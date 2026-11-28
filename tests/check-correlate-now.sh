#!/bin/bash
# COMPOSE="docker compose" must run as two arguments. A quoted "$COMPOSE"
# looks up a single command named "docker compose" and fails on macOS.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
script="$ROOT/scripts/correlate-now.sh"

if grep -E '"\$\{?COMPOSE\}?"' "$script"; then
  echo "scripts/correlate-now.sh still quotes COMPOSE as one word" >&2
  exit 1
fi

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
cat > "$tmp/docker" << 'EOF'
#!/bin/bash
if [[ "${1:-}" != "compose" || "${2:-}" != "version" ]]; then
  echo "COMPOSE was not split into words: $*" >&2
  exit 3
fi
echo split-ok
EOF
chmod 0755 "$tmp/docker"

output="$(PATH="$tmp:$PATH" COMPOSE="docker compose" CORRELATE_NOW_ARGV_CHECK=1 "$script")"
if [[ "$output" != "split-ok" ]]; then
  echo "correlate-now argv check returned: $output" >&2
  exit 1
fi
echo "compose command is split into words"
