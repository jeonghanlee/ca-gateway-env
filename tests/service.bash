#!/usr/bin/env bash
#
# Installs the gateway service in a disposable container between two container
# networks and checks access, permissions, and restarts.
#
# Usage: tests/service.bash debian-13|rocky-8.10|rocky-10.2 [<directory that holds <version>/<os>/<base>> [<base>]]
#
set -uo pipefail

TOP="$(dirname "$(dirname "$(readlink -f "$0")")")"
OS="${1:-}"
EPICS_ENV_PATH="$(readlink -f "${2:-${HOME}/EPICS-env-distribution}")"
EPICS_ENV_BASE="${3:-7.0.10}"
readonly TOP OS EPICS_ENV_PATH EPICS_ENV_BASE
readonly TREE="/opt/epics/1.5.0/${OS}/${EPICS_ENV_BASE}"
readonly IMAGE="gwtest:${OS}"
readonly GW="gwtest-gw" IOC="gwtest-ioc" CLIENT="gwtest-client" NET_IOC="gwtest-ioc-net" NET_CLIENT="gwtest-client-net"
readonly GUARDED="gwtest-guarded" NEW_IOC="gwtest-new-ioc" NEW_FAKE="gwtest-new-fake" LEGACY_FAKE="gwtest-legacy-fake"
readonly GW_IOC_IP="192.0.2.10" IOC_IP="192.0.2.20" GW_CLIENT_IP="203.0.113.10" CLIENT_IP="203.0.113.20"
readonly GUARDED_IP="192.0.2.25" NEW_IOC_IP="203.0.113.30" NEW_FAKE_IP="203.0.113.40" LEGACY_FAKE_IP="192.0.2.40"
readonly UNIT="ca-gateway@link.service"
readonly TWO_WAY="ca-gateway@legacy-to-new.service ca-gateway@new-to-legacy.service"
# sudo asks for a password when no rule matches, and names the command when a
# refusing rule matches.
readonly REFUSED='(password is required|is not allowed to execute).*exit=1$'
# Seconds that a helper waits for a sign of the target before it reports the limit.
readonly LIMIT=30
fails=0
total=0

