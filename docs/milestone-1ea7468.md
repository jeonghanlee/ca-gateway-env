# Work Register

Release line: master
Milestone index: 1ea7468
Canonical path: `docs/milestone-1ea7468.md`
Canonical branch or ref: master
Git upstream: origin/master
Remote tracker: none

Next session entry point: Review the draft plans of M8 to M16 in `docs/milestone-1ea7468.md` for acceptance; M7 waits for G1.

## Milestone

### Work

| Group | ID | Work unit | Type | Status | Ready | Deps | Done when / Evidence |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Host setup | M1 | Install and configure a gateway host with an Ansible role | Milestone | Complete | No | M2, D1, D2 | One run of the role on a fresh Rocky Linux 8.10 or Debian 13 host installs both directions through the make targets and sets the firewall, routes, beacons, and forwarding; the access checks pass, a second run changes no setting, and a missing required value stops the run before any change; [detail](#m1---install-and-configure-a-gateway-host-with-an-ansible-role) |
| Host setup | M2 | Send beacons to the clients and describe the access rules for IOCs | Milestone | Complete | No | D1 | Every instance sends beacons to the clients on its subnet without a setting, and to the addresses that its `.conf` file names; the README tells which address an IOC with its own access rules must admit, and a test shows both; [detail](#m2---send-beacons-to-the-clients-and-describe-the-access-rules-for-iocs) |
| Tests | M3 | Name the cause in the checks of refused starts | Milestone | Complete | No | | Each refused start of `tests/service.bash` fails its check when it is refused for another reason; [detail](#m3---name-the-cause-in-the-checks-of-refused-starts) |
| Tests | M4 | Replace the fixed waits of the service test | Milestone | Complete | No | | `tests/service.bash` waits for a sign of the target in place of each fixed wait, and a tracked table of mutations proves one check for each kind of wait; [detail](#m4---replace-the-fixed-waits-of-the-service-test) |
| Host setup | M5 | Run the CA repeater as a service of its own | Milestone | Complete | No | D1, D3 | One `caRepeater` service serves every instance: a restart of one instance does not take the beacons from the other, no instance leaves a defunct process, and a host with the earlier service changes to this form through `make install`; [detail](#m5---run-the-ca-repeater-as-a-service-of-its-own) |
| Tests | M7 | Move the Rocky Linux 10 test to 10.3 | Milestone | Blocked | No | G1 | The service test and its CI job run in a Rocky Linux 10.3 container with a tree for 10.3, and pass with the checks of both directions; [detail](#m7---move-the-rocky-linux-10-test-to-103) |
| Tests | G1 | A release of EPICS-env-distribution with a tree for Rocky Linux 10.3 | External gate | Open | No | | The owner publishes the release; [detail](#g1---a-release-of-epics-env-distribution-with-a-tree-for-rocky-linux-103) |
| Build | M8 | Accept a tree path that ends with a slash | Milestone | Not started | Yes |  | `make install` succeeds when `EPICS_ENV_PATH` ends with `/`; [detail](#m8---accept-a-tree-path-that-ends-with-a-slash) |
| Host setup | M9 | Make the installation path and the group settings of the role and the README | Milestone | Not started | Yes | D4 | A host set up with another installation path and group, through the role or the README, passes the checks; [detail](#m9---make-the-installation-path-and-the-group-settings-of-the-role-and-the-readme) |
| Tests | M10 | Default the virtual machine test to the last stable release | Milestone | Not started | Yes | D5 | `tests/vm.bash` without a version and a base uses 1.5.0 and 7.0.10; [detail](#m10---default-the-virtual-machine-test-to-the-last-stable-release) |
| Documentation | M11 | Remove the reset-failed command from the README | Milestone | Not started | Yes | D6 | `README.md` tells to correct the cause and start again after 2 minutes, and names no `reset-failed`; [detail](#m11---remove-the-reset-failed-command-from-the-readme) |
| Tests | M12 | Keep local settings out of the service test | Milestone | Not started | Yes |  | `tests/service.bash` builds with its own settings while the checkout holds `configure/*.local`; [detail](#m12---keep-local-settings-out-of-the-service-test) |
| Host setup | M13 | Require each writer in a listed subnet | Milestone | Not started | Yes |  | The role stops before any change when a writer is in no listed subnet of its network; [detail](#m13---require-each-writer-in-a-listed-subnet) |
| Documentation | M14 | Describe what the mutations change | Milestone | Not started | Yes |  | The texts of `README.md` and `tests/mutate.pl` agree with the table of mutations; [detail](#m14---describe-what-the-mutations-change) |
| Documentation | M15 | Name the repeater in the check of the role | Milestone | Not started | Yes |  | `README.md` names the repeater in the last check of the role; [detail](#m15---name-the-repeater-in-the-check-of-the-role) |
| Source | M16 | Observe an instance that sets its own repeater port | Milestone | Not started | Yes |  | A run shows which ports the gateway and the repeater use with `EPICS_CA_REPEATER_PORT` in a `.conf` file, and the owner has a decision on the result; [detail](#m16---observe-an-instance-that-sets-its-own-repeater-port) |

### Decisions

| ID | Decision | Decision Date |
| --- | --- | --- |
| D1 | This repository covers the settings that a gateway host needs beyond the service: beacon addresses, access rules for IOCs, firewall rules by client network, static routes, and an Ansible role. Examples and tests use simulated addresses from the documentation ranges 192.0.2.0/24, 198.51.100.0/24, and 203.0.113.0/24. Values of real hosts stay outside the repository. PVAccess gateways and an Archiver proxy are excluded. | 2026-12-29 |
| D2 | The role follows the role of `atftp-env`: it lives in `ansible/roles/`, installs through the make targets, sets the firewall for each client network, and stops before any change when a required value is missing. Unlike that role it supports Rocky Linux 8.10 and Debian 13. Both use `firewalld`, which must be active before the run. The two systems configure networks in different ways, so the role sets the routes with one `systemd` service that is the same on both. | 2026-12-29 |
| D3 | The CA repeater runs as a `systemd` service of its own. Each instance names it with `Wants` and `After`, not with `Requires`, so that an administrator can stop it without the instances. It keeps running after the instances stop, because other CA clients of the host can use it. A client registers at a repeater only once, so the service starts the running instances again whenever a new repeater holds the port. | 2026-12-31 |
| D4 | The installation path and the group of the gateways are settings of the role and of the `README.md` instructions, not fixed values. | 2027-01-01 |
| D5 | `tests/vm.bash` without a version and a base uses the last stable release of EPICS-env-distribution, which is 1.5.0 with EPICS base 7.0.10. | 2027-01-01 |
| D6 | `README.md` shows no `reset-failed` command, and the sudo rule does not allow it. An operator corrects the cause and starts the instance again after the limit interval. | 2027-01-01 |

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
Status: Complete

##### Summary

`tests/service.bash` waits a fixed number of seconds at 12 places, and reads a value at the IOC directly after a write at 3 more places. On a slow host a step can need longer, and its check then fails without a defect.

No such failure was measured. The work therefore shows that each wait ends on a sign of the target. It does not show that a failure rate fell.

##### Scope

- The 12 fixed waits and the 3 reads after a write in `tests/service.bash`, each with the check that reads the result.
- `tests/beacons.pl`, which reports when it listens.
- A table of mutations and a script that runs them, in `tests/`, and a sentence in `README.md` that tells when to run them.

Out of scope: the 20 s for which the test counts beacons; `tests/role.bash`; the check `new network reads a restarted legacy IOC`, which waits for its own pass condition; a result Incomplete and a list of planned checks in the output of the test.

##### Completion Criteria

- No wait of a fixed time is left in `tests/service.bash`, apart from the interval at which a helper asks again.
- Each wait ends on the sign that the check design table names, or at its limit. At the limit the check fails, its output names the limit, and the later checks run.
- A check whose step ended with a wrong result fails without waiting for the limit.
- Each mutation of the table fails the checks that the table names, for the reason that it names.

##### Dependencies And Decisions

- Priority decided 2026-12-31 (2026-12-30 PST): M3, M4, and M5 are done in this order. The order is no dependency.
- Decided 2026-12-31 (2026-12-30 PST): the 3 reads after a write belong to the scope. The table of mutations and its script are tracked in `tests/`. The unchanged test runs six times: on each of the three systems with the tree of the distribution and with a tree of `tests/patched-tree.bash`, because each tree reaches checks that the other skips. The mutations run on Debian 13 only. A run is repeated only when the environment stopped it, when a prediction of a mutation was corrected, or when a file of the test changed.
- Observed 2026-12-31T05:06Z to 05:12Z (2026-12-30 21:06 to 21:12 PST) with probes that judge nothing, in the containers of the test on Debian 13 (`systemd` 257), Rocky Linux 8.10 (`systemd` 239), and Rocky Linux 10.2 (`systemd` 257), with the tree of the distribution:
  1. **Write.** After 20 writes through the gateway on each system, the first read at the IOC held the new value each time.
  2. **Refused write.** `caput` answers `Write access denied` with status 1 in about 0.1 s, and the IOC keeps its value. This holds for a read-only PV on the three systems, and for an instance with an invalid access file on Debian 13.
  3. **Reload.** The gateway writes the line `Reading access security files` to its log after it read the access file and before it reads the PV list. The line is therefore no sign that the reload ended. The thread that reads both files also sends answers to clients, so an answer to a request that is sent after the line comes after the reload. Other threads send as well; they were not told apart, and are taken to be the client side toward the IOCs.
  4. **Kill.** `systemd` reports `activating` and `auto-restart` with `MainPID=0`, and after 5 s `active` and `running` with `NRestarts` one higher. Both versions of `systemd` have this property.
  5. **Refused start.** `systemctl start` returns status 1 after the check of the start script failed, and the journal holds the message at that moment.
  6. **Gateway that ends at once.** `systemctl start` returns status 0. At the first reading the gateway still runs. At the second reading, 0.2 s later, `ExecMainExitTimestampMonotonic` is not 0 and `ExecMainStatus` is 255.

##### Implementation Plan

Plan Status: accepted
Plan Acceptance: 2026-12-31
Implementation Authorization: 2026-12-31
Superseded Plan Artifacts: none

1. `tests/service.bash`: four helpers, each with a limit of 30 s, the limit of `wait_for`. At its limit a helper adds a note such as `(no change in 30 s)` to the value that the check prints, so the check fails and tells why; closed by T1 to T3.
   - `changed`: asks for a value until it differs from the value before the step.
   - `reloaded`: waits for a further line `Reading access security files` in the log of the instance, and then reads a PV through this instance.
   - `restarted`: waits until `NRestarts` of the unit grew and the unit runs, or until the unit failed.
   - `ended`: waits until `ExecMainExitTimestampMonotonic` of the unit is not 0.
2. `tests/beacons.pl` prints `ready` once it listens, and `beacons` in `tests/service.bash` reads this line from both listeners before it starts the units; closed by T1 and T2.
3. `tests/service.bash`: each place of the check design table uses its sign in place of the fixed wait; closed by T1 to T3.
4. `tests/service-mutations.json` holds the table of mutations with the checks that each must fail. `tests/mutate.pl`, in Perl with core modules only, copies the tracked files to a directory under `work/`, applies one mutation, stops unless its old text occurs exactly once, records the SHA-256 of the changed file, runs the test, and compares the failed checks with the table; closed by T2 to T4.
5. `README.md`, section Test: the mutations run when a check of the test changes, not when the gateway changes; closed by T2.

###### Check design

Each check reads the value before its step itself, so it does not rest on the state that an earlier check left.

| Check | Step | Sign that the step ended | Expected value and its source |
| --- | --- | --- | --- |
| `write to a writable PV reaches the IOC` | Write 55 to `GWT:WRITE` | `changed` at the IOC | 55, the written value; `tests/test.db` sets 22 |
| `new PV is served after the reload` | Reload after a line for `GWT:LATE` | `reloaded` | 44, from `tests/test.db` |
| `a killed gateway starts again` | `SIGKILL` to the unit | `restarted` | `active` with another process |
| `earlier access rules stay in force` | Reload with a syntax error, then write 56 | `reloaded`, then `changed` at the IOC | 56, the written value |
| `log from the last reload on shows no failure` | Reload with the valid file | `reloaded` | The line of the reload and no line after it |
| The three checks of beacons | Start of both listeners | `ready` from each listener | Counts as before |
| `IOC that admits the gateway host takes the write` | Write 63 to `GWT:GUARDED` | `changed` at the IOC | 63; `tests/guarded.db` sets 61 |
| `configuration linked to a root-only file is refused` | Start of the instance | None is needed: the start has returned. The check calls `journalctl --sync` first | No process, and the message of the start script |
| `invalid access file admits no write` | Write 66 through the instance | The answer `Write access denied` of `caput`. Without this answer: `changed` at the IOC | The answer, and 55 at the IOC |
| `allowed address writes from new to legacy` | Write 81 | `changed` at the IOC | 81 |
| `allowed address writes from legacy to new` | Write 82 to `GWT:NEW` | `changed` at the IOC | 82; `tests/test-new.db` sets 77 |
| `a reload moves the write permission` | Reload, then write 86 | `reloaded`, then `changed` at the IOC | 86, and a refusal for the earlier writer |
| `without PCAS support the gateway refuses -check_client_ip` | Start of both instances | `ended` | No gateway process, and `Bad option` in the journal |

###### Mutations

Each row changes `tests/service.bash` in one place. The predictions are written before the series. One row covers one helper; the other places that use the same helper have no row of their own and rest on T1.

| ID | Change | Tree | Checks that must fail | Reason |
| --- | --- | --- | --- | --- |
| `write-lost` | The write of 55 becomes a read | Distribution | `write to a writable PV reaches the IOC`; also `put log names the write` and `put log of the earlier run is kept` | No change at the IOC: the note of the limit |
| `reload-lost` | The first reload becomes a command that does nothing | Distribution | `new PV is served after the reload` | No further line in the log: the note of the limit |
| `kill-lost` | `SIGKILL` becomes a command that does nothing | Distribution | `a killed gateway starts again`; also `put log of the earlier run is kept` | `NRestarts` does not grow: the note of the limit |
| `listener-absent` | The first listener sleeps and reports nothing | Distribution | `beacons reach the client and not the IOC` and `beacons also reach an address in the list` | No `ready`: the note of the limit, and a count of 0 |
| `end-absent` | The option `-check_client_ip` is taken out of both instances | Distribution | `without PCAS support the gateway refuses -check_client_ip` | The gateway runs on: the note of the limit, and a process |
| `two-way-write-lost` | The write of 81 becomes a read | Patched | `allowed address writes from new to legacy`; also `refused writes change no value` and `put log names the address of the writer` | No change at the IOC: the note of the limit |
| `reload-without-effect` | No line for `GWT:LATE` is added before the reload | Distribution | `new PV is served after the reload` | `not found`, without the note of the limit |
| `write-admitted` | The access file of the instance `badrule` is valid | Distribution | `invalid access file admits no write` | No refusal, and 66 at the IOC, without the note of the limit |
| `faults-exchanged` | Each of the three refused instances gets the fault of another one | Distribution | The three checks `start is refused for its own cause` | The message of another cause |
| `other-file-missing` | The access file of `nolist` is removed in place of its PV list | Distribution | `nolist: start is refused for its own cause` | `missing: access` |

The last two rows are the mutations that proved the checks of the refused starts. They are added so that the table holds every mutation of this test.

##### Test Plan

| Label | Layer | Method | Environment | Expected Result |
| --- | --- | --- | --- | --- |
| T1 | Integration | Run the unchanged `tests/service.bash` six times: each system with the tree of the distribution and with a tree of `tests/patched-tree.bash` | Containers, Debian 13, Rocky Linux 8.10, and Rocky Linux 10.2 | Every check passes, and no output holds a note of a limit |
| T2 | Integration | Run the six mutations in which a sign never comes, `write-lost` to `two-way-write-lost`, after T1 passed | Containers, Debian 13 | The named checks fail with the note of the limit, no other check fails, and the run reaches its last check |
| T3 | Integration | Run the two mutations in which the sign comes and the result is wrong, `reload-without-effect` and `write-admitted` | Containers, Debian 13 | The named check fails without a note of the limit |
| T4 | Integration | Run `faults-exchanged` and `other-file-missing` through the same script | Containers, Debian 13 | The named checks fail as the table says |

##### Verification Results

| Label | Observed At | Environment | Result | Evidence |
| --- | --- | --- | --- | --- |
| T1 | 2026-12-31T05:31Z to 05:43Z (2026-12-30 21:31 to 21:43 PST) | Containers, Debian 13, Rocky Linux 8.10, and Rocky Linux 10.2, EPICS base 7.0.10 | Passed. Each system passed 55 checks with the tree of the distribution and 69 with the patched tree, and no output holds a note of a limit. A run took 103 s to 167 s | `tests/service.bash`, SHA-256 `7357a089d78e` |
| T2 | 2026-12-31T05:43Z to 06:05Z (2026-12-30 21:43 to 22:05 PST) | Containers, Debian 13, EPICS base 7.0.10 | Passed. Each of the six mutations failed the checks that the table names and no other, the intended check held the note of its limit, and each run reached its last check | `tests/mutate.pl` with `tests/service-mutations.json` |
| T3 | 2026-12-31T05:43Z to 06:05Z (2026-12-30 21:43 to 22:05 PST) | Containers, Debian 13, EPICS base 7.0.10 | Passed. `reload-without-effect` failed with `not found` and `write-admitted` with `written 66`, both without a note of a limit | `tests/mutate.pl` with `tests/service-mutations.json` |
| T4 | 2026-12-31T05:43Z to 06:05Z (2026-12-30 21:43 to 22:05 PST) | Containers, Debian 13, EPICS base 7.0.10 | Passed. `faults-exchanged` failed the three checks, and `other-file-missing` the check of `nolist` | `tests/mutate.pl` with `tests/service-mutations.json` |

##### Closure Evidence

- Commit `383e978` is on `origin/master`, observed 2026-12-31T19:18Z (2026-12-31 11:18 PST) after a fetch.
- The GitHub Actions runs 53023979100 (Debian 13), 53023978967 (Rocky Linux 8.10), and 53023979114 (Rocky Linux 10.2) of this commit passed with 55 checks each, and no output holds a note of a limit. They use the tree of the distribution, so the checks of both directions ran only in the local test.

#### M5 - Run the CA repeater as a service of its own

Origin: 1ea7468 / M5
Identity History: none
GitHub Issue: none
Status: Complete

##### Summary

The CA client library of a gateway needs one CA repeater on the host. It receives the beacons of the IOCs on UDP port 5065 and passes them to each registered client. The library starts it with the first PV that a client asks for, when no program holds the port. `caRepeater` is not in the `PATH` of the service, so the start fails, and two effects follow:

- The child process that failed stays as a defunct process of the gateway.
- A thread of this gateway becomes the repeater of both instances. When this gateway stops, the other one receives no beacons any more, also after the first one has started again, because a client registers only once. It then learns late that an IOC has come back.

##### Scope

- A service `ca-repeater.service` that every instance uses: its unit and its helper in `site-template/`, and their installation, check, and removal in `bin/setup-service.bash` and `configure/RULES_INSTALL`.
- The role `ansible/roles/ca_gateway`.
- `README.md`.
- Checks in `tests/service.bash` and `tests/role.bash`, a program `tests/repeater.pl`, the unit before this change as a fixture, rows in `tests/service-mutations.json`, and the files that `tests/mutate.pl` copies.
- The test on a virtual machine, which moves from `work/` to `tests/vm.bash` and `tests/vm/`.

Out of scope: the CA library, and the setup of a host on which another program runs a repeater. The service only waits for the port there.

##### Completion Criteria

1. After a restart of one instance, a beacon still reaches the other instance, and reaches the restarted one again.
2. No gateway has a defunct child process.
3. The repeater runs on after the instances stopped, and the instances run on after an administrator stopped the repeater.
4. After the repeater ended by itself or an administrator started it again, a beacon reaches every instance without a further step.
5. While another program holds the port, the service restarts no instance. It takes the port when that program ends.
6. On a host with the earlier service, `make install` and a restart of each instance, in either order, leave every instance registered at the new service.
7. One run of the role leaves both instances registered at the service, and a second run changes nothing.
8. The service runs on a Rocky Linux 8.10 host that enforces SELinux, without a denial.
9. `README.md` tells what the repeater does, how to stop it, that a start of the repeater restarts the running instances, that only root manages it, that the firewall must admit UDP to port 5065 from the IOCs, and how to run the test on a virtual machine.

##### Dependencies And Decisions

- D1: the scope of this repository.
- D3: the form of the service.
- Priority decided 2026-12-31 (2026-12-30 PST): M3, M4, and M5 are done in this order. The order is no dependency.
- Decided 2026-12-31: the service is verified again on a Rocky Linux 8.10 virtual machine that enforces SELinux, because containers cannot show a denial, and the script of this test is tracked. The role test runs once on Debian 13 and once on Rocky Linux 8.10. The change from the earlier service is tested through `make install` in the service test, not through an earlier version of the role. Six mutations intend 8 of the 12 new checks; no row intends the checks 4, 9, 11, and 12.
- Observed 2026-12-31T01:47Z (2026-12-30 17:47 PST) in a private network namespace on Debian 13 with EPICS base 7.0.10 and two gateways of the pinned source. Without a repeater service a beacon reached both; after the gateway that held port 5065 was restarted it reached this one only. With `caRepeater` as a separate process it reached the other gateway in every step. After `caRepeater` itself was started again it reached neither. A second `caRepeater` ends with status 0 while the port is in use.
- Observed 2026-12-31T02:46Z (2026-12-30 18:46 PST) in a container with Debian 13 and `systemd`, with the installed service and a trial form of the units of the plan. A beacon reached both instances after each of these steps: the change from the earlier units with a restart of the instances in either order, a restart of one instance, a stop and a start of the repeater, its end by `SIGKILL`, and a restart of the container. The instances ran on while the repeater was stopped, and it ran on while they were stopped. No defunct process was left. Rocky Linux 8.10 was not tried.
- Observed 2026-12-31T19:31Z to 19:42Z (2026-12-31 11:31 to 11:42 PST) with a probe that judges nothing, in the containers of the test on Debian 13 (`systemd` 257), Rocky Linux 8.10 (`systemd` 239), and Rocky Linux 10.2 (`systemd` 257), with a trial form of the unit. The three systems gave the same results:
  1. `systemd-analyze verify` accepts the unit. Its step after the start runs as root through the prefix `+`, and `systemctl --no-block try-restart 'ca-gateway@*.service'` restarts the running instances once.
  2. The service account runs `caRepeater` from its place in the tree.
  3. The holder of the port can be read without `ss`: `/proc/net/udp` names the socket of port 5065, and `/proc/<pid>/fd` shows whether the repeater owns it. Both ways named the same process.
  4. A beacon reaches an instance 11 s to 14 s after a client asked it for its first PV.
  5. At the first start and at a boot each instance starts once.
  6. While another program holds the port, the instances keep their processes, and the service tries again.
- Observed 2026-12-31T22:59Z to 23:15Z (2026-12-31 14:59 to 15:15 PST) with further probes on the same three systems, with a delay of 5 s between the starts of the unit. The three systems gave the same results:
  1. **Earlier service.** A gateway holds the port, and one defunct process stays. After the new units were installed and each instance was restarted, in either order, the unit holds the port, a beacon reaches both instances, and no defunct process is left.
  2. **Registration.** An instance registers only after a client asked it for a PV; a restarted instance that nobody asked got no beacon in 40 s. The repeater confirms each registration with a message to the socket of the instance, 10 s and 11 s after the requests, from a port of its own for each client. One beacon sent right after the confirmations reached both instances.
  3. **End of the repeater.** After `SIGKILL` the unit and both instances ran again after 5 s. The first reading on Rocky Linux 10.2 was void, because the probe tested the process numbers with a wrong pattern; it was repeated.
  4. **Port held by another program.** The unit tried twice in 14 s and the instances kept their processes. It held the port 2 s after the other program ended.
  5. The helper reads the holder of the port with `readlink` alone.
- Observed 2026-12-31T23:35Z to 23:39Z (2026-12-31 15:35 to 15:39 PST) on the same three systems with the service before this change. The instance that was asked for a PV first held the port, in both orders, and the repeater in it confirmed both registrations. One beacon reached both instances. After a restart of the holder, one beacon reached neither instance.
- Observed 2026-12-31T23:44Z to 2027-01-01T00:12Z (2026-12-31 15:44 to 16:12 PST) in the rehearsals of the new section, with three corrections of the check design. The checks restart the instances often enough to reach the limit of 10 starts in 120 s, so each check now resets this count while it makes its state. Check 8 passed while one instance had failed, so it now requires that both instances are active. Check 10 waits until `systemd` has no job left, because a unit with `StopWhenUnneeded` stops after the command that stops the instances returned. With these corrections the test passed on Debian 13 and Rocky Linux 8.10 with 67 checks each.

##### Implementation Plan

Plan Status: accepted
Plan Acceptance: 2026-12-31
Implementation Authorization: 2026-12-31
Superseded Plan Artifacts: none

1. `site-template/ca-repeater.service.in`: runs `caRepeater` of the EPICS base that the gateway was built with, from its place in the tree because it finds its libraries from there, as the service account and with the protection settings of the gateway unit. `Restart=always` with a delay of 30 s lets it take the port when another program gives it up. The delay is longer than that of the gateway unit, because each start that takes the port restarts the instances, and `systemd` gives up a unit after 10 starts within 120 s. The unit has no `[Install]` section: the instances start it; closed by T2.
2. `site-template/repeater-registered`, installed beside the start script: the step after the start (`ExecStartPost`) of the unit. It waits until the new process holds the port, and then requests a restart of the instances that run. It requests none when the process ends without the port. It uses only `bash`, `readlink`, and `systemctl`, so the packages of `README.md` stay as they are. It runs as root, because the service account cannot restart a unit. It does not wait for the restart (`systemctl --no-block`): the instances start after the repeater, so both would wait for each other until the start of the repeater times out; closed by T2 and T3.
3. `site-template/ca-gateway@.service.in`: `Wants=` and `After=ca-repeater.service`; closed by T1 to T3.
4. `configure/RULES_INSTALL` and `bin/setup-service.bash`: `make install` passes the path of `caRepeater`. The script installs and checks the unit and the helper, and stops when the service account cannot run `caRepeater`. The removal stops the service and removes both; closed by T2.
5. `ansible/roles/ca_gateway`: the unit and the helper belong to the installed files. The role restarts the repeater when one of them changed, and the instances follow by themselves. Its last check requires that the service runs; closed by T4.
6. `README.md`: a point on the repeater under Behavior to know, the service in the table of permissions, UDP port 5065 in the firewall commands of the manual setup, the verified systems, and the test on a virtual machine; closed by T2 and T5.
7. `tests/repeater.pl`: reports each registration that the repeater confirms, and sends one beacon and prints the local ports that it reaches. `tests/service.bash` gets a helper `registered` and a section with the checks of the check design table. `tests/unit-before-repeater/` keeps the gateway unit before this change for the two checks of the installation; closed by T1 to T3.
8. `tests/service.bash`: before its first check it tests what the new checks need in the containers: `perl` that starts `tests/repeater.pl`, `ss`, `systemd-run`, and `caRepeater` in the tree. When one is missing it names it and ends with the status of a failed setup; closed by T2.
9. `tests/role.bash`: after the first run, the unit holds the port, a beacon reaches both instances, and no defunct process is left; closed by T4.
10. `tests/service-mutations.json`: the six rows of the table below, each with the checks that fail as a consequence, derived from the change before the series. `tests/mutate.pl` copies the tracked files and also the files that are neither tracked nor ignored (`git ls-files --cached --others --exclude-standard`), because the new files of this work are untracked until their commit; closed by T3.
11. `tests/vm.bash` and `tests/vm/`: the test of the role on a virtual machine, with the checks of the unit and of the registration added. Its paths come from its own place and from arguments. Before its first check it tests that the host is reached, that SELinux enforces, and that the tree and the programs it starts exist, and ends with the status of a failed setup when one is missing; closed by T5.

###### Check design

The checks use the instance `link` and a second instance without `-check_client_ip`, so they run with both trees. Each check makes its own state: it does not rest on the step of the check before it.

An instance registers once: an instance that was asked for a PV before gets no further confirmation. The helper `registered` therefore takes the instances that the step of the check started anew. It starts to listen for confirmations, asks each instance for a PV, waits until a confirmation went to a socket of each new instance, up to the limit of 30 s, then sends one beacon and prints the instances that it reached. The confirmation is the sign that the registration ended; the beacon decides the result. Waits for the unit of the repeater have a limit of 60 s, twice its delay. A check that fails also prints the holder of port 5065 and the state of the three units.

| No | Check | Criterion | State that the check makes, and its step | Sign that the step ended | Expected value |
| --- | --- | --- | --- | --- | --- |
| 1 | `both instances register at the repeater service` | 1 | Restarts `link` and starts the second instance | `registered` for both | Both instances, and the process of the unit holds the port |
| 2 | `no gateway leaves a defunct process` | 2 | Restarts both instances, so that each gateway starts its client side in this check | `registered` for both | Both instances registered, and no defunct process |
| 3 | `a restart of one instance leaves the other registered` | 1 | Stops and starts both instances, asks `link` first so that it would hold the port without the service, then the second, and restarts `link` | `registered` for both, then `link` runs with another process | One beacon, sent at once, reaches the second instance |
| 4 | `a restarted instance registers again` | 1 | Restarts `link` | `registered` for `link` | Both instances |
| 5 | `the instances run on while the repeater is stopped` | 3 | Stops the unit | The unit is inactive | Both instances keep their processes |
| 6 | `a start of the repeater restarts and registers the instances` | 4 | Stops the unit, then starts it | `changed` on the processes, then `registered` for both | Other processes, and both instances |
| 7 | `the repeater returns after its end, and the instances register again` | 4 | `SIGKILL` to the unit | `restarted` on the unit, `changed` on the processes, then `registered` for both | Both instances |
| 8 | `the repeater leaves the instances while another program holds the port` | 5 | Stops the unit, starts another `caRepeater`, confirms that it holds the port, then starts the unit | `NRestarts` of the unit grew after this start | Both instances are active and keep their processes, and the other program holds the port |
| 9 | `the repeater takes the port when the other program ends` | 5 | Makes the state of check 8, then stops the other program | The process of the unit holds the port, `changed` on the processes of the instances, then `registered` for both | Both instances |
| 10 | `the repeater runs on after the instances stopped` | 3 | Starts both instances and the unit, then stops both instances | `systemd` has no job left | The unit is active |
| 11 | `an installation over the earlier service registers both instances`, the holder of the port restarted first | 6 | Installs the earlier unit, removes the unit of the repeater, starts both, and confirms that a gateway holds the port. Then `make install` and a restart of each instance | `registered` for both | Both instances, and the process of the unit holds the port |
| 12 | The same, the holder of the port restarted last | 6 | As check 11, in the other order | `registered` | Both instances, and the process of the unit holds the port |

###### Mutations

Each row changes one file of the product, so it shows that a check finds this defect. A row must also install and start: a change that the installation refuses proves nothing. When a prediction is wrong, it is kept beside the corrected one, and the row runs again unchanged.

| ID | Change | Intended checks | Reason |
| --- | --- | --- | --- |
| `instances-not-restarted` | The helper requests no restart | 6 | The processes stay: the note of the limit |
| `repeater-not-restarted` | The unit loses `Restart=always` | 7 | The unit stays ended: the note of the limit |
| `repeater-not-wanted` | The gateway unit loses `Wants=` and `After=` | 1, 2, and 3 | A gateway holds the port, a defunct process stays, and the other instance gets no beacon |
| `repeater-required` | `Wants=` becomes `Requires=` | 5 | The instances stop with the unit |
| `port-not-read` | The helper requests the restart without reading the port | 8 | The instances get other processes |
| `repeater-stops-unneeded` | The unit gets `StopWhenUnneeded=yes` | 10 | The unit is inactive |

No row intends the checks 4, 9, 11, and 12. `repeater-not-restarted` is expected to fail check 9 as a consequence, and `repeater-not-wanted` the checks 11 and 12. The series showed that `repeater-not-wanted` also fails check 10: without `Wants` a gateway holds the port, so the unit still tries to start when the instances stop. This check was added to the predicted consequences, which had not named it, and the row ran again unchanged. Check 4 is intended by no row; `repeater-not-wanted` fails it as a consequence. The new checks of `tests/role.bash` get no mutation either; the service test proves the same checks.

##### Test Plan

A run of `tests/service.bash` takes about 7 minutes with the new section, and the whole plan about 4 hours of machine time. A run is repeated only when the environment stopped it, when a prediction of a mutation was corrected, or when a file of the test changed. T2 runs first on Debian 13 with the tree of the distribution; the other runs start after it passed.

| Label | Layer | Method | Environment | Expected Result |
| --- | --- | --- | --- | --- |
| T1 | Integration | Run the new `tests/service.bash` against the service before this change: a copy of the tree in which `site-template/`, `bin/`, `configure/`, and `Makefile` come from commit `d6a57f3` | Containers, Debian 13 | The checks 1, 2, and 3 fail for the reasons of the defect: a gateway holds the port, a defunct process stays, and the other instance gets no beacon. The checks that operate the unit fail because it does not exist. The earlier checks pass |
| T2 | Integration | Run the unchanged `tests/service.bash` six times: each system with the tree of the distribution and with a tree of `tests/patched-tree.bash` | Containers, Debian 13, Rocky Linux 8.10, and Rocky Linux 10.2 | Every check passes, and no output holds a note of a limit |
| T3 | Integration | Run every row of `tests/service-mutations.json`, the six new rows and the ten earlier ones, after T2 passed | Containers, Debian 13 | Every row prints `predicted` |
| T4 | Integration | Run `tests/role.bash` once on each system | Containers, Debian 13 and Rocky Linux 8.10 | Every check passes: one repeater serves both instances after the first run, and the second run changes nothing |
| T5 | Integration | Run `tests/vm.bash` against a guest that the provider of test machines starts for at least 4 hours. The guest gets the tree `1.6.0/rocky-8.10/7.0.11`, built from EPICS-env `574fc22`, when it does not hold it | Virtual machine, Rocky Linux 8.10, SELinux enforcing | Every check passes, the unit holds the port, a beacon reaches both instances also after a restart of the host, and no denial is recorded |

##### Verification Results

| Label | Observed At | Environment | Result | Evidence |
| --- | --- | --- | --- | --- |
| T1 | 2027-01-01T00:52Z to 01:06Z (2026-12-31 16:52 to 17:06 PST) | Containers, Debian 13, EPICS base 7.0.10 | Passed. 11 of the 67 checks failed, all of them new: checks 1 to 4 and 6 to 12 of the design. A gateway held the port, one defunct process stayed, and after a restart of that gateway one beacon reached no instance. Check 5 passed, because stopping a unit that does not exist leaves the instances as they are. The earlier checks passed | `tests/service.bash` with `site-template/`, `bin/`, `configure/`, and `Makefile` of `d6a57f3` |
| T2 | 2027-01-01T06:56Z to 07:34Z (2026-12-31 22:56 to 23:34 PST) | Containers, Debian 13, Rocky Linux 8.10, and Rocky Linux 10.2, EPICS base 7.0.10 | Passed. Each system passed 67 checks with the tree of the distribution and 81 with the patched tree, and no output holds a note of a limit. A run took 345 s to 435 s. T1 and T3 ran before the condition of check 2 was made stricter; it now also requires that both instances registered, and no other line of the test changed since | `tests/service.bash` |
| T3 | 2027-01-01T01:06Z to 03:19Z (2026-12-31 17:06 to 19:19 PST) | Containers, Debian 13, EPICS base 7.0.10 | Passed. 15 of the 16 rows printed `predicted` in the series, and `repeater-not-wanted` printed it after the correction of its prediction | `tests/mutate.pl` with `tests/service-mutations.json` |
| T4 | 2027-01-01T03:19Z to 04:07Z (2026-12-31 19:19 to 20:07 PST) | Containers, Debian 13 and Rocky Linux 8.10, EPICS base 7.0.10 | Passed, 59 checks on each system: one repeater serves both instances, no defunct process is left, and a second run changes nothing | `tests/role.bash` |
| T5 | 2027-01-01T04:08Z to 04:13Z (2026-12-31 20:08 to 20:13 PST) | Virtual machine, Rocky Linux 8.10, SELinux enforcing, EPICS base 7.0.11 | Passed, 38 checks, and no denial is recorded. The machine held the setup of the earlier role test, so this run also changed a host with the earlier service; the steps of `tests/vm.bash` that set up a new machine found their work done | `tests/vm.bash` |

##### Closure Evidence

- Commit `a3ba3a2` is on `origin/master`, observed 2027-01-01T10:08Z (2027-01-01 02:08 PST) after a fetch.
- The GitHub Actions runs 53123592543 (Debian 13), 53123592495 (Rocky Linux 8.10), and 53123592535 (Rocky Linux 10.2) of this commit passed with 67 checks each, and no output holds a note of a limit. They use the tree of the distribution, so the checks of both directions ran only in the local test.

#### M7 - Move the Rocky Linux 10 test to 10.3

Origin: 1ea7468 / M7
Identity History: none
GitHub Issue: none
Status: Blocked

##### Summary

The service test runs on Rocky Linux 10.2, because EPICS-env-distribution 1.5.0 holds a tree for `rocky-10.2` and none for `rocky-10.3`. The build finds the tree by the version of the system, so a 10.3 container needs a tree for 10.3.

##### Scope

`tests/Dockerfile.rocky-10.2`, `.github/workflows/rocky10.yml`, the usage text of `tests/service.bash` and `tests/patched-tree.bash`, and the places in `README.md` that name 10.2. The version `1.5.0` of the distribution is fixed in `tests/service.bash`, in `tests/patched-tree.bash`, and in the three workflows, so both scripts also learn to use another version. It is also fixed in `tests/role.bash`, which this work does not change.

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

#### M8 - Accept a tree path that ends with a slash

Origin: 1ea7468 / M8
Identity History: none
GitHub Issue: none
Status: Not started

##### Summary

`make build` succeeds with `EPICS_ENV_PATH=/opt/epics/`, and `make install` then stops with `caRepeater not found`, although the file exists. The build records the base path with `//`, and `bin/setup-service.bash` refuses an empty path segment. The role accepts such a value and passes it to the same targets. The check came in with commit `a3ba3a2`.

##### Scope

The path of the tree from `configure/` to the installation.

Out of scope: relative paths and `~`.

##### Completion Criteria

- `make build` and `make install` succeed with a tree path that ends with `/`.

##### Dependencies And Decisions

- Observed 2027-01-01T10:33Z (2027-01-01 02:33 PST) in a container with Debian 13: `make install` failed at this check with `/opt/epics/`, and passed it with `/opt/epics`. The role was not run with such a value.

##### Implementation Plan

Plan Status: draft
Plan Acceptance: none
Implementation Authorization: none
Superseded Plan Artifacts: none

1. `configure/CONFIG_VARS`: form `EPICS_TREE` without empty segments and without a trailing slash; closed by T1.
2. `tests/service.bash`: build with a tree path that ends with `/`; closed by T1.

##### Test Plan

| Label | Layer | Method | Environment | Expected Result |
| --- | --- | --- | --- | --- |
| T1 | Integration | Run `tests/service.bash` before and after the change of `configure/` | Containers, Debian 13, Rocky Linux 8.10, and Rocky Linux 10.2 | The installation fails before the change and every check passes after it |

##### Verification Results

| Label | Observed At | Environment | Result | Evidence |
| --- | --- | --- | --- | --- |
| T1 | pending | Containers, Debian 13, Rocky Linux 8.10, and Rocky Linux 10.2 | Pending | none |

##### Closure Evidence

- none

#### M9 - Make the installation path and the group settings of the role and the README

Origin: 1ea7468 / M9
Identity History: none
GitHub Issue: none
Status: Not started

##### Summary

`configure/CONFIG_SITE` lets `INSTALL_LOCATION`, `GATEWAY_GROUP`, and `GATEWAY_USER` change, but the role and `README.md` name `/opt/ca-gateway` and `gateway` as fixed values.

##### Scope

Variables of the role for the installation path and the group, their validation and use in every task, the same two values in `tests/role.bash`, and the text of `README.md`.

Out of scope: moving an existing installation to another path or group, and the directories `/etc/ca-gateway` and `/var/log/ca-gateway`.

##### Completion Criteria

- One run of the role with another installation path and group installs there, starts both instances, and a second run changes nothing.
- Without these variables the role installs as before.
- `README.md` tells how to set both values, and which commands and paths change with them.
- The manual setup with another installation path and group passes `make install.check`, and an instance starts.

##### Dependencies And Decisions

- D4.
- Proposed, not decided: the service account `GATEWAY_USER` becomes a variable in the same way. Plan acceptance settles it.

##### Implementation Plan

Plan Status: draft
Plan Acceptance: none
Implementation Authorization: none
Superseded Plan Artifacts: none

1. `ansible/roles/ca_gateway`: the values in `defaults/main.yml`, their validation, `configure/CONFIG_SITE.local` of the host, and each place that names a fixed path or group; closed by T1.
2. `tests/role.bash`: takes the installation path and the group from variables, as it takes `STOP_S`, with the present values as their defaults, passes them to the role, and uses them in its checks; closed by T1.
3. `README.md`: the two settings for the manual setup and for the role; closed by T2.

##### Test Plan

| Label | Layer | Method | Environment | Expected Result |
| --- | --- | --- | --- | --- |
| T1 | Integration | Run `tests/role.bash` with the default values and with another path and group | Containers, Debian 13 and Rocky Linux 8.10 | Every check passes in both cases |
| T2 | Integration | Build the gateway, run `make install` and `make install.check` with another `INSTALL_LOCATION` and `GATEWAY_GROUP` as `make` variables, and start one instance | Containers with systemd, Debian 13 and Rocky Linux 8.10 | `make install.check` passes, and the instance is active |

##### Verification Results

| Label | Observed At | Environment | Result | Evidence |
| --- | --- | --- | --- | --- |
| T1 | pending | Containers, Debian 13 and Rocky Linux 8.10 | Pending | none |
| T2 | pending | Containers with systemd, Debian 13 and Rocky Linux 8.10 | Pending | none |

##### Closure Evidence

- none

#### M10 - Default the virtual machine test to the last stable release

Origin: 1ea7468 / M10
Identity History: none
GitHub Issue: none
Status: Not started

##### Summary

`tests/vm.bash` uses the version 1.6.0 and the base 7.0.11 when they are not given. No release of EPICS-env-distribution has this version.

##### Scope

The two default values of `tests/vm.bash`, its usage text, and `README.md`.

Out of scope: the trees that the test runs with.

##### Completion Criteria

- Without the two arguments the test uses `1.5.0/rocky-8.10/7.0.10`.
- `README.md` names the defaults, and that the PCAS of the release 1.5.0 needs the tree of `tests/patched-tree.bash`.

##### Dependencies And Decisions

- D5.

##### Implementation Plan

Plan Status: draft
Plan Acceptance: none
Implementation Authorization: none
Superseded Plan Artifacts: none

1. `tests/vm.bash` and `README.md`: the defaults and their description; closed by T1.

##### Test Plan

| Label | Layer | Method | Environment | Expected Result |
| --- | --- | --- | --- | --- |
| T1 | Integration | Run `tests/vm.bash` without a version and a base, with a tree of `tests/patched-tree.bash` | Virtual machine, Rocky Linux 8.10, SELinux enforcing | Every check passes |

##### Verification Results

| Label | Observed At | Environment | Result | Evidence |
| --- | --- | --- | --- | --- |
| T1 | pending | Virtual machine, Rocky Linux 8.10, SELinux enforcing | Pending | none |

##### Closure Evidence

- none

#### M11 - Remove the reset-failed command from the README

Origin: 1ea7468 / M11
Identity History: none
GitHub Issue: none
Status: Not started

##### Summary

`README.md`, section Behavior to know, shows `sudo systemctl reset-failed` without a unit name, which clears the failed state of every unit of the host. The sudo rule of the `gateway` group does not allow the command.

##### Scope

That text of `README.md`.

Out of scope: the sudo rule, and `reset-failed` for one unit in `tests/service.bash`.

##### Completion Criteria

- The text tells to correct the cause and to start the instance again after 2 minutes, and names no `reset-failed`.

##### Dependencies And Decisions

- D6.

##### Implementation Plan

Plan Status: draft
Plan Acceptance: none
Implementation Authorization: none
Superseded Plan Artifacts: none

1. `README.md`: the text of the completion criterion; closed by T1 and T2.

##### Test Plan

| Label | Layer | Method | Environment | Expected Result |
| --- | --- | --- | --- | --- |
| T1 | Inspection | Search `README.md` for `reset-failed`, and read the changed text | Repository checkout | No match, and the text meets the criterion |
| T2 | Integration | Set a `SERVER_ADDR` that is no address of the host, and start the instance until it reaches its start limit. Then set the right address, wait 120 s, and start it without `reset-failed` | Containers with systemd, Debian 13, Rocky Linux 8.10, and Rocky Linux 10.2 | A start at the limit is refused, and the instance is active after the correction and the wait |

##### Verification Results

| Label | Observed At | Environment | Result | Evidence |
| --- | --- | --- | --- | --- |
| T1 | pending | Repository checkout | Pending | none |
| T2 | pending | Containers with systemd, Debian 13, Rocky Linux 8.10, and Rocky Linux 10.2 | Pending | none |

##### Closure Evidence

- none

#### M12 - Keep local settings out of the service test

Origin: 1ea7468 / M12
Identity History: none
GitHub Issue: none
Status: Not started

##### Summary

`tests/service.bash` copies all of `configure/` into the gateway container, with the `.local` files of the developer. A `configure/CONFIG_SITE.local` with `EPICS_ENV_VERSION`, as `README.md` describes it, then selects the tree of the build, while the clients of the test stay at 1.5.0. The role and `tests/mutate.pl` leave these files out.

##### Scope

The copy of `tests/service.bash`.

Out of scope: the settings of `configure/`.

##### Completion Criteria

- A `.local` file of the checkout has no effect on the test.

##### Dependencies And Decisions

- Observed 2027-01-01T10:32Z (2027-01-01 02:32 PST): with such a file in a copy of the rules, `make PRINT.EPICS_TREE` names the version of the file. The test itself was not run with it.

##### Implementation Plan

Plan Status: draft
Plan Acceptance: none
Implementation Authorization: none
Superseded Plan Artifacts: none

1. `tests/service.bash`: copy no `.local` file; closed by T1.

##### Test Plan

| Label | Layer | Method | Environment | Expected Result |
| --- | --- | --- | --- | --- |
| T1 | Integration | Run `tests/service.bash` with a `configure/CONFIG_SITE.local` that names a version without a tree | Containers, Debian 13 | The run stops at the build before the change and every check passes after it |

##### Verification Results

| Label | Observed At | Environment | Result | Evidence |
| --- | --- | --- | --- | --- |
| T1 | pending | Containers, Debian 13 | Pending | none |

##### Closure Evidence

- none

#### M13 - Require each writer in a listed subnet

Origin: 1ea7468 / M13
Identity History: none
GitHub Issue: none
Status: Not started

##### Summary

`README.md` states that each writer must be in a listed subnet. The role checks only the form of the address. The firewall rules admit listed subnets only, so a writer outside them can be expected to have no effect, without a message. This was not run.

##### Scope

`GATEWAY_LEGACY_WRITERS` and `GATEWAY_NEW_WRITERS` in the validation of the role.

Out of scope: the search and beacon addresses.

##### Completion Criteria

- A writer outside the subnets of its network stops the run with a message that names it, and the host is unchanged.
- A writer inside them is accepted.

##### Dependencies And Decisions

- none

##### Implementation Plan

Plan Status: draft
Plan Acceptance: none
Implementation Authorization: none
Superseded Plan Artifacts: none

1. `ansible/roles/ca_gateway/tasks/validate.yml`: compare each writer with the subnets of its network; closed by T1.
2. `tests/role.bash`: one refused run with such a writer; closed by T1.

##### Test Plan

| Label | Layer | Method | Environment | Expected Result |
| --- | --- | --- | --- | --- |
| T1 | Negative | Run `tests/role.bash` with the new refused run | Containers, Debian 13 and Rocky Linux 8.10 | Every check passes |

##### Verification Results

| Label | Observed At | Environment | Result | Evidence |
| --- | --- | --- | --- | --- |
| T1 | pending | Containers, Debian 13 and Rocky Linux 8.10 | Pending | none |

##### Closure Evidence

- none

#### M14 - Describe what the mutations change

Origin: 1ea7468 / M14
Identity History: none
GitHub Issue: none
Status: Not started

##### Summary

`README.md` and the description in `tests/mutate.pl` state that each mutation changes one place of the test, and that the mutations run when a check of the test changes. Six rows of `tests/service-mutations.json` change files of `site-template/`.

##### Scope

These two texts.

Out of scope: the table and the program.

##### Completion Criteria

- Both texts name the files that a row can change, and tell to run the mutations also when such a file or a check changes.

##### Dependencies And Decisions

- none

##### Implementation Plan

Plan Status: draft
Plan Acceptance: none
Implementation Authorization: none
Superseded Plan Artifacts: none

1. `README.md`, section Test, and the POD of `tests/mutate.pl`; closed by T1.

##### Test Plan

| Label | Layer | Method | Environment | Expected Result |
| --- | --- | --- | --- | --- |
| T1 | Inspection | Compare both texts with the `file` field of every row, and run `tests/mutate.pl --help` | Repository checkout | The texts hold for every row, and the help prints |

##### Verification Results

| Label | Observed At | Environment | Result | Evidence |
| --- | --- | --- | --- | --- |
| T1 | pending | Repository checkout | Pending | none |

##### Closure Evidence

- none

#### M15 - Name the repeater in the check of the role

Origin: 1ea7468 / M15
Identity History: none
GitHub Issue: none
Status: Not started

##### Summary

`README.md` states that the role ends with a check of the installed files and of both instances. `tasks/check.yml` also requires that `ca-repeater.service` runs.

##### Scope

The section Verification of the role in `README.md`.

Out of scope: the role.

##### Completion Criteria

- The sentence names the installed files, both instances, and the repeater.

##### Dependencies And Decisions

- none

##### Implementation Plan

Plan Status: draft
Plan Acceptance: none
Implementation Authorization: none
Superseded Plan Artifacts: none

1. `README.md`: that sentence; closed by T1.

##### Test Plan

| Label | Layer | Method | Environment | Expected Result |
| --- | --- | --- | --- | --- |
| T1 | Inspection | Compare the sentence with `tasks/check.yml` | Repository checkout | Both name the same checks |

##### Verification Results

| Label | Observed At | Environment | Result | Evidence |
| --- | --- | --- | --- | --- |
| T1 | pending | Repository checkout | Pending | none |

##### Closure Evidence

- none

#### M16 - Observe an instance that sets its own repeater port

Origin: 1ea7468 / M16
Identity History: none
GitHub Issue: none
Status: Not started

##### Summary

A `.conf` file can set any variable. `ca-repeater.service` does not read it, and `repeater-registered` reads UDP port 5065. A gateway with `EPICS_CA_REPEATER_PORT` set to another port can therefore be expected to use another repeater than the service. This was not run.

##### Scope

One observation with this variable.

Out of scope: a change of the product, which follows the decision.

##### Completion Criteria

- The observed ports, and whether a beacon reaches the instance, are recorded, with a decision to leave the behavior or to register further work.

##### Dependencies And Decisions

- none

##### Implementation Plan

Plan Status: draft
Plan Acceptance: none
Implementation Authorization: none
Superseded Plan Artifacts: none

1. Start the installed gateway with the variable in its `.conf` file, let a client read a PV through it, and wait until a repeater confirmed its registration, or 30 s, with `tests/repeater.pl listen`. An instance registers only after a client asked it for a PV. Then record the sockets of the gateway and of each repeater, send one beacon with `tests/repeater.pl beacon` to the repeater of the service, and record whether the instance receives it; closed by T1.

##### Test Plan

| Label | Layer | Method | Environment | Expected Result |
| --- | --- | --- | --- | --- |
| T1 | Integration | The observation of the plan | Containers, Debian 13 | The ports of the gateway and of each repeater, and whether the beacon reached the instance, are recorded |

##### Verification Results

| Label | Observed At | Environment | Result | Evidence |
| --- | --- | --- | --- | --- |
| T1 | pending | Containers, Debian 13 | Pending | none |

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
