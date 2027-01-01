#!/usr/bin/env bash
#
# Applies the Ansible role of this checkout over SSH to a Rocky Linux 8.10 virtual machine
# that enforces SELinux, with both networks simulated inside the machine, and checks the
# access, a restart of the machine, and that SELinux denied nothing. The machine is changed
# for good: use one that can be thrown away.
#
# Usage: tests/vm.bash <user>@<address> <tree_path> [<version> [<base>]]
#
# The user can run sudo without a password. <tree_path> holds <version>/rocky-8.10/<base>
# on this host, with a PCAS that supports the check of client addresses; the test copies it
# to /opt/epics of the machine when the machine has none.
#
# The commands in single quotes expand on the machine.
# shellcheck disable=SC2016
set -uo pipefail

TOP="$(dirname "$(dirname "$(readlink -f "$0")")")"
H="${1:-}" TREE_PATH="${2:-}" VERSION="${3:-1.6.0}" EPICS_BASE_VERSION="${4:-7.0.11}"
readonly TOP H TREE_PATH VERSION EPICS_BASE_VERSION
readonly SUBTREE="${VERSION}/rocky-8.10/${EPICS_BASE_VERSION}"
readonly B="/opt/epics/${SUBTREE}/base/bin/linux-x86_64"
readonly SSH=(ssh -o BatchMode=yes -o ConnectTimeout=10 "${H}")
total=0
fails=0

function check {
    total=$((total + 1))
    if [[ "$3" =~ $2 ]]; then
        printf 'PASS  %s | %s\n' "$1" "${3//$'\n'/ ; }"
    else
        fails=$((fails + 1))
        printf 'FAIL  %s | expected /%s/, got: %s\n' "$1" "$2" "${3//$'\n'/ ; }"
    fi
}
function missing {
    printf 'error: %s\n' "$1" >&2
    exit 2
}
function r { "${SSH[@]}" "sudo bash -c $(printf %q "exec 2>&1; $1")"; }
function ca { r "ip netns exec $1 env EPICS_CA_AUTO_ADDR_LIST=NO EPICS_CA_ADDR_LIST=$2 ${B}/$3"; }
function new { ca "$1" 203.0.113.10 "$2"; }
function legacy { ca "$1" 192.0.2.10 "$2"; }
function at { ca "$1" 127.0.0.1 "caget -t -w 3 $2"; }
function play {
    ANSIBLE_ROLES_PATH="${TOP}/ansible/roles" ansible-playbook -i "${WORK}/hosts" "${WORK}/playbook.yml" \
        -e "EPICS_ENV_VERSION=${VERSION}" -e "EPICS_ENV_BASE=${EPICS_BASE_VERSION}" ${1:+-e "$1"} > "${WORK}/play.log" 2>&1
    local st=$?
    cat "${WORK}/play.log" >> "${WORK}/plays.log"
    printf '%s %s' "${st}" "$(grep -oE 'changed=[0-9]+' "${WORK}/play.log" | tail -n 1)"
}
function wait_for {
    local i
    for ((i = 0; i < 60; i++)); do
        "$@" 2>/dev/null | grep -qE '^[0-9]+$' && return 0
        sleep 2
    done
    return 1
}
# Prints the holder of UDP port 5065 when it is the repeater service, and the instances that
# a beacon reaches. The reads before it asked each instance for a PV.
function repeater_state {
    local ports port pid name state=""
    ports="$("${SSH[@]}" "sudo perl - beacon" < "${TOP}/tests/repeater.pl")"
    pid="$(r "systemctl show --property=MainPID --value ca-repeater.service")"
    r "ss -ulnpH 'sport = :5065'" | grep -q "pid=${pid}," && state="repeater"
    for name in legacy-to-new new-to-legacy; do
        pid="$(r "systemctl show --property=MainPID --value ca-gateway@${name}.service")"
        for port in ${ports}; do
            if r "ss -uanpH 'sport = :${port}'" | grep -q "pid=${pid},"; then
                state+=" ${name}"
                break
            fi
        done
    done
    printf "%s" "${state}"
}
function repeater_checks {
    local i
    for ((i = 0; i < 20; i++)); do
        [[ "$(repeater_state)" == "repeater legacy-to-new new-to-legacy" ]] && break
        sleep 2
    done
    check "one repeater serves both instances$1" '^repeater legacy-to-new new-to-legacy$' "$(repeater_state)"
    check "no gateway leaves a defunct process$1" '^0$' "$(r 'ps -o stat= --ppid $(pgrep -d, -x ca-gateway) | grep -c "^Z"')"
}

