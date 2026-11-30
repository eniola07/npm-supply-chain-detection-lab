FROM node:22.23.4-bookworm-slim

ARG NPM_VERSION=12.2.3
ARG PNPM_VERSION=10.34.9
ARG BUN_VERSION=1.4.5

RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates curl unzip strace \
 && npm install -g "npm@${NPM_VERSION}" "pnpm@${PNPM_VERSION}" \
 && arch="$(dpkg --print-architecture)" \
 && case "$arch" in \
      amd64) bun_arch=x64 ;; \
      arm64) bun_arch=aarch64 ;; \
      *) echo "unsupported architecture: $arch" >&2; exit 1 ;; \
    esac \
 && curl -fsSL "https://github.com/oven-sh/bun/releases/download/bun-v${BUN_VERSION}/bun-linux-${bun_arch}.zip" -o /tmp/bun.zip \
 && unzip -q /tmp/bun.zip -d /tmp/bun \
 && mv "/tmp/bun/bun-linux-${bun_arch}/bun" /usr/local/bin/bun \
 && chmod 0755 /usr/local/bin/bun \
 && rm -rf /tmp/bun /tmp/bun.zip \
 && apt-get purge -y curl unzip \
 && apt-get autoremove -y \
 && rm -rf /var/lib/apt/lists/* \
 && groupadd --gid 10001 lab \
 && useradd --uid 10001 --gid 10001 --home-dir /opt/lab-home --create-home --shell /usr/sbin/nologin lab

COPY beacon.js fs-audit.js simulate.sh ci-job.sh /opt/lab/
COPY fixtures/fake.npmrc fixtures/fake-cloud-creds fixtures/fake-ssh-key /opt/lab-fixtures/
COPY fixtures/DO-NOT-READ.txt /opt/lab-decoy/DO-NOT-READ.txt
COPY harness/ /opt/lab/harness/
COPY packages/ /opt/lab/packages/
COPY consumers/ /opt/lab/consumers/

RUN chmod 0755 /opt/lab/simulate.sh /opt/lab/ci-job.sh /usr/local/bin/bun \
 && chmod 0644 /opt/lab/beacon.js /opt/lab/fs-audit.js \
 && find /opt/lab /opt/lab-fixtures /opt/lab-decoy -type d -exec chmod 0755 {} \; \
 && find /opt/lab /opt/lab-fixtures /opt/lab-decoy -type f -exec chmod 0644 {} \; \
 && chmod 0755 /opt/lab/simulate.sh /opt/lab/ci-job.sh \
 && mkdir -p /workspace \
 && chown 10001:10001 /workspace

USER 10001:10001
ENV HOME=/opt/lab-home \
    npm_config_cache=/tmp/npm-cache \
    NPM_CONFIG_UPDATE_NOTIFIER=false \
    NPM_CONFIG_AUDIT=false \
    NPM_CONFIG_FUND=false \
    CI=true \
    LAB_LISTENER_URL=http://listener:8080
WORKDIR /workspace
CMD ["sleep", "infinity"]
