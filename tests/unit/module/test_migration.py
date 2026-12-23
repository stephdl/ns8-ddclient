#
# Copyright (C) 2026 Nethesis S.r.l.
# SPDX-License-Identifier: GPL-3.0-or-later
#

import json
import os
import stat

import pytest

OLD_ENV = {
    "DDCLIENT_HOST": "home.example.com",
    "DDCLIENT_PROTOCOL": "dyndns2",
    "DDCLIENT_SERVER": "dyn.example.org",
    "DDCLIENT_LOGIN": "user",
    "DDCLIENT_ROOT_DOMAIN": "example.com",
    "DDCLIENT_IPV6": "webv6",
}
OLD_SECRETS = {
    "DDCLIENT_PASSWORD": "pw-old",
    "DDCLIENT_APIKEY": "key-old",
    "DDCLIENT_SECRETAPIKEY": "secret-old",
}


def read(path):
    with open(path, "rb") as fp:
        return fp.read()


@pytest.fixture
def old_setup(dp):
    """password.env as an older release left it, next to an unrelated line."""
    dp.write_secrets({**OLD_SECRETS, "DDCLIENT_OTHER": "kept"})
    return dp


def test_old_setup_becomes_one_host(old_setup):
    dp = old_setup
    hosts = dp.migrate_if_needed(OLD_ENV)
    assert len(hosts) == 1
    host_id = hosts[0]["id"]
    assert hosts[0] == {
        "id": host_id,
        "host": "home.example.com",
        "protocol": "dyndns2",
        "server": "dyn.example.org",
        "login": "user",
        "root_domain": "example.com",
        "ipv6": True,
    }
    assert dp.read_hosts() == hosts
    assert dp.read_secret_file() == {
        "DDCLIENT_OTHER": "kept",
        "DDCLIENT_PASSWORD_" + host_id.upper(): "pw-old",
        "DDCLIENT_APIKEY_" + host_id.upper(): "key-old",
        "DDCLIENT_SECRETAPIKEY_" + host_id.upper(): "secret-old",
    }


def test_secrets_file_stays_private(old_setup):
    old_setup.migrate_if_needed(OLD_ENV)
    assert stat.S_IMODE(os.stat("password.env").st_mode) == 0o600


@pytest.mark.parametrize("ipv6", ["", "webv6x", "static"])
def test_ipv6_only_for_webv6(old_setup, ipv6):
    hosts = old_setup.migrate_if_needed({**OLD_ENV, "DDCLIENT_IPV6": ipv6})
    assert hosts[0]["ipv6"] is False


def test_second_run_changes_nothing(old_setup):
    dp = old_setup
    assert dp.migrate_if_needed(OLD_ENV)
    hosts_before, secrets_before = read("hosts.json"), read("password.env")
    assert dp.migrate_if_needed(OLD_ENV) == []
    assert read("hosts.json") == hosts_before
    assert read("password.env") == secrets_before


def test_existing_hosts_are_not_migrated_and_old_keys_go(old_setup):
    dp = old_setup
    existing = [{"id": "aaaa1111", "host": "kept.example.com", "protocol": "duckdns",
                 "server": "", "login": "", "root_domain": "", "ipv6": False}]
    dp.write_hosts(existing)
    assert dp.migrate_if_needed(OLD_ENV) == []
    assert dp.read_hosts() == existing
    assert dp.read_secret_file() == {"DDCLIENT_OTHER": "kept"}


def test_no_host_in_environment_migrates_nothing(old_setup):
    dp = old_setup
    env = {key: value for key, value in OLD_ENV.items() if key != "DDCLIENT_HOST"}
    assert dp.migrate_if_needed(env) == []
    assert not os.path.exists("hosts.json")
    assert dp.read_secret_file() == {"DDCLIENT_OTHER": "kept"}


def test_no_files_and_no_host(dp):
    assert dp.migrate_if_needed({}) == []
    assert not os.path.exists("hosts.json")
    assert not os.path.exists("password.env")


def test_empty_host_list_of_a_restore_is_migrated(old_setup):
    dp = old_setup
    # create-module writes this file before a restore brings an old backup
    dp.write_hosts([])
    hosts = dp.migrate_if_needed(OLD_ENV)
    assert len(hosts) == 1
    assert dp.read_hosts() == hosts


def test_crash_before_hosts_json_loses_no_secret(old_setup, monkeypatch):
    dp = old_setup

    def crash(hosts):
        # The per-host secrets must be on disk already, next to the old keys
        stored = dp.read_secret_file()
        for name in ["PASSWORD", "APIKEY", "SECRETAPIKEY"]:
            assert stored[f"DDCLIENT_{name}_{hosts[0]['id'].upper()}"] == OLD_SECRETS[f"DDCLIENT_{name}"]
        raise OSError("disk full")

    # A scoped patch: undo() would also drop the chdir of the dp fixture
    with monkeypatch.context() as patch:
        patch.setattr(dp, "write_hosts", crash)
        with pytest.raises(OSError):
            dp.migrate_if_needed(OLD_ENV)
    assert not os.path.exists("hosts.json")
    old = dp.read_secret_file()
    for key, value in OLD_SECRETS.items():
        assert old[key] == value
    assert old["DDCLIENT_OTHER"] == "kept"

    # The next run starts again from the state the crash left
    hosts = dp.migrate_if_needed(OLD_ENV)
    assert len(hosts) == 1
    final = dp.read_secret_file()
    host_id = hosts[0]["id"].upper()
    assert final["DDCLIENT_PASSWORD_" + host_id] == "pw-old"
    assert final["DDCLIENT_APIKEY_" + host_id] == "key-old"
    assert final["DDCLIENT_SECRETAPIKEY_" + host_id] == "secret-old"
    assert not any(key in final for key in OLD_SECRETS)


def test_crash_after_hosts_json_keeps_the_secrets(old_setup, monkeypatch):
    dp = old_setup
    real = dp.write_secrets

    def crash(secrets):
        # The last write, the one that drops the old keys
        if not any(key in secrets for key in OLD_SECRETS):
            raise OSError("killed")
        return real(secrets)

    with monkeypatch.context() as patch:
        patch.setattr(dp, "write_secrets", crash)
        with pytest.raises(OSError):
            dp.migrate_if_needed(OLD_ENV)
    # Hosts exist now: the next run only cleans the old keys and keeps the host
    host_id = json.loads(read("hosts.json"))[0]["id"]
    assert dp.migrate_if_needed(OLD_ENV) == []
    assert dp.read_secret_file()["DDCLIENT_PASSWORD_" + host_id.upper()] == "pw-old"


def test_single_host_without_secrets_gets_empty_values(dp):
    hosts, secrets = dp.migrate_single_host(OLD_ENV, {})
    host_id = hosts[0]["id"].upper()
    assert secrets == {
        "DDCLIENT_PASSWORD_" + host_id: "",
        "DDCLIENT_APIKEY_" + host_id: "",
        "DDCLIENT_SECRETAPIKEY_" + host_id: "",
    }


def test_single_host_without_host_drops_only_old_keys(dp):
    hosts, secrets = dp.migrate_single_host({}, {**OLD_SECRETS, "DDCLIENT_OTHER": "kept"})
    assert hosts == []
    assert secrets == {"DDCLIENT_OTHER": "kept"}