function reads {
 check "new network reads a legacy PV$1" '^11$' "$(new n-cli 'caget -t -w 10 GWT:READ')"
 check "legacy network reads a new PV$1" '^[0-9]+$' "$(legacy l-cli 'caget -t -w 10 GWT:NEW')"
 check "host behind the new router reads a legacy PV$1" '^11$' "$(new n-far 'caget -t -w 10 GWT:READ')"
 check "host behind the legacy router reads a new PV$1" '^[0-9]+$' "$(legacy l-far 'caget -t -w 10 GWT:NEW')"
 check "new network reads an IOC on a further subnet$1" '^91$' "$(new n-cli 'caget -t -w 10 GWT:FAR')"
 check "host of a subnet that is not listed gets no answer$1" 'not found' "$(legacy unl 'caget -t -w 6 GWT:NEW')"
 check "the host forwards no packets$1" '^0$' "$(r 'cat /proc/sys/net/ipv4/ip_forward')"; }
function state { r 'find /etc/ca-gateway /opt/ca-gateway /etc/systemd/system /etc/sysctl.d -type f -exec sha256sum {} + | sort; firewall-cmd --permanent --list-rich-rules | sort; ip -4 route; systemctl show --property=MainPID --value ca-repeater.service ca-gateway@legacy-to-new.service ca-gateway@new-to-legacy.service'; }

# What the test needs, before the first check
[[ -n "${H}" && -n "${TREE_PATH}" ]] || missing "usage: ${0##*/} <user>@<address> <tree_path> [<version> [<base>]]"
for tool in ssh ansible-playbook tar; do
    command -v "${tool}" >/dev/null || missing "${tool} is not installed on this host"
done
[[ -x "${TREE_PATH}/${SUBTREE}/base/bin/linux-x86_64/caRepeater" ]] || missing "no EPICS base in ${TREE_PATH}/${SUBTREE}"
grep -q CAS_HAS_CHECK_CLIENT_IP "${TREE_PATH}/${SUBTREE}/modules/pcas/include/casdef.h" || missing "the PCAS of the tree does not check client addresses"
[[ "$(r 'id -u')" == 0 ]] || missing "${H} is not reached, or sudo asks for a password"
[[ "$(r getenforce)" == Enforcing ]] || missing "SELinux of ${H} does not enforce"
[[ "$(r '. /etc/os-release; echo "$ID-$VERSION_ID"')" == rocky-8.10 ]] || missing "${H} is not Rocky Linux 8.10"

mkdir -p "${TOP}/work/tmp"
WORK="$(mktemp -d "${TOP}/work/tmp/vm.XXXXXX")"
readonly WORK
printf 'logs: %s\n' "${WORK}"

# The machine: packages, the tree, and the simulated networks with their IOCs
r 'rpm -q python39 firewalld iproute perl >/dev/null || dnf install -y -q python39 firewalld iproute perl; systemctl enable -q --now firewalld' > "${WORK}/setup.log" 2>&1 || missing "the packages cannot be installed"
if [[ "$(r "test -x ${B}/caRepeater && echo yes")" != yes ]]; then
    tar -C "${TREE_PATH}" -cf - "${SUBTREE}" | "${SSH[@]}" "sudo mkdir -p /opt/epics && sudo tar -C /opt/epics -xf -" || missing "the tree cannot be copied"
    r 'restorecon -R /opt/epics' >/dev/null
fi
tar -C "${TOP}/tests/vm" -cf - . | "${SSH[@]}" "sudo mkdir -p /opt/sim && sudo tar -C /opt/sim --no-same-owner -xf -" || missing "the simulated networks cannot be copied"
r "sed 's|@BASE@|/opt/epics/${SUBTREE}/base|' '/opt/sim/gwsim-ioc@.service' > '/etc/systemd/system/gwsim-ioc@.service'
    cp /opt/sim/gwsim-net.service /etc/systemd/system/; restorecon -R /opt/sim /etc/systemd/system; systemctl daemon-reload
    systemctl enable -q --now gwsim-net gwsim-ioc@l-ioc gwsim-ioc@l-far gwsim-ioc@n-ioc" >> "${WORK}/setup.log" 2>&1 || missing "the simulated networks cannot start, see ${WORK}/setup.log"
[[ "$(r 'systemctl is-active gwsim-net gwsim-ioc@l-ioc gwsim-ioc@l-far gwsim-ioc@n-ioc | grep -cx active')" == 4 ]] || missing "the simulated networks do not run"

address="${H#*@}"
user="${H%@*}"
printf 'gateway_host ansible_host=%s ansible_user=%s ansible_python_interpreter=/usr/bin/python3.9\n' "${address}" "${user}" > "${WORK}/hosts"
cp "${TOP}/tests/vm/playbook.yml" "${WORK}/playbook.yml"
pcas="$(basename "$(readlink -f "${TREE_PATH}/${SUBTREE}/modules/pcas")")"

