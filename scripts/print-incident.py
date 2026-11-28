#!/usr/bin/env python3
"""Print the Group into incidents item from an n8n execute --rawOutput stream."""

import json
import sys


def objects_in(text):
    decoder = json.JSONDecoder()
    index = 0
    while index < len(text):
        start = text.find("{", index)
        if start < 0:
            return
        try:
            obj, end = decoder.raw_decode(text, start)
        except json.JSONDecodeError:
            index = start + 1
            continue
        if isinstance(obj, dict):
            yield obj
        index = end


def incident_items(payload):
    data = payload.get("data") if isinstance(payload.get("data"), dict) else payload
    result = data.get("resultData") if isinstance(data, dict) else None
    run_data = result.get("runData") if isinstance(result, dict) else None
    if not isinstance(run_data, dict):
        return None
    node = run_data.get("Group into incidents")
    if not node:
        return None
    items = []
    for run in node:
        main = ((run.get("data") or {}).get("main") or [[]])[0] or []
        for item in main:
            if isinstance(item, dict) and "json" in item:
                items.append(item["json"])
    return items


def main():
    text = sys.stdin.read()
    found = None
    error = None
    for obj in objects_in(text):
        items = incident_items(obj)
        if items is not None:
            found = items
        status = obj.get("status")
        if status == "error":
            result = ((obj.get("data") or {}).get("resultData") or {})
            err = result.get("error") or {}
            error = err.get("message") or "n8n execution failed"
    if found:
        payload = found[0] if len(found) == 1 else found
        json.dump(payload, sys.stdout, indent=2)
        sys.stdout.write("\n")
        return
    if error:
        print(error, file=sys.stderr)
        sys.exit(1)
    print("Group into incidents produced no output", file=sys.stderr)
    sys.exit(1)


if __name__ == "__main__":
    main()
