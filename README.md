# npm-supply-chain-detection-lab

An open-source pack for a SOC that needs to detect, correlate, and investigate npm supply-chain activity on developer endpoints and CI runners. It is maintained by Eniola Fakoya ([eniola07](https://github.com/eniola07)).

The research question, evaluation arms, and milestone list are in [docs/PLAN.md](docs/PLAN.md). That note is the roadmap. This repository is not a developer CLI and it is not a general supply-chain protection product. The contribution is operational: correlating and automating existing and custom detections at organisational level, not a new detection technique.

The current tree is the safety stage of that plan. It replays a few bounded, inert install behaviours so later detections have something honest to measure. The behaviours are inspired by public reporting on Shai-Hulud (September 2025), Shai-Hulud 2.0 (November 2025, including a Bun runtime started from a lifecycle script), and ChainDrop (August 2026). This repository does not contain those campaigns, and it does not propagate anything.

Detection rules are in `detections/rules.ndjson` (see `detections/README.md`). The n8n workflow that groups their alerts into one incident is in `correlation/`. Its report step is a template by default. `correlation/npm-lab-incident.ai.json` is an optional variant that drafts the report with a local Ollama model, and nothing else in the lab needs a model.

## Honesty and safety

npm 12, released in July 2026, blocks **dependency** lifecycle scripts unless the root package allows them in `allowScripts`. `ignore-scripts` still defaults to false; setting it false does not turn dependency scripts back on. pnpm 10, since January 2025, does not run dependency lifecycle scripts unless the dependency is approved (`onlyBuiltDependencies`, and on current 10.x `allowBuilds`). Bun has its own `trustedDependencies` policy. The image pins npm 12.2.3, pnpm 10.34.9, and Bun 1.4.5 on Node 22.23.4.

The only lab-only override is an `allowScripts` entry for the pinned package `@lab/lifecycle-fixture@1.0.0`, in `services/workload/consumers/lifecycle-override/package.json`. The lab does not set `dangerously-allow-all-scripts` or `dangerouslyAllowAllBuilds`. A default npm install and a default pnpm install of the same package are part of the run, and they must not start the harness.

The harness:

- reads only three synthetic credential-shaped files in its home (`~/.npmrc`, `~/.aws/credentials`, `~/.ssh/id_ed25519`), which `simulate.sh` creates from fixtures and which contain an obvious canary string, then runs one fixed `uname -sr` through a shell
- posts the constant `{"beacon":"LAB-BEACON-CONSTANT"}` to a listener on the lab network, and never posts file contents
- writes non-executable `INERT-LAB-MARKER.txt` files under `.github/workflows/`, `.claude/`, and `.vscode/` in the container workspace

It does not search the filesystem, collect credentials, obfuscate code, publish outside Verdaccio, or modify a real repository. Package names, the beacon, and the marker text are ground truth for this lab. They are not detection conditions.

The simulation network is Docker-internal. The Verdaccio config has `uplinks: {}` and no `proxy`. npm 12 will not run `npm publish` unless the client has a credential configured for the target registry, so the lab registry has one local user, `lab`, with password `lab-local-only`. That password is a fixture for this internal registry. It is not a credential for any other system. Workload containers run as uid 10001, drop all capabilities, set `no-new-privileges`, and do not mount the host home directory or the Docker socket. `make test` checks those boundaries.

## Two ways to run it

Resource numbers here are **unvalidated targets** until a machine measures them. A measurement from one run, when it exists, is recorded in `docs/measurements.md` and does not replace the target for a different machine.

**(a) Local Elastic and Kibana.** For a machine with at least 16 GB of RAM. `docker compose --profile stack --profile telemetry up -d` starts Elasticsearch, Kibana, and a separate Elastic Agent next to the local workload. Elasticsearch heap is capped at 1 GB (`ES_JAVA_OPTS=-Xms1g -Xmx1g`). The compose file also caps that container at 2560 MB and Kibana at 1536 MB. Those caps have not been validated as comfortable. Local Elasticsearch turns security off so the lab can boot without a generated password. That setting is only for this local profile, and the ports are bound to 127.0.0.1 (`19200` and `15601`).

**(b) Elastic Cloud trial, local workload.** For an 8 GB machine, such as an M1 MacBook Air. Run `make up` so only Verdaccio, the listener, and the workload container start. Point the telemetry profile at a 14-day Elastic Cloud trial:

```bash
export ELASTIC_SHIP_MODE=cloud
export ELASTICSEARCH_HOSTS=https://your-deployment.es.example:443
export ELASTICSEARCH_API_KEY=your-key
docker compose --profile telemetry up -d elastic-agent
```

Do not commit the key. `.env.example` lists the variable names with an empty key. The agent is a different container from the workload. It is privileged because Auditd Manager has to manage kernel audit state, it uses the host PID namespace, and it mounts the Docker socket read-only so a later check can look for `container.id`. None of that applies to the workload. Elastic Defend is not enabled.

Images used here publish amd64 and arm64 variants (Node, Verdaccio 6.11.3, Elastic 9.5.7). Running this tree on x86_64 does not by itself prove the arm64 path.

## Commands

```bash
make up               # Verdaccio, listener, and the unprivileged workload
make simulate         # publish the fixtures locally and run the scenarios
make test             # static checks and the safety proof, including make clean
make clean            # remove project containers, volumes, and leftover markers
make telemetry-up     # three lab hosts plus one Fleet agent; no local Elasticsearch
make telemetry-check  # one simulator run on dev-1, dev-2, and ci-runner
```

`make test` needs Docker. It does not start the `stack` or `telemetry` profiles and it does not read a cloud API key. Continuous integration runs the same command.

## Milestone 4 on a 2 GB Mac

`make telemetry-up` is the path for Docker Desktop on an Apple Silicon machine whose Linux VM has about 2 GB of memory and 8 CPUs. It starts Verdaccio, the listener, `dev-1`, `dev-2`, `ci-runner`, and one Elastic Agent. It does not start Elasticsearch or Kibana. Copy `.env.example` to `.env` and set `FLEET_URL` and `FLEET_ENROLLMENT_TOKEN` from an agent policy that already has Auditd Manager and a custom log on `/var/log/lab/ci-job.ndjson`. The rules to paste, the memory caps, and the gaps are in [docs/telemetry-proof.md](docs/telemetry-proof.md).

```bash
cp .env.example .env
make telemetry-up
make telemetry-check
```

The caps for that command add up to about 1.8 GB (Verdaccio 192 MB, listener 128 MB, 256 MB for each lab host, Elastic Agent 768 MB). They are ceilings. They are not a measurement from an M1. One workload's measured peak on another machine is in `docs/measurements.md`. The agent's resident size has not been measured. The pinned Node, Verdaccio, and Elastic Agent images publish arm64 builds, and the workload image selects the bun archive for the architecture it is built on. A run on x86_64 does not prove that path.

## Prior art

script-jail, FANGS, npm-script-lens, OpenSSF package-analysis, and Socket already cover developer-side controls, sandbox traces, and package firewalls. Links and the boundary around each one are in [docs/PLAN.md](docs/PLAN.md). script-jail is an evaluation arm for prevention, not a tool this pack wraps.

## If you're a developer

This section is for one person opening one untrusted checkout, such as a job-interview take-home. It is a procedure. It does not add a command-line product, and it does not add a detection.

Run the checkout in a disposable container, then remove the container.

- Mount the checkout read-only, or copy it into the container. Do not mount the host home directory, `~/.npmrc`, `~/.ssh`, cloud credential files, tokens, or the Docker socket.
- Leave the network off unless the task needs a registry. If it does, use an ordinary bridge, not the host network.
- Block lifecycle scripts. npm 12 does not run a dependency's lifecycle scripts unless the root package names that dependency in `allowScripts`. pnpm 10 does not run them unless the dependency is approved for builds (`onlyBuiltDependencies`, and on current 10.x `allowBuilds`). `npm ci --ignore-scripts` also skips the root package's own scripts. `ignore-scripts` still defaults to false on both tools, so a plain install leaves scripts enabled. The workload image pins npm 12.2.3 and pnpm 10.34.9. The only measured prevention fact is that this lab's lifecycle fixture stays silent unless `allowScripts` opts in. That fact is in [docs/PLAN.md](docs/PLAN.md). It is not a result for an arbitrary take-home. [script-jail](https://github.com/Brooooooklyn/script-jail) is an existing developer-side control. This pack does not wrap it. No script-jail result is recorded here. [docs/PLAN.md](docs/PLAN.md) treats a script-jail comparison, once one is run, as a prevention outcome.

[`scripts/sandbox-untrusted-repo.sh`](scripts/sandbox-untrusted-repo.sh) starts that container and removes it on exit. It uses `node:22.23.4-bookworm-slim`, the same base as the workload image. That tag ships npm 10.9.9 and does not include the pinned npm 12.2.3 or pnpm 10.34.9. For the session it sets `npm_config_ignore_scripts=true`, so that npm skips lifecycle scripts, including the root package's. That environment variable is the explicit switch. It is not npm 12's `allowScripts` policy, and the script does not install pnpm. The host home directory is not mounted. The checkout is read-only at `/src`. `--copy` copies it onto a tmpfs at `/work` so an install can write `node_modules` without writing the host tree. `--network` attaches the default bridge. Arguments after `--` are the command. With no command, it starts a shell.

```bash
scripts/sandbox-untrusted-repo.sh ~/src/take-home
scripts/sandbox-untrusted-repo.sh --copy --network ~/src/take-home -- npm ci --ignore-scripts
```

If the checkout already ran on the host, this repository has no measurement for that machine. Check the host for the same behaviours the harness replays and `detections/` lists as hypotheses:

- a second runtime, especially Bun, started from the install ([B01](detections/B01.md))
- a read of a credential-shaped file such as `~/.npmrc` or `~/.ssh` ([B02](detections/B02.md)). The harness does not open a real home directory. It reads only the three synthetic files named above, which `simulate.sh` creates from fixtures.
- an outbound connection from that process (also [B02](detections/B02.md)). In the lab the only connection is the local listener.
- a new or changed file under `.vscode/`, `.claude/`, or `.github/workflows/` ([B03](detections/B03.md))

Those catalogue entries are hypotheses. No rule has been scored, and a file found on a laptop is not a detection result from this lab.

## Layout

```text
scripts/sandbox-untrusted-repo.sh   disposable container for one untrusted checkout
docs/PLAN.md                roadmap: research question, arms, milestones
docs/research.md            hypotheses, scope, limitations, references
docs/telemetry-proof.md     ECS fields and Discover queries to confirm later
detections/                 catalogue A01, B01–B04, C01, D01, hypotheses only
n8n/                        placeholder for the later investigation workflow
eval/scenarios.md           scenario list, not a runner
services/workload/          harness, fixtures, consumer projects, ci-job.sh
services/verdaccio/         registry config with no upstream
services/listener/          local canary listener
services/telemetry/         Elastic Agent policy template
```

## What this milestone does not do

It does not ship detection rules, an n8n workflow, or a scored evaluation. `dev-1`, `dev-2`, and `ci-runner` run the existing simulator. `docs/telemetry-proof.md` is a checklist for a later run against a real Elastic deployment. Until that run, process and network fields are unverified. The next planned slice is milestone 5 in `docs/PLAN.md`.

## License

Original code in this repository is under the MIT license. Copyright (c) 2026 Eniola Fakoya.
