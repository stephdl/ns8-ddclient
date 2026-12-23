#
# Copyright (C) 2026 Nethesis S.r.l.
# SPDX-License-Identifier: GPL-3.0-or-later
#

import json
import os
import stat

import pytest

# Written by hand, not read from the descriptor: a change of protocols.json must show up here
EXPECTED_REQUIRED = {
    "changeip": ["login", "password"],
    "dslreports1": ["login", "password"],
    "duckdns": ["password"],
    "dyndns1": ["login", "password"],
    "dyndns2": ["login", "password"],
    "easydns": ["login", "password"],
    "namecheap": ["login", "password"],
    "porkbun": ["apikey", "secretapikey"],
    "zoneedit1": ["login", "password"],
}
REQUIRED = [(name, field) for name, fields in EXPECTED_REQUIRED.items() for field in fields]


def complete(protocol):
    return {field: "value-" + field for field in EXPECTED_REQUIRED[protocol]}


def request(**fields):
    data = {"host": "home.example.com", "protocol": "dyndns2", "login": "user", "password": "pw1"}
    data.update(fields)
    return data


def new_entry(host_id="aaaa1111"):
    return {"id": host_id, "server": "", "login": "", "root_domain": "", "ipv6": False}


def refused(dp, capsys, *args):
    """Run save_host_request and return the validation error it prints."""
    with pytest.raises(SystemExit) as exc:
        dp.save_host_request(*args)
    assert exc.value.code == 3
    return json.loads(capsys.readouterr().out)[0]


@pytest.fixture
def status(monkeypatch, dp):
    calls = []
    monkeypatch.setattr(dp.agent, "set_status", calls.append)
    return calls


def test_descriptor_matches_expectations(dp):
    assert sorted(dp.load()) == sorted(EXPECTED_REQUIRED)
    for name, fields in EXPECTED_REQUIRED.items():
        required = [var["name"] for var in dp.load()[name]["vars"] if var["required"]]
        assert required == fields


@pytest.mark.parametrize("protocol", EXPECTED_REQUIRED)
def test_complete_protocol_is_accepted(dp, protocol):
    assert dp.entry_error(protocol, "home.example.com", complete(protocol)) is None


@pytest.mark.parametrize("protocol, field", REQUIRED)
def test_missing_required_field(dp, protocol, field):
    values = complete(protocol)
    del values[field]
    assert dp.entry_error(protocol, "home.example.com", values) == {"error": "required", "field": field}
    values[field] = ""
    assert dp.entry_error(protocol, "home.example.com", values) == {"error": "required", "field": field}


def test_unknown_protocol(dp):
    assert dp.entry_error("nope", "home.example.com", {}) == {"error": "unsupported_protocol", "field": "nope"}
    assert dp.entry_values("nope", "home.example.com", {"DDCLIENT_LOGIN": "user"}, {}) == {}


@pytest.mark.parametrize("bad", ["us#er", "user\nroot", "#"])
def test_comment_or_line_break_in_a_value(dp, bad):
    values = {"login": bad, "password": "pw1"}
    assert dp.entry_error("dyndns2", "home.example.com", values) == {"error": "invalid", "field": "login"}


def test_hash_in_a_secret(dp):
    values = {"login": "user", "password": "pw#1"}
    assert dp.entry_error("dyndns2", "home.example.com", values) is None


# What entry_values must return for each protocol. The same name sits in both sources with a
# different value, so a secret read from the environment, or the reverse, shows up.
ENVIRON = {
    "DDCLIENT_LOGIN": "env-login",
    "DDCLIENT_ROOT_DOMAIN": "env.example.org",
    "DDCLIENT_PASSWORD": "env-password",
    "DDCLIENT_APIKEY": "env-apikey",
    "DDCLIENT_SECRETAPIKEY": "env-secretapikey",
}
SECRETS = {
    "DDCLIENT_LOGIN": "secret-login",
    "DDCLIENT_ROOT_DOMAIN": "secret-root",
    "DDCLIENT_PASSWORD": "secret-password",
    "DDCLIENT_APIKEY": "secret-apikey",
    "DDCLIENT_SECRETAPIKEY": "secret-secretapikey",
}
LOGIN_PASSWORD = {"login": "env-login", "password": "secret-password"}
EXPECTED_VALUES = {
    "changeip": LOGIN_PASSWORD,
    "dslreports1": LOGIN_PASSWORD,
    "duckdns": {"password": "secret-password"},
    "dyndns1": LOGIN_PASSWORD,
    "dyndns2": LOGIN_PASSWORD,
    "easydns": LOGIN_PASSWORD,
    "namecheap": LOGIN_PASSWORD,
    "porkbun": {"apikey": "secret-apikey", "secretapikey": "secret-secretapikey", "root-domain": "env.example.org"},
    "zoneedit1": LOGIN_PASSWORD,
}


