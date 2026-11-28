#!/usr/bin/env python3
"""Require Fleet settings in .env without printing the token."""

import pathlib
import sys

path = pathlib.Path(".env")
if not path.is_file():
    print("Copy .env.example to .env and set FLEET_URL and FLEET_ENROLLMENT_TOKEN", file=sys.stderr)
    sys.exit(1)

values = {}
for raw in path.read_text().splitlines():
    line = raw.strip()
    if not line or line.startswith("#") or "=" not in line:
        continue
    key, value = line.split("=", 1)
    values[key.strip()] = value.strip().strip('"').strip("'")

missing = [key for key in ("FLEET_URL", "FLEET_ENROLLMENT_TOKEN") if not values.get(key)]
if missing:
    print("Set " + " and ".join(missing) + " in .env", file=sys.stderr)
    sys.exit(1)

url = values["FLEET_URL"]
if not (url.startswith("https://") or url.startswith("http://")):
    print("FLEET_URL must start with http:// or https://", file=sys.stderr)
    sys.exit(1)
