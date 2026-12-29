# Work Register

Release line: master
Milestone index: 1ea7468
Canonical path: `docs/milestone-1ea7468.md`
Canonical branch or ref: master
Git upstream: origin/master
Remote tracker: none

Next session entry point: M2 is implemented and its checks passed. Commit it, record the landing evidence in its Closure Evidence in `docs/milestone-1ea7468.md`, and set it to Complete. Then start M1 with `ansible/roles/ca_gateway/defaults/main.yml`.

## Milestone

### Work

| Group | ID | Work unit | Type | Status | Ready | Deps | Done when / Evidence |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Host setup | M1 | Install and configure a gateway host with an Ansible role | Milestone | Not started | No | M2, D1, D2 | One run of the role on a fresh Rocky Linux 8.10 or Debian 13 host installs both directions through the make targets and sets the firewall, routes, beacons, and forwarding; the access checks pass, a second run changes no setting, and a missing required value stops the run before any change; [detail](#m1---install-and-configure-a-gateway-host-with-an-ansible-role) |
| Host setup | M2 | Send beacons to the clients and describe the access rules for IOCs | Milestone | In progress | No | D1 | Every instance sends beacons to the clients on its subnet without a setting, and to the addresses that its `.conf` file names; the README tells which address an IOC with its own access rules must admit, and a test shows both; [detail](#m2---send-beacons-to-the-clients-and-describe-the-access-rules-for-iocs) |

### Decisions

| ID | Decision | Decision Date |
| --- | --- | --- |
| D1 | This repository covers the settings that a gateway host needs beyond the service: beacon addresses, access rules for IOCs, firewall rules by client network, static routes, and an Ansible role. Examples and tests use simulated addresses from the documentation ranges 192.0.2.0/24, 198.51.100.0/24, and 203.0.113.0/24. Values of real hosts stay outside the repository. PVAccess gateways and an Archiver proxy are excluded. | 2026-12-29 |
| D2 | The role follows the role of `atftp-env`: it lives in `ansible/roles/`, installs through the make targets, sets the firewall for each client network, and stops before any change when a required value is missing. Unlike that role it supports Rocky Linux 8.10 and Debian 13. Both use `firewalld`, which must be active before the run. The two systems configure networks in different ways, so the role sets the routes with one `systemd` service that is the same on both. | 2026-12-29 |

### Milestone Details

#### M1 - Install and configure a gateway host with an Ansible role

Origin: 1ea7468 / M1
Identity History: none
GitHub Issue: none
Status: Not started

##### Summary

An installation takes many manual steps, and the firewall rules by client network, the routes to further subnets, and the beacon addresses are not covered at all. A role in the form of the `atftp-env` role sets them from the variables of one host.

##### Scope

The role `ansible/roles/ca_gateway` installs one gateway host for two networks, in the form of the `atftp-env` role. The caller gives these variables; the examples are simulated addresses:

| Variable | Required | Meaning | Example |
| --- | --- | --- | --- |
| `GATEWAY_LEGACY_ADDR`, `GATEWAY_NEW_ADDR` | Yes | Address of the host on each network | `192.0.2.10`, `203.0.113.10` |
| `GATEWAY_LEGACY_NETWORKS`, `GATEWAY_NEW_NETWORKS` | Yes | Subnets of each network whose hosts can use the gateway and whose IOCs can answer it | `["192.0.2.0/24", "198.51.100.0/26"]` |
| `GATEWAY_LEGACY_SEARCH`, `GATEWAY_NEW_SEARCH` | Yes | Addresses that the gateway searches for IOCs of that network: a broadcast address, or IOC addresses on further subnets | `["192.0.2.255", "198.51.100.20"]` |
| `GATEWAY_LEGACY_WRITERS`, `GATEWAY_NEW_WRITERS` | No | Addresses on each network that can write to the other network | `["192.0.2.20"]` |
| `GATEWAY_LEGACY_BEACONS`, `GATEWAY_NEW_BEACONS` | No | Addresses of clients behind a router on that network that receive beacons | `["198.51.100.20"]` |
| `GATEWAY_ROUTES` | No | Further subnets and their routers | `[{network: 198.51.100.0/26, via: 192.0.2.254}]` |
| `GATEWAY_FIREWALL_ZONE` | Yes | Zone of the interfaces | `public` |
| `GATEWAY_NETWORKS_REMOVED` | No | Subnets taken off on purpose, as in the `atftp-env` role | `[]` |
| `EPICS_ENV_PATH`, `EPICS_ENV_VERSION`, `EPICS_ENV_BASE` | Yes | EPICS-env tree on the host, whose PCAS supports the check of client addresses | `/opt/epics`, `<version>`, `<base>` |

The variables of one network go to different files, because each instance serves one network and searches the other:

| Setting | `legacy-to-new` | `new-to-legacy` |
| --- | --- | --- |
| `SERVER_ADDR` in `.conf` | `GATEWAY_NEW_ADDR` | `GATEWAY_LEGACY_ADDR` |
| `CLIENT_ADDR` in `.conf` | `GATEWAY_LEGACY_SEARCH` | `GATEWAY_NEW_SEARCH` |
| `HAG(writers)` in `.access` | `GATEWAY_NEW_WRITERS` | `GATEWAY_LEGACY_WRITERS` |
| `EPICS_CAS_BEACON_ADDR_LIST` in `.conf` | `GATEWAY_NEW_BEACONS` | `GATEWAY_LEGACY_BEACONS` |

The role covers the firewall, the static routes, the beacon addresses, `net.ipv4.ip_forward = 0`, the files of the instances `legacy-to-new` and `new-to-legacy`, and one access security file for the IOCs of each network. A role test in containers and the description in `README.md` belong to the work.

Out of scope: other systems, the installation of `firewalld` and of the EPICS-env tree, PVAccess gateways, an Archiver proxy, interface addresses, the default route, switches, and routers.

##### Completion Criteria

- A host of a listed client network reads through the gateway, and a host of another network gets no answer.
- A listed writer writes in each direction, and another address does not.
- An IOC on a further subnet is read through its route, also after a restart of the host.
- A client behind a router whose address is in the beacon variable of its network reconnects within 30 s after a gateway stop of 10 minutes.
- A value removed from the variables loses its access on the next run.
- A run with a missing or invalid required value stops before any change.

##### Dependencies And Decisions

- M2: ordering, the role relies on the beacon default of the start script.
- D1: the scope of this repository.
- D2: the form of the role and its platform.

##### Implementation Plan

Plan Status: accepted
Plan Acceptance: 2026-12-29
Implementation Authorization: 2026-12-29
Superseded Plan Artifacts: none

1. `defaults/main.yml`, `tasks/validate.yml`: the variables above. Each required value must be present, and each address, network, and route must have the form of an IPv4 value; closed by T5.
2. `tasks/preflight.yml`: stops the run unless both addresses are on the host, `firewalld` is active, both interfaces are in `GATEWAY_FIREWALL_ZONE` or in no zone while it is the default zone, the PCAS header of the tree defines `CAS_HAS_CHECK_CLIENT_IP`, `docker.service` is inactive because Docker turns `ip_forward` on, no other rule or service of the zone opens the ports 5064 or 5065, and a rule to remove is named in `GATEWAY_NETWORKS_REMOVED`; closed by T5.
3. `tasks/install.yml`: packages of each system, a copy of `Makefile`, `bin/`, `configure/`, and `site-template/` from the checkout that holds the role to `/opt/src/ca-gateway-env`, `configure/CONFIG_SITE.local`, `make init`, `make build`, and `make install`. The copy keeps the role and the make rules at one version, so the role needs no version variable. When `make src.check` finds the gateway source at another commit, the role runs `make distclean` first. A gateway restarts only when the installed program changed; closed by T1 and T2.
4. `tasks/configure.yml` with templates: `.conf`, `.pvlist`, and `.access` of both instances in `/etc/ca-gateway`, with the rules of the shipped examples. Without writers the `.access` file holds no write rule, because an empty group is a syntax error. The access security files `ioc-legacy.acf` and `ioc-new.acf` admit the gateway address of their network. An instance restarts when one of its files changed; closed by T1, T2, and T3.
5. `tasks/network.yml`: `/etc/sysctl.d/90-ca-gateway.conf` with `net.ipv4.ip_forward = 0`. After `sysctl --system` the role reads the value and stops with the names of the files that set it when it is not 0. The unit `ca-gateway-routes.service` sets and removes each route with its `ExecStart` and `ExecStop` lines, and tries again every 5 seconds after a failure, because a network can come up after it. The gateways need no order to it: they find an IOC when its route appears later. When the routes change, the role stops the unit with its earlier definition first; closed by T1, T3, and T4.
6. `tasks/firewall.yml`: four rich rules for each subnet of both networks: TCP to port 5064, UDP to port 5064, UDP to port 5065 for the beacons of the IOCs, and UDP from port 5064 for the answers to a broadcast search. The rules name no destination, because searches and beacons also go to the broadcast address. After a rule was removed, both gateways restart, because an open connection survives a reload of `firewalld`; closed by T1 and T4.
7. `tasks/services.yml`, `tasks/check.yml`: starts and enables the units, runs `make install.check`, and requires that both instances are active; closed by T1.
8. `tests/patched-tree.bash <os> <directory>`: copies the tree of the distribution 1.5.0 for that system to the directory, and replaces its PCAS by a build of the EPICS-env pin with the patch `pcas-check-client-ip`, because no distribution holds the patch yet. It builds in the test image, which gets the package `readline-devel` or `libreadline-dev`; closed by T1.
9. `tests/role.bash <os> <directory>` with `tests/role/`: applies the role from the working tree to a container with systemd and `firewalld`. Each of the two networks has a router with one further subnet, and the legacy router has a second one that is not listed; closed by T1 to T5.
10. `README.md`: requirements, variables, an example playbook, and the note that the role owns the files of the two instances; closed by T1.

##### Test Plan

One script, `tests/role.bash <os> <directory>`, runs about 45 checks for each system. T3 stops the gateways once for 10 minutes for each system. A run takes about 25 minutes for one system.

| Label | Layer | Method | Environment | Expected Result |
| --- | --- | --- | --- | --- |
| T1 | Integration | Run the role on a fresh host. Read in both directions from a host of a listed subnet, from a host behind a router, and from a host of a subnet that is not listed but has a route in `GATEWAY_ROUTES`, so that only the firewall can refuse it. Read an IOC on a further subnet. Write from a listed writer, from another address, and from an address that sends the host name of the writer. Write to an IOC that loads `ioc-legacy.acf` with `asCheckClientIP` set to 1, and to one whose rules admit another host only. | Containers with systemd and firewalld, Rocky Linux 8.10 and Debian 13 | Only the listed access works, and `ip_forward` is 0 |
| T2 | Idempotence | Run the role again with the same variables | Containers with systemd and firewalld, Rocky Linux 8.10 and Debian 13 | Files, rules, routes, and the process IDs of both gateways are unchanged |
| T3 | Integration | Restart the host and repeat the reads of T1. Start the route service while its interface is down, then bring the interface up. Then stop both gateways for 10 minutes while one client behind a router on each side monitors a PV. Only one side has a beacon address, on Rocky Linux the legacy side and on Debian the new side. | Containers with a router, Rocky Linux 8.10 and Debian 13 | The access returns after the restart, and the route appears within 15 s after the interface. The client with the beacon address shows a value within 30 s after the start of the gateways, and the other one later |
| T4 | Integration | While a client of a listed subnet monitors a PV, take that subnet off the variables with its name in `GATEWAY_NETWORKS_REMOVED`, keep its route, take a writer off, and run again. Then take a route off and run again. | Containers with systemd and firewalld, Rocky Linux 8.10 and Debian 13 | The monitor loses its connection, the removed writer is refused, the route is gone after the second run, and the rest works |
| T5 | Negative | Run with each required value empty, with an address that is not on the host, with another zone, with a tree without the patch, with `firewalld` stopped, with a later file that turns `ip_forward` on, and with a subnet taken off without its name in `GATEWAY_NETWORKS_REMOVED` | Containers with systemd and firewalld, Rocky Linux 8.10 and Debian 13 | The run stops with a message that names the cause. The host is unchanged, except in the `ip_forward` case, which is found after the installation |

These mutations of the role must each fail the named checks: no `-check_client_ip` (T1, writes), no rule for UDP from port 5064 (T1, reads with a broadcast search), a firewall rule without its source (T1, subnet that is not listed), no beacon address in the `.conf` file (T3, reconnection), a route unit that does not try again (T3, interface), and no restart after a removed rule (T4, monitor).

##### Verification Results

| Label | Observed At | Environment | Result | Evidence |
| --- | --- | --- | --- | --- |
| T1 | Not run | Containers with systemd and firewalld, Rocky Linux 8.10 and Debian 13 | Pending | none |
| T2 | Not run | Containers with systemd and firewalld, Rocky Linux 8.10 and Debian 13 | Pending | none |
| T3 | Not run | Containers with a router, Rocky Linux 8.10 and Debian 13 | Pending | none |
| T4 | Not run | Containers with systemd and firewalld, Rocky Linux 8.10 and Debian 13 | Pending | none |
| T5 | Not run | Containers with systemd and firewalld, Rocky Linux 8.10 and Debian 13 | Pending | none |

##### Closure Evidence

- none

#### M2 - Send beacons to the clients and describe the access rules for IOCs

Origin: 1ea7468 / M2
Identity History: none
GitHub Issue: none
Status: In progress

##### Summary

Two facts matter on every gateway host, with or without the role.

An instance sends no beacon to its clients as it is shipped. The option `-cip` turns the automatic beacon addresses off, and PCAS then sends the beacons to the search addresses, which are on the side of the IOCs. A client that lost its gateway waits for its own search period. The setting `EPICS_CAS_AUTO_BEACON_ADDR_LIST=YES` sends them to the subnet of `SERVER_ADDR`, and `EPICS_CAS_BEACON_ADDR_LIST` adds further addresses. While that list is empty, PCAS still sends the beacons to the search addresses as well. With two opposite instances on one host, a client then receives the beacons of both from one address.

An IOC sees a write through the gateway as a write of the gateway host. An IOC with its own access rules refuses it until the rules admit that host.

##### Scope

The beacon default in `site-template/start-gateway.in`, the variable for further beacon addresses in the example files, an example access security file for an IOC, the text in `README.md`, and checks of both in `tests/service.bash`.

Out of scope: changes on real IOCs, which stay with their owners.

##### Completion Criteria

- A client on the subnet of an instance receives its beacons without a setting in the `.conf` file, and an address in `EPICS_CAS_BEACON_ADDR_LIST` receives them as well. No other host receives them.
- `README.md` names the setting for clients behind a router, and the UDP port 5065 that client firewalls must admit.
- `README.md` names the address that an IOC must admit for each direction, and the setting `asCheckClientIP`.

##### Dependencies And Decisions

- D1: the scope of this repository.

##### Implementation Plan

Plan Status: accepted
Plan Acceptance: 2026-12-29
Implementation Authorization: 2026-12-29
Superseded Plan Artifacts: none

1. `site-template/start-gateway.in`: exports `EPICS_CAS_AUTO_BEACON_ADDR_LIST=YES` before it reads the `.conf` file, so that the file can still set another value. After it read the file, it exports `EPICS_CAS_BEACON_ADDR_LIST` with the value of `SERVER_ADDR` when the file sets no list, so that PCAS does not use the search addresses; closed by T2.
2. `site-template/example/`: `EPICS_CAS_BEACON_ADDR_LIST` as a comment in `example.conf`, `legacy-to-new.conf`, and `new-to-legacy.conf`, and a new `ioc.acf` that admits the address of the gateway host; closed by T1 and T2.
3. `bin/setup-service.bash`: installs and checks `ioc.acf` with the other examples; closed by T1.
4. `README.md`: which clients need an entry in `EPICS_CAS_BEACON_ADDR_LIST`, that client firewalls must admit UDP 5065, and which gateway address the rules of an IOC must admit; closed by T1 and T2.
5. `tests/service.bash`: a listener on UDP 5065, and an IOC that loads `ioc.acf` with `asCheckClientIP` set to 1; closed by T1 and T2.

##### Test Plan

| Label | Layer | Method | Environment | Expected Result |
| --- | --- | --- | --- | --- |
| T1 | Integration | Write from a listed address through the installed gateway to an IOC whose rules admit another host only, then to the same IOC with `ioc.acf`; write to it directly from another address | Containers, Debian 13 | Refused before, written after, and the direct write is refused |
| T2 | Integration | Listen on UDP 5065 at a client of `legacy-to-new` and at a host on the subnet that this instance searches. Run it alone with the shipped `.conf` file, then with that host in `EPICS_CAS_BEACON_ADDR_LIST`, and then both opposite instances with the shipped files | Containers, Debian 13 | The client receives beacons in each case. The other host receives none in the first case and the beacons of `legacy-to-new` in the second. In the third case each host receives the beacons of one instance, so no sequence number arrives twice. The first case fails with the start script before the change |

##### Verification Results

| Label | Observed At | Environment | Result | Evidence |
| --- | --- | --- | --- | --- |
| T1 | 2026-12-29T08:47Z | Containers: Debian 13 with EPICS base 7.0.11 and 7.0.10, Rocky Linux 8.10 with 7.0.10 | Passed, through the instance `link` of the test. The IOC refused the write while its rules admitted another host only, took it with `ioc.acf`, and refused a direct write from another host. | `tests/service.bash`, section "IOC with its own access rules" |
| T2 | 2026-12-29T08:47Z | Containers: Debian 13 with EPICS base 7.0.11 and 7.0.10, Rocky Linux 8.10 with 7.0.10; both instances on Debian 13 with 7.0.11 only | Passed. The first two cases ran with the instance `link` of the test in place of `legacy-to-new`, so that they also run with a PCAS that lacks the check of client addresses. In 20 s the client received 14 beacons and the host on the searched subnet none; with that host in the list each received 14; with both instances each host received 14 and no number twice. With the start script before the change the client received none. Without the default for the list the first check fails. | `tests/service.bash`, sections "Beacons" and "Two networks, both directions" |

##### Closure Evidence

- none

## Backlog

Backlog rows are unassigned, use the same schema, and are excluded from the
release tally.

### Work

| Group | ID | Work unit | Type | Status | Ready | Deps | Done when / Evidence |
| --- | --- | --- | --- | --- | --- | --- | --- |

### Backlog Details
