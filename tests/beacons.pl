#!/usr/bin/env perl
# Prints "ready" once it listens, and then the sequence number of each Channel Access
# beacon that arrives from one address during the given time.
#
# Usage: beacons.pl <address of the sender> <seconds>
use strict;
use warnings;
use IO::Socket::INET;

my ( $sender, $seconds ) = @ARGV;
my $socket = IO::Socket::INET->new(
    LocalPort => 5065, Proto => 'udp', ReuseAddr => 1, ReusePort => 1 )
    or die "cannot listen on UDP 5065: $@\n";
$| = 1;
print "ready\n";
$SIG{ALRM} = sub { exit 0 };
alarm $seconds;
while ( $socket->recv( my $message, 1024 ) ) {
    next if $socket->peerhost ne $sender || length $message < 16;
    my ( $command, $sequence ) = ( unpack 'n4 N2', $message )[ 0, 4 ];
    print "$sequence\n" if $command == 13;
}
