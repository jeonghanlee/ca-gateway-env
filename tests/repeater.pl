#!/usr/bin/env perl
# Watches and drives the CA repeater of this host. It needs root, for the packet socket.
#
# Usage: repeater.pl listen <seconds>
#        repeater.pl beacon
#
# listen prints "ready", and then the local port of each client that the repeater confirms
# a registration to. beacon sends one beacon to the repeater, and prints the local ports
# that the repeater passes it to.
use strict;
use warnings;
use Socket;
use Time::HiRes qw(time);

use constant {
    PF_PACKET_FAMILY => 17,
    ETH_P_IP_NETWORK => 0x0008,
    REPEATER_PORT    => 5065,
    CA_BEACON        => 13,
    CA_CONFIRM       => 17,
    CA_VERSION       => 13,
    PASS_SECONDS     => 2,
};

my ( $mode, $seconds ) = @ARGV;
die "usage: $0 listen <seconds> | beacon\n"
    unless defined $mode && ( $mode eq 'beacon' || $mode eq 'listen' && defined $seconds );
socket( my $packets, PF_PACKET_FAMILY, SOCK_RAW, ETH_P_IP_NETWORK ) or die "packet socket: $!\n";

# Returns the source port, the target port, and the CA header of the next UDP packet with a
# CA header, or nothing when the time is over.
sub next_message {
    my ($end) = @_;
    while ( time < $end ) {
        my $ready = '';
        vec( $ready, fileno $packets, 1 ) = 1;
        next unless select( $ready, undef, undef, 0.3 );
        defined recv( $packets, my $frame, 2000, 0 ) or die "recv: $!\n";
        my $ip = substr $frame, 14;
        next unless length $ip >= 20 && ord( substr $ip, 9, 1 ) == 17;
        my $udp = 4 * ( ord($ip) & 0x0f );
        next unless length $ip >= $udp + 24;
        return ( unpack( 'nn', substr $ip, $udp, 4 ), unpack( 'nnnnNN', substr $ip, $udp + 8, 16 ) );
    }
    return;
}

$| = 1;
my %seen;
if ( $mode eq 'listen' ) {
    print "ready\n";
    my $end = time + $seconds;
    while ( my ( undef, $target, $command ) = next_message($end) ) {
        print "$target\n" if $command == CA_CONFIRM && !$seen{$target}++;
    }
    exit 0;
}
# The number tells this beacon apart from the beacons of the IOCs.
my $number = $$ * 65536 + int rand 65536;
socket( my $sender, PF_INET, SOCK_DGRAM, getprotobyname('udp') ) or die "socket: $!\n";
send( $sender, pack( 'nnnnNN', CA_BEACON, 0, CA_VERSION, 0, $number, 0 ), 0,
    pack_sockaddr_in( REPEATER_PORT, inet_aton('127.0.0.1') ) )
    or die "send: $!\n";
my $end = time + PASS_SECONDS;
while ( my ( undef, $target, $command, undef, undef, undef, $sequence ) = next_message($end) ) {
    $seen{$target} = 1 if $target != REPEATER_PORT && $command == CA_BEACON && $sequence == $number;
}
print join( ' ', sort keys %seen ), "\n";
