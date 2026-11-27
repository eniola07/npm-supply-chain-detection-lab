#!/usr/bin/env bash
# Open one untrusted checkout in a disposable container, then remove it.
# Procedure only. Not a scanner and not a detection. See README.md.
set -euo pipefail

usage() {
  cat <<'EOF' >&2
usage: scripts/sandbox-untrusted-repo.sh [--copy] [--network] <repo-dir> [-- command...]

  Mount <repo-dir> read-only at /src. --copy copies it to a tmpfs at /work.
  Network is none unless --network selects the default bridge (not host).
  The container is removed on exit. The host home directory, ~/.npmrc,
  ~/.ssh, and cloud credentials are not mounted.
EOF
  exit 2
}

refuse_host_credentials() {
  local path="$1"
  local home=""
  if [[ -n "${HOME:-}" && -d "$HOME" ]]; then
    home="$(cd "$HOME" && pwd -P)"
  fi
  if [[ -z "$path" || "$path" == "/" ]]; then
    echo "refusing to mount ${path:-<empty>}" >&2
    exit 1
  fi
  if [[ -n "$home" && "$path" == "$home" ]]; then
    echo "refusing to mount the host home directory" >&2
    exit 1
  fi
  if [[ -n "$home" ]]; then
    case "$path" in
      "$home"/.ssh|"$home"/.ssh/*|\
      "$home"/.aws|"$home"/.aws/*|\
      "$home"/.kube|"$home"/.kube/*|\
      "$home"/.config/gcloud|"$home"/.config/gcloud/*|\
      "$home"/.config/gh|"$home"/.config/gh/*|\
      "$home"/.npm|"$home"/.npm/*)
        echo "refusing to mount a credential directory" >&2
        exit 1
        ;;
    esac
  fi
}

if [[ $# -lt 1 ]]; then
  usage
fi

network="none"
copy=0
repo=""
cmd=()

while [[ $# -gt 0 ]]; do
  case "$1" in
    --network)
      network="bridge"
      shift
      ;;
    --copy)
      copy=1
      shift
      ;;
    -h|--help)
      usage
      ;;
    --)
      shift
      cmd=("$@")
      break
      ;;
    -*)
      echo "unknown option: $1" >&2
      usage
      ;;
    *)
      if [[ -n "$repo" ]]; then
        echo "unexpected argument: $1" >&2
        usage
      fi
      repo="$1"
      shift
      ;;
  esac
done

if [[ -z "$repo" || ! -d "$repo" ]]; then
  echo "not a directory: ${repo:-<missing>}" >&2
  usage
fi

if ! command -v docker >/dev/null 2>&1; then
  echo "docker is not on PATH" >&2
  exit 1
fi

repo="$(cd "$repo" && pwd -P)"
refuse_host_credentials "$repo"

if [[ ${#cmd[@]} -eq 0 ]]; then
  cmd=(bash)
fi

image="node:22.23.4-bookworm-slim"
args=(
  run
  --rm
  --network "$network"
  --cap-drop ALL
  --security-opt no-new-privileges:true
  --pids-limit 256
  --memory 1g
  --read-only
  --tmpfs "/tmp:rw,nosuid,nodev,mode=1777,size=512m"
  --tmpfs "/home/sandbox:rw,nosuid,nodev,uid=10001,gid=10001,mode=700,size=32m"
  --tmpfs "/work:rw,nosuid,nodev,uid=10001,gid=10001,mode=755,size=1g"
  --user 10001:10001
  --env HOME=/home/sandbox
  --env npm_config_cache=/tmp/npm-cache
  --env npm_config_ignore_scripts=true
  --env NPM_CONFIG_UPDATE_NOTIFIER=false
  --mount "type=bind,src=${repo},dst=/src,readonly"
)

if [[ -t 0 && -t 1 ]]; then
  args+=(--interactive --tty)
fi

if [[ "$copy" -eq 1 ]]; then
  # bash -c is required so the copy happens in the same container as the command.
  # The non-copy path leaves the image entrypoint in place, which execs the command.
  docker "${args[@]}" --workdir /work --entrypoint bash "$image" \
    -c 'cp -R --no-preserve=ownership /src/. /work/ && cd /work && exec "$@"' \
    bash "${cmd[@]}"
else
  docker "${args[@]}" --workdir /src "$image" "${cmd[@]}"
fi
