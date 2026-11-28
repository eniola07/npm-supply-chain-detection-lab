#!/bin/bash
# Import the lab workflow into the running n8n container and execute it once.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
# COMPOSE is often two words, docker and compose. Quoting the whole value
# looks up one command whose name contains a space, which macOS reports as not found.
read -r -a compose_cmd <<< "${COMPOSE:-docker compose}"
if [[ ${#compose_cmd[@]} -eq 0 || -z "${compose_cmd[0]}" ]]; then
  echo "COMPOSE is empty" >&2
  exit 1
fi
export COMPOSE_PROJECT_NAME="${COMPOSE_PROJECT_NAME:-npm-supply-chain-lab}"

if [[ "${CORRELATE_NOW_ARGV_CHECK:-}" == "1" ]]; then
  "${compose_cmd[@]}" version
  exit $?
fi

python3 scripts/require-elastic-env.py
"${compose_cmd[@]}" --profile correlation up -d n8n

ready=0
for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25 26 27 28 29 30; do
  if "${compose_cmd[@]}" --profile correlation exec -T n8n n8n --help >/dev/null 2>&1; then
    ready=1
    break
  fi
  sleep 2
done
if [[ "$ready" -ne 1 ]]; then
  echo "n8n did not become ready" >&2
  exit 1
fi

"${compose_cmd[@]}" --profile correlation cp correlation/npm-lab-incident.json n8n:/tmp/npm-lab-incident.json
"${compose_cmd[@]}" --profile correlation exec -T \
  -e N8N_RUNNERS_BROKER_PORT=5690 \
  -e N8N_PORT=5699 \
  -e N8N_BLOCK_ENV_ACCESS_IN_NODE=false \
  n8n n8n import:workflow --input=/tmp/npm-lab-incident.json >/tmp/n8n-import.log

since_args=()
if [[ -n "${SINCE:-}" ]]; then
  since_args=(-e "SINCE=${SINCE}")
fi

set +e
raw="$("${compose_cmd[@]}" --profile correlation exec -T \
  -e N8N_RUNNERS_BROKER_PORT=5690 \
  -e N8N_PORT=5699 \
  -e N8N_BLOCK_ENV_ACCESS_IN_NODE=false \
  "${since_args[@]}" \
  n8n n8n execute --id=npmLabIncident --rawOutput 2>/tmp/n8n-execute.err)"
status=$?
set -e
printf '%s\n' "$raw" | python3 scripts/print-incident.py
exit "$status"