check "SELinux is enforcing" '^Enforcing$' "$(r getenforce)"
since="$(r "date '+%m/%d/%Y %H:%M:%S'")"
out="$(play)"; check "the first run succeeds" '^0 changed=' "$out"; [[ "$out" == 0* ]] || { tail -n 40 "${WORK}/play.log"; exit 1; }
wait_for new n-cli 'caget -t -w 2 GWT:READ'; reads ""
repeater_checks ""
check "both gateways use the PCAS of the tree" "^2 ${pcas}\$" "$(r 'for i in legacy-to-new new-to-legacy; do grep -o "pcas[^/]*" /proc/$(systemctl show -p MainPID --value ca-gateway@$i.service)/maps | sort -u; done | sort | uniq -c | xargs')"
new n-ioc 'caput -w 5 GWT:WRITE 81' >/dev/null; check "listed writer writes from new to legacy" '^81$' "$(at l-ioc GWT:WRITE)"
legacy l-ioc 'caput -w 5 GWT:NEW 82' >/dev/null; check "listed writer writes from legacy to new" '^82$' "$(at n-ioc GWT:NEW)"
check "another address cannot write from new to legacy" 'Write access denied' "$(new n-cli 'caput -w 5 GWT:WRITE 83')"
check "another address cannot write from legacy to new" 'Write access denied' "$(legacy l-cli 'caput -w 5 GWT:NEW 84')"
check "a sent host name gives no write" 'Write access denied' "$(r "ip netns exec n-fake env EPICS_CA_AUTO_ADDR_LIST=NO EPICS_CA_ADDR_LIST=203.0.113.10 unshare --uts bash -c 'hostname 203.0.113.30; $B/caput -w 5 GWT:WRITE 85'")"
s="$(state)"; out="$(play)"; check "a second run changes nothing" '^0 changed=0 same$' "$out $([[ "$(state)" == "$s" ]] && echo same || echo different)"
r 'id gwoper >/dev/null 2>&1 || useradd -m -G gateway gwoper' >/dev/null
check "an operator reloads without a password" 'exit=0$' "$(r 'runuser -l gwoper -c "sudo -n systemctl reload ca-gateway@legacy-to-new.service"; echo exit=$?')"
check "log rotation succeeds" '^0 active$' "$(r 'logrotate -f /etc/logrotate.d/ca-gateway >/dev/null 2>&1; echo "$? $(systemctl is-active ca-gateway@legacy-to-new.service)"')"
r "sed -i 's/^HAG(writers) .*/HAG(writers) { 203.0.113.20 }/' /etc/ca-gateway/legacy-to-new.access; systemctl restart ca-gateway@legacy-to-new.service" >/dev/null; wait_for new n-cli 'caget -t -w 2 GWT:READ'
new n-cli 'caput -w 5 GWT:WRITE 89' >/dev/null; check "an edit admits another address" '^89$' "$(at l-ioc GWT:WRITE)"
play >/dev/null; wait_for new n-cli 'caget -t -w 2 GWT:READ'; check "the next run takes this access away" 'Write access denied' "$(new n-cli 'caput -w 5 GWT:WRITE 90')"
boot="$(r 'cat /proc/sys/kernel/random/boot_id')"; r 'systemd-run --on-active=1 systemctl reboot' >/dev/null; sleep 15
for ((i = 0; i < 60; i++)); do b="$(r 'cat /proc/sys/kernel/random/boot_id' 2>/dev/null)"; [[ -n "$b" && "$b" != "$boot" ]] && break; sleep 5; done
check "the host restarted" '^new$' "$([[ -n "$b" && "$b" != "$boot" ]] && echo new || echo same)"
wait_for new n-cli 'caget -t -w 2 GWT:READ'; wait_for new n-cli 'caget -t -w 2 GWT:FAR'; reads " after a restart"
repeater_checks " after a restart"
check "SELinux is enforcing after a restart" '^Enforcing$' "$(r getenforce)"
r "nohup ip netns exec n-far env EPICS_CA_AUTO_ADDR_LIST=NO EPICS_CA_ADDR_LIST=203.0.113.10 $B/camonitor GWT:READ > /tmp/monitor 2>&1 < /dev/null &" ; sleep 5
conn() { r "ss -tnH state established '( sport = :5064 )' | grep -q 198.51.100.80 && echo open || echo closed"; }
held="$(conn)"; sed -i 's/, 198.51.100.64\/26\]/]/' "${WORK}/playbook.yml"
check "a network that is not named as removed stops the run" '^2 ' "$(play)"
out="$(play '{"GATEWAY_NETWORKS_REMOVED": ["198.51.100.64/26"]}')"; sleep 3
check "the removed network loses its open connection" '^0 changed=[1-9][0-9]* open closed$' "$out $held $(conn)"
check "a host of the removed network gets no answer" 'not found' "$(new n-far 'caget -t -w 6 GWT:READ')"
check "the other networks still read" '^11$' "$(wait_for new n-cli 'caget -t -w 2 GWT:READ'; new n-cli 'caget -t -w 10 GWT:READ')"
check "SELinux denied nothing" '^0$' "$(r "ausearch --input-logs -m AVC,USER_AVC -ts $since 2>/dev/null | grep -cE '^type=(AVC|USER_AVC)' || true")"
r "ausearch --input-logs -m AVC,USER_AVC -ts $since 2>/dev/null | head -20"
printf 'checks: %s, failures: %s\n' "${total}" "${fails}"
[[ ${fails} -eq 0 ]]
