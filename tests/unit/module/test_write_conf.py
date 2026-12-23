#
# Copyright (C) 2026 Nethesis S.r.l.
# SPDX-License-Identifier: GPL-3.0-or-later
#

import pytest

HEAD = """\
daemon=300
pid=/var/run/ddclient/ddclient.pid
ssl=yes
"""
WEB_V4 = "usev4=webv4, webv4=api.ipify.org\n"

# Never written in clear: a distinctive text, with the characters that need quotes
SECRETS = {
    "DDCLIENT_PASSWORD_AAAA1111": "pw-s3cret'one",
    "DDCLIENT_PASSWORD_BBBB2222": "pw-s3cret two",
    "DDCLIENT_APIKEY_CCCC3333": "pk_apikey_value",
    "DDCLIENT_SECRETAPIKEY_CCCC3333": "sk_secretapikey_value",
}


def host(host_id="aaaa1111", name="home.example.com", **fields):
    entry = {"id": host_id, "host": name, "protocol": "dyndns2", "server": "", "login": "user",
             "root_domain": "", "ipv6": False}
    entry.update(fields)
    return entry


def block(*lines):
    return "".join(line + ", \\\n" for line in lines[:-1]) + lines[-1] + "\n"


DYNDNS2 = block("protocol=dyndns2", "server=members.dyndns.org", "login=user",
                "password_env=DDCLIENT_PASSWORD_AAAA1111", "home.example.com")


@pytest.fixture
def render(write_conf, dp, monkeypatch):
    """Write the state files, run main() and return the text of config/ddclient.conf."""
    def run(hosts, secrets=SECRETS, **env):
        for key, value in env.items():
            monkeypatch.setenv(key, value)
        dp.write_hosts(hosts)
        dp.write_secrets(secrets)
        write_conf.main()
        with open("config/ddclient.conf") as fp:
            return fp.read()
    return run


def test_web_source_with_defaults(render):
    assert render([host()]) == HEAD + WEB_V4 + DYNDNS2


def test_web_source_with_given_services_and_daemon(render):
    text = render([host(ipv6=True)], DDCLIENT_DAEMON="600", DDCLIENT_WEBV4="v4.example.net/ip",
                  DDCLIENT_WEBV6="v6.example.net")
    assert text == (
        "daemon=600\npid=/var/run/ddclient/ddclient.pid\nssl=yes\n"
        "usev4=webv4, webv4=v4.example.net/ip\n"
        + block("protocol=dyndns2", "server=members.dyndns.org", "login=user",
                "password_env=DDCLIENT_PASSWORD_AAAA1111", "usev6=webv6", "webv6=v6.example.net",
                "home.example.com")
    )


def test_empty_service_values_fall_back_to_the_defaults(render):
    text = render([host(ipv6=True)], DDCLIENT_WEBV4="", DDCLIENT_WEBV6="", DDCLIENT_DAEMON="")
    assert text.startswith(HEAD + WEB_V4)
    assert "usev6=webv6, \\\nwebv6=api6.ipify.org, \\\n" in text


def test_ipv6_is_added_only_to_the_host_that_asks(render):
    hosts = [host(ipv6=True), host("bbbb2222", "other.example.com", ipv6=False)]
    text = render(hosts)
    assert text == (
        HEAD + WEB_V4
        + block("protocol=dyndns2", "server=members.dyndns.org", "login=user",
                "password_env=DDCLIENT_PASSWORD_AAAA1111", "usev6=webv6", "webv6=api6.ipify.org",
                "home.example.com")
        + block("protocol=dyndns2", "server=members.dyndns.org", "login=user",
                "password_env=DDCLIENT_PASSWORD_BBBB2222", "other.example.com")
    )


def test_static_source_without_ipv6(render):
    text = render([host(ipv6=True)], DDCLIENT_IP_SOURCE="static", DDCLIENT_STATICV4="192.0.2.10")
    assert text == HEAD + "usev4=ipv4, ipv4=192.0.2.10\n" + DYNDNS2


def test_static_source_with_ipv6(render):
    env = {"DDCLIENT_IP_SOURCE": "static", "DDCLIENT_STATICV4": "192.0.2.10",
           "DDCLIENT_STATICV6": "2001:db8::10"}
    text = render([host(ipv6=True), host("bbbb2222", "other.example.com")], **env)
    assert text == (
        HEAD + "usev4=ipv4, ipv4=192.0.2.10\n"
        + block("protocol=dyndns2", "server=members.dyndns.org", "login=user",
                "password_env=DDCLIENT_PASSWORD_AAAA1111", "usev6=ipv6", "ipv6=2001:db8::10",
                "home.example.com")
        + block("protocol=dyndns2", "server=members.dyndns.org", "login=user",
                "password_env=DDCLIENT_PASSWORD_BBBB2222", "other.example.com")
    )


