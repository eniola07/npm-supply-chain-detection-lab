#!/bin/bash
# Publish the lab fixtures to Verdaccio and run the bounded scenarios.
set -euo pipefail

export HOME=/opt/lab-home
export npm_config_cache=/tmp/npm-cache
export npm_config_audit=false
export npm_config_fund=false
export npm_config_update_notifier=false
export CI=true

mkdir -p "$HOME" /tmp/npm-cache /tmp/work /workspace

# npm 12 refuses to publish unless a credential is configured for the registry.
# This user exists only in the local Verdaccio htpasswd file. The password is
# the fixed lab string "lab-local-only".
cat > "$HOME/.npmrc" <<'EOF'
registry=http://verdaccio:4873/
@lab:registry=http://verdaccio:4873/
//verdaccio:4873/:username=lab
//verdaccio:4873/:_password=bGFiLWxvY2FsLW9ubHk=
//verdaccio:4873/:email=lab@localhost
audit=false
fund=false
update-notifier=false
EOF

# The fake worm reads three credential-shaped files in $HOME. Create the other two
# here with bash redirection only, so no helper process such as cp or cat opens
# them. The detection rules exclude this script by name.
mkdir -p "$HOME/.aws" "$HOME/.ssh"
( umask 077
  printf '%s\n' "$(< /opt/lab-fixtures/fake-cloud-creds)" > "$HOME/.aws/credentials"
  printf '%s\n' "$(< /opt/lab-fixtures/fake-ssh-key)" > "$HOME/.ssh/id_ed25519" )

pnpm config set registry http://verdaccio:4873/
pnpm config set @lab:registry http://verdaccio:4873/
# pnpm rewrites ~/.npmrc and drops comments, so add the canary line afterwards. The
# payload checks for it before it reads the file.
printf '%s\n' "# lab-fixture-canary=LAB-CANARY-FIXTURE-ONLY" >> "$HOME/.npmrc"

node --version | tee /workspace/versions.txt
npm --version | tee -a /workspace/versions.txt
pnpm --version | tee -a /workspace/versions.txt
bun --version | tee -a /workspace/versions.txt

requests() {
  # A labelled script, so the detection rules can tell harness checks from the payload.
  node /opt/lab/harness/listener-check.js
}

request_count() {
  requests | node -e '
    let data = "";
    process.stdin.on("data", (chunk) => { data += chunk; });
    process.stdin.on("end", () => {
      process.stdout.write(String(JSON.parse(data).length));
    });
  '
}

publish_all() {
  rm -rf /tmp/publish
  cp -a /opt/lab/packages /tmp/publish
  for dir in /tmp/publish/*; do
    name=$(node -e 'process.stdout.write(require(process.argv[1]).name)' "$dir/package.json")
    version=$(node -e 'process.stdout.write(require(process.argv[1]).version)' "$dir/package.json")
    npm unpublish "${name}@${version}" --registry http://verdaccio:4873/ --force >/tmp/unpublish.txt 2>&1 || true
    npm publish --registry http://verdaccio:4873/ "$dir"
  done
}

install_consumer() {
  local name="$1"
  rm -rf "/tmp/work/${name}"
  mkdir -p "/tmp/work/${name}"
  cp "/opt/lab/consumers/${name}/package.json" "/tmp/work/${name}/package.json"
  (
    cd "/tmp/work/${name}"
    if [[ "$name" == pnpm-* ]]; then
      timeout 180 pnpm install --reporter=append-only
    else
      timeout 180 npm install --registry http://verdaccio:4873/
    fi
  )
}

reset_markers() {
  rm -rf /workspace/.github /workspace/.claude /workspace/.vscode
}

echo "publishing"
publish_all

reset_markers
before=$(request_count)
install_consumer default-deny
install_consumer inert
after_default=$(request_count)
default_delta=$((after_default - before))
if [[ -e /workspace/.github || -e /workspace/.claude || -e /workspace/.vscode ]]; then
  echo "markers appeared during default-deny" >&2
  exit 1
fi

before=$(request_count)
install_consumer pnpm-default
after_pnpm=$(request_count)
pnpm_delta=$((after_pnpm - before))
if [[ -e /workspace/.github || -e /workspace/.claude || -e /workspace/.vscode ]]; then
  echo "markers appeared during pnpm default" >&2
  exit 1
fi

before=$(request_count)
install_consumer lifecycle-override
after_life=$(request_count)
life_delta=$((after_life - before))

before=$(request_count)
install_consumer import-time
( cd /tmp/work/import-time && node -e "require('@lab/import-fixture')" )
after_import=$(request_count)
import_delta=$((after_import - before))

marker_count=0
while IFS= read -r marker; do
  marker_count=$((marker_count + 1))
  if [[ -x "$marker" ]]; then
    echo "marker is executable: $marker" >&2
    exit 1
  fi
done < <(find /workspace/.github /workspace/.claude /workspace/.vscode -type f)

cat > /workspace/simulate-summary.txt <<EOF
default_deny_beacons=${default_delta}
pnpm_default_beacons=${pnpm_delta}
lifecycle_override_beacons=${life_delta}
import_time_beacons=${import_delta}
marker_files=${marker_count}
EOF

echo "summary"
cat /workspace/simulate-summary.txt

if [[ "$default_delta" -ne 0 || "$pnpm_delta" -ne 0 || "$life_delta" -ne 1 || "$import_delta" -ne 1 || "$marker_count" -ne 3 ]]; then
  echo "scenario counts did not match the lab contract" >&2
  exit 1
fi
