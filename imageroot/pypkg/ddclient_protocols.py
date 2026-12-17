#
# Copyright (C) 2026 Nethesis S.r.l.
# SPDX-License-Identifier: GPL-3.0-or-later
#

#
# Read etc/protocols.json and tell which variables a protocol needs. Also
# read and write the host list and its secrets. Shared by the actions, the
# update hooks and bin/write-ddclient-conf, so they agree on what makes a
# host entry complete.
#

import contextlib
import fcntl
import functools
import json
import os
import secrets as pysecrets
import subprocess
import sys
import time

import agent

DESCRIPTOR = os.path.join(os.path.dirname(os.path.realpath(__file__)), "..", "etc", "protocols.json")
SECRETS_FILE = "password.env"
HOSTS_FILE = "hosts.json"
LOCK_FILE = "hosts.lock"
SECRET_NAMES = ["password", "apikey", "secretapikey"]
SECRET_KEYS = ["DDCLIENT_" + name.upper() for name in SECRET_NAMES]
HOST_FIELDS = ["host", "protocol", "server", "login", "root_domain", "ipv6"]
# Variables of the single host layout, before the host list existed
LEGACY_ENV = ["DDCLIENT_HOST", "DDCLIENT_LOGIN", "DDCLIENT_PROTOCOL", "DDCLIENT_SERVER", "DDCLIENT_ROOT_DOMAIN", "DDCLIENT_IPV6"]
IP_DEFAULTS = {
    "DDCLIENT_IP_SOURCE": "web",
    "DDCLIENT_WEBV4": "api.ipify.org",
    "DDCLIENT_WEBV6": "api6.ipify.org",
    "DDCLIENT_STATICV4": "",
    "DDCLIENT_STATICV6": "",
}
CACHE_PATH = "/run/ddclient-cache/ddclient.cache"


@functools.lru_cache(maxsize=None)
def load():
    with open(DESCRIPTOR) as fp:
        return json.load(fp)["protocols"]


def env_name(var):
    return "DDCLIENT_" + var.upper().replace("-", "_")


def read_secrets():
    # Missing before the first configure-module, partial in backups taken
    # before the API keys existed
    secrets = dict.fromkeys(SECRET_KEYS, "")
    if os.path.exists(SECRETS_FILE):
        secrets.update(agent.read_envfile(SECRETS_FILE))
    return secrets


def entry_values(protocol, host, environ, secrets):
    """Return the values of the protocol variables, filling the defaults
    that ddclient would otherwise get wrong."""
    values = {}
    if protocol not in load():
        return values
    for var in load()[protocol]["vars"]:
        source = secrets if var["secret"] else environ
        values[var["name"]] = source.get(env_name(var["name"]), "")
    # Without root-domain ddclient splits the host at the first dot, so
    # "example.com" would become the record "example" in the zone "com"
    if protocol == "porkbun" and not values["root-domain"] and host.count(".") == 1:
        values["root-domain"] = host
    return values


def entry_error(protocol, host, values):
    """Return None if the host entry can be written, otherwise a dict
    {"error": "unsupported_protocol" | "required" | "invalid" |
    "root_domain", "field": name}."""
    protocols = load()
    if protocol not in protocols:
        return {"error": "unsupported_protocol", "field": protocol}
    for var in protocols[protocol]["vars"]:
        value = values.get(var["name"], "")
        if var["required"] and not value:
            return {"error": "required", "field": var["name"]}
        # ddclient strips everything after '#' as a comment, even inside
        # quotes. Secrets are safe: they are passed through the environment
        if not var["secret"] and ("#" in value or "\n" in value):
            return {"error": "invalid", "field": var["name"]}
    # ddclient fails on every cycle when the host is outside the zone
    root = values.get("root-domain", "").lower()
    if root and not (host.lower() == root or host.lower().endswith("." + root)):
        return {"error": "root_domain", "field": "root-domain"}
    return None


def new_host_id(hosts):
    used = {entry["id"] for entry in hosts}
    while True:
        host_id = pysecrets.token_hex(4)
        if host_id not in used:
            return host_id


