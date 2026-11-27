# Detection catalogue

Status: hypotheses only. There is no rule, no query, and no index pattern to deploy.

Identifiers: A01, B01, B02, B03, B04, C01, D01. Each file is the hypothesis. Simulator package names, beacon strings, and marker text are ground truth for evaluation. A future rule must not match on them.

| ID | Class |
| --- | --- |
| [A01](A01.md) | Filename and known-indicator baseline |
| [B01](B01.md) | Secondary runtime spawned during install |
| [B02](B02.md) | Credential-shaped read followed by a connection |
| [B03](B03.md) | File created under automation or assistant paths |
| [B04](B04.md) | Import-time execution with lifecycle scripts blocked |
| [C01](C01.md) | Correlation across the ECS fields in the telemetry checklist |
| [D01](D01.md) | Deterministic score, reserved for n8n |
