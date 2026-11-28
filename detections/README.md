# Detection catalogue

The notes A01–D01 are hypotheses. They are not queries. Simulator package names, beacon strings, and marker text in those notes are ground truth for evaluation.

`rules.ndjson` is a separate demo import for Kibana. Six rules, disabled. They use fields seen on the M1 run (`event.action`, `process.executable`, `process.args`, `process.parent.pid`, `file.path`, `destination.ip`, `destination.port`, `container.name`). They have not been scored against those events. Security → Rules → Import rules, then enable the ones you want.

| Rule | What it is for | Renamed package |
| --- | --- | --- |
| `lab-behaviour-spawn-shell` | A lab host ran a shell, curl, or wget with npm, node, pnpm, or bun in the arguments. | Still matches. It does not look at the package name. |
| `lab-behaviour-credential-read` | node, npm, or bun opened a `.npmrc`, `.ssh`, `.aws/credentials`, `.git-credentials`, `.env`, or `.config/gh` path. | Still matches. It looks at `file.path`. |
| `lab-behaviour-nonregistry-connect` | node, npm, or bun connected to an IP other than `127.0.0.1` on a port other than `4873`. | Still matches. It does not look at the package name. Port 443 to a public registry is not excluded, because the events have an IP, not a domain. |
| `lab-behaviour-ci-token-file` | `npm-lab-ci-runner` opened one of those credential paths, or a path containing `token`. | Still matches. It looks at `container.name` and `file.path`. |
| `lab-ioc-package-name` | `process.args` contains `@lab/lifecycle-fixture`, `@lab/import-fixture`, or `@lab/inert-fixture`. | Misses. The new name is not in the query. |
| `lab-ioc-marker-or-beacon` | `file.path` contains `INERT-LAB-MARKER.txt`, or `process.args` contains `/opt/lab/beacon.js`. | Misses when those lab strings are gone. A rename that keeps the marker filename or the beacon path still matches. |

| ID | Class |
| --- | --- |
| [A01](A01.md) | Filename and known-indicator baseline |
| [B01](B01.md) | Secondary runtime spawned during install |
| [B02](B02.md) | Credential-shaped read followed by a connection |
| [B03](B03.md) | File created under automation or assistant paths |
| [B04](B04.md) | Import-time execution with lifecycle scripts blocked |
| [C01](C01.md) | Correlation across the ECS fields in the telemetry checklist |
| [D01](D01.md) | Deterministic score, reserved for n8n |
