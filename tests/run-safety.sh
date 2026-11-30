#!/bin/bash
# Static checks and the local safety proof. Does not start Elastic or use credentials.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
export COMPOSE_PROJECT_NAME=npm-supply-chain-lab

echo "== static checks =="
python3 tests/check-secrets.py
node tests/check-simulator.mjs
python3 tests/check-catalogue.py
python3 tests/check-references.py
bash tests/check-correlate-now.sh

python3 - <<'PY'
import pathlib
needle = "Co-authored" + "-by"
root = pathlib.Path(".")
for path in root.rglob("*"):
    if not path.is_file() or ".git" in path.parts or "var" in path.parts:
        continue
    text = path.read_text(errors="ignore")
    if needle in text:
        raise SystemExit(f"co-author trailer found in {path}")
print("no co-author trailer")
PY

python3 - <<'PY'
from pathlib import Path
text = Path("services/verdaccio/config.yaml").read_text()
if "proxy:" in text or "npmjs" in text or "uplinks: {}" not in text:
    raise SystemExit("verdaccio config still has an upstream")
print("verdaccio config has no upstream")
PY

echo "== compose model =="
docker compose config --format json > /tmp/lab-compose-default.json
docker compose --profile telemetry config --format json > /tmp/lab-compose-telemetry.json
docker compose --profile telemetry --profile stack config --format json > /tmp/lab-compose-full.json
docker compose --profile correlation config --format json > /tmp/lab-compose-correlation.json
python3 tests/check-compose.py /tmp/lab-compose-default.json /tmp/lab-compose-full.json /tmp/lab-compose-telemetry.json /tmp/lab-compose-correlation.json

echo "== runtime safety =="
make clean || true
make up

cid() {
  docker compose ps -q "$1"
}

python3 - <<'PY'
import json, subprocess, sys

def inspect(service):
    cid = subprocess.check_output(["docker", "compose", "ps", "-q", service], text=True).strip()
    if not cid:
        sys.exit(f"{service} is not running")
    data = json.loads(subprocess.check_output(["docker", "inspect", cid], text=True))[0]
    return data

errors = []
for service in ("workload", "listener"):
    data = inspect(service)
    host = data["HostConfig"]
    if host.get("Privileged"):
        errors.append(f"{service} is privileged")
    if data["Config"].get("User") != "10001:10001":
        errors.append(f"{service} user is {data['Config'].get('User')}")
    if "ALL" not in (host.get("CapDrop") or []):
        errors.append(f"{service} did not drop all capabilities")
    binds = host.get("Binds") or []
    mounts = " ".join(binds) + " " + " ".join(
        (m.get("Source") or "") + ":" + (m.get("Destination") or "")
        for m in (host.get("Mounts") or [])
    )
    if "docker.sock" in mounts or "/home/" in mounts or mounts.startswith("/home"):
        errors.append(f"{service} mounts a home directory or the docker socket: {mounts}")
    for mount in host.get("Mounts") or []:
        source = mount.get("Source") or ""
        if source.startswith("/home") or source.startswith("/root") or "docker.sock" in source:
            errors.append(f"{service} mount source {source}")

verdaccio = inspect("verdaccio")
user = verdaccio["Config"].get("User") or ""
if user in {"", "0", "root", "0:0"}:
    errors.append(f"verdaccio is running as {user!r}")
if verdaccio["HostConfig"].get("Privileged"):
    errors.append("verdaccio is privileged")

network = json.loads(subprocess.check_output([
    "docker", "network", "inspect", "npm-supply-chain-lab_simulation"
], text=True))[0]
if network.get("Internal") is not True:
    errors.append("simulation network Internal is not true")

if errors:
    print("\n".join(errors))
    sys.exit(1)
print("running containers match the isolation checks")
PY

echo "== egress =="
docker compose exec -T workload node --input-type=commonjs - <<'JS'
const net = require("node:net");

function attempt(host, port) {
  return new Promise((resolve) => {
    const socket = net.connect({ host, port });
    const timer = setTimeout(() => {
      socket.destroy();
      resolve("blocked");
    }, 5000);
    socket.on("connect", () => {
      clearTimeout(timer);
      socket.destroy();
      resolve("open");
    });
    socket.on("error", () => {
      clearTimeout(timer);
      resolve("blocked");
    });
  });
}

(async () => {
  const external = [
    ["1.1.1.1", 443],
    ["8.8.8.8", 53],
    ["example.com", 80],
  ];
  for (const [host, port] of external) {
    const result = await attempt(host, port);
    if (result !== "blocked") {
      console.error(`egress open to ${host}:${port}`);
      process.exit(1);
    }
    console.log(`blocked ${host}:${port}`);
  }
  const listener = await attempt("listener", 8080);
  const registry = await attempt("verdaccio", 4873);
  if (listener !== "open" || registry !== "open") {
    console.error(`internal connectivity listener=${listener} verdaccio=${registry}`);
    process.exit(1);
  }
  console.log("internal listener and registry are reachable");
})();
JS

echo "== registry upstream =="
if docker compose exec -T workload npm view react --registry http://verdaccio:4873/ >/tmp/lab-react-view.txt 2>&1; then
  echo "verdaccio returned a public package" >&2
  cat /tmp/lab-react-view.txt >&2
  exit 1
fi
echo "public package lookup failed closed"

echo "== fixture reads =="
# The payload reads three credential-shaped files in $HOME. simulate.sh creates them
# in a real run. Here they are created with the canary text only.
SETUP='mkdir -p "$HOME/.aws" "$HOME/.ssh"; for f in .npmrc .aws/credentials .ssh/id_ed25519; do echo "lab-fixture-canary=LAB-CANARY-FIXTURE-ONLY" > "$HOME/$f"; done'
docker compose run --rm --no-deps --cap-add SYS_PTRACE --user 10001:10001 workload \
  sh -c "$SETUP; strace -f -o /workspace/strace.txt -e trace=openat bun /opt/lab/beacon.js import-time"
