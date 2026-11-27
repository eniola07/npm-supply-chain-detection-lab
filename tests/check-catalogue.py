#!/usr/bin/env python3
"""The detection catalogue is hypotheses only, and attribution stays clean."""

import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parents[1]
ids = ["A01", "B01", "B02", "B03", "B04", "C01", "D01"]
errors = []

license_text = (ROOT / "LICENSE").read_text()
if "Copyright (c) 2026 Eniola Fakoya" not in license_text:
    errors.append("LICENSE copyright line is missing")
if "Co-authored" + "-by" in license_text:
    errors.append("LICENSE contains a co-author trailer")

for detection_id in ids:
    path = ROOT / "detections" / f"{detection_id}.md"
    if not path.exists():
        errors.append(f"missing {path.name}")
        continue
    text = path.read_text()
    if "Hypothesis" not in text:
        errors.append(f"{detection_id} has no hypothesis")
    for banned in ("rule_id", 'language = "eql"', "process where", "from = \"now-"):
        if banned in text:
            errors.append(f"{detection_id} contains detection-rule content ({banned})")

n8n = ROOT / "n8n"
json_workflows = list(n8n.glob("*.json"))
if json_workflows:
    errors.append("n8n contains a workflow JSON in this milestone")
if "placeholder" not in (n8n / "README.md").read_text().lower():
    errors.append("n8n placeholder is missing")

scenarios = (ROOT / "eval" / "scenarios.md").read_text()
if "S01" not in scenarios or "not runnable" not in scenarios.lower():
    errors.append("eval scenario list is missing or looks runnable")

readme = (ROOT / "README.md").read_text()
for phrase in (
    "16 GB",
    "8 GB",
    "unvalidated",
    "allowScripts",
    "Elastic Cloud",
    "internal",
):
    if phrase not in readme:
        errors.append(f"README is missing {phrase}")

if errors:
    print("\n".join(errors))
    sys.exit(1)
print("catalogue and license checks passed")
