#!/usr/bin/env bash
#
# Makes an EPICS-env tree whose PCAS supports the check of client addresses. It holds
# the EPICS base of the distribution 1.5.0 and PCAS with the patch of EPICS-env.
#
# Usage: tests/patched-tree.bash debian-13|rocky-8.10|rocky-10.2 <directory> [<distribution>]
#
set -euo pipefail

TOP="$(dirname "$(dirname "$(readlink -f "$0")")")"
readonly TOP OS="${1:-}" TARGET="${2:-}"
readonly SUBTREE="1.5.0/${OS}/7.0.10" IMAGE="gwtest:${OS}"
readonly PCAS_URL="https://github.com/epics-modules/pcas.git" PCAS_COMMIT="e075fd450ab9a66bbc044eaa4c2035d3d26d9651"
readonly ENV_URL="https://github.com/jeonghanlee/EPICS-env.git" ENV_COMMIT="c43bf39"
readonly PATCH="patch/pcas-check-client-ip.p0.patch"

if [[ ! -f "${TOP}/tests/Dockerfile.${OS}" || -z "${TARGET}" ]]; then
    printf "usage: %s debian-13|rocky-8.10|rocky-10.2 <directory> [<distribution>]\n" "$0" >&2
    exit 2
fi
source_path="$(readlink -f "${3:-${HOME}/EPICS-env-distribution}")/${SUBTREE}"
if [[ ! -d "${source_path}/base" ]]; then
    printf "error: no EPICS base in %s\n" "${source_path}" >&2
    exit 2
fi
if [[ -e "${TARGET}/${SUBTREE}" ]]; then
    printf "error: %s exists\n" "${TARGET}/${SUBTREE}" >&2
    exit 2
fi

mkdir -p "${TARGET}/${SUBTREE}/modules"
target="$(readlink -f "${TARGET}")"
cp -a "${source_path}/base" "${target}/${SUBTREE}/"
git clone --quiet "${PCAS_URL}" "${target}/${SUBTREE}/modules/pcas-patched"
git -C "${target}/${SUBTREE}/modules/pcas-patched" checkout --quiet "${PCAS_COMMIT}"
git clone --quiet --filter=blob:none --no-checkout "${ENV_URL}" "${target}/EPICS-env"
git -C "${target}/EPICS-env" show "${ENV_COMMIT}:${PATCH}" > "${target}/pcas.patch"
git -C "${target}/${SUBTREE}/modules/pcas-patched" apply -p0 "${target}/pcas.patch"
ln -s pcas-patched "${target}/${SUBTREE}/modules/pcas"

docker build -q -t "${IMAGE}" -f "${TOP}/tests/Dockerfile.${OS}" "${TOP}/tests" >/dev/null
# The build runs at the path at which the test mounts the tree, because the libraries
# hold the path of the EPICS base.
docker run --rm -v "${target}:/opt/epics" -e OWNER="$(id -u):$(id -g)" -e TREE="/opt/epics/${SUBTREE}" "${IMAGE}" bash -c '
    set -euo pipefail
    if command -v dnf >/dev/null; then
        dnf install -y -q readline-devel
    else
        apt-get update -qq && apt-get install -y -qq --no-install-recommends libreadline-dev
    fi >/dev/null 2>&1
    printf "EPICS_BASE=%s/base\nCHECK_RELEASE=NO\n" "${TREE}" > "${TREE}/modules/pcas-patched/configure/RELEASE.local"
    status=0
    make -C "${TREE}/modules/pcas-patched" CHECK_RELEASE=NO > /opt/epics/pcas-build.log 2>&1 || status=$?
    chown -R "${OWNER}" /opt/epics
    exit "${status}"'
grep -q CAS_HAS_CHECK_CLIENT_IP "${target}/${SUBTREE}/modules/pcas/include/casdef.h"
printf "%s\n" "${target}/${SUBTREE}"
