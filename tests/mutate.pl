#!/usr/bin/env perl
#
# Runs the mutations of a table against copies of the repository files, and compares the
# checks that fail in each copy with the checks that the table names.
#
use strict;
use warnings;
use Cwd qw(abs_path);
use File::Basename qw(dirname);
use File::Copy qw(copy);
use File::Path qw(make_path);
use Getopt::Long qw(GetOptionsFromArray);
use JSON::PP;
use POSIX ();
use Pod::Usage qw(pod2usage);

my $TOP           = dirname(dirname(abs_path($0)));
my $DEFAULT_TABLE = "$TOP/tests/service-mutations.json";
my $DEFAULT_WORK  = "$TOP/work/tmp/mutations";
my $HASH_COMMAND  = 'sha256sum';
my $EXEC_FAILURE  = 127;
# Note that a helper of the test adds when it reaches its limit.
my $LIMIT_NOTE = qr/\(no [a-z ]+ in \d+ s\)/;
# Status with which the test reports that its environment failed.
my $TEST_SETUP_FAILURE = 2;
my %EXIT = (predicted => 0, differs => 1, usage => 2);

sub read_bytes {
    my ($path) = @_;
    open(my $fh, '<:raw', $path) or die "$path: $!\n";
    my $data = do { local $/; <$fh> };
    close($fh) or die "$path: $!\n";
    return $data;
}

sub write_bytes {
    my ($path, $data) = @_;
    open(my $fh, '>:raw', $path) or die "$path: $!\n";
    print {$fh} $data or die "$path: $!\n";
    close($fh) or die "$path: $!\n";
    return;
}

sub exec_or_exit {
    my (@command) = @_;
    {
        no warnings 'exec';
        exec { $command[0] } @command;
    }
    POSIX::_exit($EXEC_FAILURE);
}

# Runs a command without a shell and returns its exit status and its output.
sub run_capture {
    my (@command) = @_;
    my $pid = open(my $out, '-|');
    defined $pid or die "$command[0]: fork: $!\n";
    exec_or_exit(@command) if !$pid;
    my $text = do { local $/; <$out> };
    close($out);
    die "$command[0]: terminated by signal " . ($? & 127) . "\n" if $? & 127;
    return ($? >> 8, defined $text ? $text : '');
}

# Runs a command without a shell, with its output and its errors in one file.
sub run_logged {
    my ($log, @command) = @_;
    my $pid = fork();
    defined $pid or die "$command[0]: fork: $!\n";
    if (!$pid) {
        open(STDOUT, '>', $log)       or POSIX::_exit($EXEC_FAILURE);
        open(STDERR, '>&', \*STDOUT) or POSIX::_exit($EXEC_FAILURE);
        exec_or_exit(@command);
    }
    my $waited;
    do { $waited = waitpid($pid, 0) } while ($waited == -1 && $! == POSIX::EINTR());
    die "$command[0]: terminated by signal " . ($? & 127) . "\n" if $? & 127;
    return $? >> 8;
}

sub sha256 {
    my ($path) = @_;
    my ($status, $text) = run_capture($HASH_COMMAND, '--', $path);
    die "$HASH_COMMAND: exit $status\n" if $status;
    my ($hex) = $text =~ /^\\?([0-9a-f]{64})\s/ or die "$HASH_COMMAND: bad output\n";
    return $hex;
}

sub is_list_of_strings {
    my ($value) = @_;
    return 0 if ref $value ne 'ARRAY';
    return !grep { !defined $_ || ref $_ } @{$value};
}

# Reads the table and returns its rows after a check of every field.
sub read_table {
    my ($path) = @_;
    my $table = eval { JSON::PP->new->decode(read_bytes($path)) };
    defined $table or die "$path: $@";
    ref $table eq 'HASH' && ref $table->{mutations} eq 'ARRAY'
        or die "$path: no list \"mutations\"\n";
    my %seen;
    for my $row (@{ $table->{mutations} }) {
        ref $row eq 'HASH' or die "$path: a mutation is not an object\n";
        for my $key (qw(id file tree old new)) {
            defined $row->{$key} && !ref $row->{$key} or die "$path: \"$key\" is not a string\n";
        }
        my $id = $row->{id};
        $id =~ /^[a-z0-9][a-z0-9-]*$/ or die "$path: invalid id: $id\n";
        !$seen{$id}++             or die "$path: id occurs twice: $id\n";
        $row->{file} !~ m{^/|(?:^|/)\.\.(?:/|$)} or die "$path: $id: invalid file\n";
        $row->{tree} =~ /^(?:distribution|patched)$/ or die "$path: $id: invalid tree\n";
        is_list_of_strings($row->{intended}) && @{ $row->{intended} }
            or die "$path: $id: \"intended\" is not a list of checks\n";
        is_list_of_strings($row->{also}) or die "$path: $id: \"also\" is not a list of checks\n";
        JSON::PP::is_bool($row->{limit}) or die "$path: $id: \"limit\" is not true or false\n";
    }
    return @{ $table->{mutations} };
}

