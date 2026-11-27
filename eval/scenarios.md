# Scenario list

These scenarios are not runnable in this milestone. There is no runner, no Elastic assertion, and no score. `make simulate` exercises the local fixtures so the safety tests can watch them. It is not this evaluation.

Ground-truth labels below are for a later comparison. They are not detection conditions.

| ID | What a later run would do | Ground truth to record |
| --- | --- | --- |
| S01 | npm 12 install of the lifecycle fixture with no `allowScripts` entry | No harness process, no beacon, no marker files |
| S02 | npm 12 install with the lab-only `allowScripts` pin for `@lab/lifecycle-fixture@1.0.0` | `bun` child, fixture reads, one local beacon, three inert markers |
| S03 | pnpm 10 install of the lifecycle fixture with no build approval | Same silence as S01 |
| S04 | npm 12 install of the import fixture, then import it | No lifecycle script; harness runs at import |
| S05 | Install of the inert fixture, without importing a side effect | No harness, no beacon, no markers |

A01 through D01 are not scored against these rows yet.
