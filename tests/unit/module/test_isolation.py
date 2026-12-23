#
# Copyright (C) 2026 Nethesis S.r.l.
# SPDX-License-Identifier: GPL-3.0-or-later
#

"""A call that a test did not fake must fail it, even where the module catches every Exception."""

import pytest


def swallow(call):
    try:
        call()
    except Exception:
        pass


def test_agent_call_not_faked(dp):
    with pytest.raises(pytest.fail.Exception, match="agent call not faked"):
        swallow(lambda: dp.fail_validation("host", "host_exists"))


def test_unknown_agent_name_not_faked(dp):
    # The stub does not define these, and a plain AttributeError would be swallowed
    with pytest.raises(pytest.fail.Exception, match="agent call not faked"):
        swallow(lambda: dp.agent.unset_env("X"))
    with pytest.raises(pytest.fail.Exception, match="agent call not faked"):
        swallow(lambda: dp.agent.assert_exp(False))
    with pytest.raises(pytest.fail.Exception, match="agent call not faked"):
        swallow(lambda: dp.agent.tasks.run("module/x", "action"))
    with pytest.raises(pytest.fail.Exception, match="agent call not faked"):
        swallow(lambda: dp.agent.tasks.other())


def test_dunder_names_stay_attribute_errors(dp):
    assert not hasattr(dp.agent, "__wrapped__")
    assert not hasattr(dp.agent.tasks, "__wrapped__")


def test_command_not_faked(dp):
    with pytest.raises(pytest.fail.Exception, match="command not faked"):
        swallow(dp.read_cache)
    with pytest.raises(pytest.fail.Exception, match="command not faked"):
        swallow(lambda: dp.subprocess.Popen(["true"]))
