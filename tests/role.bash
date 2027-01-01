#!/usr/bin/env bash
#
# Applies the Ansible role of this checkout to a container that stands for the gateway
# host, between two networks with a router and further subnets, and checks the access.
#
# Usage: tests/role.bash debian-13|rocky-8.10 <tree of tests/patched-tree.bash> [<distribution>]
# STOP_S: seconds for which the gateways are stopped in the reconnection check, 600 by default
#
set -uo pipefail

TOP="$(dirname "$(dirname "$(readlink -f "$0")")")"
OS="${1:-}"
TREES="$(readlink -f "${2:-/nonexistent}")"
PLAIN="$(readlink -f "${3:-${HOME}/EPICS-env-distribution}")"
STOP_S="${STOP_S:-600}"
readonly TOP OS TREES PLAIN STOP_S
readonly B="/opt/epics/1.5.0/${OS}/7.0.10/base/bin/linux-x86_64"
readonly HOST_IMAGE="gwrole:${OS}" IMAGE="gwtest:${OS}"
readonly GW="gwrole-gw"
# Hosts of the legacy network (l) and of the new network (n), on the subnet of the
# gateway host and behind a router (far), and on a subnet that is in no list (unl).
readonly L_IOC="gwrole-l-ioc" L_CLI="gwrole-l-cli" L_GUARD="gwrole-l-guard" L_R="gwrole-l-router" L_FAR="gwrole-l-far" UNL="gwrole-unl"
readonly N_IOC="gwrole-n-ioc" N_CLI="gwrole-n-cli" N_FAKE="gwrole-n-fake" N_R="gwrole-n-router" N_FAR="gwrole-n-far"
readonly NETS=(gwrole-legacy gwrole-new gwrole-l-far-net gwrole-n-far-net gwrole-unl-net)
readonly L_GW="192.0.2.10" N_GW="203.0.113.10" L_VIA="192.0.2.254" N_VIA="203.0.113.254"
readonly L_NET="192.0.2.0/24" N_NET="203.0.113.0/24" L_FAR_NET="198.51.100.0/26" N_FAR_NET="198.51.100.64/26" UNL_NET="198.51.100.128/26"
readonly L_IOC_IP="192.0.2.20" L_FAR_IP="198.51.100.20" N_IOC_IP="203.0.113.30" N_FAR_IP="198.51.100.80"
fails=0
total=0
PLAY_STATUS=0
WORK=""

function cleanup {
    if [[ -n "${WORK}" ]]; then
        docker exec "${GW}" journalctl --no-pager > "${WORK}/journal.log" 2>/dev/null
    fi
    docker rm --force "${GW}" "${L_IOC}" "${L_CLI}" "${L_GUARD}" "${L_R}" "${L_FAR}" "${UNL}" \
        "${N_IOC}" "${N_CLI}" "${N_FAKE}" "${N_R}" "${N_FAR}" >/dev/null 2>&1
    docker network rm "${NETS[@]}" >/dev/null 2>&1
}

function check {
    local name="$1" pattern="$2" observed="$3"
    total=$((total + 1))
    if [[ "${observed}" =~ ${pattern} ]]; then
        printf "PASS  %s | %s\n" "${name}" "${observed//$'\n'/ ; }"
    else
        printf "FAIL  %s | expected /%s/, got: %s\n" "${name}" "${pattern}" "${observed//$'\n'/ ; }"
        fails=$((fails + 1))
    fi
}

# docker exec carries stdout and stderr apart, so they are merged in the container to keep
# their order.
function gw { docker exec "${GW}" bash -c "exec 2>&1; $1" 2>&1; }

# Runs a CA client tool: container, gateway address, command...
function ca {
    local node="$1" addr="$2"
    shift 2
    docker exec -e EPICS_CA_AUTO_ADDR_LIST=NO -e EPICS_CA_ADDR_LIST="${addr}" "${node}" "${B}/$1" "${@:2}" 2>&1
}
function from_new { ca "$1" "${N_GW}" "${@:2}"; }
function from_legacy { ca "$1" "${L_GW}" "${@:2}"; }
function at { ca "$1" 127.0.0.1 caget -t -w 3 "$2"; }

