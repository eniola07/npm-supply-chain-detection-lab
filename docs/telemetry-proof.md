# Telemetry proof checklist

This is a checklist for a later run. It is not a result. `make test` does not start Elasticsearch, Kibana, or Elastic Agent, and it does not prove that any field below is present.

The demo path for a machine with about 2 GB of Docker VM memory is Fleet enrollment. It does not start the `stack` profile. Local Elasticsearch is capped at 2560 MB and Kibana at 1536 MB, so those two containers do not fit that VM. Install the Auditd Manager integration on the agent policy in Elastic Cloud before judging fields. A Fleet agent ships the events that policy asks for. The integration assets in the cluster are what map them onto ECS. Elastic Defend is optional and is not enabled by this repository. If you enable it later, repeat the same field list on `logs-endpoint.events.*`.

## What to run

On the Mac, from this repository:

```bash
cp .env.example .env
# Edit .env. Set FLEET_URL and FLEET_ENROLLMENT_TOKEN. Do not commit .env.
make telemetry-up
make telemetry-check
```

`make telemetry-up` builds the lab image and starts Verdaccio, the listener, `dev-1`, `dev-2`, `ci-runner`, and one Elastic Agent. `make telemetry-check` runs the existing simulator once on each of those three hosts, in that order. The CI runner then appends `/workspace/ci-job.ndjson`. The agent sees that file read-only at `/var/log/lab/ci-job.ndjson`.

Create the agent policy before enrolling. Add Auditd Manager with the rules below, and a custom log (filestream) whose path is the file `/var/log/lab/ci-job.ndjson` and not the whole `/var/log/lab` directory. That directory is the CI workspace volume. It also holds the simulator summary and the inert marker files. Copy the Fleet Server URL and the enrollment token for that policy into `.env`.

Set the integration socket type to `unicast`. The M1 policy did not deliver events on `multicast`. `arch=b64` is the audit name for both x86_64 and arm64. `exit_group` stays with `execve` because session metadata uses it. It is not a file rule. `openat` is limited to credential paths:

```text
-a always,exit -F arch=b64 -S execve,execveat -k lab_exec
-a always,exit -F arch=b64 -S exit_group -k lab_exec
-a always,exit -F arch=b64 -S connect -k lab_connect
-a always,exit -F arch=b64 -S openat,openat2 -F path=/opt/lab-home/.npmrc -k lab_cred
-a always,exit -F arch=b64 -S openat,openat2 -F dir=/opt/lab-home/.ssh -k lab_cred
-a always,exit -F arch=b64 -S openat,openat2 -F path=/opt/lab-home/.aws/credentials -k lab_cred
-a always,exit -F arch=b64 -S openat,openat2 -F path=/opt/lab-home/.git-credentials -k lab_cred
-a always,exit -F arch=b64 -S openat,openat2 -F path=/opt/lab-home/.env -k lab_cred
-a always,exit -F arch=b64 -S openat,openat2 -F dir=/opt/lab-home/.config/gh -k lab_cred
-a always,exit -F arch=b64 -S openat,openat2 -F path=/root/.npmrc -k lab_cred
-a always,exit -F arch=b64 -S openat,openat2 -F dir=/root/.ssh -k lab_cred
-a always,exit -F arch=b64 -S openat,openat2 -F path=/root/.aws/credentials -k lab_cred
-a always,exit -F arch=b64 -S openat,openat2 -F path=/root/.git-credentials -k lab_cred
-a always,exit -F arch=b64 -S openat,openat2 -F path=/root/.env -k lab_cred
-a always,exit -F arch=b64 -S openat,openat2 -F dir=/root/.config/gh -k lab_cred
-a always,exit -F arch=b64 -S openat,openat2 -F path=/workspace/.env -k lab_cred
```

The same block is in `services/telemetry/elastic-agent.yml.tpl`. Fleet does not read that file. Paste the block into the Auditd Manager integration on policy `npm-lab`, save, and deploy. Then, on the Mac:

```bash
docker compose --profile telemetry restart elastic-agent
docker compose --profile telemetry logs --tail 80 elastic-agent
```

Saving the integration bumps the policy revision. The restart makes this agent load it instead of waiting for the next check-in. Do not put the enrollment token in the command line.

Audit `path` and `dir` filters are resolved from the agent's mount namespace. The lab hosts keep those files under `/opt/lab-home`, which is not that namespace. If `event.action: executed` continues and `event.action: opened-file` stops, remove the `openat` lines and use one syscall rule again:

```text
-a always,exit -F arch=b64 -S openat,openat2 -k lab_open
```

Then drop non-credential file events in the integration's processors, before they are indexed:

```yaml
- drop_event:
    when:
      and:
        - equals.event.action: opened-file
        - not:
            or:
              - contains.file.path: ".npmrc"
              - contains.file.path: "/.ssh"
              - contains.file.path: "/.aws/credentials"
              - contains.file.path: ".git-credentials"
              - contains.file.path: "/.env"
              - contains.file.path: "/.config/gh"
```

