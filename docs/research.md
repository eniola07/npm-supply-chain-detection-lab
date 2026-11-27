# Research note

Checked 2026-11-27. Every URL in [the reference list](#references) returned HTTP 200 to `tests/check-references.py`. None is marked unverified. Re-run that script with `make test`.

## Question

Can a small lab show the difference between a filename or known-indicator check and a behavioural check, for a few install-time and import-time actions that public reporting has associated with npm worms, without replaying the campaigns themselves?

The later comparison is against modular behavioural detections in Elastic, plus a deterministic score in n8n. Neither of those is written in this milestone. The catalogue in `detections/` is the hypothesis list.

## What was reported, at the level this lab needs

The September 2025 and November 2025 npm incidents, and the August 2026 ChainDrop incident, were self-propagating package compromises. Public write-ups describe lifecycle scripts, a Bun runtime started during install in the later incidents, credential theft, republishing, and in some cases new files under repository automation or assistant configuration paths. Package counts are not the same from one vendor to another. Datadog's 2.0 note and Check Point's 2.0 note disagree with each other; both are cited below and this lab does not pick a winner.

npm 12 (8 July 2026) changed the default for **dependency** lifecycle scripts. They do not run unless the root package's `allowScripts` policy allows that dependency. `npm install-scripts approve` records the decision. `ignore-scripts` still defaults to false, and it is a separate switch: leaving it false does not restore dependency scripts. `dangerously-allow-all-scripts` exists as an escape hatch. This lab does not use it.

pnpm 10 (7 January 2025) stopped running dependency lifecycle scripts unless the package is listed for builds. On the 10.x settings page, `ignoreScripts` still defaults to false. `allowBuilds`, added in 10.26, disallows packages that are not listed. `dangerouslyAllowAllBuilds` defaults to false. The image pins pnpm 10.34.9, which is in that 10.x line. The lab never sets an allow-list for pnpm.

Bun documents its own allow-list, `trustedDependencies`, and does not treat lifecycle scripts as universally trusted. This lab does not run `bun install`. It runs the `bun` binary from an npm lifecycle script, or from an import, to execute one local harness file.

The GitHub changelog posts of 29 September 2025 and 9 December 2025 are about npm authentication: shorter granular write tokens, the end of classic tokens, and session tokens. They are not the lifecycle-script change. They matter because they are part of the same period, and because the Databricks report below starts from the token revocation.

Databricks' 2026 report, covering packages it classified as malicious from December 2025 through October 2026, says that 54% of that set declared a lifecycle script and that the rest executed on import or invocation. That is their measurement, not one made in this lab. It is the reason the lab has an import-time fixture with an empty `scripts` field.

## Vendor detections are not one thing

This lab does not claim that every EDR product detects these campaigns. It also does not claim that commercial detections are only indicators of compromise.

Elastic's detection-rules repository, as retrieved on 2026-11-27, includes both of the following:

- "Node.js Pre or Post-Install Script Execution" correlates a Node package-manager process with a child process whose parent is `node`. Its data sources are Elastic Defend, CrowdStrike, and SentinelOne. Auditd Manager is not one of them. The rule's own setup text says it requires Elastic Defend.
- "Credential Access via TruffleHog Execution" matches a TruffleHog process started with filesystem-scanning arguments. Its index list includes `logs-auditd_manager.auditd-*` as well as endpoint and other sources.

Elastic's Shai-Hulud 2.0 blog also publishes hunting queries. Some of those queries look for specific filenames and strings, and some look for process relationships. A filename hunt and a process hunt are different, and both exist in public vendor material. That is the comparison this lab is for. It is not a survey of every vendor, and a blog query is not proof that a product alerted in any particular environment.

A practical consequence for later rules: a check copied from the published Node lifecycle rule would not be an Auditd Manager rule, and a Bun process whose immediate parent is a shell may sit outside a "parent is node" check. Those are reasons to write lab rules later, not results from running the vendor rule here.

The lab harness does not run TruffleHog and does not search for credentials, so the TruffleHog rule is context only.

## Hypotheses

The statements below are the same ones as in `detections/`. They are not rules.

**A01.** A detection that matches previously published package names or payload filenames will miss a run that keeps the behaviour and changes the names. It is the comparison baseline. This lab's package names are ground truth, not the indicator list.

**B01.** A package-manager process that starts a secondary runtime such as `bun` during install is a behavioural signal on its own.

**B02.** A process in that tree that reads a credential-shaped file and then opens a network connection is a second signal. In this lab the only such files are the two fixtures, and the only connection is the local listener. The lab does not discover files; it reads two paths that it created.

**B03.** A process in that tree that creates a file under `.github/workflows/`, `.claude/`, or `.vscode/` is a third signal. The lab writes inert text files there, with no `run` step and no execute bit. A rule that requires a valid workflow will not match them. A rule on the create event can. Both outcomes are informative.

**B04.** The same effects can happen when the module is imported, after an install that ran no lifecycle script. A rule that only watches preinstall and postinstall will miss that path. npm 12's default and pnpm 10's default both leave that path open, because they gate scripts, not `require`.

**C01.** The signals can be tied together when events share `process.entity_id`, `process.parent.entity_id`, `host.id`, and `container.id`, with `file.path` and `destination.ip` on the related events. This is unconfirmed until `docs/telemetry-proof.md` is run on a real stack.

**D01.** A deterministic function of which behavioural signals fired, with no model in the loop, can rank a scenario for an analyst. The inputs are signal identifiers, not simulator strings. The n8n workflow is not in this milestone.

## Scope

In scope now: this note, the compose lab, the inert fixtures, the safety tests, and the telemetry checklist.

Out of scope until a later milestone: Elastic detection rules, n8n scoring, and a pass/fail evaluation against a live stack. The scenario names for that evaluation are listed in `eval/scenarios.md` and are not runnable.

## Limitations

- The fixtures are synthetic. They do not propagate, republish, scan a home directory, delete data, or obfuscate their source. A detection whose only job is to catch republishing cannot be evaluated here.
- Marker files are `.txt` files so they are not GitHub Actions workflows, Claude hooks, or VS Code tasks.
- The lifecycle path runs only when the consumer opts in through `allowScripts` for one pinned package. That override is disclosed in the README. The default npm and pnpm installs are expected to stay silent.
- The workload cannot reach the public internet, so this lab cannot show what a real package manager would do against the public registry. That is intentional.
- Auditd Manager inside Docker needs a privileged collector with the host PID namespace. Whether it then fills the ECS fields in the checklist is not known yet. Standalone Elastic Agent does not install integration assets by itself; those assets are what map raw audit records onto fields such as `destination.ip` and `process.entity_id`.
- Elasticsearch with a 1 GB heap, and the memory caps in the compose file, are unvalidated targets. See the README.
- The selected images publish arm64 builds. The safety run that accompanies this milestone is the run recorded in `docs/measurements.md` when that file is present, and it does not silently cover every architecture.
- Nothing here is an employer environment, an employer tool, or employer data.

## References

Primary sources for the claims above. All returned HTTP 200 on 2026-11-27.

npm 12 changelog and the install-script command:

- https://github.com/npm/cli/releases/tag/v12.0.0
- https://docs.npmjs.com/cli/v12/using-npm/changelog
- https://docs.npmjs.com/cli/v12/commands/npm-install-scripts

GitHub npm security changelogs:

- https://github.blog/changelog/2025-09-29-strengthening-npm-security-important-changes-to-authentication-and-token-management/
- https://github.blog/changelog/2025-12-09-npm-classic-tokens-revoked-session-based-auth-and-cli-token-management-now-available/

Elastic detection-rules and the Shai-Hulud write-ups:

- https://github.com/elastic/detection-rules/blob/main/rules/cross-platform/execution_nodejs_pre_or_post_install_script_execution.toml
- https://github.com/elastic/detection-rules/blob/main/rules/cross-platform/credential_access_trufflehog_execution.toml
- https://www.elastic.co/blog/shai-hulud-worm-2-0-updated-response
- https://www.elastic.co/blog/shai-hulud-worm-npm-supply-chain-compromise

ChainDrop, Datadog, Check Point, and Databricks:

- https://www.microsoft.com/en-us/security/blog/2026/08/04/chaindrop-supply-chain-compromise-anatomy-self-propagating-worm/
- https://securitylabs.datadoghq.com/articles/shai-hulud-2.0-npm-worm/
- https://blog.checkpoint.com/research/shai-hulud-2-0-inside-the-second-coming-the-most-aggressive-npm-supply-chain-attack-of-2025/
- https://www.databricks.com/blog/what-5400-malicious-npm-packages-reveal-about-software-supply-chain-risk-2026

pnpm 10 and Bun lifecycle scripts:

- https://pnpm.io/10.x/settings
- https://github.com/pnpm/pnpm/releases/tag/v10.0.0
- https://bun.com/docs/pm/lifecycle
- https://bun.sh/docs/pm/lifecycle

Both Bun URLs resolved on the check date. `bun.com` is the current docs host.

Auditd Manager and standalone Elastic Agent, used by the telemetry scaffold:

- https://www.elastic.co/docs/reference/integrations/auditd_manager
- https://www.elastic.co/docs/reference/fleet/configure-standalone-elastic-agents
