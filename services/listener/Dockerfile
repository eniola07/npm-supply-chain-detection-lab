FROM node:22.23.4-bookworm-slim

RUN groupadd --gid 10001 lab \
 && useradd --uid 10001 --gid 10001 --home-dir /opt/lab-home --shell /usr/sbin/nologin lab

COPY server.js /opt/lab/server.js
USER 10001:10001
EXPOSE 8080
CMD ["node", "/opt/lab/server.js"]