function wait_for {
    local i
    for ((i = 0; i < 45; i++)); do
        "$@" >/dev/null 2>&1 && return 0
        sleep 1
    done
    return 1
}

# Starts a host: name, network, address, then the command and docker options before --
function host {
    local name="$1" net="$2" ip="$3"
    shift 3
    docker run -d --name "${name}" --cap-add NET_ADMIN --network "${net}" --ip "${ip}" \
        -v "${TREES}:/opt/epics:ro" -v "${TOP}:/src:ro" -v "${WORK}:/work:ro" "$@" >/dev/null || exit 2
}
function router {
    docker run -d --name "$1" --privileged --network "$2" --ip "$3" "${IMAGE}" sleep infinity >/dev/null || exit 2
    docker exec "$1" sysctl -qw net.ipv4.ip_forward=1
}
function guard {
    docker rm --force "${L_GUARD}" >/dev/null 2>&1
    host "${L_GUARD}" gwrole-legacy 192.0.2.25 -e ACF="$1" "${IMAGE}" "${B}/softIoc" -S /src/tests/guarded.cmd
    wait_for from_new "${N_CLI}" caget -t -w 2 GWT:GUARDED
}

# Runs the role with the variables of a file and more values: file, more JSON
function play {
    (cd "${TOP}/tests/role" && ANSIBLE_CONFIG=ansible.cfg timeout 1800 ansible-playbook playbook.yml -i "${GW}," \
        -c community.docker.docker -e "ansible_python_interpreter=${PYTHON}" -e "@$1" -e "${2:-{\}}") > "${WORK}/play.log" 2>&1
    PLAY_STATUS=$?
    cat "${WORK}/play.log" >> "${WORK}/plays.log"
}
function play_message { grep -oE '"?(msg|fail_msg)"?: .*' "${WORK}/play.log" | tail -n 1; }

