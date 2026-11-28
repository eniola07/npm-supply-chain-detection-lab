#!/bin/bash
# Run the lab simulator, then write one JSON line per installed @lab package.
# The lines are a CI job record for the demo. They are not a detection rule.
set -euo pipefail

/opt/lab/simulate.sh

repo="${LAB_REPO:-eniola07/npm-supply-chain-detection-lab}"
commit="${LAB_COMMIT:-unknown}"
host="${LAB_HOST:-ci-runner}"
out=/workspace/ci-job.ndjson
: > "$out"

while IFS= read -r -d '' manifest; do
  consumer="${manifest#/tmp/work/}"
  consumer="${consumer%%/*}"
  LAB_REPO="$repo" LAB_COMMIT="$commit" LAB_HOST="$host" LAB_CONSUMER="$consumer" \
    node -e '
      const fs = require("fs");
      const pkg = JSON.parse(fs.readFileSync(process.argv[1], "utf8"));
      const line = {
        dataset: "ci.job",
        host: process.env.LAB_HOST,
        repo: process.env.LAB_REPO,
        commit: process.env.LAB_COMMIT,
        consumer: process.env.LAB_CONSUMER,
        package: { name: pkg.name, version: pkg.version }
      };
      process.stdout.write(JSON.stringify(line) + "\n");
    ' "$manifest" | tee -a "$out"
done < <(find /tmp/work -path '*/node_modules/@lab/*/package.json' -print0 | sort -z)

if [ ! -s "$out" ]; then
  echo "ci job log is empty" >&2
  exit 1
fi
