# Group lab alerts into one incident

`npm-lab-incident.json` is one n8n workflow. It reads open alerts tagged `npm-lab` and emits one incident. Alerts that share a container, a package name, or a non-loopback destination IP are joined. `127.0.0.0/8` and `::1` are not evidence. Optional `SINCE` replaces the default `now-30m` lower bound. Building-block alerts (the per-event children of an EQL sequence alert) are left out, because Kibana hides them. Times in the report are the event time (`kibana.alert.original_time`), not the alert creation time. This does not score an incident.

`npm-lab-incident.json` ends in a template report (**Build incident report**, then an HTML node). It needs no model. `npm-lab-incident.ai.json` is the same workflow with an optional AI drafting step, described below.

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

## Optional: AI-drafted incident report with a local model

`npm-lab-incident.ai.json` replaces the template report with a Tier 1 SOC analyst step. This is optional. The template workflow above does not need it.

After **Group into incidents**, the workflow:

1. **Pull raw auditd events** reads `logs-auditd_manager.auditd-*` for the incident's workloads and time window, limited to shell and `bun` execs, credential-file opens, package-directory execs and non-loopback connects.
2. **Summarise alerts and events** folds repeats and keeps at most 60 event lines with key fields only. It also writes a per-workload fact list. Normal npm and pnpm activity is marked, and lab scaffolding is dropped.
3. **Tier 1 SOC analyst** (Basic LLM Chain, temperature 0.1) writes the report from only that data. Anything not in the data is reported as "not observed".
4. **Ollama Chat Model** supplies the model. Model: `qwen2.5:3b`. It fits on an 8 GB machine next to the lab, but a 3B model can still make mistakes. Check its report against the alert list.
5. **Markdown to HTML** and **AI incident report (HTML)** render the result.

To run it:

```bash
brew install ollama            # or see https://ollama.com/download
ollama serve &                 # listens on 127.0.0.1:11434
ollama pull qwen2.5:3b
```

In n8n, create an **Ollama** credential named `Ollama (local)` with Base URL `http://host.docker.internal:11434` (the n8n container reaches the host through that name), then import `correlation/npm-lab-incident.ai.json` and select the credential on the **Ollama Chat Model** node. The exported file references the credential by name only and holds no secret. To point at another Ollama host, set the Base URL to `={{ $env.OLLAMA_BASE_URL || 'http://host.docker.internal:11434' }}` and add `OLLAMA_BASE_URL` to the n8n container environment.

The Elastic API key also needs `read` and `view_index_metadata` on `logs-auditd_manager.auditd-*` for step 1. If Ollama is not running, the workflow fails at the model step and nothing else changes.
