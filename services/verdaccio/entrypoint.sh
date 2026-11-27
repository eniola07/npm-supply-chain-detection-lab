#!/bin/sh
# Seed the local registry user, then start Verdaccio.
# The password is the lab fixture "lab-local-only", not a credential for any other system.
set -eu
cp /verdaccio/conf/lab-htpasswd /verdaccio/storage/htpasswd
chmod 644 /verdaccio/storage/htpasswd
exec /opt/verdaccio/docker-bin/uid_entrypoint \
  verdaccio --config /verdaccio/conf/config.yaml --listen http://0.0.0.0:4873