That condition uses `file.path`, which the M1 run already filled. The lab home inside each host is `/opt/lab-home`. The harness does not open a real home directory.

## M1 run, 2026-11-28

Recorded from Eniola's Mac. Apple Silicon M1, LinuxKit kernel 6.10, Elastic Agent 9.5.7, Fleet policy `npm-lab` revision 4. This repository did not re-run that collection.

Telemetry works after Auditd Manager `socket_type` was changed from `multicast` to `unicast` in Fleet. In 15 minutes, `logs-auditd_manager.auditd-*` held 81,600 events. About 70 percent were `opened-file` events on shared libraries. Health checks added more: the listener's `node` HTTP get to `127.0.0.1:8080` and Verdaccio's busybox wget to `127.0.0.1:4873`, about every 2 seconds. Those intervals are now 30 seconds, with a 2 second start interval so `make telemetry-up` can still become healthy quickly.

`container.name` and `container.id` were filled for `npm-lab-dev-1`, `npm-lab-dev-2`, and `npm-lab-ci-runner`, and empty on many other events. `process.executable`, `process.args`, `process.entity_id`, `process.parent.pid`, `file.path`, and `destination.ip` were present. `host.name` was the agent container id `f4dc6adef0b7` on every event. `lab.ci_job` had 5 documents, and `consumer`, `package.name`, `package.version`, `repo`, and `commit` parsed.

An earlier failed start was a full Docker VM disk, not a fault in this repository.

These rules in `detections/rules.ndjson` are written against those fields. A later hour on Fleet revision 5, with the fallback `openat` rule, the `drop_event` processor, and the six rules enabled, produced 295 alerts, all with `host.name` `f4dc6adef0b7`: nonregistry-connect 81 (dev-1 25, dev-2 25, ci-runner 31), credential-read 80, IOC package-name 61 (44 with an empty `container.name`), ci-token-file 43, IOC marker/beacon 30 (10 per host), spawn-shell 0. Auditd actions in that window were about 1.16k `executed`, 1.04k `end`, 1.06k with a null action, 366 `connected-to`, and 129 `opened-file`. The `drop_event` processor is what cut file volume. One ci-token-file sample was `node /usr/local/bin/npm install` opening `.npmrc`, which is npm itself. Version 2 of the rules is the tune for that sample. `process.parent.executable` and `process.parent.name` were not in the reported auditd fields.

A later single run on the same M1 and Docker Desktop, T0 01:18:59Z on 28 Nov 2026, used those version 2 rules. `make telemetry-check` printed the simulator summary once per host. 14 alerts: marker/beacon 1 per host, credential-read 1 per host, connect 1 per host, EQL shell sequence 3 on dev-1 only, package-name IOC 1 on ci-runner only, and ci-token-file 1 on ci-runner. The same counts are in `detections/README.md`. The shell sequence is unexplained by any dev-1-only branch in the simulator. The three hosts run one script, the beacon starts bun, and `max_signals: 3` can be filled by dev-1 because that host runs first. The payloads were not inspected.

`SINCE=2026-11-28T01:18:59Z make correlate-now` on that Mac, with n8n 2.49.8, printed one incident. Hosts were ci-runner, dev-1, and dev-2. Six rules fired, 14 open alerts. `first_seen` was 2026-11-28T01:22:11.702Z and `last_seen` was 2026-11-28T01:23:17.101Z. Evidence was destination `172.28.200.11` and package `@lab/import-fixture`. This repository did not re-run that command.

Memory caps on `make telemetry-up`, as ceilings rather than a measurement from an M1:

| Container | Cap |
| --- | --- |
| verdaccio | 192 MB |
| listener | 128 MB |
| dev-1, dev-2, ci-runner | 256 MB each |
| elastic-agent | 768 MB |

The caps add up to about 1.8 GB. The Docker Desktop Linux VM also needs memory of its own. One workload on another machine peaked near 35 MB during `make simulate` (`docs/measurements.md`). The three hosts use that same image. They are not all running the simulator at once. The agent's resident size has not been measured. If the agent is killed, the record of this demo says so. Do not start the `stack` profile on this machine.

`make telemetry-check` does not wait until Fleet reports the agent healthy. If the agent log is still enrolling, the simulator can finish before any audit event is shipped.

## One agent, and what this machine could not show

The simplest collector that can attribute a process to a container is one Elastic Agent in the VM's initial PID namespace, not one agent inside each lab host. Audit is a kernel facility. The kernel allows the audit control socket from the initial PID namespace, and there is one stream of events for the whole VM. The agent container is privileged, `pid: host`, and `cgroup: host`, and it mounts the Docker socket read-only. Those settings stay on the `telemetry` profile. `dev-1`, `dev-2`, and `ci-runner` stay unprivileged, on the internal simulation network, with no host home directory and no Docker socket.

