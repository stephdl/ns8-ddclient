#
# Copyright (C) 2026 Nethesis S.r.l.
# SPDX-License-Identifier: GPL-3.0-or-later
#

import os
import pathlib
import sys

import pytest

ROOT = pathlib.Path(__file__).resolve().parents[3]
sys.path[:0] = [str(ROOT / "tests/unit/stubs"), str(ROOT / "imageroot/pypkg")]

import ddclient_protocols  # noqa: E402


@pytest.fixture
def dp(tmp_path, monkeypatch):
    """The module library, in an empty state directory and without the variables of a configured module."""
    for key in list(os.environ):
        if key.startswith("DDCLIENT_"):
            monkeypatch.delenv(key)
    # Every path of the module is relative to its state directory
    monkeypatch.chdir(tmp_path)

    def not_faked(*args, **kwargs):
        pytest.fail(f"command not faked by this test: {args}")

    monkeypatch.setattr(ddclient_protocols.subprocess, "run", not_faked)
    monkeypatch.setattr(ddclient_protocols.subprocess, "Popen", not_faked)
    return ddclient_protocols