def secret_key(name, host_id):
    return "DDCLIENT_" + name.upper() + "_" + host_id.upper()


def host_secrets(secrets, host_id):
    """Return the secrets of one host, keyed like entry_values expects."""
    return {env_name(name): secrets.get(secret_key(name, host_id), "") for name in SECRET_NAMES}


def stored_secret_names(secrets, host_id):
    return [name for name in SECRET_NAMES if secrets.get(secret_key(name, host_id))]


def host_values(entry, secrets):
    environ = {
        "DDCLIENT_LOGIN": entry.get("login", ""),
        "DDCLIENT_ROOT_DOMAIN": entry.get("root_domain", ""),
    }
    return entry_values(entry["protocol"], entry["host"], environ, host_secrets(secrets, entry["id"]))


def host_error(entry, secrets):
    return entry_error(entry["protocol"], entry["host"], host_values(entry, secrets))


def fail_validation(field, error):
    agent.set_status('validation-failed')
    json.dump([{'field': field, 'parameter': field, 'value': '', 'error': error}], fp=sys.stdout)
    sys.exit(3)


def save_host_request(data, entry, hosts, secrets):
    """Apply an add-host or alter-host request to entry, check it, then write
    the host list and the secrets. Exit with a validation error otherwise."""
    protocol_changed = data["protocol"] != entry.get("protocol")
    if data["host"].lower() != entry.get("host", "").lower():
        # ddclient keeps cache lines by name: older lines belong to a host
        # removed or renamed before
        entry["added"] = int(time.time())
    for field in HOST_FIELDS:
        if field in data:
            entry[field] = data[field]
    others = [other for other in hosts if other["id"] != entry["id"]]
    if any(other["host"].lower() == entry["host"].lower() for other in others):
        fail_validation("host", "host_exists")

    # A stored secret belongs to the protocol it was given for: after a switch,
    # a dyndns2 password must not become a duckdns token. An empty or missing
    # secret in the request keeps the stored one only for the same protocol.
    for name in SECRET_NAMES:
        key = secret_key(name, entry["id"])
        if protocol_changed:
            secrets[key] = ""
        if data.get(name, ""):
            secrets[key] = data[name]
        secrets.setdefault(key, "")

    error = host_error(entry, secrets)
    if error:
        field = "protocol" if error["error"] == "unsupported_protocol" else error["field"].replace("-", "_")
        fail_validation(field, "entry_" + error["error"])

    write_secrets(secrets)
    if len(others) == len(hosts):
        hosts = hosts + [entry]
    write_hosts([entry if other["id"] == entry["id"] else other for other in hosts])


@contextlib.contextmanager
def locked(name=LOCK_FILE):
    """Serialize tasks that read and write the host list: NS8 runs module
    tasks in parallel, and the last writer would win."""
    with open(name, "a") as fp:
        fcntl.flock(fp, fcntl.LOCK_EX)
        try:
            yield
        finally:
            fcntl.flock(fp, fcntl.LOCK_UN)


def read_secret_file():
    if not os.path.exists(SECRETS_FILE):
        return {}
    return agent.read_envfile(SECRETS_FILE)


def read_hosts():
    if not os.path.exists(HOSTS_FILE):
        return []
    with open(HOSTS_FILE) as fp:
        return json.load(fp)


def write_hosts(hosts):
    tmp = HOSTS_FILE + ".tmp"
    with open(tmp, "w") as fp:
        json.dump(hosts, fp, indent=2)
        fp.write("\n")
    os.replace(tmp, HOSTS_FILE)


def write_secrets(secrets):
    # The file holds provider credentials: keep it private to the module user
    oldmask = os.umask(0o077)
    try:
        agent.write_envfile(SECRETS_FILE + ".tmp", secrets)
        os.replace(SECRETS_FILE + ".tmp", SECRETS_FILE)
    finally:
        os.umask(oldmask)