Per-container attribution is not a separate `host.id`. `host.id` is the Linux VM, shared by every container. The split is `container.id` and `container.name`, filled if `add_docker_metadata` can read `/proc/<pid>/cgroup` and the Docker socket. On 2026-11-28, on this development machine (Linux 6.12.113+, x86_64, not a Mac), a `pid: host` container could see a sibling container's cgroup path in the form `0::/../<64 hex characters>`, and that hex string was the sibling's container id. The same machine rejected audit control: `auditctl -s` returned `Operation not permitted` from a privileged `pid: host` container, and an `AUDIT_GET` on the audit netlink socket from the workspace also returned `EPERM`. No audit event was collected here. This machine is nested, so that refusal is not evidence about Docker Desktop.

A public report from 2026-10-02 says a Docker Desktop kernel identifying itself as `7.0.14-linuxkit` was built with `CONFIG_AUDIT=y` and `CONFIG_AUDITSYSCALL=y`, and that opening the audit netlink socket succeeded there. The report is https://github.com/orbstack/orbstack/issues/2724. The M1 run above is the measurement for kernel 6.10. It is not a measurement for every Desktop build.

Gaps that remain after that run:

- `container.id` and `container.name` are empty on many events. When they are empty, the event is not attributed to `dev-1`, `dev-2`, or `ci-runner`.
- `host.name` is the agent container, one value for the whole VM. It does not name the lab host.
- The Mac user's `~/.npmrc`, `~/.ssh`, and cloud credentials are not inside the Linux VM unless something bind-mounts them. The lab hosts do not.
- The unfiltered `openat` rule indexed shared-library opens. The narrowed rules above are not yet what produced the 81,600 events.
- The CI job log is a JSON line written by `services/workload/ci-job.sh`. The five `lab.ci_job` documents are that record. They are not a detection.
- arm64 images are published for the pinned Node, Verdaccio, and Elastic Agent tags, and the Dockerfile picks the bun archive from `dpkg --print-architecture`. The safety run that exists was x86_64. It does not prove the M1 path.
- The standalone policy in `services/telemetry/elastic-agent.yml.tpl` is still available when `FLEET_URL` is empty. `make telemetry-up` does not use that path. It requires `FLEET_URL` and `FLEET_ENROLLMENT_TOKEN`.

The standalone policy uses the `audit/auditd` input, `socket_type: unicast`, `failure_mode: silent`, and the syscall rules above. Session metadata is enabled because that is the Auditd Manager setting aimed at `process.entity_id`. The Fleet policy `npm-lab` needs the same socket type and the same rules. The M1 run already showed that unicast delivers events.

Primary data stream to open in Kibana Discover:

```text
logs-auditd_manager.auditd-*
```

The seven fields are not expected on a single event. Confirm each one on the event type that should carry it. A missing field is a gap to write down, not a pass.

| Field | Where to look | Discover query |
| --- | --- | --- |
| `event.category` | process, file, and network events | `event.category:(process or file or network)` |
| `process.entity_id` | process events for `bun` and its parent | `event.category:process and process.name:bun and process.entity_id:*` |
| `process.parent.entity_id` | the same process events | `event.category:process and process.name:bun and process.parent.entity_id:* and host.id:*` |
| `host.id` | the same process events | `event.category:process and process.name:bun and host.id:*` |
| `container.id` | the same process events, after `add_docker_metadata` | `event.category:process and process.name:bun and container.id:*` |
| `file.path` | file events from the `openat` audit rule | `event.category:file and file.path:* and process.entity_id:* and host.id:*` |
| `destination.ip` | network events from the `connect` audit rule | `event.category:network and destination.ip:* and process.entity_id:* and host.id:*` |

Record, for each query, the time range, the hit count, and one event's `_index` and `_id`. Then answer these separately:

1. Does a `bun` process event have both `process.entity_id` and `process.parent.entity_id`?
2. Does that event have `host.id`?
3. Does that event have `container.id`? The agent policy adds `add_docker_metadata` and mounts the Docker socket on the **collector only**. If `container.id` is empty, say so.
4. Is there a file event whose `file.path` is one of the fixture or marker paths, and whose `process.entity_id` matches the `bun` process?
5. Is there a network event with `destination.ip` for the listener, tied by `process.entity_id`? If the address exists only under a raw `auditd.data` field, the ingest pipeline did not map it. That is a gap.

Do not turn a simulator string into the query. Package names, `LAB-BEACON-CONSTANT`, and `INERT-LAB-MARKER.txt` are ground truth for the person running the checklist. They are not detection logic. The queries above use process name, event category, and the ECS fields only.

Suggested order on the 2 GB machine:

1. Create the Fleet policy, then `make telemetry-up`. Wait until the agent log says it is enrolled. Do not commit the token.
2. Run `make telemetry-check`.
3. Run the seven queries in Discover. Also look for `container.name` of `npm-lab-dev-1`, `npm-lab-dev-2`, and `npm-lab-ci-runner` on the process events, and for one `ci.job` line per installed `@lab` package.
4. Write the hit counts next to this checklist in the lab notes for that run. Do not commit an API key or an enrollment token with those notes.
