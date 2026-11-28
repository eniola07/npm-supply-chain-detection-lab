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

```text
-a always,exit -F arch=b64 -S execve,execveat -k lab_exec
-a always,exit -F arch=b64 -S exit_group -k lab_exec
-a always,exit -F arch=b64 -S connect -k lab_connect
-a always,exit -F arch=b64 -S openat,openat2 -k lab_open
```

`arch=b64` is the audit name for both x86_64 and arm64. The open rule is not limited to a directory. A `dir=` filter was not shown to match paths inside a container mount namespace, so use Discover to keep the file events that matter:

```text
file.path:*npmrc* or file.path:*.ssh* or file.path:*.vscode* or file.path:*.claude* or file.path:*.github/workflows*
```

The lab home inside each host is `/opt/lab-home`, so a `.npmrc` or `.ssh` path opened by the simulator would be under that directory. The marker files are under `/workspace/.vscode`, `/workspace/.claude`, and `/workspace/.github/workflows`. The harness does not open a real home directory.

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

A public report from 2026-10-02 says a Docker Desktop kernel identifying itself as `7.0.14-linuxkit` was built with `CONFIG_AUDIT=y` and `CONFIG_AUDITSYSCALL=y`, and that opening the audit netlink socket succeeded there. The report is https://github.com/orbstack/orbstack/issues/2724. This lab did not repeat that probe, and the report does not say that syscall events or `container.id` were present. It is also not a statement about Docker Desktop 27.4. Whether the owner's M1 VM emits `execve`, `openat`, and `connect` events, and whether those events carry `container.id`, is the checklist below.

Gaps already known, before that run:

- No audit event from this repository has been shipped to Elastic Cloud.
- `container.id` is unverified. If it is empty, the cgroup path above is the field to look for in the raw event, and the gap stands.
- The Mac user's `~/.npmrc`, `~/.ssh`, and cloud credentials are not inside the Linux VM unless something bind-mounts them. The lab hosts do not. An audit rule cannot see files that are not on that VM.
- The open rule records opens generally. It will include ordinary package-manager reads. The Discover filter above is how to look at the sensitive paths. It is not a tuned rule, and its noise level is unmeasured.
- `destination.ip` may remain under a raw audit field until the integration assets map it. That mapping is unmeasured.
- The CI job log is a JSON line written by `services/workload/ci-job.sh` with `dataset`, `host`, `repo`, `commit`, `consumer`, and `package.name` / `package.version`. It is a lab record of what the simulator installed. It is not a detection. It is shipped only if the agent policy collects that one file.
- arm64 images are published for the pinned Node, Verdaccio, and Elastic Agent tags, and the Dockerfile picks the bun archive from `dpkg --print-architecture`. The safety run that exists was x86_64. It does not prove the M1 path.
- The standalone policy in `services/telemetry/elastic-agent.yml.tpl` is still available when `FLEET_URL` is empty. `make telemetry-up` does not use that path. It requires `FLEET_URL` and `FLEET_ENROLLMENT_TOKEN`.

The standalone policy uses the `audit/auditd` input, multicast socket type, `failure_mode: silent`, and the syscall rules above. Session metadata is enabled because that is the Auditd Manager setting aimed at `process.entity_id`. Put the same choices on the Fleet integration. Whether the containerised agent receives audit records on the M1 kernel is part of what this checklist is for.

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