# Copies the files of the repository that git tracks or does not ignore to a new directory.
sub copy_tracked {
    my ($target) = @_;
    my ($status, $text) = run_capture('git', '-C', $TOP, 'ls-files', '-z', '--cached', '--others', '--exclude-standard');
    my @names = $status ? () : split /\0/, $text;
    @names or die "git lists no file in $TOP; run this program in a clone of the repository\n";
    for my $name (@names) {
        my $source = "$TOP/$name";
        next if !-f $source;
        make_path(dirname("$target/$name"));
        copy($source, "$target/$name") or die "$target/$name: $!\n";
        chmod((stat $source)[2] & 07777, "$target/$name") or die "$target/$name: $!\n";
    }
    return;
}

# Applies one change, which must match exactly one place.
sub mutate {
    my ($path, $row) = @_;
    my $data  = read_bytes($path);
    my $count = () = $data =~ /\Q$row->{old}\E/g;
    $count == 1 or die "$row->{id}: the old text occurs $count times in $row->{file}\n";
    my $at = index($data, $row->{old});
    substr($data, $at, length $row->{old}, $row->{new});
    my $mode = (stat $path)[2] & 07777;
    write_bytes($path, $data);
    chmod($mode, $path) or die "$path: $!\n";
    return;
}

# Compares the failed checks of a run with the row and returns the differences.
sub compare {
    my ($row, $log) = @_;
    my %failed;
    for my $line (split /\n/, $log) {
        $failed{$1} = $line if $line =~ /^FAIL  (.+?) \| /;
    }
    my %expected = map { $_ => 1 } @{ $row->{intended} }, @{ $row->{also} };
    my @differences;
    push @differences, map {"did not fail: $_"} grep { !$failed{$_} } sort keys %expected;
    push @differences, map {"failed as well: $_"} grep { !$expected{$_} } sort keys %failed;
    for my $name (grep { $failed{$_} } @{ $row->{intended} }) {
        my $noted = $failed{$name} =~ $LIMIT_NOTE ? 1 : 0;
        push @differences, "the note of the limit is missing: $name" if $row->{limit} && !$noted;
        push @differences, "failed at the limit: $name" if !$row->{limit} && $noted;
    }
    return ([ sort keys %failed ], \@differences);
}

sub run_row {
    my ($row, $options) = @_;
    my $dir = "$options->{work}/$row->{id}";
    !-e $dir or die "$dir exists; remove it or name another --work\n";
    copy_tracked("$dir/src");
    my $file   = "$dir/src/$row->{file}";
    my $before = sha256($file);
    mutate($file, $row);
    my $after = sha256($file);
    $after ne $before or die "$row->{id}: the change left $row->{file} as it was\n";

    my @command = ('bash', "$dir/src/tests/service.bash", $options->{os});
    my $tree = $row->{tree} eq 'patched' ? $options->{patched} : $options->{tree};
    push @command, $tree if defined $tree;
    my $status = run_logged("$dir/run.log", @command);
    my $log    = read_bytes("$dir/run.log");
    my ($checks, $failures) = $log =~ /^checks: (\d+), failures: (\d+)$/m;
    my ($failed, $differences) = compare($row, $log);
    my $verdict =
          !defined $checks || $status == $TEST_SETUP_FAILURE ? 'incomplete'
        : @{$differences}                                      ? 'differs'
        :                                                        'predicted';
    # A run that did not reach its end says nothing about the checks.
    $differences = [] if $verdict eq 'incomplete';
    my %result = (
        id          => $row->{id},
        file        => $row->{file},
        os          => $options->{os},
        tree        => $row->{tree},
        sha256      => $before,
        mutated     => $after,
        run         => sha256($file),
        status      => $status,
        checks      => $checks,
        failures    => $failures,
        failed      => $failed,
        differences => $differences,
        verdict     => $verdict,
    );
    write_bytes("$dir/result.json", JSON::PP->new->canonical->pretty->encode(\%result));
    print "$row->{id}: $verdict",
        (defined $checks ? " (checks $checks, failures $failures)" : " (status $status)"), "\n";
    print "  $_\n" for @{$differences};
    return $verdict;
}

