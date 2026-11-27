#!/bin/sh
# Render a standalone Elastic Agent policy and run the agent.
# The API key is written to the policy file and is not printed.
set -eu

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

if [ -x /usr/share/elastic-agent/elastic-agent ]; then
  bin=/usr/share/elastic-agent/elastic-agent
elif [ -x /usr/bin/elastic-agent ]; then
  bin=/usr/bin/elastic-agent
else
  echo "elastic-agent binary was not found in the image" >&2
  exit 1
fi

exec "$bin" run -e -c "$rendered"
