#
# Copyright (C) 2026 Nethesis S.r.l.
# SPDX-License-Identifier: GPL-3.0-or-later
#

import pytest

# As ddclient writes it: comments, an empty line, a line without a host, an upper case host
CACHE_TEXT = """\
## ddclient cache
## Do not edit.

atime=1700000100,ip=203.0.113.7,ipv4=203.0.113.7,mtime=1700000000,status-ipv4=good home.example.com
atime=1700000200,ipv4=203.0.113.7,mtime=1700000000 failing.example.com
atime=1700000300,ipv4=203.0.113.9,ipv6=2001:db8::1,mtime=1700000250,status-ipv4=good,status-ipv6=good Dual.Example.COM
atime=1700000400,mtime=1700000400
   atime=1700000500,mtime=1700000500 padded.example.com   
"""


def entry(host="home.example.com", **extra):
    return {"id": "aaaa1111", "host": host, "protocol": "dyndns2", **extra}


def test_parse_cache_reads_every_host(dp):
    cache = dp.parse_cache(CACHE_TEXT)
    for host in ["dual.example.com", "failing.example.com", "home.example.com", "padded.example.com"]:
        assert host in cache
    assert cache["home.example.com"] == {
        "atime": "1700000100",
        "ip": "203.0.113.7",
        "ipv4": "203.0.113.7",
        "mtime": "1700000000",
        "status-ipv4": "good",
    }


def test_parse_cache_host_is_lower_case(dp):
    cache = dp.parse_cache(CACHE_TEXT)
    assert cache["dual.example.com"]["status-ipv6"] == "good"
    assert "Dual.Example.COM" not in cache


def test_parse_cache_skips_comments_and_empty_lines(dp):
    assert dp.parse_cache("# a\n\n   \n#b\n") == {}


def test_parse_cache_hostless_line_gives_no_host_data(dp):
    # The line has no space. It must not give data to any host name
    cache = dp.parse_cache("atime=1,mtime=2\n")
    assert all(not fields for fields in cache.values())


def test_parse_cache_empty_text(dp):
    assert dp.parse_cache("") == {}


def test_parse_cache_ignores_a_pair_without_equal(dp):
    assert dp.parse_cache("atime=5,junk,mtime=6 a.example.com\n") == {"a.example.com": {"atime": "5", "mtime": "6"}}


def test_parse_cache_keeps_equal_signs_in_a_value(dp):
    assert dp.parse_cache("key=a=b h.example.com\n") == {"h.example.com": {"key": "a=b"}}


def test_good(dp):
    cache = dp.parse_cache(CACHE_TEXT)
    assert dp.host_status(cache, entry()) == {
        "state": "good",
        "state_ipv6": "",
        "ipv4": "203.0.113.7",
        "ipv6": "",
        "mtime": 1700000000,
        "atime": 1700000100,
    }


def test_failed_attempt_after_a_success(dp):
    # ddclient drops status-ipv4 on a failure and keeps the old address and mtime
    cache = dp.parse_cache(CACHE_TEXT)
    status = dp.host_status(cache, entry("failing.example.com"))
    assert status["state"] == "failed"
    assert status["mtime"] == 1700000000
    assert status["atime"] == 1700000200
    assert status["ipv4"] == "203.0.113.7"


def test_unknown_when_attempt_is_not_after_the_success(dp):
    cache = {"home.example.com": {"atime": "100", "mtime": "100"}}
    assert dp.host_status(cache, entry())["state"] == "unknown"


def test_status_text_of_ddclient_is_passed_on(dp):
    cache = {"home.example.com": {"atime": "100", "mtime": "50", "status-ipv4": "failed"}}
    assert dp.host_status(cache, entry())["state"] == "failed"


def test_ipv6_fields(dp):
    cache = dp.parse_cache(CACHE_TEXT)
    status = dp.host_status(cache, entry("Dual.Example.com", ipv6=True))
    assert status["state"] == "good"
    assert status["state_ipv6"] == "good"
    assert status["ipv4"] == "203.0.113.9"
    assert status["ipv6"] == "2001:db8::1"


def test_host_name_case_is_ignored(dp):
    cache = dp.parse_cache(CACHE_TEXT)
    assert dp.host_status(cache, entry("HOME.example.COM"))["state"] == "good"


def test_never_tried(dp):
    assert dp.host_status({}, entry()) is None
    assert dp.host_status(dp.parse_cache(CACHE_TEXT), entry("other.example.com")) is None


def test_cache_unreadable(dp):
    assert dp.host_status(None, entry()) is None


def test_line_older_than_the_host_is_not_its_status(dp):
    # A host removed and added again must not show the old line
    cache = {"home.example.com": {"atime": "1000", "mtime": "1000", "status-ipv4": "good"}}
    assert dp.host_status(cache, entry(added=1001)) is None
    assert dp.host_status(cache, entry(added=1000))["state"] == "good"
    assert dp.host_status(cache, entry(added=999))["state"] == "good"


def test_host_without_added_takes_any_line(dp):
    cache = {"home.example.com": {"atime": "1", "mtime": "1", "status-ipv4": "good"}}
    assert dp.host_status(cache, entry())["state"] == "good"


def test_line_without_atime_is_older_than_a_dated_host(dp):
    assert dp.host_status({"home.example.com": {"status-ipv4": "good"}}, entry(added=5)) is None


def test_porkbun_good_without_mtime_takes_the_attempt_time(dp):
    # ddclient 4.0.0 stores neither mtime nor the address for porkbun
    cache = {"home.example.com": {"atime": "1700000300", "status-ipv4": "good"}}
    status = dp.host_status(cache, entry(protocol="porkbun"))
    assert status["state"] == "good"
    assert status["mtime"] == 1700000300
    assert status["ipv4"] == ""


def test_porkbun_rule_is_for_porkbun_only(dp):
    cache = {"home.example.com": {"atime": "1700000300", "status-ipv4": "good"}}
    assert dp.host_status(cache, entry(protocol="dyndns2"))["mtime"] == 0


def test_porkbun_keeps_a_real_mtime(dp):
    cache = {"home.example.com": {"atime": "300", "mtime": "200", "status-ipv4": "good"}}
    assert dp.host_status(cache, entry(protocol="porkbun"))["mtime"] == 200


def test_porkbun_failure_is_not_turned_into_a_success(dp):
    cache = {"home.example.com": {"atime": "300"}}
    status = dp.host_status(cache, entry(protocol="porkbun"))
    assert status["state"] == "failed"
    assert status["mtime"] == 0


def test_cache_text_to_status(dp):
    cache = dp.parse_cache("atime=9,mtime=0,status-ipv4=good home.example.com\n")
    assert dp.host_status(cache, entry(protocol="porkbun"))["mtime"] == 9