@pytest.mark.parametrize("protocol", EXPECTED_VALUES)
def test_entry_values_per_protocol(dp, protocol):
    values = dp.entry_values(protocol, "home.example.com", ENVIRON, SECRETS)
    assert values == EXPECTED_VALUES[protocol]


def test_entry_values_reads_secrets_apart(dp):
    values = dp.entry_values("dyndns2", "home.example.com", {"DDCLIENT_LOGIN": "user", "DDCLIENT_PASSWORD": "env"},
                             {"DDCLIENT_PASSWORD": "stored"})
    assert values == {"login": "user", "password": "stored"}


def test_porkbun_root_domain_filled_for_two_labels(dp):
    secrets = {"DDCLIENT_APIKEY": "pk", "DDCLIENT_SECRETAPIKEY": "sk"}
    values = dp.entry_values("porkbun", "example.com", {}, secrets)
    assert values == {"apikey": "pk", "secretapikey": "sk", "root-domain": "example.com"}
    assert dp.entry_error("porkbun", "example.com", values) is None


def test_porkbun_root_domain_not_guessed(dp):
    secrets = {"DDCLIENT_APIKEY": "pk", "DDCLIENT_SECRETAPIKEY": "sk"}
    assert dp.entry_values("porkbun", "home.example.com", {}, secrets)["root-domain"] == ""
    assert dp.entry_values("porkbun", "localhost", {}, secrets)["root-domain"] == ""
    given = dp.entry_values("porkbun", "example.com", {"DDCLIENT_ROOT_DOMAIN": "other.org"}, secrets)
    assert given["root-domain"] == "other.org"


def test_other_protocol_has_no_root_domain_fill(dp):
    values = dp.entry_values("dyndns2", "example.com", {}, {})
    assert "root-domain" not in values


@pytest.mark.parametrize("host, ok", [
    ("example.com", True),
    ("EXAMPLE.com", True),
    ("home.Example.com", True),
    ("notexample.com", False),
    ("home.example.org", False),
    ("com", False),
])
def test_host_in_root_domain(dp, host, ok):
    values = {"apikey": "pk", "secretapikey": "sk", "root-domain": "example.com"}
    expected = None if ok else {"error": "root_domain", "field": "root-domain"}
    assert dp.entry_error("porkbun", host, values) == expected


def test_new_host_is_written(dp, status):
    entry = new_entry()
    dp.save_host_request(request(), entry, [], {})
    assert status == []
    hosts = json.load(open("hosts.json"))
    assert hosts == [{"id": "aaaa1111", "server": "", "login": "user", "root_domain": "", "ipv6": False,
                      "host": "home.example.com", "protocol": "dyndns2", "added": entry["added"]}]
    assert dp.agent.read_envfile("password.env") == {
        "DDCLIENT_PASSWORD_AAAA1111": "pw1",
        "DDCLIENT_APIKEY_AAAA1111": "",
        "DDCLIENT_SECRETAPIKEY_AAAA1111": "",
    }


def test_secrets_file_is_private(dp, status):
    os.umask(0o022)
    dp.save_host_request(request(), new_entry(), [], {})
    assert stat.S_IMODE(os.stat("password.env").st_mode) == 0o600


def test_changed_host_replaces_its_entry(dp, status):
    other = {"id": "bbbb2222", "host": "other.example.com", "protocol": "dyndns2", "login": "o", "added": 5}
    old = {"id": "aaaa1111", "host": "home.example.com", "protocol": "dyndns2", "login": "user", "added": 7}
    secrets = {"DDCLIENT_PASSWORD_AAAA1111": "pw1", "DDCLIENT_PASSWORD_BBBB2222": "pw2"}
    dp.save_host_request(request(login="newuser", password=""), dict(old), [other, old], secrets)
    hosts = json.load(open("hosts.json"))
    assert [entry["id"] for entry in hosts] == ["bbbb2222", "aaaa1111"]
    assert hosts[0] == other
    assert hosts[1]["login"] == "newuser"
    assert hosts[1]["added"] == 7


def test_duplicate_name_is_refused_in_another_case(dp, status, capsys):
    other = {"id": "bbbb2222", "host": "Home.Example.com", "protocol": "dyndns2", "login": "o", "added": 5}
    error = refused(dp, capsys, request(), new_entry(), [other], {})
    assert error == {"field": "host", "parameter": "host", "value": "", "error": "host_exists"}
    assert status == ["validation-failed"]


def test_host_keeps_its_own_name_when_altered(dp, status):
    old = {"id": "aaaa1111", "host": "home.example.com", "protocol": "dyndns2", "login": "user", "added": 7}
    dp.save_host_request(request(host="HOME.example.com"), dict(old), [old], {"DDCLIENT_PASSWORD_AAAA1111": "pw1"})
    assert json.load(open("hosts.json"))[0]["added"] == 7


