//
// Copyright (C) 2026 Nethesis S.r.l.
// SPDX-License-Identifier: GPL-3.0-or-later
//

// Hosts and Status share it, so they agree on which hosts are in error.
// Any state but these is a provider answer like badauth or nohost.
export function hostState(host) {
  return host.status ? host.status.state || "unknown" : "";
}

export function hostStateKind(state) {
  if (state === "good" || state === "nochg") {
    return "green";
  }
  return state === "" || state === "unknown" ? "gray" : "red";
}

export function isHostInError(host) {
  return !!host.entry_error || hostStateKind(hostState(host)) === "red";
}