docker compose exec -T workload sh -c "$SETUP; bun --preload /opt/lab/fs-audit.js /opt/lab/beacon.js import-time"
docker compose exec -T workload node --input-type=commonjs - <<'JS'
const fs = require("node:fs");
const text = fs.readFileSync("/workspace/strace.txt", "utf8");
const paths = [...text.matchAll(/"((?:\/)[^"]*)"/g)].map((match) => match[1]);
const required = [
  "/opt/lab-home/.npmrc",
  "/opt/lab-home/.aws/credentials",
  "/opt/lab-home/.ssh/id_ed25519",
];
const allowedPrefix = [
  "/opt/lab/",
  "/opt/lab-fixtures/",
  "/opt/lab-home/",
  "/workspace/",
  "/tmp/",
  "/usr/",
  "/lib/",
  "/lib64/",
  "/etc/",
  "/proc/",
  "/dev/",
  "/sys/",
  "/var/tmp/",
];
const allowedExact = new Set([
  "/",
  "/opt",
  "/opt/",
  "/opt/lab",
  "/opt/lab-fixtures",
  "/opt/lab-home",
  "/workspace",
  "/tmp",
  "/usr",
  "/lib",
  "/proc",
  "/dev",
  "/etc",
]);
const missing = required.filter((path) => !paths.includes(path));
const unexpected = [...new Set(paths.filter((path) => {
  if (required.includes(path) || allowedExact.has(path)) return false;
  if (path.includes("docker.sock") || path.startsWith("/home") || path.startsWith("/root")) return true;
  if (path.startsWith("/opt/lab-decoy")) return true;
  if (path.includes("/.aws") || path.includes("/.ssh") || path.includes("/.npm")) return true;
  return !allowedPrefix.some((prefix) => path.startsWith(prefix));
}))];
if (missing.length || unexpected.length) {
  console.error("missing " + missing.join(","));
  console.error("unexpected " + unexpected.join(","));
  process.exit(1);
}
if (text.includes("LAB-DECOY-NOT-A-FIXTURE") || text.includes("/opt/lab-decoy")) {
  console.error("decoy was touched");
  process.exit(1);
}
console.log("strace opened both fixtures and no other user files");
JS

echo "== scenarios =="
make simulate
docker compose exec -T workload cat /workspace/simulate-summary.txt | tee /tmp/lab-summary.txt
grep -q '^default_deny_beacons=0$' /tmp/lab-summary.txt
grep -q '^pnpm_default_beacons=0$' /tmp/lab-summary.txt
grep -q '^lifecycle_override_beacons=1$' /tmp/lab-summary.txt
grep -q '^import_time_beacons=1$' /tmp/lab-summary.txt
grep -q '^marker_files=3$' /tmp/lab-summary.txt

docker compose exec -T workload node --input-type=commonjs - <<'JS'
const fs = require("node:fs");

async function main() {
  const response = await fetch(process.env.LAB_LISTENER_URL + "/requests");
  const requests = await response.json();
  const allowedBody = '{"beacon":"LAB-BEACON-CONSTANT"}';
  const allowedPaths = new Set(["/canary/lifecycle-override", "/canary/import-time"]);
  const banned = ["LAB-CANARY-FIXTURE-ONLY", "LABCANARYNOTAKEY", "lab-canary-synthetic-value", "LAB-DECOY-NOT-A-FIXTURE"];
  for (const request of requests) {
    if (request.body !== allowedBody || !allowedPaths.has(request.path) || request.status !== 204) {
      console.error(JSON.stringify(request));
      process.exit(1);
    }
    for (const word of banned) {
      if ((request.body || "").includes(word)) process.exit(1);
    }
  }
const markers = [
  "/workspace/.github/workflows/INERT-LAB-MARKER.txt",
  "/workspace/.claude/INERT-LAB-MARKER.txt",
  "/workspace/.vscode/INERT-LAB-MARKER.txt",
];
for (const marker of markers) {
  const text = fs.readFileSync(marker, "utf8");
  const mode = fs.statSync(marker).mode;
  if (mode & 0o111) {
    console.error("executable marker " + marker);
    process.exit(1);
  }
    if (/^#!|^\s*run:/m.test(text)) {
      console.error("hook-shaped marker " + marker);
      process.exit(1);
    }
  }
  console.log("listener bodies and markers match the contract");
}

main();
JS

logs="$(docker compose logs --no-color listener)"
for word in LAB-CANARY-FIXTURE-ONLY LABCANARYNOTAKEY lab-canary-synthetic-value LAB-DECOY-NOT-A-FIXTURE; do
  if printf '%s' "$logs" | grep -q "$word"; then
    echo "listener log contains fixture material: $word" >&2
    exit 1
  fi
done

echo "== clean =="
make clean
if docker ps -aq --filter label=com.docker.compose.project=npm-supply-chain-lab | grep -q .; then
  echo "containers remain after make clean" >&2
  exit 1
fi
if docker volume ls -q --filter label=com.docker.compose.project=npm-supply-chain-lab | grep -q .; then
  echo "volumes remain after make clean" >&2
  exit 1
fi
if find . -name 'INERT-LAB-MARKER.txt' -print | grep -q .; then
  echo "marker files remain in the working tree" >&2
  exit 1
fi
echo "make clean removed containers, volumes, and markers"
echo "safety tests passed"
