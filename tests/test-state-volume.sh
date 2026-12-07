#!/usr/bin/env bash
# Shared writable state for wav→mp3 (worker-recording) and upload (worker-outbox).
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PASS=0; FAIL=0
ok()  { PASS=$((PASS + 1)); printf 'ok   %s\n' "$1"; }
bad() { FAIL=$((FAIL + 1)); printf 'FAIL %s\n' "$1"; }
check() { local d="$1"; shift; if "$@" >/dev/null 2>&1; then ok "${d}"; else bad "${d}"; fi; }
COMPOSE="${ROOT}/docker-compose.yml"

# ── native: both units share one StateDirectory (STATE_DIRECTORY), no reliance on /tmp ──
for u in connector-recording connector-outbox; do
  check "${u}: StateDirectory=connector" grep -q '^StateDirectory=connector$' "${ROOT}/deploy/systemd/${u}.service"
done
check "native: no unit overrides STATE_DIRECTORY" bash -c "! grep -rq 'STATE_DIRECTORY\|CONNECTOR_STATE_DIR' '${ROOT}/deploy/systemd'"

# ── docker: static ──
check "compose: connector-state volume declared" grep -q '^  connector-state:$' "${COMPOSE}"
check "compose: state-init one-shot present" grep -q '^  state-init:' "${COMPOSE}"

if command -v docker >/dev/null 2>&1 && docker compose version >/dev/null 2>&1; then
  tmp="$(mktemp -d)"
  cp "${COMPOSE}" "${tmp}/docker-compose.yml"
  printf 'CONNECTOR_VERSION=1.0.0\nDB__PASSWORD=x\n' >"${tmp}/.env"; : >"${tmp}/db.env"
  cfg="$(cd "${tmp}" && docker compose config 2>&1)"
  svc() { awk -v s="  $1:" '$0==s{f=1;next} /^  [a-z-]+:$/{f=0} f' <<<"${cfg}"; }
  for s in worker-recording worker-outbox; do
    check "${s}: CONNECTOR_STATE_DIR set" grep -q 'CONNECTOR_STATE_DIR: /var/lib/connector-state' <<<"$(svc "${s}")"
    check "${s}: connector-state mounted rw" bash -c "grep -q 'source: connector-state' <<<\"\$1\" && ! grep -A4 'source: connector-state' <<<\"\$1\" | grep -q read_only: true" _ "$(svc "${s}")"
    check "${s}: waits for state-init" grep -q 'state-init' <<<"$(svc "${s}")"
  done
  check "worker-recording: recordings stay read-only" grep -q 'read_only: true' <<<"$(svc worker-recording | grep -B3 -A3 'target: /var/spool/asterisk/monitor')"
  check "app: no state volume needed" bash -c "! grep -q 'connector-state' <<<\"\$1\"" _ "$(svc app)"
  # user override (extra mounts) must not conflict with the main file
  printf 'services:\n  worker-recording:\n    volumes:\n      - /usr/bin/true:/usr/local/bin/ffmpeg:ro\n  worker-outbox:\n    volumes:\n      - /tmp:/var/spool/send:ro\n' >"${tmp}/docker-compose.override.yml"
  check "override with extra mounts merges cleanly" bash -c "cd '${tmp}' && docker compose config >/dev/null"
  check "override keeps state volume" bash -c "cd '${tmp}' && docker compose config | grep -c 'source: connector-state' | grep -qx 3"
  rm -rf "${tmp}"
else
  printf 'skip docker compose config checks (docker not available)\n'
fi
printf '\n%d passed, %d failed\n' "${PASS}" "${FAIL}"
[[ ${FAIL} -eq 0 ]]