def test_added_is_reset_on_rename_only(dp, status):
    old = {"id": "aaaa1111", "host": "home.example.com", "protocol": "dyndns2", "login": "user", "added": 7}
    secrets = {"DDCLIENT_PASSWORD_AAAA1111": "pw1"}
    dp.save_host_request(request(host="new.example.com"), dict(old), [old], secrets)
    assert json.load(open("hosts.json"))[0]["added"] > 7


def test_stored_secret_kept_for_same_protocol(dp, status):
    old = {"id": "aaaa1111", "host": "home.example.com", "protocol": "dyndns2", "login": "user", "added": 7}
    secrets = {"DDCLIENT_PASSWORD_AAAA1111": "pw1"}
    dp.save_host_request(request(password=""), dict(old), [old], secrets)
    assert dp.agent.read_envfile("password.env")["DDCLIENT_PASSWORD_AAAA1111"] == "pw1"
    # A missing field keeps it as well
    data = request()
    del data["password"]
    dp.save_host_request(data, dict(old), [old], {"DDCLIENT_PASSWORD_AAAA1111": "pw1"})
    assert dp.agent.read_envfile("password.env")["DDCLIENT_PASSWORD_AAAA1111"] == "pw1"


def test_new_secret_replaces_stored_one(dp, status):
    old = {"id": "aaaa1111", "host": "home.example.com", "protocol": "dyndns2", "login": "user", "added": 7}
    dp.save_host_request(request(password="pw2"), dict(old), [old], {"DDCLIENT_PASSWORD_AAAA1111": "pw1"})
    assert dp.agent.read_envfile("password.env")["DDCLIENT_PASSWORD_AAAA1111"] == "pw2"


def test_secret_dropped_after_protocol_switch(dp, status, capsys):
    old = {"id": "aaaa1111", "host": "home.example.com", "protocol": "dyndns2", "login": "user", "added": 7}
    secrets = {"DDCLIENT_PASSWORD_AAAA1111": "pw1"}
    # The password of dyndns2 must not become the duckdns token
    error = refused(dp, capsys, request(protocol="duckdns", password=""), dict(old), [old], secrets)
    assert error["field"] == "password"
    assert error["error"] == "entry_required"


def test_secret_given_after_protocol_switch_is_used(dp, status):
    old = {"id": "aaaa1111", "host": "home.example.com", "protocol": "dyndns2", "login": "user", "added": 7}
    dp.save_host_request(request(protocol="duckdns", password="token"), dict(old), [old],
                         {"DDCLIENT_PASSWORD_AAAA1111": "pw1", "DDCLIENT_APIKEY_AAAA1111": "old-key"})
    assert dp.agent.read_envfile("password.env") == {
        "DDCLIENT_PASSWORD_AAAA1111": "token",
        "DDCLIENT_APIKEY_AAAA1111": "",
        "DDCLIENT_SECRETAPIKEY_AAAA1111": "",
    }


@pytest.mark.parametrize("data, field, error", [
    (request(protocol="nope", host="new.example.com"), "protocol", "entry_unsupported_protocol"),
    (request(login="", host="new.example.com"), "login", "entry_required"),
    (request(login="us#er", host="new.example.com"), "login", "entry_invalid"),
    (request(protocol="porkbun", apikey="pk", secretapikey="sk", root_domain="example.org", host="new.example.com"),
     "root_domain", "entry_root_domain"),
    (request(host="HOME.example.com"), "host", "host_exists"),
])
def test_refused_request_writes_nothing(dp, status, capsys, data, field, error):
    other = {"id": "bbbb2222", "host": "home.example.com", "protocol": "dyndns2", "login": "o", "added": 5}
    result = refused(dp, capsys, data, new_entry(), [other], {})
    assert (result["field"], result["error"]) == (field, error)
    assert status == ["validation-failed"]
    assert not os.path.exists("hosts.json")
    assert not os.path.exists("password.env")
    assert not os.path.exists("hosts.json.tmp")
    assert not os.path.exists("password.env.tmp")


def test_refused_request_leaves_existing_files_alone(dp, status, capsys):
    other = {"id": "bbbb2222", "host": "other.example.com", "protocol": "dyndns2", "login": "o", "added": 5}
    dp.save_host_request(request(host="other.example.com"), other, [], {})
    hosts_before = open("hosts.json", "rb").read()
    secrets_before = open("password.env", "rb").read()
    refused(dp, capsys, request(host="OTHER.example.com", login=""), new_entry(), json.load(open("hosts.json")),
            dp.read_secret_file())
    assert open("hosts.json", "rb").read() == hosts_before
    assert open("password.env", "rb").read() == secrets_before