def test_static_source_ignores_the_web_services(render):
    text = render([host()], DDCLIENT_IP_SOURCE="static", DDCLIENT_STATICV4="192.0.2.10",
                  DDCLIENT_WEBV4="v4.example.net")
    assert "webv" not in text


def test_server_of_the_host_replaces_the_default(render):
    text = render([host(server="dyn.example.org")])
    assert "server=dyn.example.org, \\\n" in text
    assert "members.dyndns.org" not in text


def test_porkbun_host(render):
    text = render([host("cccc3333", "example.com", protocol="porkbun", login="")])
    assert text == HEAD + WEB_V4 + block(
        "protocol=porkbun", "server=api.porkbun.com", "apikey_env=DDCLIENT_APIKEY_CCCC3333",
        "secretapikey_env=DDCLIENT_SECRETAPIKEY_CCCC3333", "root-domain=example.com", "example.com")


def test_quote_and_backslash_in_a_value(render):
    text = render([host(login="us'er\\x")])
    assert "login='us\\'er\\\\x', \\\n" in text


def test_space_in_a_value_is_quoted(render):
    assert "login='my user', \\\n" in render([host(login="my user")])


@pytest.mark.parametrize("value", ["user", "a.b_c-d+e", "me@example.com", "dir/x", "a:b"])
def test_safe_value_is_not_quoted(render, value):
    assert f"login={value}, \\\n" in render([host(login=value)])


def test_host_in_error_is_left_out_and_the_others_stay(render, capsys):
    hosts = [
        host("aaaa1111", "first.example.com"),
        host("dddd4444", "broken.example.com"),
        host("bbbb2222", "last.example.com"),
    ]
    text = render(hosts)
    assert "broken.example.com" not in text
    assert "first.example.com" in text
    assert "last.example.com" in text
    err = capsys.readouterr().err
    assert err == "'password' is required by protocol dyndns2: broken.example.com is not updated\n"


def test_unsupported_protocol_is_left_out(render, capsys):
    text = render([host(protocol="nope"), host("bbbb2222", "last.example.com")])
    assert "home.example.com" not in text
    assert "last.example.com" in text
    assert "protocol 'nope' is not supported by ddclient 4.0.0: home.example.com is not updated" in capsys.readouterr().err


def test_hash_in_a_plain_value_is_left_out(render, capsys):
    text = render([host(login="us#er")])
    assert text == HEAD + WEB_V4
    assert "cannot contain '#' or a newline" in capsys.readouterr().err


def test_host_outside_the_root_domain_is_left_out(render, capsys):
    text = render([host("cccc3333", "example.com", protocol="porkbun", root_domain="other.org")])
    assert text == HEAD + WEB_V4
    assert "does not end with the root domain" in capsys.readouterr().err


def test_no_host_gives_only_the_global_lines(render):
    assert render([]) == HEAD + WEB_V4


def test_no_secret_value_in_the_file(render):
    hosts = [host(), host("bbbb2222", "other.example.com"),
             host("cccc3333", "example.org", protocol="porkbun", login="")]
    text = render(hosts)
    for value in SECRETS.values():
        assert value not in text
    # Not the value in any form: the quote character of the value is escaped by quote()
    assert "s3cret" not in text
    assert "pk_apikey" not in text
    assert "sk_secretapikey" not in text


def test_each_secret_is_named_by_a_variable_of_password_env(render, dp):
    hosts = [host(), host("bbbb2222", "other.example.com"),
             host("cccc3333", "example.org", protocol="porkbun", login="")]
    text = render(hosts)
    refs = [part.split("=", 1) for line in text.splitlines() for part in [line.rstrip(", \\")]
            if "_env=" in part]
    assert [name for name, _ in refs] == ["password_env", "password_env", "apikey_env", "secretapikey_env"]
    stored = dp.read_secret_file()
    for _, variable in refs:
        assert variable in stored


def test_secret_with_hash_and_quote_stays_out_of_the_file(render):
    secrets = {"DDCLIENT_PASSWORD_AAAA1111": "p#ss'w\\rd"}
    text = render([host()], secrets=secrets)
    assert "p#ss" not in text
    assert "password_env=DDCLIENT_PASSWORD_AAAA1111" in text


def test_conf_is_rewritten_not_appended(render):
    first = render([host()])
    assert render([host()]) == first
