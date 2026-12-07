#!/usr/bin/env bash
# Offline checks: ffmpeg installation for native installs and the doctor hint.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PASS=0; FAIL=0
ok()  { PASS=$((PASS + 1)); printf 'ok   %s\n' "$1"; }
bad() { FAIL=$((FAIL + 1)); printf 'FAIL %s\n' "$1"; }
check() { local d="$1"; shift; if "$@" >/dev/null 2>&1; then ok "${d}"; else bad "${d}"; fi; }

check "install-native.sh calls ensure_ffmpeg" grep -q '^ensure_ffmpeg$' "${ROOT}/scripts/install-native.sh"
check "doctor checks ffmpeg as warning (not fail)" bash -c "grep -A6 'ffmpeg найден' '${ROOT}/scripts/connectorctl' | grep -q 'd_warn'"

# isolated PATH: only our stubs + env, so a host ffmpeg cannot interfere
W="$(mktemp -d)"; BIN="${W}/bin"; mkdir -p "${BIN}"
wrap() { printf '#!/bin/bash\nexec "%s" "$@"\n' "$(command -v "$1")" >"${BIN}/$1"; chmod +x "${BIN}/$1"; }
wrap env; wrap chmod
CALLS="${W}/calls"; : >"${CALLS}"; export CALLS BIN
mkstub() { printf '#!/bin/bash\n%s\n' "$2" >"${BIN}/$1"; chmod +x "${BIN}/$1"; }
mkstub apt-get 'echo "apt-get $*" >>"$CALLS"; [[ "$*" == *install* && -n "${FF_OK:-}" ]] && printf "#!/bin/sh\n" >"$BIN/ffmpeg" && chmod +x "$BIN/ffmpeg"; exit 0'
mkstub dnf 'echo "dnf $*" >>"$CALLS"; [[ "$*" == *install* && -n "${FF_OK:-}" ]] && printf "#!/bin/sh\n" >"$BIN/ffmpeg" && chmod +x "$BIN/ffmpeg"; exit 0'

run() {  # run FAMILY FF_OK → output
  local fam="$1"
  ( export SUDO="" NO_COLOR=1 FF_OK="$2"
    # shellcheck source=../scripts/lib/common.sh
    source "${ROOT}/scripts/lib/common.sh" >/dev/null 2>&1
    detect_os_family() { echo "${fam}"; }
    PATH="${BIN}"
    ensure_ffmpeg; echo "rc=$?" )
}

out="$(run debian 1 2>&1)"
[[ "${out}" == *"rc=0"* ]] && grep -q 'apt-get install -y -qq ffmpeg' "${CALLS}" && [[ -x "${BIN}/ffmpeg" ]] && ok "debian: ffmpeg installed via apt" || bad "debian: ${out}"
: >"${CALLS}"
printf '#!/bin/sh
' >"${BIN}/ffmpeg"; chmod +x "${BIN}/ffmpeg"
out="$(run debian "" 2>&1)"
[[ "${out}" == *"rc=0"* && ! -s "${CALLS}" ]] && ok "already present: no package manager call" || bad "present: ${out}"
: >"${CALLS}"; rm -f "${BIN}/ffmpeg"
out="$(run debian "" 2>&1)"
[[ "${out}" == *"rc=0"* && "${out}" == *"apt-get install -y ffmpeg"* ]] && ok "debian: failed install → warning + hint, rc=0" || bad "debian failure: ${out}"
: >"${CALLS}"; rm -f "${BIN}/ffmpeg"
out="$(run rhel 1 2>&1)"
grep -q 'dnf -y install ffmpeg' "${CALLS}" && [[ "${out}" == *"rc=0"* ]] && ok "rhel: dnf install ffmpeg" || bad "rhel: ${out}"
rm -rf "${W}"
printf '\n%d passed, %d failed\n' "${PASS}" "${FAIL}"
[[ ${FAIL} -eq 0 ]]
