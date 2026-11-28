# Group lab alerts into one incident

`npm-lab-incident.json` is one n8n workflow. Every 5 minutes it reads `.alerts-security.alerts-default` for the last 30 minutes, keeps `npm-lab-dev-1`, `npm-lab-dev-2`, and `npm-lab-ci-runner`, and emits one item per package name or destination IP. A package name is taken from `process.args` when it contains an `@lab/` name. Otherwise the group key is `destination.ip`. This is a grouping demo. It does not score an incident, and it has not been run against the M1 alerts.

## Start n8n

`make correlation-up` starts only the `correlation` profile. The image is `n8nio/n8n:2.49.8`, with a 256 MB cap, and the UI is on `127.0.0.1:5678`. Copy `.env.example` to `.env` and set:

- `ELASTIC_URL`, the Elasticsearch endpoint, such as `https://your-deployment.es.example:443`
- `ELASTIC_API_KEY`, the encoded Elasticsearch API key

The key needs one index privilege: `read` on `.alerts-security.alerts-*`. It does not need write, cluster, or Kibana privileges. Create it with a role descriptor limited to that index pattern. Do not commit `.env`.

```bash
cp .env.example .env
make correlation-up
```

## Import

1. Open `http://127.0.0.1:5678`.
2. Import `correlation/npm-lab-incident.json`.
3. The HTTP node calls `{{ $env.ELASTIC_URL }}/.alerts-security.alerts-default/_search` and sends `Authorization: ApiKey {{ $env.ELASTIC_API_KEY }}`. Those values come from the container environment. Do not paste the key into the workflow.
4. Save and activate.

The container sets `N8N_BLOCK_ENV_ACCESS_IN_NODE=false` so that node can read those two variables. The last node is the incident. Add a notification node after it if you want one.