function cleanup {
    docker rm --force "${GW}" "${IOC}" "${CLIENT}" "${GUARDED}" "${NEW_IOC}" "${NEW_FAKE}" "${LEGACY_FAKE}" >/dev/null 2>&1
    docker network rm "${NET_IOC}" "${NET_CLIENT}" >/dev/null 2>&1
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
function as { docker exec "${GW}" runuser -u "$1" -- bash -c "exec 2>&1; $2; printf 'exit=%s' \$?" 2>&1; }

# Runs a CA client tool: container, address, port, command...
function ca {
    local node="$1" addr="$2" port="$3"
    shift 3
    docker exec -e EPICS_CA_AUTO_ADDR_LIST=NO -e EPICS_CA_ADDR_LIST="${addr}" -e EPICS_CA_SERVER_PORT="${port}" \
        "${node}" "${TREE}/base/bin/linux-x86_64/$1" "${@:2}" 2>&1
}
function client { ca "${CLIENT}" "${GW_CLIENT_IP}" 5064 "$@"; }
function at_ioc { ca "${IOC}" 127.0.0.1 5064 caget -t -w 3 "$1"; }
function at_new_ioc { ca "${NEW_IOC}" 127.0.0.1 5064 caget -t -w 3 "$1"; }

function wait_for {
    local i
    for ((i = 0; i < 30; i++)); do
        "$@" >/dev/null 2>&1 && return 0
        sleep 1
    done
    return 1
}
# Each helper below waits for a sign that a step ended, and adds a note at the limit, which
# fails the check that prints it.

# Prints the output of a command once it differs from the value before a step.
# Arguments: value before, command...
function changed {
    local before="$1" end=$((SECONDS + LIMIT)) now
    shift
    while true; do
        now="$("$@")"
        if [[ "${now}" != "${before}" ]]; then
            printf "%s" "${now}"
            return 0
        fi
        if ((SECONDS >= end)); then
            printf "%s (no change in %s s)" "${now}" "${LIMIT}"
            return 0
        fi
        sleep 0.2
    done
}

# Prints the number of reloads in the log of an instance: instance
function reloads { gw "grep -c 'Reading access security files' /var/log/ca-gateway/$1.log 2>/dev/null || true"; }

# Waits for a reload after the given number of them. The gateway writes the line before it
# reads the PV list, and answers clients from the same thread, so the read that follows
# the line returns after the reload.
# Arguments: instance, reloads before, command that reads a PV through the instance...
function reloaded {
    local instance="$1" before="$2" end=$((SECONDS + LIMIT))
    shift 2
    while [[ "$(reloads "${instance}")" -le "${before}" ]]; do
        if ((SECONDS >= end)); then
            printf " (no reload in %s s)" "${LIMIT}"
            return 0
        fi
        sleep 0.2
    done
    "$@" >/dev/null 2>&1
    return 0
}

# Prints the number of restarts of a unit by systemd: unit
function restarts { gw "systemctl show --property=NRestarts --value $1"; }

# Waits until systemd restarted a unit and it runs, or until the unit failed.
# Arguments: unit, restarts before, limit in seconds
function restarted {
    local unit="$1" before="$2" limit="${3:-${LIMIT}}" end count active state
    end=$((SECONDS + limit))
    while true; do
        read -r count active state <<< "$(gw "systemctl show --property=NRestarts --value ${unit}; systemctl is-active ${unit}; systemctl show --property=SubState --value ${unit}" | xargs)"
        if [[ "${active}" == failed || "${active}" == inactive ]]; then
            return 0
        fi
        if [[ "${count}" -gt "${before}" && "${state}" == running ]]; then
            return 0
        fi
        if ((SECONDS >= end)); then
            printf " (no restart in %s s)" "${limit}"
            return 0
        fi
        sleep 0.2
    done
}

# Waits until the main process of a unit ended: unit
function ended {
    local unit="$1" end=$((SECONDS + LIMIT))
    until [[ "$(gw "systemctl show --property=ExecMainExitTimestampMonotonic --value ${unit}")" =~ ^[1-9] ]]; do
        if ((SECONDS >= end)); then
            printf "(no end in %s s) " "${LIMIT}"
            return 0
        fi
        sleep 0.2
    done
}

# One repeater serves the instances link and second. An instance registers there once, about
# 10 s after a client asked it for its first PV.
readonly REPEATER="ca-repeater.service"
readonly SECOND="ca-gateway@second.service"
readonly BOTH="${UNIT} ${SECOND}"
# The repeater starts again 30 s after its end, so a wait for it is longer than LIMIT.
readonly REPEATER_LIMIT=60

function main_pid { gw "systemctl show --property=MainPID --value $1"; }
function pids { printf "%s %s" "$(main_pid "${UNIT}")" "$(main_pid "${SECOND}")"; }
function units { gw "systemctl is-active ${BOTH} ${REPEATER}" | xargs; }

# Prints which service holds UDP port 5065: repeater, link, second, other, or none.
function holder {
    local pid name
    pid="$(gw "ss -ulnpH 'sport = :5065'" | grep -o 'pid=[0-9]*' | head -n 1)"
    pid="${pid#pid=}"
    if [[ -z "${pid}" ]]; then
        printf none
        return 0
    fi
    for name in ca-repeater ca-gateway@link ca-gateway@second other; do
        if [[ "${pid}" == "$(main_pid "${name}.service")" ]]; then
            name="${name#ca-}"
            printf "%s" "${name#gateway@}"
            return 0
        fi
    done
    printf unknown
}
# Resets the count of starts, which the checks would use up: systemd gives a unit up after
# 10 starts in 120 seconds. Each check of the repeater calls it while it makes its state.
function fresh { gw "systemctl reset-failed ${BOTH}" >/dev/null; }
# What explains a failed check of the repeater
function state { printf "; holder=%s units=%s" "$(holder)" "$(units)"; }

# Asks an instance for a PV, which starts its client side: link or second
function ask {
    local port=5064
    [[ "$1" == link ]] || port=5074
    ca "${CLIENT}" "${GW_CLIENT_IP}" "${port}" caget -t -w 5 GWT:READ >/dev/null
}

# Sends one beacon to the repeater, and prints the instances that it reaches.
function reached {
    local ports port pid name names=""
    ports="$(gw "perl /src/tests/repeater.pl beacon")"
    for name in link second; do
        pid="$(main_pid "ca-gateway@${name}.service")"
        for port in ${ports}; do
            if gw "ss -uanpH 'sport = :${port}'" | grep -q "pid=${pid},"; then
                names="${names:+${names} }${name}"
                break
            fi
        done
    done
    printf "%s" "${names:-none}"
}

# Asks both instances for a PV, waits until the repeater confirmed a registration of each
# instance that is named, and prints the instances that a beacon reaches. Name the instances
# that the step started anew, because an instance registers only once.
# Arguments: instances..., with the order of the requests in ASK_ORDER
function registered {
    local -A waiting=()
    local name port ready end left note=""
    for name in "$@"; do
        waiting[${name}]="$(main_pid "ca-gateway@${name}.service")"
    done
    exec 5< <(docker exec "${GW}" perl /src/tests/repeater.pl listen "${LIMIT}")
    if ! read -r -t "${LIMIT}" -u 5 ready || [[ "${ready}" != ready ]]; then
        note=" (no ready in ${LIMIT} s)"
    fi
    for name in ${ASK_ORDER:-link second}; do
        ask "${name}"
    done
    end=$((SECONDS + LIMIT))
    while [[ ${#waiting[@]} -gt 0 ]]; do
        left=$((end - SECONDS))
        if ((left <= 0)) || ! read -r -t "${left}" -u 5 port; then
            note=" (no confirmation in ${LIMIT} s)"
            break
        fi
        for name in "${!waiting[@]}"; do
            if gw "ss -uanpH 'sport = :${port}'" | grep -q "pid=${waiting[${name}]},"; then
                unset "waiting[${name}]"
            fi
        done
    done
    exec 5<&-
    printf "%s%s" "$(reached)" "${note}"
}

# Waits until both instances run with other processes than before: processes before [limit]
function renewed {
    local limit="${2:-${LIMIT}}" end first second new_first new_second
    end=$((SECONDS + limit))
    read -r first second <<< "$1"
    while true; do
        read -r new_first new_second <<< "$(pids)"
        if [[ "${new_first}" != 0 && "${new_second}" != 0 && "${new_first}" != "${first}" && "${new_second}" != "${second}" ]]; then
            printf renewed
            return 0
        fi
        if ((SECONDS >= end)); then
            printf "kept (no new processes in %s s)" "${limit}"
            return 0
        fi
        sleep 0.5
    done
}

# Waits until systemd has no job left.
function idle {
    local end=$((SECONDS + LIMIT))
    until [[ -z "$(gw "systemctl list-jobs --no-legend | grep -v '^No jobs'")" ]]; do
        if ((SECONDS >= end)); then
            printf " (jobs left after %s s)" "${LIMIT}"
            return 0
        fi
        sleep 0.2
    done
}
# Waits until systemd has no job left and both instances listen.
function settled {
    idle
    wait_for listening 5064 || printf " (link does not listen)"
    wait_for listening 5074 || printf " (second does not listen)"
}

# Waits until a service holds port 5065, and for the repeater also until its start ended:
# holder name
function holds {
    local end=$((SECONDS + REPEATER_LIMIT))
    until [[ "$(holder)" == "$1" ]] && { [[ "$1" != repeater ]] || gw "systemctl is-active -q ${REPEATER}"; }; do
        if ((SECONDS >= end)); then
            printf " (%s does not hold the port in %s s)" "$1" "${REPEATER_LIMIT}"
            return 0
        fi
        sleep 0.5
    done
}

# Waits until the number of restarts of a unit grew: unit, restarts before
function attempted {
    local end=$((SECONDS + REPEATER_LIMIT))
    until [[ "$(restarts "$1")" -gt "$2" ]]; do
        if ((SECONDS >= end)); then
            printf "none (no restart in %s s)" "${REPEATER_LIMIT}"
            return 0
        fi
        sleep 0.5
    done
    printf grew
}

# Puts the service of before the repeater in place, installs the present one over it, and
# restarts the instances. Prints the holder of the port before the installation and the
# instances that a beacon reaches after it: first and second instance to restart
function upgrade {
    local before note name
    fresh
    gw "systemctl stop ${BOTH} ${REPEATER}; rm -f /etc/systemd/system/${REPEATER}
        sed -e 's|@INSTALL_LOCATION@|/opt/ca-gateway|g' -e 's|@CONF_DIR@|/etc/ca-gateway|g' -e 's|@LOG_DIR@|/var/log/ca-gateway|g' \
            -e 's|@GATEWAY_USER@|gateway-srv|g' -e 's|@GATEWAY_GROUP@|gateway|g' /src/tests/unit-before-repeater/ca-gateway@.service.in > /etc/systemd/system/ca-gateway@.service
        systemctl daemon-reload; systemctl start ${BOTH}" >/dev/null
    note="$(settled)"
    registered link second >/dev/null
    before="$(holder)"
    gw "make -C /root/env install" >/dev/null 2>&1 || note="${note} (install failed)"
    for name in "$1" "$2"; do
        gw "systemctl restart ca-gateway@${name}.service" >/dev/null
    done
    note="${note}$(holds repeater)$(settled)"
    printf "%s %s%s" "${before}" "$(registered link second)" "${note}"
}

# Starts an IOC with its own access rules: access security file
function start_guarded {
    docker rm --force "${GUARDED}" >/dev/null 2>&1
    docker run -d --name "${GUARDED}" --network "${NET_IOC}" --ip "${GUARDED_IP}" -e ACF="$1" "${mounts[@]}" "${IMAGE}" \
        "${TREE}/base/bin/linux-x86_64/softIoc" -S /src/tests/guarded.cmd >/dev/null || exit 2
    wait_for client caget -t -w 2 GWT:GUARDED
}

# Stops units, starts them again once two hosts listen, and prints the beacons of
# the first 20 s, as "<count at the first host> <count at the second host> <repeated numbers>"
# Arguments: units, then host and sender address of each of the two listeners
function beacons {
    local units="$1" first second line fd note=""
    gw "systemctl stop ${units}" >/dev/null
    exec 3< <(docker exec "$2" perl /src/tests/beacons.pl "$3" 20)
    exec 4< <(docker exec "$4" perl /src/tests/beacons.pl "$5" 20)
    for fd in 3 4; do
        if ! read -r -t "${LIMIT}" -u "${fd}" line || [[ "${line}" != ready ]]; then
            note=" (no ready in ${LIMIT} s)"
        fi
    done
    gw "systemctl start ${units}" >/dev/null
    first="$(cat <&3)"
    second="$(cat <&4)"
    exec 3<&- 4<&-
    printf "%s %s %s%s" "$(grep -c . <<< "${first}")" "$(grep -c . <<< "${second}")" \
        "$(printf "%s\n" "${first}" | sort | uniq -d | grep -c .)" "${note}"
}
function listening { gw "ss -ltnH" | grep -qF "${GW_CLIENT_IP}:$1 "; }

if [[ ! -f "${TOP}/tests/Dockerfile.${OS}" ]]; then
    printf "usage: %s debian-13|rocky-8.10|rocky-10.2 [<tree_path> [<base_version>]]\n" "$0" >&2
    exit 2
fi
if [[ ! -d "${EPICS_ENV_PATH}${TREE#/opt/epics}/base" ]]; then
    printf "error: no EPICS-env tree %s in: %s\n" "${TREE#/opt/epics/}" "${2:-${HOME}/EPICS-env-distribution}" >&2
    exit 2
fi

trap cleanup EXIT
cleanup
docker build -q -t "${IMAGE}" -f "${TOP}/tests/Dockerfile.${OS}" "${TOP}/tests" >/dev/null || exit 2
docker network create --subnet 192.0.2.0/24 "${NET_IOC}" >/dev/null || exit 2
docker network create --subnet 203.0.113.0/24 "${NET_CLIENT}" >/dev/null || exit 2
mounts=(-v "${EPICS_ENV_PATH}:/opt/epics:ro" -v "${TOP}:/src:ro")
docker create --name "${GW}" --privileged --cgroupns=private --tmpfs /run --tmpfs /run/lock \
    --network "${NET_IOC}" --ip "${GW_IOC_IP}" "${mounts[@]}" "${IMAGE}" >/dev/null || exit 2
docker network connect --ip "${GW_CLIENT_IP}" "${NET_CLIENT}" "${GW}" || exit 2
docker start "${GW}" >/dev/null || exit 2
docker run -d --name "${IOC}" --network "${NET_IOC}" --ip "${IOC_IP}" "${mounts[@]}" "${IMAGE}" \
    "${TREE}/base/bin/linux-x86_64/softIoc" -S -d /src/tests/test.db >/dev/null || exit 2
docker run -d --name "${CLIENT}" --network "${NET_CLIENT}" --ip "${CLIENT_IP}" "${mounts[@]}" "${IMAGE}" sleep infinity >/dev/null || exit 2
wait_for gw "systemctl is-system-running | grep -E 'running|degraded'"

missing="$(gw "for p in ss systemd-run perl; do command -v \$p >/dev/null || printf '%s ' \$p; done
    test -x ${TREE}/base/bin/linux-x86_64/caRepeater || printf 'caRepeater '
    perl /src/tests/repeater.pl listen 1 >/dev/null || printf 'tests/repeater.pl'")"
if [[ -n "${missing}" ]]; then
    printf "error: missing in the gateway container: %s\n" "${missing}" >&2
    exit 2
fi

printf "%s\n" "== Build and install"
gw "mkdir /root/env && cd /src && cp -r LICENSE Makefile bin configure site-template /root/env/" >/dev/null
if ! out="$(gw "make -C /root/env init build EPICS_ENV_PATH=/opt/epics EPICS_ENV_BASE=${EPICS_ENV_BASE}")"; then
    tail -n 20 <<< "${out}" >&2
    exit 1
fi
out="$(gw "make -C /root/env install 2>&1; printf 'exit=%s' \$?")"
printf "%s\n" "${out}"
check "install" 'exit=0$' "${out##*$'\n'}"
[[ "${fails}" -eq 0 ]] || exit 1
gw "useradd -m -G gateway gwoper && useradd -m outsider" || exit 2

# A tree with two copies of PCAS, and a copy of the built source that uses it. Prints
# whether a build changes the program: without a change of the tree, and after the link
# to PCAS moved to the other copy.
function pcas_move {
    gw "tree=/root/tree/${TREE#/opt/epics/}; mkdir -p \$tree/modules; ln -s ${TREE}/base \$tree/base
        for copy in one two; do cp -rL ${TREE}/modules/pcas \$tree/modules/pcas-\$copy; done; ln -s pcas-one \$tree/modules/pcas
        cp -a /root/env /root/env-move; program=\$(echo /root/env-move/ca-gateway-src/bin/*)/gateway
        build() { make -C /root/env-move build EPICS_ENV_PATH=/root/tree EPICS_ENV_BASE=${EPICS_ENV_BASE} > /root/move.log 2>&1 || printf 'failed '; }
        state() { stat -c '%i %y' \$program; }
        build; before=\$(state); build; [[ \$(state) == \"\$before\" ]] && printf 'same ' || printf 'changed '
        ln -sfn pcas-two \$tree/modules/pcas; build; [[ \$(state) == \"\$before\" ]] && printf same || printf changed"
}
check "a build follows the link to another PCAS" '^same changed$' "$(pcas_move)"

printf "%s\n" "== Operator permissions"
gw "install -d /tmp/new; cp /src/tests/link.* /tmp/new/; chmod -R a+rX /tmp/new" >/dev/null
check "operator creates an instance" 'exit=0$' "$(as gwoper "cp /tmp/new/link.* /etc/ca-gateway/")"
check "new files get the group" '^gwoper:gateway 644$' "$(gw "stat -c '%U:%G %a' /etc/ca-gateway/link.conf")"
check "operator starts it without a password" 'exit=0$' "$(as gwoper "sudo -n systemctl start ${UNIT}")"
check "operator enables it" 'exit=0$' "$(as gwoper "sudo -n systemctl enable ${UNIT}")"
check "operator cannot start another unit" "${REFUSED}" "$(as gwoper "sudo -n systemctl start cron.service")"
check "operator cannot add a second unit" "${REFUSED}" "$(as gwoper "sudo -n systemctl stop ${UNIT} dbus.service")"
check "operator cannot add an option" "${REFUSED}" "$(as gwoper "sudo -n systemctl stop ${UNIT} --no-block x.service")"
check "operator cannot use a name with a dot" "${REFUSED}" "$(as gwoper "sudo -n systemctl start ca-gateway@a.b.service")"
check "operator cannot use a name of 65 characters" "${REFUSED}" "$(as gwoper "sudo -n systemctl start ca-gateway@$(printf 'a%.0s' {1..65}).service")"
check "outsider cannot read the configuration" 'Permission denied.*exit=1$' "$(as outsider "cat /etc/ca-gateway/link.conf")"
check "outsider cannot stop the gateway" 'password is required.*exit=1$' "$(as outsider "sudo -n systemctl stop ${UNIT}")"

printf "%s\n" "== Access between the networks"
wait_for listening 5064
check "service runs as the service account" '^gateway-srv gateway$' "$(gw "ps -o user:20=,group:20= -C ca-gateway | xargs")"
check "client has no direct path to the IOC" 'not found' "$(ca "${CLIENT}" "${IOC_IP}" 5064 caget -t -w 3 GWT:READ)"
check "client reads through the gateway" '^11$' "$(client caget -t -w 5 GWT:READ)"
check "PV outside the list is refused" 'not found' "$(client caget -t -w 5 GWT:SECRET)"
check "write to a read-only PV is refused" 'Write access denied' "$(client caput -w 5 GWT:READ 99)"
check "read-only PV keeps its value" '^11$' "$(at_ioc GWT:READ)"
before="$(at_ioc GWT:WRITE)"
client caput -w 5 GWT:WRITE 55 >/dev/null
check "write to a writable PV reaches the IOC" '^55$' "$(changed "${before}" at_ioc GWT:WRITE)"
check "outsider reads the log" 'exit=0$' "$(as outsider "grep -c 'PV Gateway Version' /var/log/ca-gateway/link.log")"
check "put log names the write" 'GWT:WRITE' "$(gw "cat /var/log/ca-gateway/link.putlog")"
check "log owner and mode" '^gateway-srv:gateway 644 gateway-srv:gateway 644$' "$(gw "stat -c '%U:%G %a' /var/log/ca-gateway/link.log /var/log/ca-gateway/link.putlog | xargs")"

printf "%s\n" "== Reload and restart"
as gwoper "printf 'GWT:LATE ALLOW READONLY 1\n' >> /etc/ca-gateway/link.pvlist" >/dev/null
check "new PV is refused before the reload" 'not found' "$(client caget -t -w 3 GWT:LATE)"
before="$(reloads link)"
check "operator reloads" 'exit=0$' "$(as gwoper "sudo -n systemctl reload ${UNIT}")"
note="$(reloaded link "${before}" client caget -t -w 5 GWT:READ)"
check "new PV is served after the reload" '^44$' "$(client caget -t -w 10 GWT:LATE)${note}"
old_pid="$(gw "systemctl show --property=MainPID --value ${UNIT}")"
before="$(restarts "${UNIT}")"
gw "systemctl kill -s KILL ${UNIT}" >/dev/null
note="$(restarted "${UNIT}" "${before}")"
wait_for listening 5064
new_pid="$(gw "systemctl show --property=MainPID --value ${UNIT}")"
check "a killed gateway starts again" '^active changed$' "$(gw "systemctl is-active ${UNIT}") $([[ "${old_pid}" != "${new_pid}" ]] && printf changed)${note}"
check "put log of the earlier run is kept" 'GWT:WRITE' "$(gw "cat /var/log/ca-gateway/link.putlog.[0-9]*")"
gw "cd /etc/ca-gateway && cp link.access good.access && printf 'ASG(WRITABLE { RULE(1,READ\n' > link.access" >/dev/null
before="$(reloads link)"
check "reload with an access syntax error reports success" 'exit=0$' "$(as gwoper "sudo -n systemctl reload ${UNIT}")"
note="$(reloaded link "${before}" client caget -t -w 5 GWT:READ)"
before="$(at_ioc GWT:WRITE)"
client caput -w 5 GWT:WRITE 56 >/dev/null
check "earlier access rules stay in force" '^56$' "$(changed "${before}" at_ioc GWT:WRITE)${note}"
check "log reports the rejected access file" 'Failed to install access security file' "$(gw "tail -n 20 /var/log/ca-gateway/link.log")"
before="$(reloads link)"
gw "cd /etc/ca-gateway && cat good.access > link.access && rm good.access && systemctl reload ${UNIT}" >/dev/null
note="$(reloaded link "${before}" client caget -t -w 5 GWT:READ)"
check "log from the last reload on shows no failure" '^[^;]*Reading access security files$' "$(gw "tac /var/log/ca-gateway/link.log | sed '/Reading access security files/q' | tac")${note}"
client caput -w 5 GWT:WRITE 55 >/dev/null
docker restart "${GW}" >/dev/null
wait_for listening 5064
check "enabled gateway starts at boot" '^11$' "$(client caget -t -w 10 GWT:READ)"

printf "%s\n" "== Beacons"
check "beacons reach the client and not the IOC" '^[1-9][0-9]* 0 0$' "$(beacons "${UNIT}" "${CLIENT}" "${GW_CLIENT_IP}" "${IOC}" "${GW_IOC_IP}")"
gw "echo 'EPICS_CAS_BEACON_ADDR_LIST=${IOC_IP}' >> /etc/ca-gateway/link.conf" >/dev/null
check "beacons also reach an address in the list" '^[1-9][0-9]* [1-9][0-9]* 0$' "$(beacons "${UNIT}" "${CLIENT}" "${GW_CLIENT_IP}" "${IOC}" "${GW_IOC_IP}")"
gw "sed -i '/^EPICS_CAS_BEACON/d' /etc/ca-gateway/link.conf && systemctl restart ${UNIT}" >/dev/null
wait_for listening 5064

printf "%s\n" "== IOC with its own access rules"
start_guarded /src/tests/guarded-other.acf
check "IOC that does not admit the gateway host refuses the write" 'Write access denied' "$(client caput -w 5 GWT:GUARDED 62)"
start_guarded /src/site-template/example/ioc.acf
before="$(ca "${GUARDED}" 127.0.0.1 5064 caget -t -w 3 GWT:GUARDED)"
client caput -w 5 GWT:GUARDED 63 >/dev/null
check "IOC that admits the gateway host takes the write" '^63$' "$(changed "${before}" ca "${GUARDED}" 127.0.0.1 5064 caget -t -w 3 GWT:GUARDED)"
check "IOC refuses a direct write from another host" 'Write access denied' "$(ca "${IOC}" "${GUARDED_IP}" 5064 caput -w 5 GWT:GUARDED 64)"

printf "%s\n" "== Unsafe configuration"
for bad in nolist noread noaddr; do
    gw "cd /etc/ca-gateway && for x in conf pvlist access; do cp link.\$x ${bad}.\$x; done; sed -i 's/5064/5074/' ${bad}.conf" >/dev/null
done
gw "cd /etc/ca-gateway && rm nolist.pvlist && chown root:root noread.pvlist && chmod 600 noread.pvlist && sed -i '/SERVER_ADDR/d' noaddr.conf" >/dev/null
# systemd names no file when an assertion fails, so the test adds the files that are missing.
declare -A cause=(
    [nolist]='Assertion failed.*missing: pvlist$'
    [noread]='/noread.pvlist is not readable.*missing:$'
    [noaddr]='SERVER_ADDR is not set in [^ ]*/noaddr.conf.*missing:$'
)
for bad in nolist noread noaddr; do
    check "${bad}: start reports the failure" 'exit=1$' "$(gw "systemctl start ca-gateway@${bad}.service; printf 'exit=%s' \$?")"
    check "${bad}: gateway does not run" '^none$' "$(gw "pgrep -f 'prefix [^ ]*:${bad} ' || printf none")"
    check "${bad}: start is refused for its own cause" "${cause[${bad}]}" "$(gw "journalctl --sync; journalctl --no-pager -o cat -u ca-gateway@${bad}.service; cd /etc/ca-gateway; printf 'missing:'; for x in conf pvlist access; do [[ -s ${bad}.\$x ]] || printf ' %s' \$x; done")"
    gw "systemctl stop ca-gateway@${bad}.service" >/dev/null
done
gw "printf 'ROOT_ONLY=1\nSERVER_ADDR=${GW_CLIENT_IP}\nCLIENT_ADDR=${IOC_IP}\nSERVER_PORT=5074\n' > /root/only.conf; chmod 600 /root/only.conf; cd /etc/ca-gateway && cp link.pvlist linked.pvlist && cp link.access linked.access" >/dev/null
# The start returns after the start script refused the instance, so nothing is waited for.
as gwoper "ln -s /root/only.conf /etc/ca-gateway/linked.conf; sudo -n systemctl start ca-gateway@linked.service" >/dev/null
check "configuration linked to a root-only file is refused" '^none .*linked.conf is not readable' "$(gw "pgrep -f 'prefix [^ ]*:linked ' || printf 'none '; journalctl --sync; journalctl --no-pager -o cat -u ca-gateway@linked.service")"
gw "systemctl stop ca-gateway@linked.service" >/dev/null
gw "cd /etc/ca-gateway && for x in conf pvlist access; do cp link.\$x badrule.\$x; done; printf 'SERVER_PORT=5074\nHOST=x\nNAME=x\nCONF=x\nLOG=x\n' >> badrule.conf; printf 'ASG(WRITABLE) { RULE(1,WRITE\n' > badrule.access; systemctl start ca-gateway@badrule.service" >/dev/null
check "invalid access file: gateway answers" '^yes 1 55$' "$(wait_for listening 5074 && printf yes || printf no) $(gw "pgrep -c -f 'prefix [^ ]*:badrule '") $(ca "${CLIENT}" "${GW_CLIENT_IP}" 5074 caget -t -w 5 GWT:WRITE)"
# The refusal that caput prints ends the write. Without it, the value at the IOC is awaited.
before="$(at_ioc GWT:WRITE)"
if [[ "$(ca "${CLIENT}" "${GW_CLIENT_IP}" 5074 caput -w 5 GWT:WRITE 66)" == *"Write access denied"* ]]; then
    after="refused $(at_ioc GWT:WRITE)"
else
    after="written $(changed "${before}" at_ioc GWT:WRITE)"
fi
check "invalid access file admits no write" '^refused 55$' "${after}"
gw "systemctl stop ca-gateway@badrule.service" >/dev/null

printf "%s\n" "== Two networks, both directions"
gw "systemctl stop ${UNIT}; cd /etc/ca-gateway && cp /opt/ca-gateway/share/legacy-to-new.* /opt/ca-gateway/share/new-to-legacy.* . && systemctl start ${TWO_WAY}" >/dev/null
if grep -q CAS_HAS_CHECK_CLIENT_IP "${EPICS_ENV_PATH}${TREE#/opt/epics}/modules/pcas/include/casdef.h"; then
    docker run -d --name "${NEW_IOC}" --network "${NET_CLIENT}" --ip "${NEW_IOC_IP}" "${mounts[@]}" "${IMAGE}" \
        "${TREE}/base/bin/linux-x86_64/softIoc" -S -d /src/tests/test-new.db >/dev/null || exit 2
    # Each of these hosts sends the address of the allowed writer as its host name.
    docker run -d --name "${NEW_FAKE}" --hostname "${NEW_IOC_IP}" --network "${NET_CLIENT}" --ip "${NEW_FAKE_IP}" "${mounts[@]}" "${IMAGE}" sleep infinity >/dev/null || exit 2
    docker run -d --name "${LEGACY_FAKE}" --hostname "${IOC_IP}" --network "${NET_IOC}" --ip "${LEGACY_FAKE_IP}" "${mounts[@]}" "${IMAGE}" sleep infinity >/dev/null || exit 2
    wait_for listening 5064
    check "both instances run" '^active active$' "$(gw "systemctl is-active ${TWO_WAY} | xargs")"
    check "new network reads a legacy PV" '^11$' "$(client caget -t -w 10 GWT:READ)"
    check "legacy network reads a new PV" '^77$' "$(ca "${LEGACY_FAKE}" "${GW_IOC_IP}" 5064 caget -t -w 10 GWT:NEW)"
    before="$(at_ioc GWT:WRITE)"
    ca "${NEW_IOC}" "${GW_CLIENT_IP}" 5064 caput -w 5 GWT:WRITE 81 >/dev/null
    check "allowed address writes from new to legacy" '^81$' "$(changed "${before}" at_ioc GWT:WRITE)"
    before="$(at_new_ioc GWT:NEW)"
    ca "${IOC}" "${GW_IOC_IP}" 5064 caput -w 5 GWT:NEW 82 >/dev/null
    check "allowed address writes from legacy to new" '^82$' "$(changed "${before}" at_new_ioc GWT:NEW)"
    check "another address on the new network cannot write" 'Write access denied' "$(client caput -w 5 GWT:WRITE 83)"
    check "a sent host name gives no write from new to legacy" 'Write access denied' "$(ca "${NEW_FAKE}" "${GW_CLIENT_IP}" 5064 caput -w 5 GWT:WRITE 84)"
    check "a sent host name gives no write from legacy to new" 'Write access denied' "$(ca "${LEGACY_FAKE}" "${GW_IOC_IP}" 5064 caput -w 5 GWT:NEW 85)"
    check "refused writes change no value" '^81 82$' "$(at_ioc GWT:WRITE) $(at_new_ioc GWT:NEW)"
    check "the gateways form no loop" 'not found' "$(ca "${LEGACY_FAKE}" "${GW_IOC_IP}" 5064 caget -t -w 5 GWT:READ)"
    check "allowed address cannot stop the gateway" 'Write access denied' "$(ca "${NEW_IOC}" "${GW_CLIENT_IP}" 5064 caput -w 5 "$(gw hostname):legacy-to-new:quitFlag" 1)"
    check "put log names the address of the writer" "@${NEW_IOC_IP} GWT:WRITE" "$(gw "cat /var/log/ca-gateway/legacy-to-new.putlog")"
    before="$(reloads legacy-to-new)"
    gw "sed -i 's/${NEW_IOC_IP}/${CLIENT_IP}/' /etc/ca-gateway/legacy-to-new.access && systemctl reload ca-gateway@legacy-to-new.service" >/dev/null
    note="$(reloaded legacy-to-new "${before}" client caget -t -w 5 GWT:READ)"
    before="$(at_ioc GWT:WRITE)"
    client caput -w 5 GWT:WRITE 86 >/dev/null
    check "a reload moves the write permission" '^86 .*Write access denied' "${note# }$(changed "${before}" at_ioc GWT:WRITE) $(ca "${NEW_IOC}" "${GW_CLIENT_IP}" 5064 caput -w 5 GWT:WRITE 87)"
    check "opposite instances send no beacon twice" '^[1-9][0-9]* [1-9][0-9]* 0$' "$(beacons "${TWO_WAY}" "${CLIENT}" "${GW_CLIENT_IP}" "${LEGACY_FAKE}" "${GW_IOC_IP}")"
    docker restart "${IOC}" >/dev/null
    check "new network reads a restarted legacy IOC" '^11$' "$(wait_for client caget -t -w 2 GWT:READ; client caget -t -w 5 GWT:READ)"
else
    note="$(ended ca-gateway@legacy-to-new.service)"
    check "without PCAS support the gateway refuses -check_client_ip" '^0 .*Bad option: -check_client_ip' "${note}$(gw "pgrep -c -x ca-gateway; journalctl --sync; journalctl --no-pager -o cat -u ca-gateway@legacy-to-new.service | grep -m 1 'Bad option'" | xargs)"
fi
gw "systemctl stop ${TWO_WAY}; systemctl start ${UNIT}" >/dev/null
wait_for listening 5064

printf "%s\n" "== One repeater for the gateways"
gw "cd /etc/ca-gateway && for x in conf pvlist access; do cp link.\$x second.\$x; done; sed -i 's/5064/5074/' second.conf" >/dev/null

fresh
gw "systemctl restart ${UNIT} && systemctl start ${SECOND}" >/dev/null
note="$(settled)"
check "both instances register at the repeater service" '^link second ; holder=repeater ' "$(registered link second)${note} $(state)"

fresh
gw "systemctl restart ${BOTH}" >/dev/null
note="$(settled)$(registered link second)"
running="$(pids)"
check "no gateway leaves a defunct process" '^0 link second ;' "$(gw "ps -o stat= --ppid ${running// /,} | grep -c '^Z'") ${note} $(state)"

fresh
gw "systemctl stop ${BOTH}; systemctl start ${BOTH}" >/dev/null
note="$(settled)$(registered link second)"
gw "systemctl restart ${UNIT}" >/dev/null
wait_for listening 5064
check "a restart of one instance leaves the other registered" '^link second second ;' "${note} $(reached) $(state)"

fresh
gw "systemctl restart ${UNIT}" >/dev/null
note="$(settled)"
check "a restarted instance registers again" '^link second ;' "$(registered link)${note} $(state)"

fresh
before="$(pids)"
gw "systemctl stop ${REPEATER}" >/dev/null
check "the instances run on while the repeater is stopped" '^same ; holder=[a-z]+ units=active active inactive$' "$([[ "$(pids)" == "${before}" ]] && printf same || printf other) $(state)"

fresh
gw "systemctl stop ${REPEATER}" >/dev/null
before="$(pids)"
gw "systemctl start ${REPEATER}" >/dev/null
note="$(renewed "${before}")$(settled)"
check "a start of the repeater restarts and registers the instances" '^renewed link second ;' "${note} $(registered link second) $(state)"

fresh
before="$(pids)"
count="$(restarts "${REPEATER}")"
gw "systemctl kill -s KILL ${REPEATER}" >/dev/null
note="$(restarted "${REPEATER}" "${count}" "${REPEATER_LIMIT}")"
note="$(renewed "${before}" "${REPEATER_LIMIT}")${note}$(settled)"
check "the repeater returns after its end, and the instances register again" '^renewed link second ;' "${note} $(registered link second) $(state)"

fresh
other="systemd-run --quiet --unit=other --uid=gateway-srv ${TREE}/base/bin/linux-x86_64/caRepeater"
gw "systemctl stop ${REPEATER}; ${other}" >/dev/null
note="$(holds other)"
before="$(pids)"
gw "systemctl start ${REPEATER}" >/dev/null
count="$(restarts "${REPEATER}")"
note="$(attempted "${REPEATER}" "${count}")${note}"
check "the repeater leaves the instances while another program holds the port" '^grew same ; holder=other units=active active ' "${note} $([[ "$(pids)" == "${before}" ]] && printf same || printf other) $(state)"

fresh
gw "systemctl stop ${REPEATER}; systemctl is-active -q other || ${other}" >/dev/null
note="$(holds other)"
gw "systemctl start ${REPEATER}" >/dev/null
before="$(pids)"
gw "systemctl stop other" >/dev/null
note="${note}$(holds repeater)"
note="$(renewed "${before}" "${REPEATER_LIMIT}")${note}$(settled)"
check "the repeater takes the port when the other program ends" '^renewed link second ;' "${note} $(registered link second) $(state)"

fresh
gw "systemctl start ${BOTH} ${REPEATER}" >/dev/null
note="$(settled)"
gw "systemctl stop ${BOTH}" >/dev/null
note="${note}$(idle)"
check "the repeater runs on after the instances stopped" '^active ;' "$(gw "systemctl is-active ${REPEATER}")${note} $(state)"

check "an installation over the earlier service registers both instances, holder restarted first" '^link link second ; holder=repeater ' "$(upgrade link second) $(state)"
check "an installation over the earlier service registers both instances, holder restarted last" '^link link second ; holder=repeater ' "$(upgrade second link) $(state)"

gw "systemctl stop ${SECOND}; rm /etc/ca-gateway/second.*; systemctl start ${UNIT}" >/dev/null
wait_for listening 5064

printf "%s\n" "== Removal"
check "uninstall refuses while an instance runs" 'stop and disable' "$(gw "make -C /root/env uninstall")"
check "operator stops and disables" 'exit=0$' "$(as gwoper "sudo -n systemctl stop ${UNIT} && sudo -n systemctl disable ${UNIT}")"
check "stopped, not failed" '^inactive$' "$(gw "systemctl is-active ${UNIT}")"
check "uninstall keeps configuration and logs" 'Removed.*kept$' "$(gw "make -C /root/env uninstall && test ! -e /opt/ca-gateway -a ! -e /etc/systemd/system/ca-repeater.service -a -s /etc/ca-gateway/link.conf -a -s /var/log/ca-gateway/link.log && printf kept")"

printf "%s\n" "checks: ${total}, failures: ${fails}"
[[ ${fails} -eq 0 ]]
