#!/usr/bin/env python3
"""Check the rendered compose model for the safety boundaries."""

import json
import os
import pathlib
import sys

default_path, full_path, telemetry_path, correlation_path = sys.argv[1:]
default = json.loads(pathlib.Path(default_path).read_text())
full = json.loads(pathlib.Path(full_path).read_text())
telemetry_config = json.loads(pathlib.Path(telemetry_path).read_text())
correlation_config = json.loads(pathlib.Path(correlation_path).read_text())

errors = []


def fail(message):
    errors.append(message)


def as_bytes(value):
    if isinstance(value, int):
        return value
    if isinstance(value, str) and value.isdigit():
        return int(value)
    return None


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


def split_mount(mount):
    if ":" not in mount:
        return mount, ""
    source, target = mount.rsplit(":", 1)
    return source, target


def is_checkout_or_actions_workspace(source):
    """Repo files stay allowed when GitHub Actions checks the tree out under /home/runner/work."""
    if not source.startswith("/"):
        return False
    normalized = os.path.normpath(source)
    checkout = pathlib.Path(".").resolve()
    try:
        pathlib.Path(normalized).resolve().relative_to(checkout)
        return True
    except ValueError:
        pass
    parts = normalized.split("/")
    return len(parts) >= 5 and parts[1] == "home" and parts[2] == "runner" and parts[3] == "work"


def is_user_home_or_dotpath(source):
    normalized = os.path.normpath(source)
    lowered = normalized.lower()
    if lowered == "/root" or lowered.startswith("/root/"):
        return True
    parts = lowered.split("/")
    if len(parts) < 3 or parts[1] != "home" or not parts[2]:
        return False
    if len(parts) == 3:
        return True
    return parts[3].startswith(".")


def mount_is_forbidden(mount, *, allow_docker_sock=False):
    source, target = split_mount(mount)
    target_l = target.lower()
    if target_l in {"/home", "/root"} or target_l.startswith("/home/") or target_l.startswith("/root/"):
        return True
    if "docker.sock" in mount.lower() and not allow_docker_sock:
        return True
    if is_checkout_or_actions_workspace(source):
        return False
    return is_user_home_or_dotpath(source)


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
        if mount_is_forbidden(mount):
            fail(f"{name} has a forbidden mount: {mount}")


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
    if mount_is_forbidden(f"{source}:/workspace"):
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
for mount in mounts_of(agent):
    if mount_is_forbidden(mount, allow_docker_sock=True):
        fail(f"elastic-agent mounts a home directory: {mount}")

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

telemetry_services = set(telemetry_config.get("services", {}))
for name in ("elasticsearch", "kibana"):
    if name in telemetry_services:
        fail(f"{name} is in the telemetry profile; a 2 GB VM must not start it")
for name in ("dev-1", "dev-2", "ci-runner", "elastic-agent", "verdaccio", "listener"):
    if name not in telemetry_services:
        fail(f"telemetry profile is missing {name}")

host_volumes = {}
for name in ("dev-1", "dev-2", "ci-runner"):
    service = full["services"][name]
    assert_isolated(name, service)
    profiles = service.get("profiles") or []
    if "telemetry" not in profiles:
        fail(f"{name} is not behind the telemetry profile")
    if service.get("hostname") != name:
        fail(f"{name} hostname is {service.get('hostname')!r}")
    limit = as_bytes(service.get("mem_limit"))
    if limit is None or limit > 256 * 1024 * 1024:
        fail(f"{name} mem_limit is {service.get('mem_limit')!r}")
    sources = [
        volume.get("source")
        for volume in (service.get("volumes") or [])
        if isinstance(volume, dict) and volume.get("target") == "/workspace"
    ]
    if sources != [f"{name}-workspace"]:
        fail(f"{name} workspace volume is {sources}")
    host_volumes[name] = sources[0]

if len(set(host_volumes.values())) != 3:
    fail(f"lab hosts share workspace volumes: {host_volumes}")

if agent.get("pid") != "host" or agent.get("cgroup") != "host":
    fail("elastic-agent does not share the VM pid and cgroup namespaces")
agent_limit = as_bytes(agent.get("mem_limit"))
if agent_limit is None or agent_limit > 768 * 1024 * 1024:
    fail(f"elastic-agent mem_limit is {agent.get('mem_limit')!r}")
agent_networks = agent.get("networks") or {}
if isinstance(agent_networks, list):
    agent_network_names = set(agent_networks)
else:
    agent_network_names = set(agent_networks)
if "simulation" in agent_network_names:
    fail("elastic-agent is attached to the simulation network")
log_mounts = [
    volume
    for volume in (agent.get("volumes") or [])
    if isinstance(volume, dict) and volume.get("target") == "/var/log/lab"
]
if len(log_mounts) != 1 or log_mounts[0].get("source") != "ci-runner-workspace" or log_mounts[0].get("read_only") is not True:
    fail(f"elastic-agent CI log mount is {log_mounts}")

for name in ("dev-1", "dev-2", "ci-runner", "elastic-agent", "elasticsearch", "kibana"):
    if name in correlation_config.get("services", {}):
        fail(f"{name} is in the correlation profile")
n8n = correlation_config.get("services", {}).get("n8n")
if n8n is None:
    fail("correlation profile is missing n8n")
else:
    if n8n.get("profiles") != ["correlation"]:
        fail(f"n8n profiles are {n8n.get('profiles')}")
    if n8n.get("image") != "n8nio/n8n:2.49.8":
        fail(f"n8n image is {n8n.get('image')!r}")
    n8n_limit = as_bytes(n8n.get("mem_limit"))
    if n8n_limit != 640 * 1024 * 1024:
        fail(f"n8n mem_limit is {n8n.get('mem_limit')!r}")
    env_preview = n8n.get("environment") or {}
    if isinstance(env_preview, list):
        env_preview = dict(item.split("=", 1) for item in env_preview if "=" in item)
    if env_preview.get("NODE_OPTIONS") != "--max-old-space-size=512":
        fail(f"n8n NODE_OPTIONS is {env_preview.get('NODE_OPTIONS')!r}")
    if n8n.get("privileged"):
        fail("n8n is privileged")
    n8n_networks = n8n.get("networks") or {}
    if isinstance(n8n_networks, list):
        n8n_network_names = set(n8n_networks)
    else:
        n8n_network_names = set(n8n_networks)
    if "simulation" in n8n_network_names:
        fail("n8n is attached to the simulation network")
    env = n8n.get("environment") or {}
    if isinstance(env, list):
        env = dict(item.split("=", 1) for item in env if "=" in item)
    if env.get("ELASTIC_API_KEY"):
        fail("rendered n8n environment contains an API key")
    if env.get("ELASTIC_URL"):
        fail("rendered n8n environment contains an Elastic URL")

if errors:
    print("\n".join(errors))
    sys.exit(1)
print("compose safety model passed")
