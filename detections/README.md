# Detection catalogue

The notes A01–D01 are hypotheses. They are not queries. Simulator package names, beacon strings, and marker text in those notes are ground truth for evaluation.

`rules.ndjson` is a separate demo import for Kibana. Six rules, version 2, enabled. Re-import overwrites the same rule ids. Each rule allows at most 3 alerts per run and suppresses further alerts for the same `container.name` for 30 minutes, so one host produces about one alert per rule per `make telemetry-check`. The M1 auditd documents have `process.parent.pid` and `process.entity_id`. They do not have `process.parent.executable` or `process.parent.name`. These queries have not been scored again after the hour of 295 alerts.

| Rule | What it is for | Renamed package |
| --- | --- | --- |
| `lab-behaviour-spawn-shell` | In one container, a node or npm execve is followed within 30 seconds by sh, bash, dash, curl, or wget. The shell's own arguments do not need to mention npm. | Still matches. It does not look at the package name. |
| `lab-behaviour-credential-read` | A lab host opened `.ssh`, `.aws/credentials`, `.git-credentials`, `.env`, `.config/gh`, or `.npmrc`. npm and pnpm reading `.npmrc` during install are excluded. | Still matches. It looks at `file.path` and `process.args`. |
| `lab-behaviour-nonregistry-connect` | node or bun connected somewhere other than `127.0.0.1`, Verdaccio at `172.28.200.10`, port `4873`, or DNS port `53`. npm and pnpm's own process arguments are excluded. The beacon to the listener at `172.28.200.11:8080` still matches. The previous query produced 81 alerts in about an hour. | Still matches. It does not look at the package name. |
| `lab-behaviour-ci-token-file` | `npm-lab-ci-runner` opened one of those credential paths, or a path containing `token`, with the same npm and pnpm `.npmrc` exclusion. | Still matches. It looks at `container.name` and `file.path`. |
| `lab-ioc-package-name` | `process.args` contains `@lab/lifecycle-fixture`, `@lab/import-fixture`, or `@lab/inert-fixture`, and `container.name` is present. | Misses. The new name is not in the query. |
| `lab-ioc-marker-or-beacon` | `file.path` contains `INERT-LAB-MARKER.txt`, or `process.args` contains `/opt/lab/beacon.js`, and `container.name` is present. | Misses when those lab strings are gone. A rename that keeps the marker filename or the beacon path still matches. |

| ID | Class |
| --- | --- |
| [A01](A01.md) | Filename and known-indicator baseline |
| [B01](B01.md) | Secondary runtime spawned during install |
| [B02](B02.md) | Credential-shaped read followed by a connection |
| [B03](B03.md) | File created under automation or assistant paths |
| [B04](B04.md) | Import-time execution with lifecycle scripts blocked |
| [C01](C01.md) | Correlation across the ECS fields in the telemetry checklist |
| [D01](D01.md) | Deterministic score, reserved for n8n |
