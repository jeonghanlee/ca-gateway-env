#!/bin/bash -p
#
# Installs, checks, or removes the ca-gateway services of this host.
#
# Usage: setup-service.bash install <gateway-binary> <caRepeater> | check | uninstall
#
# Accounts    : service user without login, operator group that manages instances
# Boundaries  : configuration readable by the group only, systemctl through sudo
#               limited to ca-gateway@<name>.service, logs readable by everyone,
#               ca-repeater.service managed by root only
#
set -euo pipefail
export PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
unset BASH_ENV ENV LD_LIBRARY_PATH LD_PRELOAD
umask 022

readonly INSTALL_LOCATION="${INSTALL_LOCATION:-/opt/ca-gateway}"
readonly GATEWAY_USER="${GATEWAY_USER:-gateway-srv}"
readonly GATEWAY_GROUP="${GATEWAY_GROUP:-gateway}"
readonly CONF_DIR="/etc/ca-gateway"
readonly LOG_DIR="/var/log/ca-gateway"
readonly UNIT_FILE="/etc/systemd/system/ca-gateway@.service"
readonly REPEATER_UNIT="/etc/systemd/system/ca-repeater.service"
readonly SUDOERS_FILE="/etc/sudoers.d/10-ca-gateway"
readonly LOGROTATE_FILE="/etc/logrotate.d/ca-gateway"
readonly SELINUX_STATE="/sys/fs/selinux/enforce"
readonly GATEWAY_BIN="${INSTALL_LOCATION}/bin/ca-gateway"
readonly START_BIN="${INSTALL_LOCATION}/bin/start-gateway"
readonly REGISTERED_BIN="${INSTALL_LOCATION}/bin/repeater-registered"
readonly SHARE_DIR="${INSTALL_LOCATION}/share"
readonly EXAMPLE_FILES=({example,legacy-to-new,new-to-legacy}.{conf,pvlist,access} ioc.acf)
readonly SHARE_FILES=(gateway.command "${EXAMPLE_FILES[@]}")
readonly LABELED_PATHS=("${INSTALL_LOCATION}" "${UNIT_FILE}" "${REPEATER_UNIT}" "${SUDOERS_FILE}" "${LOGROTATE_FILE}")

TEMPLATE_DIR="$(dirname "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")")/site-template"
readonly TEMPLATE_DIR

sudoers_template="ca-gateway.sudoers.in"

staged=""
repeater=""
check_failures=0
trap '[[ -z "${staged}" ]] || rm -f -- "${staged}"' EXIT

function die {
    printf "error: %s\n" "$1" >&2
    exit 1
}

function preflight {
    local tool
    local version
    [[ ${EUID} -eq 0 ]] || die "root is required"
    [[ "${GATEWAY_USER}" =~ ^[a-z_][a-z0-9_-]{0,30}$ ]] || die "invalid GATEWAY_USER: ${GATEWAY_USER}"
    [[ "${GATEWAY_GROUP}" =~ ^[a-z_][a-z0-9_-]{0,30}$ ]] || die "invalid GATEWAY_GROUP: ${GATEWAY_GROUP}"
    [[ "${INSTALL_LOCATION}" =~ ^(/[A-Za-z0-9._-]+)+$ ]] || die "invalid INSTALL_LOCATION: ${INSTALL_LOCATION}"
    for tool in getent groupadd useradd runuser ldd sudo visudo logrotate systemctl systemd-analyze; do
        command -v "${tool}" >/dev/null || die "${tool} not found"
    done
    version="$(sudo -V | sed -n '1s/^Sudo version \([0-9.]*\).*/\1/p')"
    [[ -n "${version}" ]] || die "the sudo version cannot be read"
    if [[ "$(printf "%s\n" 1.9.10 "${version}" | sort -V | head -n 1)" != 1.9.10 ]]; then
        sudoers_template="ca-gateway.sudoers-glob.in"
    fi
}

