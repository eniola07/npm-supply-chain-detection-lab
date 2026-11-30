# Detection catalogue

The notes A01–D01 are hypotheses. They are not queries. Simulator package names, beacon strings, and marker text in those notes are ground truth for evaluation.

`rules.ndjson` is a separate demo import for Kibana. Six rules, version 2. Re-import overwrites the same rule ids. `lab-behaviour-spawn-shell` changed from a query rule to an EQL rule. Kibana will not overwrite a rule when the type changes. Delete the old query rule, then import this file.

Each rule allows at most 3 alerts per run and suppresses further alerts for the same `container.name` for 30 minutes. The M1 auditd documents have `process.parent.pid` and `process.entity_id`. They do not have `process.parent.executable` or `process.parent.name`.

## Version 3 rules

Version 3 fixes three problems found when the alert documents of the first run were opened. Open and connect events carry `process.title` but no `process.args`, so the npm exclusions never worked on them. The harness check `node -e fetch(.../requests)` fired the connect rule. The harness `npm unpublish @lab/import-fixture@1.0.0` fired the package-name rule. Changes:

- npm and pnpm are excluded by `process.title`. The lab harness scripts (`simulate.sh`, `ci-job.sh`, `/opt/lab/harness/*`) are excluded by title too. The listener check is now `/opt/lab/harness/listener-check.js`.
- `lab-ioc-package-name` matches `process.working_directory` inside `node_modules/@lab/<package>`, which is install-time evidence, not command arguments.
- `lab-behaviour-spawn-shell` joins a node or bun process that is not npm to the shell it starts (`process.pid` to `process.parent.pid`). `max_signals` is 100 on every rule, because an EQL sequence writes building-block alerts that count against the cap. With a cap of 3, only the first host that ran got a shell alert.
- Alert suppression keeps one alert per container for 30 minutes and represents the group by its first event. Harness events that match first hide the payload's events behind one alert. The harness exclusions are what stop that.

The payload (`beacon.js`) now opens `~/.npmrc`, `~/.aws/credentials` and `~/.ssh/id_ed25519` (synthetic), starts `sh -c "uname -sr"`, and posts to the listener from bun.

### Version 3 measured run, 28 Nov 2026

One run on the same M1 host. T0 was 02:52:41Z. `simulate.sh` ran in `dev-1` and `dev-2` and `ci-job.sh` ran in `ci-runner`. Every alert since T0 was opened and checked against the auditd events behind it. 14 alerts were visible and 6 building-block alerts (two per EQL sequence) were hidden, 20 documents in all. None was caused by the harness. Every alert's process was the payload (`bun /opt/lab/beacon.js`) or the npm lifecycle shell that started it, and the harness connections to the listener were present in auditd but fired nothing.

| Rule | dev-1 | dev-2 | ci-runner |
| --- | --- | --- | --- |
| Credential read (`.npmrc`, by bun) | 1 | 1 | 1 |
| CI token or credential read | n/a | n/a | 1 |
| node or bun connected to `172.28.200.11:8080` | 1 | 1 | 1 |
| node or bun started a shell outside npm (sequence) | 1 | 1 | 1 |
| IOC: package name | 1 | 0 | 1 |
| IOC: marker file or beacon path | 1 | 0 | 1 |

The two zeros are suppression, not a miss. The failed first attempt at 02:21Z had already raised the `dev-2` IOC alerts, and the 30 minute suppression window ran from alert creation, so the new `dev-2` events were folded into that older alert. Their `docs_count` is 18 (marker) and 38 (package name), and their suppression end is 02:52:48Z and 02:52:47Z. The `.aws` and `.ssh` opens are in auditd for all three hosts, but suppression shows only the first credential open per host (`.npmrc`). The sequence alert's `kibana.alert.original_time` is the rule run time, not the event time. The event times are on its building-block alerts.

The run below used the version 2 rules and is superseded.

## Superseded measured run, 28 Nov 2026

One run on an Apple Silicon M1 with Docker Desktop. T0 was 01:18:59Z. The tuned version 2 rules were enabled. `make telemetry-check` printed the simulator summary three times, once per host. 14 alerts in total:

| Rule | Alerts |
| --- | --- |
| `lab-ioc-marker-or-beacon` | 1 on dev-1, 1 on dev-2, 1 on ci-runner |
| `lab-behaviour-credential-read` | 1 on dev-1, 1 on dev-2, 1 on ci-runner |
| `lab-behaviour-nonregistry-connect` | 1 on dev-1, 1 on dev-2, 1 on ci-runner |
| `lab-behaviour-spawn-shell` | 3 on dev-1, none on dev-2 or ci-runner |
| `lab-ioc-package-name` | 1 on ci-runner only |
| `lab-behaviour-ci-token-file` | 1 on ci-runner |

The behaviour rules for credential reads and connections saw all three hosts. The package-name IOC saw only the CI runner. That is the comparison this demo is for: a renamed package drops out of the IOC, and the behaviour rules do not use the package name.

The shell sequence did not come from a dev-1-only path in the simulator. `dev-1`, `dev-2`, and `ci-runner` run the same `simulate.sh`. The lifecycle script is `bun /opt/lab/beacon.js lifecycle-override`, and the import path starts bun with `spawnSync`. Neither is a shell. The sequence can still match a shell that npm starts, or the bash process that runs the script, if a node or npm exec falls in the previous 30 seconds. The rule also stops after 3 alerts in one execution (`max_signals` is 3 for the whole run, not per host), and `make telemetry-check` runs dev-1 first. Three sequences on dev-1 would fill that cap before the other two hosts. The alert documents were not opened here, so that cap is a fitting explanation and not a confirmed event trace. Nothing in the scenario list itself explains a dev-1-only shell.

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
