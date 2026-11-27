# Telemetry proof checklist

This is a checklist for a later run. It is not a result. `make test` does not start Elasticsearch, Kibana, or Elastic Agent, and it does not prove that any field below is present.

Run it against either deployment mode in the README: local Elastic (`stack` plus `telemetry` profiles) or an Elastic Cloud trial with the local workload and the `telemetry` profile. Install the Auditd Manager integration assets in that cluster before judging fields. A standalone agent ships events; the assets are what map them onto ECS. Elastic Defend is optional and is not enabled by this repository. If you enable it later, repeat the same field list on `logs-endpoint.events.*`.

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

The agent policy that produces this stream is `services/telemetry/elastic-agent.yml.tpl`. It uses the `audit/auditd` input, multicast socket type, `failure_mode: silent`, and syscall rules for `execve`, `connect`, and `openat`. Session metadata is enabled because that is the Auditd Manager setting aimed at `process.entity_id`. Whether this containerised agent actually receives audit records on a given kernel is part of what this checklist is for.

Suggested order, once a stack is available:

1. Start the workload with `make up` and run `make simulate`.
2. Start the agent in `local` or `cloud` mode, as the README describes, and wait until its log says it is publishing.
3. Run the seven queries in Discover.
4. Write the hit counts next to this checklist in the lab notes for that run. Do not commit an API key with those notes.