sub main {
    my (@arguments) = @_;
    my %options = (table => $DEFAULT_TABLE, work => $DEFAULT_WORK);
    GetOptionsFromArray(
        \@arguments,
        'table=s'        => \$options{table},
        'work=s'         => \$options{work},
        'os=s'           => \$options{os},
        'tree=s'         => \$options{tree},
        'patched-tree=s' => \$options{patched},
        'list'           => \$options{list},
        'help'           => \$options{help},
    ) or do {
        pod2usage(-exitval => 'NOEXIT', -verbose => 0, -output => \*STDERR);
        return $EXIT{usage};
    };
    if ($options{help}) {
        pod2usage(-exitval => 'NOEXIT', -verbose => 2, -noperldoc => 1, -output => \*STDOUT);
        return $EXIT{predicted};
    }
    my @rows = read_table($options{table});
    if ($options{list}) {
        printf "%-22s %-13s %s\n", $_->{id}, $_->{tree}, join('; ', @{ $_->{intended} }) for @rows;
        return $EXIT{predicted};
    }
    defined $options{os} && @arguments or die "an --os and a mutation, or \"all\", are required; see --help\n";
    my %by_id    = map { $_->{id} => $_ } @rows;
    my @selected = (@arguments == 1 && $arguments[0] eq 'all') ? @rows : map {
        $by_id{$_} or die "no mutation \"$_\" in $options{table}\n";
    } @arguments;
    for my $row (@selected) {
        $row->{tree} ne 'patched' || defined $options{patched}
            or die "$row->{id} needs --patched-tree\n";
    }
    make_path($options{work});
    my $differs = 0;
    for my $row (@selected) {
        $differs++ if run_row($row, \%options) ne 'predicted';
    }
    return $differs ? $EXIT{differs} : $EXIT{predicted};
}

my $status;
eval {
    $status = main(@ARGV);
    defined $status or die "internal error: main returned no exit status\n";
    1;
} or do {
    my $error = $@;
    print STDERR "mutate.pl: $error";
    $status = $EXIT{usage};
};
exit $status;

__END__

=head1 NAME

mutate.pl - prove that the checks of the service test can fail

=head1 SYNOPSIS

tests/mutate.pl --list

tests/mutate.pl --os <os> [--tree <dir>] [--patched-tree <dir>] <id>... | all

=head1 DESCRIPTION

This program runs in a clone of the repository, because git names the files that it
copies: the tracked ones and the new ones that no rule ignores. Each mutation of the table changes one place of the test. For each one, this program
copies the files that git tracks or does not ignore to a new directory, applies the change, runs
F<tests/service.bash> of the copy, and compares the checks that failed with the checks
that the table names. It writes F<run.log> and F<result.json> beside each copy.

Run the unchanged test first: a check that fails without a mutation proves nothing here.

=head1 OPTIONS

=over 4

=item B<--os> I<os>

System of the test, as for F<tests/service.bash>.

=item B<--tree> I<dir>

Directory of EPICS-env-distribution. Without it the test uses its own default.

=item B<--patched-tree> I<dir>

Tree of F<tests/patched-tree.bash>, for the mutations that the list marks C<patched>.

=item B<--table> I<file>

Table of mutations. The default is F<tests/service-mutations.json>.

=item B<--work> I<dir>

Directory for the copies. The default is F<work/tmp/mutations>. A copy that exists stops
the program.

=item B<--list>

Print the mutations of the table and run nothing.

=item B<--help>

Print this text.

=back

=head1 TABLE

The table is a JSON object with one list, C<mutations>. Each row is an object with these
keys:

=over 4

=item C<id>

Name of the mutation and of its directory: lower-case letters, digits, and hyphens.

=item C<file>

File that the mutation changes, as a path from the top of the repository.

=item C<tree>

C<distribution> or C<patched>: the tree that the run uses. The checks of both directions
run with a patched tree only.

=item C<old>, C<new>

Text to replace, and its replacement. The old text must occur exactly once in the file.

=item C<intended>

Names of the checks that the mutation is written to fail.

=item C<also>

Names of further checks that fail as a consequence. A check outside both lists must pass.

=item C<limit>

C<true> when each intended check must fail at the limit of a wait, which its output shows
with a note such as C<(no change in 30 s)>. C<false> when it must fail without this note.

=back

=head1 OUTPUT

One line for each mutation, with one of these results:

=over 4

=item C<predicted>

The checks of both lists failed and no other, and the intended checks hold the note or
lack it as C<limit> says. This is the result that every row must have.

=item C<differs>

Other checks failed than the table names, or the note differs. The lines below the result
name each difference. Either the check is too weak, or the row is wrong.

=item C<incomplete>

The test stopped before its last check, or reported that its environment failed. The run
says nothing about the checks; run the mutation again.

=back

=head1 EXIT STATUS

=over 4

=item Z<>0

Every selected mutation failed the checks that the table names, and no other check.

=item Z<>1

A mutation failed other checks than the table names, or its run did not reach the end.

=item Z<>2

The arguments or the table are invalid, a change did not match exactly one place, or a
command could not run.

=back

=cut
