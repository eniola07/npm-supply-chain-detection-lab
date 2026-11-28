# Plan

This note supersedes the earlier roadmap where they differ. The repository is a reusable open-source SOC detection and investigation pack. It is not a developer CLI and it is not a general supply-chain protection product.

## Research question

How effectively can a SOC detect, correlate, and investigate evolving npm supply-chain attacks across developer endpoints and CI runners without relying exclusively on campaign-specific indicators of compromise or on commercial EDR agents?

## What this pack is for

A SOC analyst should be able to import the rules, run the lab, and follow one investigation record that says which hosts were affected, which dependency name and version was involved, which repository was touched, and how wide the blast radius is inside the lab organisation.

Elastic holds the behavioural detections:

- an unexpected runtime during install, especially Bun
- access to the lab's sensitive fixture files
- a suspicious network connection from that process
- tampering with developer configuration under `.github/workflows/`, `.claude/`, and `.vscode/`

n8n holds the investigation: enrichment, correlation of related alerts into one record, and escalation. The record carries the evidence, not a second copy of the detection logic.

The safe simulator, the internal Verdaccio registry, and the isolated Docker network stay. They are the validation lab. They are not a tool for developers to install on their laptops.

## What this pack does not become

No standalone developer CLI. No general "protect your supply chain" agent. No new detection technique. The contribution is operational: taking existing and custom detections and correlating and automating them at organisational level.

Prevention and detection stay in separate columns. npm 12 `allowScripts` blocking a dependency script, and a later script-jail run, are prevention outcomes. An alert, a correlated investigation, and a time-to-detect number are detection outcomes. A prevented install is not counted as a detection.

## Prior art

These projects already exist. This pack does not replace them.

| Project | Role relative to this pack |
| --- | --- |
| [script-jail](https://github.com/Brooooooklyn/script-jail) (MIT) | Developer-side control used only as a comparison arm. |
| [FANGS](https://github.com/irchaosclub/FANGS) | Sandboxed behavioural delta detection of npm releases. |
| [npm-script-lens](https://github.com/Booyaka101/npm-script-lens) | Static review of install scripts to support `allowScripts` decisions. |
| [OpenSSF package-analysis](https://github.com/ossf/package-analysis) | Registry-scale sandbox traces of install and import behaviour. |
| [Socket](https://socket.dev) | Commercial package firewall and detection product. |

URLs above returned HTTP 200 on 2026-11-27.

## Evaluation

Four arms, scored separately:

1. IOC-based rules written for this lab.
2. Elastic prebuilt rules, run as published. They are not rewritten to fit the lab.
3. script-jail, as a developer-side comparison. Its result is a prevention outcome.
4. Custom behavioural detections, plus the n8n correlation step.

Metrics, reported only from an actual run:

- detection coverage
- false positives
- time to detect
- alert-volume reduction after correlation

A table cell stays empty until that run exists. The single-host safety run already measured one prevention fact: with npm 12.2.3 and pnpm 10.34.9, the lifecycle fixture does not run unless the lab opts in through `allowScripts`. That number is not a detection metric.

## Telemetry limits already known

Auditd Manager is the intended collector. Elastic Defend is optional and is not required for the research question. These are still unverified, because no Elastic stack has been enrolled:

- `process.entity_id` and `process.parent.entity_id` from Auditd Manager in Docker
- `container.id` from the collector's read-only Docker socket
- `destination.ip` mapped from connect audit records, rather than left under a raw audit field
- whether a Bun process whose parent is a shell matches Elastic's prebuilt Node lifecycle rule, which looks for a child of `node` on endpoint data

The checklist for that confirmation is `docs/telemetry-proof.md`.

## Deliverables, in the order they become real

Each item ships only when it works. None of the detection or investigation items exist yet.

- Importable Elastic rules: TOML source and the NDJSON a stack can import.
- One reusable n8n investigation workflow, as JSON, with no credentials in the file.
- The safe lab, kept reproducible.
- Sanitised ECS event fixtures, with no real customer data and no campaign payloads.
- Detection-as-code tests and CI.
- Deployment notes for the two modes already described in the README.
- An evaluation table filled only with measured results.

## Milestones

Safety stage, done and committed. One workload container, Verdaccio with no upstream, internal network, inert harness, safety tests, research note, telemetry checklist, and a hypothesis catalogue. `make test` passed on 2026-11-27. Details are in `docs/measurements.md` and `docs/research.md`.

**Milestone 4, in the tree.** `dev-1`, `dev-2`, and `ci-runner` run the same harness on the internal network. One Elastic Agent enrolls with Fleet. No detection rules and no n8n workflow. The telemetry checklist has not been filled in. `host.id` is the VM. Per-container attribution, if it appears, is `container.id`. Details and the gaps are in `docs/telemetry-proof.md`.

**Milestone 5.** One IOC rule and one behavioural rule, TOML plus importable NDJSON, one sanitised ECS fixture, and a test that scores coverage on that fixture. Still no live cluster required for the test. A smaller demo set is already in `detections/rules.ndjson`, with one grouping workflow in `correlation/`. That set is not a scored run.

**Milestone 6.** Run those two rules on the multi-host lab and record time to detect, coverage, and false positives for that one scenario.

**Milestone 7.** One n8n workflow that folds the related alerts into a single investigation record: affected hosts, dependency name and version, repository, and organisational blast radius inside the lab. Record the alert count before and after.

**Milestone 8.** Add the Elastic prebuilt arm and the script-jail prevention arm. Publish the metrics table. Leave cells blank where a run did not happen.

Milestone 5 is the next piece of work. It is not started.
