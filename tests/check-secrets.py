#!/usr/bin/env python3
"""Reject secrets and transferable credential-collection logic in the lab source."""

import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parents[1]
SKIP_DIRS = {".git", "node_modules", "var"}
TEXT_SUFFIXES = {
    ".md",
    ".js",
    ".py",
    ".sh",
    ".yml",
    ".yaml",
    ".json",
    ".txt",
    ".tpl",
    ".example",
    "",
}

SECRET_PATTERNS = [
    re.compile(r"-----BEGIN (?:RSA |OPENSSH |EC |DSA )?PRIVATE KEY-----"),
    re.compile(r"\bAKIA[0-9A-Z]{16}\b"),
    re.compile(r"\bghp_[A-Za-z0-9]{20,}\b"),
    re.compile(r"github_pat_[A-Za-z0-9_]{20,}"),
    re.compile(r"\bnpm_[A-Za-z0-9]{30,}\b"),
    re.compile(r"\bxox[baprs]-[A-Za-z0-9-]{10,}"),
    re.compile(r"\bsk_live_[A-Za-z0-9]{10,}\b"),
]

# Code-only patterns. Documentation may name public tools and the public registry.
CODE_PATTERNS = [
    re.compile(r"trufflehog", re.I),
    re.compile(r"readdir"),
    re.compile(r"homedir\s*\("),
    re.compile(r"registry\.npmjs\.org"),
    re.compile(r"dangerously-allow-all-scripts"),
    re.compile(r"dangerouslyAllowAllBuilds"),
    re.compile(r"\beval\s*\("),
    re.compile(r"new Function\s*\("),
    re.compile(r"child_process"),
    re.compile(r"process\.env\.(?:AWS|NPM|GITHUB|GH_|NODE_AUTH)"),
]
CODE_ROOTS = [
    ROOT / "services",
    ROOT / "n8n",
    ROOT / "eval",
]
CODE_SUFFIXES = {".js", ".sh", ".py", ".yml", ".yaml", ".json"}
# The import fixture is allowed to spawn bun and nothing else. Checked separately.
IMPORT_INDEX = ROOT / "services/workload/packages/import-fixture/index.js"

failures = []


def files_under(path: pathlib.Path):
    for item in path.rglob("*"):
        if not item.is_file():
            continue
        if any(part in SKIP_DIRS for part in item.parts):
            continue
        if item.suffix not in TEXT_SUFFIXES and item.name not in {".env.example", "Makefile"}:
            continue
        yield item


for path in files_under(ROOT):
    text = path.read_text(errors="replace")
    for pattern in SECRET_PATTERNS:
        if pattern.search(text):
            failures.append(f"secret pattern {pattern.pattern} in {path.relative_to(ROOT)}")

for root in CODE_ROOTS:
    if not root.exists():
        continue
    for path in files_under(root):
        if path.suffix not in CODE_SUFFIXES and path.suffix != ".sh":
            continue
        if path == IMPORT_INDEX:
            text = path.read_text()
            if "spawnSync" not in text or "trufflehog" in text.lower():
                failures.append(f"import fixture shape changed: {path.relative_to(ROOT)}")
            if re.search(r"readdir|homedir\s*\(|eval\s*\(|registry\.npmjs\.org", text):
                failures.append(f"import fixture has collection logic: {path.relative_to(ROOT)}")
            continue
        text = path.read_text(errors="replace")
        for pattern in CODE_PATTERNS:
            if pattern.search(text):
                failures.append(
                    f"forbidden logic {pattern.pattern} in {path.relative_to(ROOT)}"
                )

if failures:
    print("\n".join(failures))
    sys.exit(1)
print("secret and collection scan passed")
