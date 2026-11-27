#!/usr/bin/env python3
"""Fetch every reference URL and require HTTP 200 plus a mention in the research note."""

import pathlib
import sys
import time
import urllib.error
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parents[1]
urls = [
    line.strip()
    for line in (ROOT / "tests" / "reference-urls.txt").read_text().splitlines()
    if line.strip() and not line.startswith("#")
]
research = (ROOT / "docs" / "research.md").read_text()
failed = False
for url in urls:
    if url not in research:
        print(f"missing from docs/research.md: {url}")
        failed = True
        continue
    status = None
    last_error = "no response"
    for attempt in range(3):
        request = urllib.request.Request(
            url,
            headers={"User-Agent": "npm-supply-chain-detection-lab-linkcheck"},
        )
        try:
            with urllib.request.urlopen(request, timeout=30) as response:
                status = response.status
                response.read(64)
            if status == 200:
                break
            last_error = f"HTTP {status}"
        except urllib.error.HTTPError as exc:
            status = exc.code
            last_error = f"HTTP {exc.code}"
            if exc.code not in {429, 500, 502, 503, 504}:
                break
        except Exception as exc:  # noqa: BLE001 - report the failure, do not pass it.
            last_error = str(exc)
        time.sleep(2)
    if status != 200:
        print(f"UNVERIFIED {url} ({last_error})")
        failed = True
    else:
        print(f"200 {url}")

sys.exit(1 if failed else 0)
