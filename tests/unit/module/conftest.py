#
# Copyright (C) 2026 Nethesis S.r.l.
# SPDX-License-Identifier: GPL-3.0-or-later
#

import importlib.machinery
import importlib.util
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


@pytest.fixture
def write_conf(dp, monkeypatch):
    """imageroot/bin/write-ddclient-conf, loaded by its path: it has no .py extension."""
    path = str(ROOT / "imageroot/bin/write-ddclient-conf")
    # The loader would write a __pycache__ next to the script
    monkeypatch.setattr(sys, "dont_write_bytecode", True)
    loader = importlib.machinery.SourceFileLoader("write_ddclient_conf", path)
    module = importlib.util.module_from_spec(importlib.util.spec_from_loader(loader.name, loader))
    loader.exec_module(module)
    return module
