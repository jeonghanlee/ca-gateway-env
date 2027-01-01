# ca-gateway-env

[![Debian 13](https://github.com/jeonghanlee/ca-gateway-env/actions/workflows/debian13.yml/badge.svg)](https://github.com/jeonghanlee/ca-gateway-env/actions/workflows/debian13.yml)
[![Rocky 8.10](https://github.com/jeonghanlee/ca-gateway-env/actions/workflows/rocky8.yml/badge.svg)](https://github.com/jeonghanlee/ca-gateway-env/actions/workflows/rocky8.yml)
[![Rocky 10.2](https://github.com/jeonghanlee/ca-gateway-env/actions/workflows/rocky10.yml/badge.svg)](https://github.com/jeonghanlee/ca-gateway-env/actions/workflows/rocky10.yml)

Builds the Experimental Physics and Industrial Control System (EPICS) Channel
Access (CA) gateway from source with `make`, and installs it as a `systemd`
service. One host can run several gateways, each with its own addresses,
process variable (PV) list, and access rules.

The source is the branch `check-client-ip` of a
[ca-gateway fork](https://github.com/jeonghanlee/ca-gateway), pinned by commit in
`configure/RELEASE`. It adds the option `-check_client_ip` to the
[upstream source](https://github.com/epics-extensions/ca-gateway) after release
2.2.0. EPICS base and the portable CA server module (PCAS) come from an installed
[EPICS-env](https://github.com/jeonghanlee/EPICS-env) tree.

## Scope

- Verified platforms: Debian 13, Rocky Linux 8.10, and Rocky Linux 10.2, with EPICS
  base 7.0.10 and PCAS `e075fd4`. The test runs in containers. The service is also
  verified on a Rocky Linux 8.10 virtual machine that enforces SELinux.
- Two networks in both directions are verified on these three systems in containers,
  with a PCAS that supports the check of client addresses.
- `make install` sets no firewall rules and no network settings. The
  [Ansible role](#set-up-a-gateway-host-with-ansible) does. PVAccess gateways are
  not covered.

## Prerequisites

- An EPICS-env tree, such as a clone of
  [EPICS-env-distribution](https://github.com/jeonghanlee/EPICS-env-distribution).
  The program loads its libraries from this path at run time, so the path must
  exist on the gateway host and be readable by the service account. Place the
  tree outside a home directory, for example in `/opt/epics`: Debian 13 and
  Rocky Linux 8.10 create home directories with mode 700, which the service
  account cannot enter.
- These packages:

  | System | Build | Service |
  | --- | --- | --- |
  | Debian 13 | `git`, `make`, `g++`, `perl`, `python3` | `sudo`, `logrotate`, `procps` |
  | Rocky Linux 8.10 and 10.2 | `git`, `make`, `gcc-c++`, `perl`, `python3`, `diffutils` | `sudo`, `logrotate` |

## Build the gateway

1. Clone this repository, and enter it. Every `make` command runs there:

   ```bash
   git clone https://github.com/jeonghanlee/ca-gateway-env.git
   cd ca-gateway-env
   ```

2. Set the location of the tree:

   ```bash
   echo "EPICS_ENV_PATH=<tree_path>" > configure/CONFIG_SITE.local
   ```

   `<tree_path>` is the directory that holds `<version>/<os>/<base>`. Without
   this file, the build uses `~/EPICS-env-distribution`.

   The build uses the tree of version 1.5.0 and EPICS base 7.0.10. For another
   tree, add its version and base:

   ```bash
   echo "EPICS_ENV_VERSION=<version>" >> configure/CONFIG_SITE.local
   echo "EPICS_ENV_BASE=<base>" >> configure/CONFIG_SITE.local
   ```

3. Clone the gateway source and check its commit:

   ```bash
   make init
   ```

4. Build the program:

   ```bash
   make build
   ```

`make help` lists every target, and `make vars` prints the settings.

## Install the service

1. Install the program and the services. The recipe calls `sudo` itself:

   ```bash
   make install
   ```

2. Add each operator to the `gateway` group:

   ```bash
   sudo usermod -aG gateway <user_name>
   ```

   The membership takes effect at the next login.

`make install.check` checks the installed files, owners, modes, and SELinux
labels.
`make uninstall` removes the program and the services after every instance is
stopped and disabled. It stops `ca-repeater.service`. It keeps the accounts, `/etc/ca-gateway`, and
`/var/log/ca-gateway`.

## Run a gateway instance

An operator needs no root password for these steps. `<name>` holds up
to 64 letters, digits, `_`, and `-`, and does not start with `-`.

1. Copy the three example files to one name:

   ```bash
   cp /opt/ca-gateway/share/example.conf /etc/ca-gateway/<name>.conf
   cp /opt/ca-gateway/share/example.pvlist /etc/ca-gateway/<name>.pvlist
   cp /opt/ca-gateway/share/example.access /etc/ca-gateway/<name>.access
   ```

2. Edit the copies:

   | File | Content |
   | --- | --- |
   | `<name>.conf` | Address that clients search, addresses that the gateway searches, ports, and more options |
   | `<name>.pvlist` | PVs that the instance serves, each with an access group |
   | `<name>.access` | Read and write rules of each access group |

3. Start the instance, and enable it for the next boot:

   ```bash
   sudo systemctl start ca-gateway@<name>.service
   sudo systemctl enable ca-gateway@<name>.service
   ```

4. Check that the instance runs:

   ```bash
   systemctl is-active ca-gateway@<name>.service
   ```

   The command prints `active`. For any other state,
   `sudo systemctl status ca-gateway@<name>.service` shows the last messages of
   `systemd`, and `/var/log/ca-gateway/<name>.log` those of the gateway.

5. On a client host, read a PV of the list through the instance:

   ```bash
   export EPICS_CA_AUTO_ADDR_LIST=NO EPICS_CA_ADDR_LIST=<server_address>
   caget <pv_name>
   ```

   `<server_address>` is the `SERVER_ADDR` of the instance. Append `:<port>` when
   its `SERVER_PORT` is not 5064. `caget` is a program of EPICS base. When it
   reports `not found`, check the firewall of the gateway host. Rocky Linux runs
   `firewalld` by default. It must admit TCP and UDP to the `SERVER_PORT`. When
   `CLIENT_ADDR` is a broadcast address, it must also admit the answers of the
   IOCs, which come as UDP from the `CLIENT_PORT`. It must admit the beacons of
   the IOCs, which come as UDP to port 5065. These commands do so for the
   default ports:

   ```bash
   sudo firewall-cmd --permanent --add-port=5064/tcp --add-port=5064/udp
   sudo firewall-cmd --permanent --add-port=5065/udp
   sudo firewall-cmd --permanent --add-source-port=5064/udp
   sudo firewall-cmd --reload
   ```

   They need root permission, which the `gateway` group does not give.

6. After a change of the PV list or access rules, reload the instance:

   ```bash
   sudo systemctl reload ca-gateway@<name>.service
   ```

   A change of `<name>.conf` needs `restart` instead of `reload`.

7. Check that the reload took the access rules:

   ```bash
   tac /var/log/ca-gateway/<name>.log | sed '/Reading access security files/q' | tac
   ```

   The command prints the log from the last reload on. The reload reports success
   even when `<name>.access` has a syntax error. The output then holds the line
   `Failed to install access security file`, and the earlier access rules are in
   force. Correct the file and reload again.

## Connect two networks in both directions

Two instances on one gateway host let every host of two networks read the PVs of
the other network. Only the addresses that you list can write. The two networks
are called `legacy` and `new` here:

| Instance | Clients | IOCs | Listed writers |
| --- | --- | --- | --- |
| `legacy-to-new` | new network | legacy network | Addresses on the new network |
| `new-to-legacy` | legacy network | new network | Addresses on the legacy network |

### Prerequisites

- The gateway host has one address on each network, and does not forward IP
  packets between them. Otherwise hosts can reach the IOCs of the other network
  without the gateway, and the write limit has no effect. This command prints `0`
  when the host forwards no packets:

  ```bash
  cat /proc/sys/net/ipv4/ip_forward
  ```

  Programs such as Docker turn forwarding on. Without such a program, these
  commands turn it off, now and at every boot:

  ```bash
  echo 'net.ipv4.ip_forward = 0' | sudo tee /etc/sysctl.d/90-ca-gateway.conf
  sudo sysctl --system
  ```
- The PCAS of the tree supports the check of client addresses. This command
  prints a line when it does:

  ```bash
  grep CAS_HAS_CHECK_CLIENT_IP <tree_path>/<version>/<os>/<base>/modules/pcas/include/casdef.h
  ```

  EPICS-env supports it since commit `c43bf39`. EPICS-env-distribution 1.5.0
  does not, and the gateway then stops with `Bad option: -check_client_ip`. In
  that case, build a tree with EPICS-env, select it as in step 2 of
  [Build the gateway](#build-the-gateway), and build and install the gateway
  again.
- The firewall of the gateway host admits Channel Access on both networks, as in
  step 5 of [Run a gateway instance](#run-a-gateway-instance).

### Procedure

1. Copy the files of both instances:

   ```bash
   cp /opt/ca-gateway/share/legacy-to-new.* /opt/ca-gateway/share/new-to-legacy.* /etc/ca-gateway/
   ```

2. In both `.conf` files, set the addresses of your networks:

   | File | `SERVER_ADDR` | `CLIENT_ADDR` |
   | --- | --- | --- |
   | `legacy-to-new.conf` | Gateway host on the new network | Broadcast address of the legacy network |
   | `new-to-legacy.conf` | Gateway host on the legacy network | Broadcast address of the new network |

3. In both `.access` files, list the addresses that can write in
   `HAG(writers)`, separated by commas.

   An IOC with its own access rules must also admit the gateway host, as
   [Behavior to know](#behavior-to-know) describes.

4. Start both instances, and enable them for the next boot:

   ```bash
   sudo systemctl start ca-gateway@legacy-to-new.service
   sudo systemctl start ca-gateway@new-to-legacy.service
   sudo systemctl enable ca-gateway@legacy-to-new.service
   sudo systemctl enable ca-gateway@new-to-legacy.service
   ```

### Verification

Check that both instances compare client addresses:

```bash
grep 'Access security checks' /var/log/ca-gateway/legacy-to-new.log /var/log/ca-gateway/new-to-legacy.log
```

Each file prints `Access security checks the client IP address`. Then read a PV
of the other network from a host of each network, as in step 5 of
[Run a gateway instance](#run-a-gateway-instance).

## Set up a gateway host with Ansible

The role `ansible/roles/ca_gateway` sets up a gateway host for the two networks of
the section above from one set of variables. It runs the make targets of this
repository, and also sets what they leave out: the firewall, the routes to
further subnets, and the forwarding of packets.

### Prerequisites

- A gateway host with Rocky Linux 8.10 or Debian 13, one address on each network,
  `sudo`, and a running `firewalld`. Debian 13 does not install `firewalld` by
  default, and can lack `sudo`.
- The firewall zone of both interfaces does not open the Channel Access ports yet,
  because the role opens them for the listed subnets only. No other zone has a
  source, because `firewalld` applies such a zone before the zone of the interface.
  The role stops and names what it finds. These commands take back those of step 5 of
  [Run a gateway instance](#run-a-gateway-instance); clients then have no access until
  the role has run:

  ```bash
  sudo firewall-cmd --permanent --remove-port=5064/tcp --remove-port=5064/udp
  sudo firewall-cmd --permanent --remove-port=5065/udp
  sudo firewall-cmd --permanent --remove-source-port=5064/udp
  sudo firewall-cmd --reload
  ```

- Docker does not run on the host, because it turns the forwarding of packets on.
- An EPICS-env tree on the host, whose PCAS supports the check of client
  addresses, as in the [section above](#connect-two-networks-in-both-directions).
- On the first run, a path from the host to GitHub and to the package servers of
  the system. A later run that changes only settings needs neither.
- On the machine that runs Ansible, this repository and `ansible-core`. The role is
  tested with version 2.19.11. On Rocky Linux 8.10 the host needs the package
  `python39` for it.

### Procedure

1. Write a playbook with the values of your networks, outside this repository. This
   example uses addresses that are reserved for documentation:

   ```yaml
   - name: Set up the Channel Access gateway
     hosts: gateway_host
     become: true
     roles:
       - role: ca_gateway
         vars:
           GATEWAY_LEGACY_ADDR: 192.0.2.10
           GATEWAY_NEW_ADDR: 203.0.113.10
           GATEWAY_LEGACY_NETWORKS: [192.0.2.0/24, 198.51.100.0/26]
           GATEWAY_NEW_NETWORKS: [203.0.113.0/24]
           GATEWAY_LEGACY_SEARCH: [192.0.2.255, 198.51.100.20]
           GATEWAY_NEW_SEARCH: [203.0.113.255]
           GATEWAY_LEGACY_WRITERS: [192.0.2.20]
           GATEWAY_NEW_WRITERS: [203.0.113.30]
           GATEWAY_LEGACY_BEACONS: [198.51.100.20]
           GATEWAY_ROUTES:
             - {network: 198.51.100.0/26, via: 192.0.2.254}
           GATEWAY_FIREWALL_ZONE: public
           EPICS_ENV_PATH: /opt/epics
           EPICS_ENV_VERSION: <version>
           EPICS_ENV_BASE: <base>
   ```

   | Variable | Meaning |
   | --- | --- |
   | `GATEWAY_*_ADDR` | Address of the gateway host on the network |
   | `GATEWAY_*_NETWORKS` | Subnets whose hosts can use the gateway, and whose IOCs can answer it |
   | `GATEWAY_*_SEARCH` | Addresses that the gateway searches for the IOCs of the network |
   | `GATEWAY_*_WRITERS` | Optional: addresses that can write to the other network. Each must be in a listed subnet |
   | `GATEWAY_*_BEACONS` | Optional: clients behind a router that receive beacons |
   | `GATEWAY_ROUTES` | Optional: further subnets and the routers that lead to them |
   | `GATEWAY_FIREWALL_ZONE` | `firewalld` zone of both interfaces |
   | `GATEWAY_NETWORKS_REMOVED` | Optional: subnets that you took off a list on purpose |
   | `EPICS_ENV_PATH`, `EPICS_ENV_VERSION`, `EPICS_ENV_BASE` | Location of the EPICS-env tree on the host: `<path>/<version>/<os>/<base>` |

2. Run the playbook, with the roles of this repository in the search path:

   ```bash
   ANSIBLE_ROLES_PATH=<repository_path>/ansible/roles ansible-playbook -i <inventory> <playbook>
   ```

   `<inventory>` names the host `gateway_host`. For Rocky Linux 8.10, set its
   variable `ansible_python_interpreter` to `/usr/bin/python3.9`. The role stops
   before any change when a value is missing or invalid, or when the host does not
   meet the prerequisites.

3. When an IOC has its own access rules, give its owner the file
   `/etc/ca-gateway/ioc-legacy.acf` or `/etc/ca-gateway/ioc-new.acf`, for the
   network of the IOC.

To change a setting, change the playbook and run it again. The role writes the files
of both instances anew, so it replaces a change that an operator made in them. It
restarts an instance when its files or the program changed since the last run, and
both instances when a subnet was taken off, to close the connections of its hosts. It
also restarts the repeater when its unit or its helper changed, and with it both
instances.
Clients then lose their values until they connect again. A subnet that is in no
list any more keeps its firewall rules, and stops the run, until you name it in
`GATEWAY_NETWORKS_REMOVED`.

The IOCs answer a broadcast search from UDP port 5064 to any port of the gateway
host, so the role admits this from the listed subnets. A host there that sends from
port 5064 can therefore reach every UDP service of the gateway host.

### Verification

The role ends with a check of the installed files and of both instances. Then read a
PV of the other network from a host of each network, as in step 5 of
[Run a gateway instance](#run-a-gateway-instance).

## Permissions

| Path or account | Owner and mode | Purpose |
| --- | --- | --- |
| `gateway-srv` | No login | Runs every gateway |
| `gateway` group | | Edits the configuration and manages the instances |
| `/etc/ca-gateway` | `root:gateway 2770` | Instance files, closed to other users |
| `/var/log/ca-gateway` | `root:gateway 2775` | Logs, readable by every user |
| `ca-repeater.service` | Runs as `gateway-srv`, managed by root | Passes beacons to every instance |
| `/etc/sudoers.d/10-ca-gateway` | `root:root 0440` | `start`, `stop`, `restart`, `reload`, `status`, `enable`, and `disable` of one `ca-gateway@<name>.service` for each command |

## Behavior to know

- **Missing files.** An instance does not start without a readable PV list and
  access file.
- **Invalid access rules.** A syntax error in `<name>.access` does not stop a
  start or a reload. After a start, the gateway refuses every write and lets
  clients read every PV in the list. After a reload, the earlier access rules
  stay in force, so writes that they allow continue.
- **Logs.** `<name>.log` holds the messages, and `<name>.putlog` holds the
  writes that a `TRAPWRITE` rule covers. A restart keeps the earlier files
  under a time-stamped name, and nothing removes them. An operator can change
  both files, because `gateway-srv` runs the commands in `<name>.conf`.
- **Value after a write.** The gateway answers a read from its cache, so
  `caput` prints the earlier value as `New` although the write reached the IOC.
  `caput -c` waits for the write and prints the new value. For an instance that
  admits writes, `GATEWAY_ARGS="-no_cache"` has the same effect for every client.
  The gateway then sends each read to the IOC, which adds load there.
- **Address missing at boot.** The gateway exits while `SERVER_ADDR` is not an
  address of the host. `systemd` starts it again every 5 seconds, and gives up
  after 10 starts within 120 seconds. It refuses another start until that time
  has passed.
- **Repeater.** One `ca-repeater.service` passes the beacons of the IOCs, which
  come to UDP port 5065, to every instance. It runs `caRepeater` of the EPICS
  base of the build. It runs on after the instances stopped, because other CA
  clients of the host can use it. Only root manages it.
  `sudo systemctl stop ca-repeater.service` stops it, and the instances run on
  without beacons. Each start of an instance starts the repeater again, also a
  restart by `systemd` after a failure. An instance registers at the repeater only
  once, so each start of the repeater also restarts the other running instances,
  and their clients connect again. While another program holds the port, the
  service tries again every 30 seconds. `systemd` gives an instance up after 10
  starts within 120 seconds, also after starts that the repeater caused;
  `sudo systemctl reset-failed` allows the next one.
- **Another PCAS.** The installed program uses the PCAS directory of its build, also
  after the link `modules/pcas` of the tree moved to another version. Run
  `make build` and `make install` again, and restart each instance. Keep the earlier
  PCAS directory until then, because the gateway does not start without it. The
  [Ansible role](#set-up-a-gateway-host-with-ansible) does these steps in its next run.
- **Beacons.** A client that lost its gateway searches again at once when it
  receives a beacon of the restarted gateway. An instance sends its beacons to
  the subnet of `SERVER_ADDR`. For a client behind a router, set
  `EPICS_CAS_BEACON_ADDR_LIST` in `<name>.conf` to the address of the client.
  Separate several addresses by spaces, inside one pair of quotation marks:

  ```bash
  EPICS_CAS_BEACON_ADDR_LIST="198.51.100.20 198.51.100.21"
  ```

  Restart the instance after the change. The firewall of a client must admit UDP
  to port 5065.
- **Access rules of an IOC.** To an IOC, a write through the gateway comes from
  the gateway host. An IOC with its own access security file refuses it until the
  file admits the address of the gateway host on the network of the IOC. For
  `legacy-to-new` this is the address on the legacy network, and for
  `new-to-legacy` the address on the new network.
  `/opt/ca-gateway/share/ioc.acf` is an example for the owner of the IOC. The IOC
  must set `asCheckClientIP` to 1 before `iocInit`, because otherwise it compares
  a host name and not the address.
- **Identity.** CA carries no authentication. The gateway takes the user and
  host names that a client sends, and a client can send any name. With
  `-check_client_ip`, the access file compares the address of the client
  connection instead, and the put log shows this address. Every program on a
  listed host can then write.
- **Opposite instances.** An instance with `-signore` ignores searches from its
  own `SERVER_ADDR`. This prevents a loop between two opposite gateways. Clients
  on the gateway host itself then get no answer from that instance.
- **Control PVs.** Each instance serves PVs that control it, such as
  `<host>:<name>:quitFlag`, which stops the gateway. A PV list that admits every
  name needs a separate line that makes them read-only, as in
  `legacy-to-new.pvlist`.

## Test

The test needs Docker and the EPICS-env tree. It starts privileged containers
that stand for the gateway host, IOCs, and clients on two networks, and removes
them at the end:

```bash
tests/service.bash <os> <tree_path> <base>
```

`<os>` is `debian-13`, `rocky-8.10`, or `rocky-10.2`, and `<tree_path>` must hold
`1.5.0/<os>/<base>`. Without `<base>`, the test uses 7.0.10, and without
`<tree_path>` also `~/EPICS-env-distribution`. When the PCAS of the tree does not
support the check of client addresses, the test of both directions only checks
that the gateway refuses the option. The last line of a successful run ends with
`failures: 0`.

A tree for the test of both directions comes from this command. It copies the EPICS
base of EPICS-env-distribution 1.5.0 to `<directory>`, and builds PCAS there with the
patch of EPICS-env:

```bash
tests/patched-tree.bash <os> <directory> <distribution>
```

`<distribution>` is the directory of EPICS-env-distribution. Without it, this script
and the next one use `~/EPICS-env-distribution`.

The test of the Ansible role uses the same tree. It needs `ansible-playbook` and the
collection `community.docker`:

```bash
tests/role.bash <os> <directory> <distribution>
```

For this test, `<os>` is `debian-13` or `rocky-8.10`. It takes about 20 minutes, because
it stops the gateways for 10 minutes to compare the reconnection of clients with and
without beacons.

Mutations prove that the checks of `tests/service.bash` can fail. Each row of
`tests/service-mutations.json` changes one place of the test and names the checks that
must then fail. Run them when a check of the test changes, not when the gateway changes,
and run the unchanged test first:

```bash
tests/mutate.pl --os debian-13 --patched-tree <directory> all
```

`<directory>` is the tree of `tests/patched-tree.bash`. The program needs a clone of this
repository and Perl with the module `JSON::PP`. It runs the test once for each row, and
prints `predicted` for a row whose checks failed as the table says; every row must print
it. `tests/mutate.pl --help` describes the other results, the options, and the table.

A virtual machine shows what containers cannot: a restart of the host, and SELinux. This
test applies the role over SSH to a Rocky Linux 8.10 machine that enforces SELinux, and
simulates both networks inside the machine. It changes the machine for good:

```bash
tests/vm.bash <user>@<address> <tree_path> <version> <base>
```

The user can run `sudo` without a password. `<tree_path>` holds
`<version>/rocky-8.10/<base>` on the machine that runs the test, with a PCAS that
supports the check of client addresses. The test copies it to the virtual machine when
that one has none. This machine also needs `ansible-core`.

## License

GNU General Public License version 2 or later; see [LICENSE](LICENSE). The
`ca-gateway` source that `make init` clones has its own license.
