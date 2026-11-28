#!/bin/sh
# Fleet enrollment when FLEET_URL is set. Otherwise render the standalone policy.
# Secrets are not printed.
set -eu

if [ -x /usr/share/elastic-agent/elastic-agent ]; then
  bin=/usr/share/elastic-agent/elastic-agent
elif [ -x /usr/bin/elastic-agent ]; then
  bin=/usr/bin/elastic-agent
else
  echo "elastic-agent binary was not found in the image" >&2
  exit 1
fi

if [ -n "${FLEET_URL:-}" ]; then
  token="${FLEET_ENROLLMENT_TOKEN:-}"
  if [ -z "$token" ]; then
    echo "FLEET_ENROLLMENT_TOKEN is required when FLEET_URL is set" >&2
    exit 1
  fi
  case "$FLEET_URL" in
    https://*|http://*) ;;
    *)
      echo "FLEET_URL must be an http or https URL" >&2
      exit 1
      ;;
  esac
  case "$token" in
    *[!A-Za-z0-9._~+/=-]*)
      echo "FLEET_ENROLLMENT_TOKEN has characters this lab will not pass to the agent" >&2
      exit 1
      ;;
  esac
  if [ "${ENABLE_ELASTIC_DEFEND:-false}" = "true" ]; then
    echo "Elastic Defend is optional and is not enabled in this milestone" >&2
  fi
  export FLEET_ENROLL=1
  export STATE_PATH="${STATE_PATH:-/usr/share/elastic-agent/state}"
  echo "enrolling elastic-agent with Fleet at ${FLEET_URL}"
  exec "$bin" container
fi

mode="${ELASTIC_SHIP_MODE:-local}"
hosts="${ELASTICSEARCH_HOSTS:-}"
key="${ELASTICSEARCH_API_KEY:-}"

if [ "$mode" != "local" ] && [ "$mode" != "cloud" ]; then
  echo "ELASTIC_SHIP_MODE must be local or cloud" >&2
  exit 1
fi

if [ -z "$hosts" ]; then
  echo "ELASTICSEARCH_HOSTS is required" >&2
  exit 1
fi

case "$hosts" in
  *[!a-zA-Z0-9:/._-]*)
    echo "ELASTICSEARCH_HOSTS has characters this lab will not place in the policy" >&2
    exit 1
    ;;
esac

if [ "$mode" = "cloud" ] && [ -z "$key" ]; then
  echo "cloud mode requires ELASTICSEARCH_API_KEY" >&2
  exit 1
fi

if [ -n "$key" ]; then
  case "$key" in
    *\"*|*\\*|*" "*|*"
"*)
      echo "ELASTICSEARCH_API_KEY has characters this lab will not place in the policy" >&2
      exit 1
      ;;
  esac
fi

if [ "${ENABLE_ELASTIC_DEFEND:-false}" = "true" ]; then
  echo "Elastic Defend is optional and is not enabled in this milestone" >&2
fi

template=/policy/elastic-agent.yml.tpl
rendered=/tmp/elastic-agent.yml
sed "s#__ELASTICSEARCH_HOSTS__#${hosts}#" "$template" > "$rendered"

if [ -n "$key" ]; then
  printf '    api_key: "%s"\n' "$key" >> "$rendered"
fi

chmod 0600 "$rendered"
exec "$bin" run -e -c "$rendered"
