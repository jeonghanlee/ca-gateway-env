# ca-gateway-env

[![Debian 13](https://github.com/jeonghanlee/ca-gateway-env/actions/workflows/debian13.yml/badge.svg)](https://github.com/jeonghanlee/ca-gateway-env/actions/workflows/debian13.yml)
[![Rocky 8.10](https://github.com/jeonghanlee/ca-gateway-env/actions/workflows/rocky8.yml/badge.svg)](https://github.com/jeonghanlee/ca-gateway-env/actions/workflows/rocky8.yml)

Builds the Experimental Physics and Industrial Control System (EPICS) Channel
Access (CA) gateway from source with `make`, and installs it as a `systemd`
service. One host can run several gateways, each with its own addresses,
process variable (PV) list, and access rules.

The source is [ca-gateway](https://github.com/epics-extensions/ca-gateway)
2.2.0, pinned by tag and commit in `configure/RELEASE`. EPICS base and the
portable CA server module (PCAS) come from an installed
[EPICS-env](https://github.com/jeonghanlee/EPICS-env) tree.

## Scope

- Verified platforms: Debian 13 and Rocky Linux 8.10, with EPICS base 7.0.10 and
  PCAS `e075fd4`. The test runs in containers. The service is also verified on a
  Rocky Linux 8.10 virtual machine that enforces SELinux.
- PVAccess gateways, firewall rules, and network settings are not covered.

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
  | Rocky Linux 8.10 | `git`, `make`, `gcc-c++`, `perl`, `python3`, `diffutils` | `sudo`, `logrotate` |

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

1. Install the program and the service. The recipe calls `sudo` itself:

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
`make uninstall` removes the program and the service after every instance is
stopped and disabled. It keeps the accounts, `/etc/ca-gateway`, and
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
   reports `not found`, check that the firewall of the gateway host admits TCP
   and UDP on the `SERVER_PORT`. Rocky Linux runs `firewalld` by default.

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

## Permissions

| Path or account | Owner and mode | Purpose |
| --- | --- | --- |
| `gateway-srv` | No login | Runs every gateway |
| `gateway` group | | Edits the configuration and manages the instances |
| `/etc/ca-gateway` | `root:gateway 2770` | Instance files, closed to other users |
| `/var/log/ca-gateway` | `root:gateway 2775` | Logs, readable by every user |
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
- **Identity.** CA carries no authentication. The gateway takes the user and
  host names that a client sends, so limit who can reach a writable instance
  by network address.

## Test

The test needs Docker and the EPICS-env tree. It starts privileged containers
that stand for the gateway host, an IOC, and a client on two networks, and
removes them at the end:

```bash
tests/service.bash <os> <tree_path>
```

`<os>` is `debian-13` or `rocky-8.10`, and `<tree_path>` must hold
`1.5.0/<os>/7.0.10`. Without `<tree_path>`, the test uses
`~/EPICS-env-distribution`. The last line of a successful run ends with
`failures: 0`.

## License

GNU General Public License version 2 or later; see [LICENSE](LICENSE). The
`ca-gateway` source that `make init` clones has its own license.