def migrate_single_host(environ, secrets):
    """Turn the single host layout into a host list. Return the list and the
    secrets keyed by host id. Return an empty list if no host was set."""
    host = environ.get("DDCLIENT_HOST", "")
    migrated = {key: value for key, value in secrets.items() if key not in SECRET_KEYS}
    if not host:
        return [], migrated
    entry = {
        "id": new_host_id([]),
        "host": host,
        "protocol": environ.get("DDCLIENT_PROTOCOL", ""),
        "server": environ.get("DDCLIENT_SERVER", ""),
        "login": environ.get("DDCLIENT_LOGIN", ""),
        "root_domain": environ.get("DDCLIENT_ROOT_DOMAIN", ""),
        "ipv6": environ.get("DDCLIENT_IPV6", "") == "webv6",
    }
    for name, key in zip(SECRET_NAMES, SECRET_KEYS):
        migrated[secret_key(name, entry["id"])] = secrets.get(key, "")
    return [entry], migrated


def read_cache():
    """Return the ddclient cache parsed, or None if it cannot be read."""
    # Read the volume, not the container: the page reloads right after a
    # host change, while the container restarts. The file belongs to the
    # container user, so podman unshare is needed to open it
    try:
        mountpoint = subprocess.run(["podman", "volume", "inspect", "cache", "--format", "{{.Mountpoint}}"],
                                    capture_output=True, text=True, timeout=10, check=True).stdout.strip()
        result = subprocess.run(["podman", "unshare", "cat", os.path.join(mountpoint, "ddclient.cache")],
                                capture_output=True, text=True, timeout=10)
    except (subprocess.TimeoutExpired, subprocess.CalledProcessError):
        # No volume before the first start
        return None
    if result.returncode != 0:
        # No cache yet before the first update attempt
        return {} if "No such file" in result.stderr else None
    return parse_cache(result.stdout)


def host_status(cache, entry):
    """Tell what ddclient last did for a host, from its cache line."""
    line = None if cache is None else cache.get(entry["host"].lower())
    if line is None or int(line.get("atime") or 0) < entry.get("added", 0):
        return None
    mtime = int(line.get("mtime") or 0)
    atime = int(line.get("atime") or 0)
    # ddclient drops status-ipv4 when an attempt fails, and keeps the
    # address and mtime of the last success
    if line.get("status-ipv4"):
        state = line["status-ipv4"]
    elif atime > mtime:
        state = "failed"
    else:
        state = "unknown"
    # ddclient 4.0.0 porkbun stores neither mtime nor the address: a good
    # status comes from the last attempt. Drop once the image ships ddclient
    # 4.0.1 or later (ddclient#885)
    if entry.get("protocol") == "porkbun" and state == "good" and not mtime:
        mtime = atime
    return {
        "state": state,
        "state_ipv6": line.get("status-ipv6", ""),
        "ipv4": line.get("ipv4", ""),
        "ipv6": line.get("ipv6", ""),
        "mtime": mtime,
        "atime": atime,
    }


def migrate_if_needed(environ):
    """Move a single host layout to the host list, unless hosts exist.
    Decide from the data: create-module writes an empty hosts.json before a
    restore brings back an old backup without one."""
    old = read_secret_file()
    if not environ.get("DDCLIENT_HOST") or read_hosts():
        if any(key in old for key in SECRET_KEYS):
            write_secrets({key: value for key, value in old.items() if key not in SECRET_KEYS})
        return []
    hosts, secrets = migrate_single_host(environ, old)
    # Keep the old keys until hosts.json is written: a crash in between
    # leaves a state the next run can migrate again
    write_secrets({**old, **secrets})
    write_hosts(hosts)
    write_secrets(secrets)
    return hosts


def parse_cache(text):
    """Parse the ddclient cache: one "key=value,key=value host" line per host.
    Return {host: {key: value}}."""
    status = {}
    for line in text.splitlines():
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        fields, _, host = line.rpartition(" ")
        if not host:
            continue
        status[host.lower()] = dict(pair.split("=", 1) for pair in fields.split(",") if "=" in pair)
    return status
