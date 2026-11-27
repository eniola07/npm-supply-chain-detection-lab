#!/usr/bin/env python3
"""Check the rendered compose model for the safety boundaries."""

import json
import pathlib
import sys

default_path, full_path = sys.argv[1:]
default = json.loads(pathlib.Path(default_path).read_text())
full = json.loads(pathlib.Path(full_path).read_text())

errors = []


def fail(message):
    errors.append(message)


default_services = set(default.get("services", {}))
expected_default = {"verdaccio", "listener", "workload"}
if default_services != expected_default:
    fail(f"default services are {sorted(default_services)}, expected {sorted(expected_default)}")

full_services = set(full.get("services", {}))
for name in ("elasticsearch", "kibana", "elastic-agent"):
    if name not in full_services:
        fail(f"profile service missing: {name}")

simulation = full.get("networks", {}).get("simulation", {})
if simulation.get("internal") is not True:
    fail("simulation network is not internal")

telemetry = full.get("networks", {}).get("telemetry", {})
if telemetry.get("internal") is True:
    fail("telemetry network is internal, so the agent cannot reach Elastic Cloud")


def mounts_of(service):
    mounts = []
    for volume in service.get("volumes") or []:
        if isinstance(volume, str):
            mounts.append(volume)
        elif isinstance(volume, dict):
            source = volume.get("source", "")
            target = volume.get("target", "")
            mounts.append(f"{source}:{target}")
    return mounts


def assert_isolated(name, service):
    if service.get("privileged"):
        fail(f"{name} is privileged")
    user = str(service.get("user") or "")
    if name == "verdaccio":
        # The image USER is 10001. Compose may omit it when unset.
        if user and user not in {"10001", "10001:10001", "verdaccio"}:
            fail(f"verdaccio user is {user}")
    elif user != "10001:10001":
        fail(f"{name} user is {user!r}")
    caps = service.get("cap_drop") or []
    if "ALL" not in caps:
        fail(f"{name} does not drop all capabilities")
    security = " ".join(service.get("security_opt") or [])
    if "no-new-privileges:true" not in security:
        fail(f"{name} does not set no-new-privileges")
    if service.get("ports"):
        fail(f"{name} publishes ports")
    networks = service.get("networks") or {}
    if isinstance(networks, list):
        network_names = set(networks)
    else:
        network_names = set(networks)
    if network_names != {"simulation"}:
        fail(f"{name} networks are {network_names}")
    for mount in mounts_of(service):
        lowered = mount.lower()
        if "docker.sock" in lowered or lowered.startswith("/home") or ":/home" in lowered:
            fail(f"{name} has a forbidden mount: {mount}")
        if "/root" in lowered:
            fail(f"{name} has a root mount: {mount}")


for name in ("verdaccio", "listener", "workload"):
    assert_isolated(name, full["services"][name])

workload_volumes = [
    volume
    for volume in (full["services"]["workload"].get("volumes") or [])
    if isinstance(volume, dict)
]
if not any(volume.get("target") == "/workspace" for volume in workload_volumes):
    fail(f"workload workspace mount missing: {workload_volumes}")
for volume in workload_volumes:
    if volume.get("type") == "bind":
        fail(f"workload bind-mounts a host path: {volume}")
    source = volume.get("source") or ""
    if source.startswith("/home") or source.startswith("/root") or "docker.sock" in source:
        fail(f"workload mount source is forbidden: {source}")

agent = full["services"]["elastic-agent"]
profiles = agent.get("profiles") or []
if "telemetry" not in profiles:
    fail("elastic-agent is not behind the telemetry profile")
if agent.get("privileged") is not True:
    fail("elastic-agent is not privileged; Auditd Manager in Docker needs this, and it must stay on the telemetry profile only")
agent_mounts = " ".join(mounts_of(agent))
if "docker.sock" not in agent_mounts:
    fail("elastic-agent is missing the read-only docker socket used for container.id enrichment")
if "/home" in agent_mounts:
    fail("elastic-agent mounts a home directory")

es = full["services"]["elasticsearch"]
if "stack" not in (es.get("profiles") or []):
    fail("elasticsearch is not behind the stack profile")
env = es.get("environment") or {}
if isinstance(env, list):
    env = dict(item.split("=", 1) for item in env if "=" in item)
heap = str(env.get("ES_JAVA_OPTS", ""))
if "-Xms1g" not in heap or "-Xmx1g" not in heap:
    fail(f"elasticsearch heap is {heap!r}")
if str(env.get("xpack.security.enabled", "")).lower() not in {"false", "0"}:
    fail("local elasticsearch security flag is not the disclosed lab setting")

if errors:
    print("\n".join(errors))
    sys.exit(1)
print("compose safety model passed")