# What a run can change on the host. Ansible keeps temporary files under /root/.ansible.
function snapshot {
    gw 'find /etc/ca-gateway /opt/ca-gateway /opt/src /var/lib/ca-gateway /etc/systemd/system /etc/sysctl.d /etc/firewalld /etc/sudoers.d -type f -exec sha256sum {} + 2>/dev/null | sort
        cut -d: -f1 /etc/passwd /etc/group; (rpm -qa || dpkg -l) 2>/dev/null | sort
        firewall-cmd --permanent --list-all; firewall-cmd --list-rich-rules; ip -4 route; cat /proc/sys/net/ipv4/ip_forward'
}
function access_state {
    gw 'find /etc/ca-gateway /opt/ca-gateway /etc/systemd/system /etc/sysctl.d -type f -exec sha256sum {} + | sort
        stat -c "%n %U:%G %a" /etc/ca-gateway/*; firewall-cmd --permanent --list-rich-rules | sort; firewall-cmd --list-rich-rules | sort; ip -4 route
        systemctl show --property=MainPID --value ca-repeater.service ca-gateway@legacy-to-new.service ca-gateway@new-to-legacy.service'
}

if [[ ! -f "${TOP}/tests/role/Dockerfile.${OS}" || ! -d "${TREES}/1.5.0/${OS}/7.0.10/modules/pcas" ]]; then
    printf "usage: %s debian-13|rocky-8.10 <tree of tests/patched-tree.bash> [<distribution>]\n" "$0" >&2
    exit 2
fi
PYTHON=/usr/bin/python3
[[ "${OS}" != rocky-8.10 ]] || PYTHON=/usr/bin/python3.9
# One side has a beacon address and the other has none, to compare the two.
if [[ "${OS}" == rocky-8.10 ]]; then BEACON_SIDE=LEGACY BEACON_IP="${L_FAR_IP}"; else BEACON_SIDE=NEW BEACON_IP="${N_FAR_IP}"; fi

trap cleanup EXIT
cleanup
mkdir -p "${TOP}/work/tmp"
WORK="$(mktemp -d "${TOP}/work/tmp/role.XXXXXX")"
chmod 755 "${WORK}"
printf "logs: %s\n" "${WORK}"
docker build -q -t "${IMAGE}" -f "${TOP}/tests/Dockerfile.${OS}" "${TOP}/tests" >/dev/null || exit 2
docker build -q -t "${HOST_IMAGE}" -f "${TOP}/tests/role/Dockerfile.${OS}" "${TOP}/tests/role" >/dev/null || exit 2
docker network create --subnet "${L_NET}" gwrole-legacy >/dev/null || exit 2
docker network create --subnet "${N_NET}" gwrole-new >/dev/null || exit 2
docker network create --subnet "${L_FAR_NET}" gwrole-l-far-net >/dev/null || exit 2
docker network create --subnet "${N_FAR_NET}" gwrole-n-far-net >/dev/null || exit 2
docker network create --subnet "${UNL_NET}" gwrole-unl-net >/dev/null || exit 2
router "${L_R}" gwrole-legacy "${L_VIA}"
docker network connect --ip 198.51.100.62 gwrole-l-far-net "${L_R}"
docker network connect --ip 198.51.100.190 gwrole-unl-net "${L_R}"
router "${N_R}" gwrole-new "${N_VIA}"
docker network connect --ip 198.51.100.126 gwrole-n-far-net "${N_R}"
host "${L_IOC}" gwrole-legacy "${L_IOC_IP}" "${IMAGE}" "${B}/softIoc" -S -d /src/tests/test.db
host "${L_CLI}" gwrole-legacy 192.0.2.50 "${IMAGE}" sleep infinity
host "${L_FAR}" gwrole-l-far-net "${L_FAR_IP}" "${IMAGE}" "${B}/softIoc" -S -d /src/tests/role/far.db
host "${UNL}" gwrole-unl-net 198.51.100.140 "${IMAGE}" sleep infinity
host "${N_IOC}" gwrole-new "${N_IOC_IP}" "${IMAGE}" "${B}/softIoc" -S -d /src/tests/test-new.db
host "${N_CLI}" gwrole-new 203.0.113.20 "${IMAGE}" sleep infinity
# This host sends the address of a listed writer as its host name.
host "${N_FAKE}" gwrole-new 203.0.113.40 --hostname "${N_IOC_IP}" "${IMAGE}" sleep infinity
host "${N_FAR}" gwrole-n-far-net "${N_FAR_IP}" "${IMAGE}" sleep infinity
docker exec "${L_FAR}" ip route replace "${L_NET}" via 198.51.100.62
docker exec "${UNL}" ip route replace "${L_NET}" via 198.51.100.190
docker exec "${N_FAR}" ip route replace "${N_NET}" via 198.51.100.126

docker create --name "${GW}" --privileged --cgroupns=private --tmpfs /run --tmpfs /run/lock --network gwrole-legacy --ip "${L_GW}" \
    -v "${TREES}:/opt/epics:ro" -v "${PLAIN}:/opt/epics-plain:ro" "${HOST_IMAGE}" >/dev/null || exit 2
docker network connect --ip "${N_GW}" gwrole-new "${GW}" || exit 2
docker start "${GW}" >/dev/null || exit 2
wait_for gw "firewall-cmd --state"

cat > "${WORK}/vars.json" <<JSON
{
  "GATEWAY_LEGACY_ADDR": "${L_GW}", "GATEWAY_NEW_ADDR": "${N_GW}",
  "GATEWAY_LEGACY_NETWORKS": ["${L_NET}", "${L_FAR_NET}"], "GATEWAY_NEW_NETWORKS": ["${N_NET}", "${N_FAR_NET}"],
  "GATEWAY_LEGACY_SEARCH": ["192.0.2.255", "${L_FAR_IP}"], "GATEWAY_NEW_SEARCH": ["203.0.113.255"],
  "GATEWAY_LEGACY_WRITERS": ["${L_IOC_IP}"], "GATEWAY_NEW_WRITERS": ["${N_IOC_IP}"],
  "GATEWAY_${BEACON_SIDE}_BEACONS": ["${BEACON_IP}"],
  "GATEWAY_ROUTES": [{"network": "${L_FAR_NET}", "via": "${L_VIA}"}, {"network": "${UNL_NET}", "via": "${L_VIA}"},
                     {"network": "${N_FAR_NET}", "via": "${N_VIA}"}],
  "GATEWAY_FIREWALL_ZONE": "public",
  "EPICS_ENV_PATH": "/opt/epics", "EPICS_ENV_VERSION": "1.5.0", "EPICS_ENV_BASE": "7.0.10"
}
JSON

printf "%s\n" "== Refused runs on a new host"
before="$(snapshot)"
# Runs the role with one changed value and requires its message and an unchanged host
function refused {
    local name="$1" message="$2" changed
    play "${WORK}/vars.json" "$3"
    changed="same"
    [[ "$(snapshot)" == "${before}" ]] || changed="changed"
    check "${name}" "^[1-9][0-9]* same .*${message}" "${PLAY_STATUS} ${changed} $(play_message)"
}
for value in GATEWAY_LEGACY_ADDR GATEWAY_NEW_ADDR GATEWAY_FIREWALL_ZONE EPICS_ENV_PATH EPICS_ENV_VERSION EPICS_ENV_BASE; do
    refused "empty ${value}" "${value}" "{\"${value}\": \"\"}"
done
for value in GATEWAY_LEGACY_NETWORKS GATEWAY_NEW_NETWORKS GATEWAY_LEGACY_SEARCH GATEWAY_NEW_SEARCH; do
    refused "empty ${value}" "${value}" "{\"${value}\": []}"
done
refused "address that is not on the host" "192.0.2.11 is not an address of this host" '{"GATEWAY_LEGACY_ADDR": "192.0.2.11"}'
refused "another zone" "interface eth[0-9]+ is in the zone public, not in GATEWAY_FIREWALL_ZONE internal" '{"GATEWAY_FIREWALL_ZONE": "internal"}'
refused "tree without the patch" "no PCAS that supports" '{"EPICS_ENV_PATH": "/opt/epics-plain"}'
gw "systemctl stop firewalld" >/dev/null
before="$(snapshot)"
refused "firewalld stopped" "firewalld is not active" '{}'
gw "systemctl start firewalld" >/dev/null
wait_for gw "firewall-cmd --state"
before="$(snapshot)"
refused "the same address for both networks" "must differ" "{\"GATEWAY_LEGACY_ADDR\": \"${N_GW}\"}"
refused "route to an address inside a network" "198.51.100.20/26" "{\"GATEWAY_ROUTES\": [{\"network\": \"198.51.100.20/26\", \"via\": \"${L_VIA}\"}]}"
refused "router that is not on a subnet of the host" "198.51.100.62 .*not on a subnet" "{\"GATEWAY_ROUTES\": [{\"network\": \"${L_FAR_NET}\", \"via\": \"198.51.100.62\"}]}"
gw "firewall-cmd --permanent --zone=public --set-target=ACCEPT; firewall-cmd --reload" >/dev/null
before="$(snapshot)"
refused "zone that admits everything" "target ACCEPT" '{}'
gw "firewall-cmd --permanent --zone=public --set-target=default; firewall-cmd --permanent --zone=public --add-rich-rule='rule family=ipv4 source address=${UNL_NET} accept'; firewall-cmd --reload" >/dev/null
before="$(snapshot)"
refused "rule that admits everything from a subnet" "in another way .*${UNL_NET}" '{}'
gw "firewall-cmd --permanent --zone=public --remove-rich-rule='rule family=ipv4 source address=${UNL_NET} accept'; firewall-cmd --permanent --zone=trusted --add-source=${UNL_NET}; firewall-cmd --reload" >/dev/null
before="$(snapshot)"
refused "subnet that is a source of another zone" "trusted ${UNL_NET}" '{}'
gw "firewall-cmd --permanent --zone=trusted --remove-source=${UNL_NET}; firewall-cmd --reload" >/dev/null

printf "%s\n" "== First run"
play "${WORK}/vars.json"
check "the role succeeds" '^0$' "${PLAY_STATUS}"
[[ "${PLAY_STATUS}" -eq 0 ]] || { tail -n 30 "${WORK}/play.log"; exit 1; }
gw "cat /etc/ca-gateway/ioc-legacy.acf" > "${WORK}/ioc-legacy.acf"
guard /work/ioc-legacy.acf
check "the host forwards no packets" '^0$' "$(gw "cat /proc/sys/net/ipv4/ip_forward")"

# Prints the holder of UDP port 5065 when it is the repeater service, and the instances that
# a beacon reaches.
function repeater_state {
    local ports port pid name state=""
    ports="$(docker exec -i "${GW}" perl - beacon < "${TOP}/tests/repeater.pl")"
    pid="$(gw "systemctl show --property=MainPID --value ca-repeater.service")"
    gw "ss -ulnpH 'sport = :5065'" | grep -q "pid=${pid}," && state="repeater"
    for name in legacy-to-new new-to-legacy; do
        pid="$(gw "systemctl show --property=MainPID --value ca-gateway@${name}.service")"
        for port in ${ports}; do
            if gw "ss -uanpH 'sport = :${port}'" | grep -q "pid=${pid},"; then
                state+=" ${name}"
                break
            fi
        done
    done
    printf "%s" "${state}"
}
function both_registered { [[ "$(repeater_state)" == "repeater legacy-to-new new-to-legacy" ]]; }

# Reads that must work after the first run and after a restart of the host: suffix of the names
function reads {
    check "new network reads a legacy PV$1" '^[0-9]+$' "$(from_new "${N_CLI}" caget -t -w 10 GWT:READ)"
    check "legacy network reads a new PV$1" '^[0-9]+$' "$(from_legacy "${L_CLI}" caget -t -w 10 GWT:NEW)"
    check "host behind the new router reads a legacy PV$1" '^[0-9]+$' "$(from_new "${N_FAR}" caget -t -w 10 GWT:READ)"
    check "host behind the legacy router reads a new PV$1" '^[0-9]+$' "$(from_legacy "${L_FAR}" caget -t -w 10 GWT:NEW)"
    check "new network reads an IOC on a further subnet$1" '^91$' "$(from_new "${N_CLI}" caget -t -w 10 GWT:FAR)"
}
reads ""
# The reads asked each instance for a PV, and an instance registers about 10 s later.
wait_for both_registered
check "one repeater serves both instances" '^repeater legacy-to-new new-to-legacy$' "$(repeater_state)"
check "no gateway leaves a defunct process" '^0$' "$(gw "ps -o stat= --ppid \$(pgrep -d, -x ca-gateway) | grep -c '^Z'")"
check "host of a subnet that is not listed gets no answer" 'not found' "$(from_legacy "${UNL}" caget -t -w 6 GWT:NEW)"
from_new "${N_IOC}" caput -w 5 GWT:WRITE 81 >/dev/null
check "listed writer writes from new to legacy" '^81$' "$(at "${L_IOC}" GWT:WRITE)"
from_legacy "${L_IOC}" caput -w 5 GWT:NEW 82 >/dev/null
check "listed writer writes from legacy to new" '^82$' "$(at "${N_IOC}" GWT:NEW)"
check "another address cannot write from new to legacy" 'Write access denied' "$(from_new "${N_CLI}" caput -w 5 GWT:WRITE 83)"
check "another address cannot write from legacy to new" 'Write access denied' "$(from_legacy "${L_CLI}" caput -w 5 GWT:NEW 84)"
check "a sent host name gives no write" 'Write access denied' "$(from_new "${N_FAKE}" caput -w 5 GWT:WRITE 85)"
from_new "${N_IOC}" caput -w 5 GWT:GUARDED 86 >/dev/null
check "IOC with the generated rules takes a write of the gateway" '^86$' "$(at "${L_GUARD}" GWT:GUARDED)"
guard /src/tests/guarded-other.acf
check "IOC that admits another host only refuses it" 'Write access denied' "$(from_new "${N_IOC}" caput -w 5 GWT:GUARDED 87)"

printf "%s\n" "== Second run"
before="$(access_state)"
play "${WORK}/vars.json"
check "a second run changes nothing" '^0 changed=0 same$' "${PLAY_STATUS} $(grep -oE 'changed=[0-9]+' "${WORK}/play.log" | tail -n 1) $([[ "$(access_state)" == "${before}" ]] && printf same || printf different)"

printf "%s\n" "== Edit of an operator"
gw "sed -i 's/^HAG(writers) .*/HAG(writers) { 203.0.113.20 }/' /etc/ca-gateway/legacy-to-new.access; systemctl restart ca-gateway@legacy-to-new.service" >/dev/null
wait_for from_new "${N_CLI}" caget -t -w 2 GWT:READ
from_new "${N_CLI}" caput -w 5 GWT:WRITE 89 >/dev/null
check "an operator admits another address" '^89$' "$(at "${L_IOC}" GWT:WRITE)"
play "${WORK}/vars.json"
wait_for from_new "${N_CLI}" caget -t -w 2 GWT:READ
check "the next run takes this access away" 'Write access denied' "$(from_new "${N_CLI}" caput -w 5 GWT:WRITE 90)"

printf "%s\n" "== Restart of the host"
docker restart "${GW}" >/dev/null
wait_for from_new "${N_CLI}" caget -t -w 2 GWT:READ
wait_for from_new "${N_CLI}" caget -t -w 2 GWT:FAR
reads " after a restart"
check "the host forwards no packets after a restart" '^0$' "$(gw "cat /proc/sys/net/ipv4/ip_forward")"
gw "i=\$(ip -o -4 addr show | awk '/ 192.0.2.10\\//{print \$2}'); systemctl stop ca-gateway-routes; ip link set \$i down; systemctl start --no-block ca-gateway-routes; sleep 4; ip link set \$i up" >/dev/null
sleep 15
check "the routes appear after a late interface" '^3$' "$(gw "ip -4 route | grep -c 198.51.100")"
# The later runs change settings on a host that has no path to the package servers.
gw "ip route del default" >/dev/null

printf "%s\n" "== Reconnection after a stop of ${STOP_S} s"
wait_for from_new "${N_FAR}" caget -t -w 2 GWT:READ
wait_for from_legacy "${L_FAR}" caget -t -w 2 GWT:NEW
function monitor {
    docker exec -d -e EPICS_CA_AUTO_ADDR_LIST=NO -e EPICS_CA_ADDR_LIST="$2" "$1" bash -c \
        "${B}/camonitor $3 2>/dev/null | while read -r line; do printf '%s %s\n' \"\$(date +%s)\" \"\$line\"; done > /tmp/monitor"
}
# State of the connections of a host to the gateways: address of the host
function connection { if gw "ss -tnH state established '( sport = :5064 )'" | grep -q "$1"; then printf open; else printf closed; fi; }
# Seconds from a start time to the first value of a monitor: host, start time
function reconnected {
    docker exec "$1" awk -v s="$2" '$1 >= s && !/\*\*\*/ { print $1 - s; exit }' /tmp/monitor
}
monitor "${N_FAR}" "${N_GW}" GWT:READ
monitor "${L_FAR}" "${L_GW}" GWT:NEW
sleep 5
gw "systemctl stop ca-gateway@legacy-to-new.service ca-gateway@new-to-legacy.service" >/dev/null
sleep "${STOP_S}"
start="$(date +%s)"
gw "systemctl start ca-gateway@legacy-to-new.service ca-gateway@new-to-legacy.service" >/dev/null
for ((i = 0; i < 40; i++)); do
    sleep 10
    [[ -n "$(reconnected "${N_FAR}" "${start}")" && -n "$(reconnected "${L_FAR}" "${start}")" ]] && break
done
if [[ "${BEACON_SIDE}" == LEGACY ]]; then named="${L_FAR}" other="${N_FAR}"; else named="${N_FAR}" other="${L_FAR}"; fi
with="$(reconnected "${named}" "${start}")"
without="$(reconnected "${other}" "${start}")"
check "client with a beacon address reconnects within 30 s" '^([0-9]|[12][0-9]|30)$' "${with:-none}"
check "client without a beacon address reconnects later" '^later ' "$( ((${without:-9999} > ${with:-0})) && printf later || printf earlier) ${without:-none} s"

printf "%s\n" "== Removal of access"
sed "s|, \"${N_FAR_NET}\"\]|]|; s|\"GATEWAY_LEGACY_WRITERS\": \[[^]]*\]|\"GATEWAY_LEGACY_WRITERS\": []|" "${WORK}/vars.json" > "${WORK}/less.json"
before="$(access_state)"
play "${WORK}/less.json"
check "a network that is not named as removed stops the run" "^[1-9][0-9]* same .*${N_FAR_NET}" "${PLAY_STATUS} $([[ "$(access_state)" == "${before}" ]] && printf same || printf changed) $(play_message)"
play "${WORK}/less.json" "{\"GATEWAY_NETWORKS_REMOVED\": [\"${N_FAR_NET}\"]}"
check "the run with the named network succeeds" '^0$' "${PLAY_STATUS}"
sleep 5
check "the open monitor of the removed network is closed" 'closed$' "$(docker exec "${N_FAR}" tail -n 1 /tmp/monitor) $(connection "${N_FAR_IP}")"
check "a host of the removed network gets no answer" 'not found' "$(from_new "${N_FAR}" caget -t -w 6 GWT:READ)"
check "the removed writer cannot write" 'Write access denied' "$(from_legacy "${L_IOC}" caput -w 5 GWT:NEW 88)"
check "the other networks still read" '^[0-9]+ [0-9]+$' "$(from_new "${N_CLI}" caget -t -w 10 GWT:READ) $(from_legacy "${L_FAR}" caget -t -w 10 GWT:NEW)"
# The permanent rules are gone and the running ones are not, as after a run that stopped early.
monitor "${L_FAR}" "${L_GW}" GWT:NEW
sleep 5
held="$(connection "${L_FAR_IP}")"
gw "firewall-cmd --permanent --zone=public --list-rich-rules | grep '${L_FAR_NET}' | while read -r rule; do firewall-cmd --permanent --zone=public --remove-rich-rule=\"\$rule\"; done" >/dev/null
sed -i "s|{\"network\": \"${L_FAR_NET}\", \"via\": \"${L_VIA}\"}, ||; s|, \"${L_FAR_NET}\"\]|]|" "${WORK}/less.json"
play "${WORK}/less.json" "{\"GATEWAY_NETWORKS_REMOVED\": [\"${L_FAR_NET}\"]}"
check "a run after an interrupted removal closes the connection" '^open closed$' "${held} $(connection "${L_FAR_IP}")"
check "a route taken off the list is removed" '^0 198.51.100.64/26 198.51.100.128/26$' "${PLAY_STATUS} $(gw "ip -4 route" | grep -oE '^198[^ ]+' | xargs)"
gw "printf 'net.ipv4.ip_forward = 1\n' > /etc/sysctl.d/99-other.conf" >/dev/null
play "${WORK}/less.json"
check "a file that turns the forwarding on at the next boot stops the run" '^[1-9].*/etc/sysctl.d/99-other.conf' "${PLAY_STATUS} $(play_message)"
gw "printf 'net.ipv4.conf.all.forwarding = 1\n' > /etc/sysctl.d/99-other.conf; sysctl -qw net.ipv4.ip_forward=1" >/dev/null
play "${WORK}/less.json"
check "forwarding that is on under its other name stops the run" '^[1-9].*/etc/sysctl.d/99-other.conf' "${PLAY_STATUS} $(play_message)"

printf "%s\n" "checks: ${total}, failures: ${fails}"
[[ ${fails} -eq 0 ]]
