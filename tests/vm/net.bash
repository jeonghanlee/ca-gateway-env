#!/bin/bash
# Two networks of the gateway host inside one guest: bridges, and hosts in network namespaces.
set -e
br() { ip link add "$1" type bridge; ip addr add "$2" dev "$1"; ip link set "$1" up; }
ns() { ip netns add "$1"; ip -n "$1" link set lo up; }
join() { ip link add "v$3" type veth peer name "$4" netns "$1"; ip link set "v$3" master "$2" up; ip -n "$1" addr add "$5" dev "$4"; ip -n "$1" link set "$4" up; }
pair() { ip link add "$2" netns "$1" type veth peer name eth0 netns "$4"; ip -n "$1" addr add "$3" dev "$2"; ip -n "$1" link set "$2" up; ip -n "$4" addr add "$5" dev eth0; ip -n "$4" link set eth0 up; ip -n "$4" route add default via "${3%/*}"; }
br br-legacy 192.0.2.10/24; br br-new 203.0.113.10/24
for n in l-ioc l-cli l-r l-far unl n-ioc n-cli n-fake n-r n-far; do ns $n; done
join l-ioc br-legacy 1 eth0 192.0.2.20/24; join l-cli br-legacy 2 eth0 192.0.2.50/24; join l-r br-legacy 3 eth0 192.0.2.254/24
join n-ioc br-new 4 eth0 203.0.113.30/24; join n-cli br-new 5 eth0 203.0.113.20/24; join n-fake br-new 6 eth0 203.0.113.40/24; join n-r br-new 7 eth0 203.0.113.254/24
pair l-r far 198.51.100.62/26 l-far 198.51.100.20/26; pair l-r unl 198.51.100.190/26 unl 198.51.100.140/26; pair n-r far 198.51.100.126/26 n-far 198.51.100.80/26
for r in l-r n-r; do ip netns exec $r sysctl -qw net.ipv4.ip_forward=1; done
