# Work Register

Release line: master
Milestone index: 1ea7468
Canonical path: `docs/milestone-1ea7468.md`
Canonical branch or ref: master
Git upstream: origin/master
Remote tracker: none

Next session entry point: Review the plan of M4 in `docs/milestone-1ea7468.md` with the owner, then the plan of M5.

## Milestone

### Work

| Group | ID | Work unit | Type | Status | Ready | Deps | Done when / Evidence |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Host setup | M1 | Install and configure a gateway host with an Ansible role | Milestone | Complete | No | M2, D1, D2 | One run of the role on a fresh Rocky Linux 8.10 or Debian 13 host installs both directions through the make targets and sets the firewall, routes, beacons, and forwarding; the access checks pass, a second run changes no setting, and a missing required value stops the run before any change; [detail](#m1---install-and-configure-a-gateway-host-with-an-ansible-role) |
| Host setup | M2 | Send beacons to the clients and describe the access rules for IOCs | Milestone | Complete | No | D1 | Every instance sends beacons to the clients on its subnet without a setting, and to the addresses that its `.conf` file names; the README tells which address an IOC with its own access rules must admit, and a test shows both; [detail](#m2---send-beacons-to-the-clients-and-describe-the-access-rules-for-iocs) |
| Tests | M3 | Name the cause in the checks of refused starts | Milestone | Complete | No | | Each refused start of `tests/service.bash` fails its check when it is refused for another reason; [detail](#m3---name-the-cause-in-the-checks-of-refused-starts) |
| Tests | M4 | Replace the fixed waits of the service test | Milestone | Not started | Yes | | `tests/service.bash` waits for an observable sign in place of each fixed wait that has one; [detail](#m4---replace-the-fixed-waits-of-the-service-test) |
| Host setup | M5 | Run the CA repeater as a service of its own | Milestone | Not started | Yes | D1, D3 | One `caRepeater` service serves both instances: a restart of one instance does not take the beacons from the other, no instance leaves a defunct process, and the role changes a host with the earlier service to this form; [detail](#m5---run-the-ca-repeater-as-a-service-of-its-own) |
| Tests | M7 | Move the Rocky Linux 10 test to 10.3 | Milestone | Blocked | No | G1 | The service test and its CI job run in a Rocky Linux 10.3 container with a tree for 10.3, and pass with the checks of both directions; [detail](#m7---move-the-rocky-linux-10-test-to-103) |
| Tests | G1 | A release of EPICS-env-distribution with a tree for Rocky Linux 10.3 | External gate | Open | No | | The owner publishes the release; [detail](#g1---a-release-of-epics-env-distribution-with-a-tree-for-rocky-linux-103) |

### Decisions

| ID | Decision | Decision Date |
| --- | --- | --- |
| D1 | This repository covers the settings that a gateway host needs beyond the service: beacon addresses, access rules for IOCs, firewall rules by client network, static routes, and an Ansible role. Examples and tests use simulated addresses from the documentation ranges 192.0.2.0/24, 198.51.100.0/24, and 203.0.113.0/24. Values of real hosts stay outside the repository. PVAccess gateways and an Archiver proxy are excluded. | 2026-12-29 |
| D2 | The role follows the role of `atftp-env`: it lives in `ansible/roles/`, installs through the make targets, sets the firewall for each client network, and stops before any change when a required value is missing. Unlike that role it supports Rocky Linux 8.10 and Debian 13. Both use `firewalld`, which must be active before the run. The two systems configure networks in different ways, so the role sets the routes with one `systemd` service that is the same on both. | 2026-12-29 |
| D3 | The CA repeater runs as a `systemd` service of its own. Each instance names it with `Wants` and `After`, not with `Requires`, so that an administrator can stop it without the instances. It keeps running after the instances stop, because other CA clients of the host can use it. A client registers at a repeater only once, so the service starts the running instances again whenever a new repeater holds the port. | 2026-12-31 |

### Assignment History

| Work Identity | From Canonical | To Canonical | Target Commit | Authority Moved At |
| --- | --- | --- | --- | --- |
| M3 | `docs/milestone-1ea7468.md`, Backlog | `docs/milestone-1ea7468.md`, Milestone | this synchronization commit | this synchronization commit |
| M4 | `docs/milestone-1ea7468.md`, Backlog | `docs/milestone-1ea7468.md`, Milestone | this synchronization commit | this synchronization commit |

### Milestone Details

#### M1 - Install and configure a gateway host with an Ansible role

Origin: 1ea7468 / M1
Identity History: none
GitHub Issue: none
Status: Complete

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

1. `defaults/main.yml`, `tasks/validate.yml`: the variables above. Each required value must be present, each address, network, and route must have the form of an IPv4 value, the two addresses must differ, and a route must name the address of a network; closed by T5.
2. `tasks/preflight.yml`: stops the run unless both addresses are on the host, `firewalld` is active, both interfaces are in `GATEWAY_FIREWALL_ZONE` or in no zone while it is the default zone, the PCAS header of the tree defines `CAS_HAS_CHECK_CLIENT_IP`, `docker.service` is inactive because Docker turns `ip_forward` on, each router is on a subnet of the host, the zone does not open the ports 5064 or 5065 in another way (its target, a port, service, or protocol, or a rule, also with a range of ports or for everything from a source), no other zone has a source, because `firewalld` applies it before the zone of the interface, and a rule to remove is named in `GATEWAY_NETWORKS_REMOVED`; closed by T5.
3. `tasks/install.yml`: packages of each system, a copy of `Makefile`, `bin/`, `configure/`, and `site-template/` from the checkout that holds the role to `/opt/src/ca-gateway-env`, `configure/CONFIG_SITE.local`, `make init`, `make build`, and `make install`. The copy keeps the role and the make rules at one version, so the role needs no version variable. When `make src.check` finds the gateway source at another commit, the role runs `make distclean` first. Before the first change it removes the record of the last start (item 7) of each instance whose program or files changed since, for example by an operator; closed by T1, T2, and T4.
4. `tasks/configure.yml` with templates: `.conf`, `.pvlist`, and `.access` of both instances in `/etc/ca-gateway`, with the rules of the shipped examples. Without writers the `.access` file holds no write rule, because an empty group is a syntax error. The access security files `ioc-legacy.acf` and `ioc-new.acf` admit the gateway address of their network. Closed by T1, T2, and T3.
5. `tasks/network.yml`: `/etc/sysctl.d/90-ca-gateway.conf` with `net.ipv4.ip_forward = 0`. After `sysctl --system` the role reads the value, and the last setting that the boot would apply from the `sysctl.d` directories. It stops with the names of the files that turn the forwarding on when one of the two is not 0. The unit `ca-gateway-routes.service` sets each route, and tries again every 5 seconds after a failure, because a network can come up after it. The gateways need no order to it: they find an IOC when its route appears later. When the routes change, the role compares the unit with the variables and removes each route that is no longer listed; closed by T1, T3, and T4.
6. `tasks/firewall.yml`: four rich rules for each subnet of both networks: TCP to port 5064, UDP to port 5064, UDP to port 5065 for the beacons of the IOCs, and UDP from port 5064 for the answers to a broadcast search. The rules name no destination, because searches and beacons also go to the broadcast address. Before it removes a rule, the role removes the records of the last start (item 7), so that both gateways restart, because an open connection survives a reload of `firewalld`. A later run does so as well when this one stops early; closed by T1 and T4.
7. `tasks/services.yml`, `tasks/check.yml`: starts and enables the units, and records the state of the program and the files with which each instance started in `/var/lib/ca-gateway`. An instance restarts when its record is missing or differs. Then the role runs `make install.check`, and requires that both instances are active; closed by T1.
8. `tests/patched-tree.bash <os> <directory>`: copies the tree of the distribution 1.5.0 for that system to the directory, and replaces its PCAS by a build of the EPICS-env pin with the patch `pcas-check-client-ip`, because no distribution holds the patch yet. It builds in the test image, which gets the package `readline-devel` or `libreadline-dev`; closed by T1.
9. `tests/role.bash <os> <directory>` with `tests/role/`: applies the role from the working tree to a container with systemd and `firewalld`. Each of the two networks has a router with one further subnet, and the legacy router has a second one that is not listed; closed by T1 to T5.
10. `README.md`: requirements, variables, an example playbook, and the note that the role owns the files of the two instances; closed by T1.

##### Test Plan

One script, `tests/role.bash <os> <directory>`, runs 57 checks for each system. T3 stops the gateways once for 10 minutes for each system. A run takes about 20 minutes for one system.

| Label | Layer | Method | Environment | Expected Result |
| --- | --- | --- | --- | --- |
| T1 | Integration | Run the role on a fresh host. Read in both directions from a host of a listed subnet, from a host behind a router, and from a host of a subnet that is not listed but has a route in `GATEWAY_ROUTES`, so that only the firewall can refuse it. Read an IOC on a further subnet. Write from a listed writer, from another address, and from an address that sends the host name of the writer. Write to an IOC that loads `ioc-legacy.acf` with `asCheckClientIP` set to 1, and to one whose rules admit another host only. | Containers with systemd and firewalld, Rocky Linux 8.10 and Debian 13 | Only the listed access works, and `ip_forward` is 0 |
| T2 | Idempotence | Run the role again with the same variables | Containers with systemd and firewalld, Rocky Linux 8.10 and Debian 13 | Files, rules, routes, and the process IDs of both gateways are unchanged |
| T3 | Integration | Restart the host and repeat the reads of T1. Start the route service while its interface is down, then bring the interface up. Then stop both gateways for 10 minutes while one client behind a router on each side monitors a PV. Only one side has a beacon address, on Rocky Linux the legacy side and on Debian the new side. | Containers with a router, Rocky Linux 8.10 and Debian 13 | The access returns after the restart, and the route appears within 15 s after the interface. The client with the beacon address shows a value within 30 s after the start of the gateways, and the other one later |
| T4 | Integration | While a client of a listed subnet monitors a PV, take that subnet off the variables with its name in `GATEWAY_NETWORKS_REMOVED`, keep its route, take a writer off, and run again. Then take a route off and run again. Let an operator admit another writer in an `.access` file and restart the instance, and run again. Remove the permanent rules of a subnet without a reload, as after a run that stopped early, and run again with this subnet taken off. | Containers with systemd and firewalld, Rocky Linux 8.10 and Debian 13 | The monitor loses its connection, the removed writer is refused, the route is gone after the second run, and the rest works. The writer of the operator is refused, and the monitor of the second subnet loses its connection |
| T5 | Negative | Run with each required value empty, with an address that is not on the host, with another zone, with a tree without the patch, with `firewalld` stopped, with the same address twice, with a route to an address inside a network, with a router on no subnet of the host, with a zone whose target is `ACCEPT`, with a rule that admits everything from a subnet, with a subnet that is a source of another zone, with a later file that turns `ip_forward` on, now or at the next boot, and with a subnet taken off without its name in `GATEWAY_NETWORKS_REMOVED` | Containers with systemd and firewalld, Rocky Linux 8.10 and Debian 13 | The run stops with a message that names the cause. The host is unchanged, except in the `ip_forward` case, which is found after the installation |

These mutations of the role must each fail the named checks: no `-check_client_ip` (T1, writes), no rule for UDP from port 5064 (T1, reads with a broadcast search), a firewall rule without its source (T1, subnet that is not listed), no beacon address in the `.conf` file (T3, reconnection), a route unit that does not try again (T3, interface), and no restart after a removed rule (T4, monitor). Each of the six failed its named checks on Debian 13 between 2026-12-29T11:01Z and 2026-12-29T12:15Z, with a stop of 20 s, and of 300 s for the beacon address.

##### Verification Results

| Label | Observed At | Environment | Result | Evidence |
| --- | --- | --- | --- | --- |
| T1 | 2026-12-29T23:42Z (Debian), 2026-12-30T00:06Z (Rocky) | Containers with systemd and firewalld, Rocky Linux 8.10 and Debian 13 | Passed. Listed hosts read in both directions, also behind the routers, and an IOC on a further subnet was read. The host of the subnet that is not listed got no answer. Only the listed writers wrote, and a sent host name gave no write. The IOC with the generated rules took the write, and the one that admits another host refused it. | `tests/role.bash`, 57 checks, 0 failures on each system |
| T2 | 2026-12-29T23:42Z (Debian), 2026-12-30T00:06Z (Rocky) | Containers with systemd and firewalld, Rocky Linux 8.10 and Debian 13 | Passed. Ansible reported no change, and files, rules, routes, and process IDs were the same. | `tests/role.bash`, 57 checks, 0 failures on each system |
| T3 | 2026-12-29T23:42Z (Debian), 2026-12-30T00:06Z (Rocky) | Containers with a router, Rocky Linux 8.10 and Debian 13 | Passed. The access returned after the restart, and the routes appeared after the late interface. After a stop of 600 s the client with a beacon address showed a value after 1 s on both systems, and the other one after 182 s (Debian) and 181 s (Rocky). | `tests/role.bash`, 57 checks, 0 failures on each system |
| T4 | 2026-12-29T23:42Z (Debian), 2026-12-30T00:06Z (Rocky) | Containers with systemd and firewalld, Rocky Linux 8.10 and Debian 13 | Passed. The open monitor of the removed network lost its connection, the removed writer and network were refused, the removed route was gone, and the rest worked. The writer of the operator was refused after the next run, and the run after the interrupted removal closed the open connection. These runs had no path to the package servers. | `tests/role.bash`, 57 checks, 0 failures on each system |
| T5 | 2026-12-29T23:42Z (Debian), 2026-12-30T00:06Z (Rocky) | Containers with systemd and firewalld, Rocky Linux 8.10 and Debian 13 | Passed. Each of 20 runs with a missing or invalid value or host setting stopped with its cause and left the host unchanged. A network taken off without its name, and a later file that turns the forwarding on, now or at the next boot, also stopped the run. | `tests/role.bash`, 57 checks, 0 failures on each system |

##### Closure Evidence

- Commit `1f1d128` (role) and commit `16554ff` (order of the output in the tests) are on `origin/master`, observed 2026-12-30T03:16Z after a fetch.
- The GitHub Actions runs 52669027187 (Debian 13) and 52669027182 (Rocky Linux 8.10) of `16554ff` passed with 51 checks each. They run `tests/service.bash`. The run 52651787306 (Debian 13) of `1f1d128` failed at one check of that test, which `16554ff` corrects.
- The role test runs in no GitHub Actions workflow. Its results are the Verification Results above.

#### M2 - Send beacons to the clients and describe the access rules for IOCs

Origin: 1ea7468 / M2
Identity History: none
GitHub Issue: none
Status: Complete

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

- Commit `52e6ba1` is on `origin/master`, observed 2026-12-29T09:26Z after a fetch.
- The GitHub Actions runs 52491007326 (Debian 13) and 52491007208 (Rocky Linux 8.10) of this commit passed with 51 checks each. The check of both instances needs a PCAS that supports the check of client addresses, and ran only in the local test.

#### M3 - Name the cause in the checks of refused starts

Origin: 1ea7468 / M3
Identity History: none
GitHub Issue: none
Status: Complete

##### Summary

The checks `nolist`, `noread`, and `noaddr` of `tests/service.bash` require only `exit=1`. A start that is refused for another reason passes them.

##### Scope

The three checks of refused starts in `tests/service.bash`: each also requires its own cause.

Out of scope: the messages themselves, and other checks.

##### Completion Criteria

- Each check fails when its instance is refused for the cause of another one.

##### Dependencies And Decisions

- Priority decided 2026-12-31 (2026-12-30 PST): M3, M4, and M5 are done in this order. The order is no dependency.

##### Implementation Plan

Plan Status: accepted
Plan Acceptance: 2026-12-31
Implementation Authorization: 2026-12-31
Superseded Plan Artifacts: none

1. `tests/service.bash`: `noread` and `noaddr` require the message of `start-gateway` in the journal, which names the file or the variable. For `nolist`, `systemd` reports only `Assertion failed` and names no file, so this check requires that message and that the PV list is the only one of the three files that is missing; closed by T1 and T2.

##### Test Plan

| Label | Layer | Method | Environment | Expected Result |
| --- | --- | --- | --- | --- |
| T1 | Integration | Run `tests/service.bash` | Containers, Debian 13 and Rocky Linux 8.10 | Every check passes |
| T2 | Integration | In a copy of the test, give each of the three instances the fault of another one. In a second copy, remove the access file of `nolist` and keep its PV list | Containers, Debian 13 and Rocky Linux 8.10 | The check of each changed instance fails |

##### Verification Results

| Label | Observed At | Environment | Result | Evidence |
| --- | --- | --- | --- | --- |
| T1 | 2026-12-31T02:02Z (2026-12-30 18:02 PST) | Containers, Debian 13 and Rocky Linux 8.10, EPICS base 7.0.10 | Passed, 55 checks on each system | `tests/service.bash`, section "Unsafe configuration" |
| T2 | 2026-12-31T02:02Z (2026-12-30 18:02 PST) | Containers, Debian 13 and Rocky Linux 8.10, EPICS base 7.0.10 | Passed. With exchanged faults the three new checks failed and named the other cause, while the earlier checks of the same instances passed. With the access file of `nolist` missing in place of its PV list, only the new check of `nolist` failed, with `missing: access`. The result was the same on both systems | Copies of `tests/service.bash` in which only the line that sets the faults differs |

##### Closure Evidence

- Commit `e7ae1c9` is on `origin/master`, observed 2026-12-31T02:57Z (2026-12-30 18:57 PST) after a fetch.
- The GitHub Actions runs 52890170441 (Debian 13) and 52890170488 (Rocky Linux 8.10) of this commit passed with 55 checks each, and the three new checks passed in both.

#### M4 - Replace the fixed waits of the service test

Origin: 1ea7468 / M4
Identity History: none
GitHub Issue: none
Status: Not started

##### Summary

`tests/service.bash` waits a fixed number of seconds at 12 places. On a slow host a step can need longer, and its check then fails without a defect.

##### Scope

The fixed waits of `tests/service.bash`, each with the check that reads the result.

Out of scope: the 20 s for which the test counts beacons, and `tests/role.bash`.

##### Completion Criteria

- Each fixed wait that has an observable sign of completion waits for this sign, up to a stated limit.
- Each fixed wait that stays has its reason in a comment.

##### Dependencies And Decisions

- Priority decided 2026-12-31 (2026-12-30 PST): M3, M4, and M5 are done in this order. The order is no dependency.

##### Implementation Plan

Plan Status: draft
Plan Acceptance: none
Implementation Authorization: none
Superseded Plan Artifacts: none

1. `tests/service.bash`: name the sign of completion for each wait, such as a line in the log after a reload or the value at the IOC, and wait for it; closed by T1 and T2.

##### Test Plan

| Label | Layer | Method | Environment | Expected Result |
| --- | --- | --- | --- | --- |
| T1 | Integration | Run `tests/service.bash` | Containers, Debian 13 and Rocky Linux 8.10 | Every check passes |
| T2 | Integration | Run a copy in which a step that a check waits for never completes | Containers, Debian 13 and Rocky Linux 8.10 | The check fails at its limit, and the later checks still run |

##### Verification Results

| Label | Observed At | Environment | Result | Evidence |
| --- | --- | --- | --- | --- |
| T1 | pending | Containers, Debian 13 and Rocky Linux 8.10 | Pending | none |
| T2 | pending | Containers, Debian 13 and Rocky Linux 8.10 | Pending | none |

##### Closure Evidence

- none

#### M5 - Run the CA repeater as a service of its own

Origin: 1ea7468 / M5
Identity History: none
GitHub Issue: none
Status: Not started

##### Summary

The CA client library of a gateway needs one CA repeater on the host. It receives the beacons of the IOCs on UDP port 5065 and passes them to each registered client. The library starts it with the first PV that a client asks for, when no program holds the port. `caRepeater` is not in the `PATH` of the service, so the start fails, and two effects follow:

- The child process that failed stays as a defunct process of the gateway.
- A thread of this gateway becomes the repeater of both instances. When this gateway stops, the other one receives no beacons any more, also after the first one has started again, because a client registers only once. It then learns late that an IOC has come back.

##### Scope

A service `ca-repeater.service` that both instances use: its unit, installation, check, and removal; the role; `README.md`; and checks in `tests/service.bash` and `tests/role.bash`.

Out of scope: a repeater that another program of the host started, and the CA library.

##### Completion Criteria

- After a restart of one instance, a beacon still reaches the other instance, and reaches the restarted one again.
- No gateway has a defunct child process.
- The repeater runs on after both instances stopped, and the instances run on after an administrator stopped the repeater.
- After the repeater ended by itself or an administrator started it again, a beacon reaches both instances without a further step.
- On a host with the earlier service, `make install` and a restart of each instance, in either order, leave both registered at the new service. One run of the role does the same, and a second run changes nothing.
- `README.md` tells how to stop the repeater, that a start of the repeater also restarts the running instances, and that the firewall of the gateway host must admit UDP to port 5065 from the IOCs.

##### Dependencies And Decisions

- D1: the scope of this repository.
- D3: the form of the service.
- Priority decided 2026-12-31 (2026-12-30 PST): M3, M4, and M5 are done in this order. The order is no dependency.
- Observed 2026-12-31T01:47Z (2026-12-30 17:47 PST) in a private network namespace on Debian 13 with EPICS base 7.0.10 and two gateways of the pinned source. Without a repeater service a beacon reached both; after the gateway that held port 5065 was restarted it reached this one only. With `caRepeater` as a separate process it reached the other gateway in every step. After `caRepeater` itself was started again it reached neither. A second `caRepeater` ends with status 0 while the port is in use.
- Observed 2026-12-31T02:46Z (2026-12-30 18:46 PST) in a container with Debian 13 and `systemd`, with the installed service and a trial form of the units of the plan. A beacon reached both instances after each of these steps: the change from the earlier units with a restart of the instances in either order, a restart of one instance, a stop and a start of the repeater, its end by `SIGKILL`, and a restart of the container. The instances ran on while the repeater was stopped, and it ran on while they were stopped. No defunct process was left. Rocky Linux 8.10 was not tried.

##### Implementation Plan

Plan Status: draft
Plan Acceptance: none
Implementation Authorization: none
Superseded Plan Artifacts: none

1. `site-template/ca-repeater.service.in`: runs `caRepeater` of the EPICS base that the gateway was built with, from its place in the tree because it finds its libraries from there, as the service account and with the protection settings of the gateway unit. `Restart=always` with a delay of 30 s lets it take the port over when another program gives it up. After each start a step of the unit (`ExecStartPost`) waits until this process holds the port, and then requests a restart of the instances that run. It requests none when the process ends without the port. This step runs as root, because the service account cannot restart a unit. It does not wait for the restart (`systemctl --no-block`): the instances start after the repeater, so both would wait for each other until the start of the repeater times out; closed by T1.
2. `site-template/ca-gateway@.service.in`: `Wants=` and `After=ca-repeater.service`; closed by T1.
3. `configure/RULES_INSTALL` and `bin/setup-service.bash`: install, check, and remove the unit. The installation stops when the service account cannot run the program. The removal stops the service first; closed by T1.
4. `ansible/roles/ca_gateway`: the unit belongs to the installed files and to the start record of each instance. When it changed or does not run, the role stops both instances, starts the repeater, and starts both; closed by T2.
5. `README.md`: the behavior, the commands, and the firewall port of the completion criteria; closed by T1.
6. `tests/service.bash` and `tests/role.bash`: the checks of the Test Plan; closed by T1 and T2.

##### Test Plan

| Label | Layer | Method | Environment | Expected Result |
| --- | --- | --- | --- | --- |
| T1 | Integration | `tests/service.bash` with new checks. They use two instances without `-check_client_ip`, so that they also run with a PCAS that lacks this option. An instance registers at the repeater about 10 s after a client asked it for its first PV, so each check asks both instances for a PV and waits for this before it sends a beacon. The checks: beacons at both instances before and after a restart of one, no defunct process, stop of both instances, stop and start of the repeater, its end by `SIGKILL`, the change from the earlier units with a restart of the instances in either order, and a start of the repeater while another program holds the port. The new checks also run with the units before the change | Containers, Debian 13 and Rocky Linux 8.10 | Every check passes, and no instance restarts while another program holds the port. With the earlier units the checks of the beacons and of the defunct process fail |
| T2 | Integration | `tests/role.bash` with new checks: run the role on a fresh host, a second time, and on a host that an earlier version of the role set up | Containers, Debian 13 and Rocky Linux 8.10 | One repeater serves both instances after the first and the third run, and the second run changes nothing |

##### Verification Results

| Label | Observed At | Environment | Result | Evidence |
| --- | --- | --- | --- | --- |
| T1 | pending | Containers, Debian 13 and Rocky Linux 8.10 | Pending | none |
| T2 | pending | Containers, Debian 13 and Rocky Linux 8.10 | Pending | none |

##### Closure Evidence

- none

#### M7 - Move the Rocky Linux 10 test to 10.3

Origin: 1ea7468 / M7
Identity History: none
GitHub Issue: none
Status: Blocked

##### Summary

The service test runs on Rocky Linux 10.2, because EPICS-env-distribution 1.5.0 holds a tree for `rocky-10.2` and none for `rocky-10.3`. The build finds the tree by the version of the system, so a 10.3 container needs a tree for 10.3.

##### Scope

`tests/Dockerfile.rocky-10.2`, `.github/workflows/rocky10.yml`, the usage text of `tests/service.bash` and `tests/patched-tree.bash`, and the places in `README.md` that name 10.2. The version `1.5.0` of the distribution is fixed in `tests/service.bash`, in `tests/patched-tree.bash`, and in the three workflows, so both scripts also learn to use another version.

Out of scope: the Ansible role on Rocky Linux 10, and the trees of the two other systems.

##### Completion Criteria

- `tests/service.bash rocky-10.3` passes in a Rocky Linux 10.3 container with the tree for 10.3, and its checks of both directions run: the output holds the check `both instances run`. When the PCAS of that tree does not support the check of client addresses, the test skips them, so a tree of `tests/patched-tree.bash` is used.
- The CI job of Rocky Linux 10 runs this test, and `README.md` names 10.3.
- The tests of Debian 13 and Rocky Linux 8.10 still pass.

##### Dependencies And Decisions

- G1: the release that holds the tree. While it is Open: resume as Not started.
- Decided 2026-12-31 (2026-12-30 PST): the test uses 10.2 until that release, and moves to 10.3 with it.
- Observed 2026-12-31T03:08Z (2026-12-30 19:08 PST): `caget` and `softIoc` of the 10.2 tree run in a `rockylinux/rockylinux:10.3` container. The gateway was not built there, and the test was not run.

##### Implementation Plan

Plan Status: draft
Plan Acceptance: none
Implementation Authorization: none
Superseded Plan Artifacts: none

1. `tests/service.bash` and `tests/patched-tree.bash`: take the version of the distribution from an argument or a variable, with `1.5.0` as the default; closed by T1 and T2.
2. `tests/Dockerfile.rocky-10.2` and `.github/workflows/rocky10.yml`: rename the Dockerfile to `rocky-10.3` with the 10.3 image, and check out the tree for 10.3 from the new release; closed by T1.
3. `README.md` and the usage text: name 10.3 in place of 10.2; closed by T1.

##### Test Plan

| Label | Layer | Method | Environment | Expected Result |
| --- | --- | --- | --- | --- |
| T1 | Integration | Run `tests/service.bash rocky-10.3` with the tree of the new release, or with a tree of `tests/patched-tree.bash` when the PCAS of the release does not support the check of client addresses | Container, Rocky Linux 10.3 | Every check passes, and the output holds the check `both instances run` |
| T2 | Integration | Run `tests/service.bash` for `debian-13` and `rocky-8.10` with the tree of 1.5.0 | Containers, Debian 13 and Rocky Linux 8.10 | Every check passes |

##### Verification Results

| Label | Observed At | Environment | Result | Evidence |
| --- | --- | --- | --- | --- |
| T1 | pending | Container, Rocky Linux 10.3 | Pending | none |
| T2 | pending | Containers, Debian 13 and Rocky Linux 8.10 | Pending | none |

##### Closure Evidence

- none

#### G1 - A release of EPICS-env-distribution with a tree for Rocky Linux 10.3

Origin: 1ea7468 / G1
GitHub Issue: none
Status: Open

##### Summary

M7 needs a tree `<version>/rocky-10.3/<base>` in a release of [EPICS-env-distribution](https://github.com/jeonghanlee/EPICS-env-distribution). The owner builds and publishes the releases of that repository. Release 1.5.0 holds `rocky-10.2` only.

##### Completion Criteria

- A tag of EPICS-env-distribution holds a directory `<version>/rocky-10.3`.

##### Verification Results

| Observed At | Result | Evidence |
| --- | --- | --- |
| 2026-12-31T03:23Z (2026-12-30 19:23 PST) | Pending | The tag `1.5.0` holds `rocky-10.2` and no `rocky-10.3`; recheck with `git ls-tree --name-only <tag> <version>/` in a clone of the repository |

##### Closure Evidence

- none

## Backlog

Backlog rows are unassigned, use the same schema, and are excluded from the
release tally.

### Work

| Group | ID | Work unit | Type | Status | Ready | Deps | Done when / Evidence |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Source | M6 | Study the gateway source and its use of the CA client library | Milestone | Open | No | D1 | A tracked document describes how the gateway uses the CA client library and PCAS, and each defect found has a decision of its own; [detail](#m6---study-the-gateway-source-and-its-use-of-the-ca-client-library) |

### Backlog Details

#### M6 - Study the gateway source and its use of the CA client library

Origin: 1ea7468 / M6
Identity History: none
GitHub Issue: none
Status: Open

##### Summary

A gateway registers at the CA repeater only once, so it receives no beacons after the repeater was started again. This came to light by chance, from a defunct process. The source of the gateway, and the parts of the CA client library and of PCAS that it uses, were not read as a whole.

##### Scope

The pinned source of the gateway, and its calls into the CA client library and PCAS.

Out of scope: changes of that code, which need work items of their own.

##### Completion Criteria

- A tracked document describes the life of a channel through the gateway: search, connection, monitor, write, loss of the IOC, and return of the IOC.
- Each defect found is recorded with its evidence and a decision.

##### Dependencies And Decisions

- D1: the scope of this repository.
- Open since 2026-12-31 (2026-12-30 PST): priority and scope are not decided.

##### Implementation Plan

Plan Status: draft
Plan Acceptance: none
Implementation Authorization: none
Superseded Plan Artifacts: none

1. Read the source along the life of a channel, and confirm each statement about behavior by a run; closed by T1.

##### Test Plan

| Label | Layer | Method | Environment | Expected Result |
| --- | --- | --- | --- | --- |
| T1 | Integration | Run the gateway for each behavior that the document states | Containers, Debian 13 | Each statement is observed |

##### Verification Results

| Label | Observed At | Environment | Result | Evidence |
| --- | --- | --- | --- | --- |
| T1 | pending | Containers, Debian 13 | Pending | none |

##### Closure Evidence

- none
