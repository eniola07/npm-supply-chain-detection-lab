# Group lab alerts into one incident

`npm-lab-incident.json` is one n8n workflow. It reads open alerts tagged `npm-lab` and emits one incident. Alerts that share a container, a package name, or a non-loopback destination IP are joined. `127.0.0.0/8` and `::1` are not evidence. Optional `SINCE` replaces the default `now-30m` lower bound. This does not score an incident.

A 30 minute poll on 28 Nov 2026, before this grouping change, returned 265 alerts and 7 groups, including Docker DNS `127.0.0.11` (54) and the previous Verdaccio address `172.24.0.2` (30). The beacon address `172.28.200.11` was one group of 3 alerts across all three hosts.

## Start n8n

`make correlation-up` starts only the `correlation` profile. The image is `n8nio/n8n:2.49.8`. A 256 MB cap with a 192 MB Node heap was killed on start on the M1. The cap is 640 MB and the heap is 512 MB. That process used about 420 MB on the Mac. The UI is on `127.0.0.1:5678`. Copy `.env.example` to `.env` and set:

- `ELASTIC_URL`, the Elasticsearch endpoint, such as `https://your-deployment.es.example:443`
- `ELASTIC_API_KEY`, the encoded Elasticsearch API key

The key needs one index privilege: `read` on `.alerts-security.alerts-*`. It does not need write, cluster, or Kibana privileges. Create it with a role descriptor limited to that index pattern. Do not commit `.env`.

```bash
cp .env.example .env
make correlation-up
```

Run one poll from the shell. `SINCE` is optional.

```bash
make correlate-now
SINCE=2026-11-28T01:18:59Z make correlate-now
```

`correlate-now` imports `correlation/npm-lab-incident.json` and runs `n8n execute --id=npmLabIncident --rawOutput` inside the container with `N8N_RUNNERS_BROKER_PORT=5690` and `N8N_PORT=5699`. It prints the **Group into incidents** item.

## Import in the UI

1. Open `http://127.0.0.1:5678`.
2. Import `correlation/npm-lab-incident.json`.
3. **Run now** is a manual trigger for `n8n execute`. **Every 5 minutes** stays connected to the same poll.
4. The HTTP node calls `$env.ELASTIC_URL` and sends `Authorization: ApiKey` from `$env.ELASTIC_API_KEY`. Do not paste the key into the workflow.
5. Save and activate.

The container sets `N8N_BLOCK_ENV_ACCESS_IN_NODE=false` so that node can read those variables. The last node is the one incident. Add a notification node after it if you want one.