# Renders a template beside its target, validates it, and renames it into place.
# 1: template  2: target  3: mode  4...: validation command, given the file last
function deploy {
    local template="$1" target="$2" mode="$3"
    shift 3
    [[ ! -L "${target}" ]] || die "${target} is a symbolic link"
    staged="$(mktemp "${target}.XXXXXX")"
    sed -e "s|@INSTALL_LOCATION@|${INSTALL_LOCATION}|g" -e "s|@CONF_DIR@|${CONF_DIR}|g" \
        -e "s|@LOG_DIR@|${LOG_DIR}|g" -e "s|@GATEWAY_USER@|${GATEWAY_USER}|g" \
        -e "s|@GATEWAY_GROUP@|${GATEWAY_GROUP}|g" -e "s|@CA_REPEATER@|${repeater}|g" \
        "${TEMPLATE_DIR}/${template}" > "${staged}"
    if [[ $# -gt 0 ]] && ! "$@" "${staged}" >/dev/null 2>&1; then
        die "validation of ${target} failed: $*"
    fi
    chmod "${mode}" "${staged}"
    mv -f -- "${staged}" "${target}"
    staged=""
}

function verify_path {
    local path="$1" expected="$2" actual
    actual="$(stat -c "%U:%G %a" "${path}" 2>/dev/null)" || actual="missing"
    if [[ "${actual}" == "${expected}" ]]; then
        printf "ok    %s (%s)\n" "${path}" "${actual}"
    else
        printf "FAIL  %s: expected %s, found %s\n" "${path}" "${expected}" "${actual}"
        check_failures=$((check_failures + 1))
    fi
}

function do_install {
    local binary="${1:-}" name
    repeater="${2:-}"
    [[ -f "${binary}" && -x "${binary}" ]] || die "gateway binary not found: ${binary:-none}"
    [[ "${repeater}" =~ ^(/[A-Za-z0-9._+-]+)+$ && -f "${repeater}" ]] || die "caRepeater not found: ${repeater:-none}"

    getent group "${GATEWAY_GROUP}" >/dev/null || groupadd --system "${GATEWAY_GROUP}"
    id -u "${GATEWAY_USER}" >/dev/null 2>&1 || useradd --system --no-create-home --home-dir /nonexistent \
        --gid "${GATEWAY_GROUP}" --shell /usr/sbin/nologin --comment "CA Gateway Service Account" "${GATEWAY_USER}"
    [[ "$(id -u "${GATEWAY_USER}")" -ne 0 ]] || die "${GATEWAY_USER} must not be root"
    [[ "$(id -gn "${GATEWAY_USER}")" == "${GATEWAY_GROUP}" ]] || die "${GATEWAY_USER} is not in group ${GATEWAY_GROUP}"

    install -d -o root -g root -m 0755 "${INSTALL_LOCATION}" "${INSTALL_LOCATION}/bin" "${SHARE_DIR}"
    install -d -o root -g "${GATEWAY_GROUP}" -m 2770 "${CONF_DIR}"
    install -d -o root -g "${GATEWAY_GROUP}" -m 2775 "${LOG_DIR}"

    staged="$(mktemp "${GATEWAY_BIN}.XXXXXX")"
    install -o root -g root -m 0755 "${binary}" "${staged}"
    if runuser -u "${GATEWAY_USER}" -- ldd "${staged}" 2>&1 | grep -q "not found"; then
        die "${GATEWAY_USER} cannot load the EPICS libraries; set EPICS_ENV_PATH to a tree that it can read, then build again"
    fi
    mv -f -- "${staged}" "${GATEWAY_BIN}"
    staged=""
    # The repeater runs from the tree, because it finds its libraries from its own place.
    if ! runuser -u "${GATEWAY_USER}" -- test -x "${repeater}" ||
        runuser -u "${GATEWAY_USER}" -- ldd "${repeater}" 2>&1 | grep -q "not found"; then
        die "${GATEWAY_USER} cannot run ${repeater}"
    fi

    deploy start-gateway.in "${START_BIN}" 0755 bash -n
    deploy repeater-registered "${REGISTERED_BIN}" 0755 bash -n
    deploy gateway.command "${SHARE_DIR}/gateway.command" 0644
    for name in "${EXAMPLE_FILES[@]}"; do
        deploy "example/${name}" "${SHARE_DIR}/${name}" 0644
    done
    deploy "${sudoers_template}" "${SUDOERS_FILE}" 0440 visudo -cf
    deploy ca-gateway.logrotate.in "${LOGROTATE_FILE}" 0644 logrotate -d
    deploy ca-repeater.service.in "${REPEATER_UNIT}" 0644
    deploy ca-gateway@.service.in "${UNIT_FILE}" 0644
    # A file created by a rename keeps the label of its directory, not the one
    # that the SELinux policy defines for its path.
    if [[ -e "${SELINUX_STATE}" ]]; then
        restorecon -R "${LABELED_PATHS[@]}"
    fi
    systemctl daemon-reload
    do_check
    printf "Installed. Restart running instances, and ca-repeater.service when it runs, to use the new programs.\n"
}

function do_check {
    local name mislabeled
    verify_path "${GATEWAY_BIN}" "root:root 755"
    verify_path "${START_BIN}" "root:root 755"
    verify_path "${REGISTERED_BIN}" "root:root 755"
    for name in "${SHARE_FILES[@]}"; do
        verify_path "${SHARE_DIR}/${name}" "root:root 644"
    done
    verify_path "${CONF_DIR}" "root:${GATEWAY_GROUP} 2770"
    verify_path "${LOG_DIR}" "root:${GATEWAY_GROUP} 2775"
    verify_path "${SUDOERS_FILE}" "root:root 440"
    verify_path "${LOGROTATE_FILE}" "root:root 644"
    verify_path "${UNIT_FILE}" "root:root 644"
    verify_path "${REPEATER_UNIT}" "root:root 644"
    if [[ -e "${SELINUX_STATE}" ]]; then
        mislabeled="$(restorecon -nRv "${LABELED_PATHS[@]}")"
        if [[ -z "${mislabeled}" ]]; then
            printf "ok    SELinux labels\n"
        else
            printf "FAIL  SELinux labels: %s\n" "${mislabeled}"
            check_failures=$((check_failures + 1))
        fi
    fi
    if ! systemd-analyze verify "${UNIT_FILE/@/@check}" ; then
        printf "FAIL  %s: systemd-analyze verify\n" "${UNIT_FILE}"
        check_failures=$((check_failures + 1))
    fi
    if ! systemd-analyze verify "${REPEATER_UNIT}" ; then
        printf "FAIL  %s: systemd-analyze verify\n" "${REPEATER_UNIT}"
        check_failures=$((check_failures + 1))
    fi
    [[ ${check_failures} -eq 0 ]] || die "${check_failures} checks failed"
}

# Removes what install created, except the accounts, configuration, and logs.
function do_uninstall {
    local name used
    used="$(systemctl list-units --plain --no-legend --state=active,activating,reloading "ca-gateway@*.service"
        find /etc/systemd/system -name "ca-gateway@?*.service" -type l)"
    [[ -z "${used}" ]] || die "stop and disable these instances first: ${used}"
    [[ ! -e "${REPEATER_UNIT}" ]] || systemctl stop ca-repeater.service
    for name in "${SHARE_FILES[@]}"; do
        rm -f -- "${SHARE_DIR}/${name}"
    done
    rm -f -- "${GATEWAY_BIN}" "${START_BIN}" "${REGISTERED_BIN}" "${UNIT_FILE}" "${REPEATER_UNIT}" "${SUDOERS_FILE}" \
        "${LOGROTATE_FILE}"
    for name in "${SHARE_DIR}" "${INSTALL_LOCATION}/bin" "${INSTALL_LOCATION}"; do
        [[ ! -d "${name}" ]] || rmdir --ignore-fail-on-non-empty -- "${name}"
    done
    systemctl daemon-reload
    printf "Removed. Kept: %s, %s, user %s, group %s\n" "${CONF_DIR}" "${LOG_DIR}" "${GATEWAY_USER}" "${GATEWAY_GROUP}"
}

preflight
case "${1:-}" in
    install) do_install "${2:-}" "${3:-}" ;;
    check) do_check ;;
    uninstall) do_uninstall ;;
    *) die "usage: ${0##*/} install <gateway-binary> <caRepeater> | check | uninstall" ;;
esac
