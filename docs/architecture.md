# Architecture

**English** · [Français](fr/architecture.md) · [Español](es/architecture.md) · [Italiano](it/architecture.md) · [Deutsch](de/architecture.md)

This page is for developers who change the module. For day to day use, see the
[Admin guide](admin-guide.md) and the [API guide](api.md).

## Overview

The module is rootless. Its pod `ddclient.service` holds one container, `ddclient-app`, from
the `linuxserver/ddclient` image pinned in [build-images.sh](../build-images.sh). The image
runs ddclient 4.0.0 as the user `abc`, in daemon mode, with `/config/ddclient.conf` and the
cache `/run/ddclient-cache/ddclient.cache`. ddclient logs to the journal with the instance
name as tag.

The module never edits `ddclient.conf` by hand. Actions write the module state, and
`bin/write-ddclient-conf` renders the configuration from it every time the container starts.

```mermaid
flowchart LR
    A[Admin browser] -- "cluster-admin" --> API["api-server"]
    subgraph NS8["NS8 node"]
        API -- "tasks" --> AG["module agent<br/>actions"]
        AG --> ST[("module state<br/>environment, hosts.json,<br/>password.env")]
        subgraph Pod["rootless pod ddclient.service"]
            APP["ddclient-app.service<br/>ddclient 4 daemon, user abc"]
        end
        ST -- "write-ddclient-conf<br/>at each start" --> CONF["config/ddclient.conf"]
        CONF -- "podman cp" --> APP
        ST -- "env-file: password.env" --> APP
        APP --- CV[("volume cache<br/>ddclient.cache")]
        AG -. "reads the status" .-> CV
        APP -- "tag ddclientN" --> J["journald"]
    end
    APP -- "HTTPS: public address" --> W["api.ipify.org<br/>api6.ipify.org"]
    APP -- "HTTPS: update" --> P["DNS providers"]
```

The pod opens no port. Every connection goes out from the container.

## Module state

| File | Content | In the backup |
| --- | --- | --- |
| `environment` | Global settings: `DDCLIENT_DAEMON`, `DDCLIENT_IP_SOURCE`, `DDCLIENT_WEBV4`, `DDCLIENT_WEBV6`, `DDCLIENT_STATICV4`, `DDCLIENT_STATICV6` | yes |
| `hosts.json` | The hosts, without secrets: `id`, `host`, `protocol`, `server`, `login`, `root_domain`, `ipv6`, `added` | yes |
| `password.env` | One line per secret and host: `DDCLIENT_PASSWORD_<ID>`, `DDCLIENT_APIKEY_<ID>`, `DDCLIENT_SECRETAPIKEY_<ID>`. Mode 600 | yes |
| `config/ddclient.conf` | Rendered configuration, copied into the container | no, rendered again |
| volume `cache` | ddclient cache, the status of each host | no |

```mermaid
flowchart LR
    subgraph Backup["in the backup"]
        E["environment<br/>global settings"]
        H["hosts.json<br/>id, host, protocol, server,<br/>login, root_domain, ipv6"]
        S["password.env<br/>DDCLIENT_PASSWORD_ID<br/>DDCLIENT_APIKEY_ID<br/>DDCLIENT_SECRETAPIKEY_ID"]
    end
    subgraph Rebuilt["rebuilt or lost"]
        C["config/ddclient.conf"]
        V[("volume cache")]
    end
    E & H --> C
    S -. "referenced by name only<br/>password_env=..." .-> C
```

Secrets never go through `agent.set_env()`, which would store them in Redis. `password.env`
reaches the container with `--env-file`, and the configuration refers to each secret with
`password_env=`, `apikey_env=` or `secretapikey_env=`. A secret can then hold any character.

[pypkg/ddclient_protocols.py](../imageroot/pypkg/ddclient_protocols.py) holds the shared
code: reading and writing the state, validation, the 1.x migration and the cache parser. The
host actions take `hosts.lock` with `flock`, since NS8 runs tasks of a module in parallel and
the last writer would win.

## Protocols

[etc/protocols.json](../imageroot/etc/protocols.json) lists the protocols the module can
configure, with the default server and the variables of each one, taken from the
`%protocols` table of ddclient 4.0.0. The UI builds the host form from it, and
`write-ddclient-conf` writes only the variables a protocol uses. To offer a new protocol,
add it there and check its variables in `ddclient.in`.

A host entry is skipped, with a line in the journal, when `host_error()` finds a problem: an
unknown protocol, an empty required field, a `#` or line break in a field written in clear,
or a root domain that does not match. The other entries are still written.
`get-configuration` returns the same check as `entry_error`.

## Rendering

`write-ddclient-conf` runs in `ExecStartPre` of `ddclient-app.service`. It writes:

- the global lines: `daemon=`, then `usev4=webv4, webv4=<url>` for the web source or
  `usev4=ipv4, ipv4=<address>` for the static one;
- one entry per valid host, with its protocol, server, login and secret references. A host
  with `ipv6` adds `usev6=webv6, webv6=<url>` or `usev6=ipv6, ipv6=<address>` to its own
  entry.

`ExecStartPost` copies the file into the container. Every host action ends with
`80restart`, which runs `systemctl --user try-restart` on the units: the new configuration
is rendered and ddclient checks the hosts again.

```mermaid
sequenceDiagram
    actor Admin
    participant UI as Hosts page
    participant Act as add-host / alter-host
    participant St as module state
    participant Unit as ddclient-app.service
    participant D as ddclient
    Admin->>UI: Save the host
    UI->>Act: task with the fields and secrets
    Act->>St: lock hosts.lock
    Act->>Act: check name, protocol fields
    alt refused
        Act-->>UI: validation-failed, field and error
    else accepted
        Act->>St: write password.env, then hosts.json
        Act->>Unit: 80restart: try-restart
        Unit->>St: write-ddclient-conf
        Unit->>D: start with the new ddclient.conf
        D->>D: check each host, update if the address changed
    end
```

## Status cache

The cache volume keeps the ddclient cache across restarts, so a restart does not send every
host again, and the status survives. ddclient keeps one line per host name with `ipv4`,
`mtime` (last success), `atime` (last attempt) and `status-ipv4`. A failed attempt drops
`status-ipv4` and leaves `atime` newer than `mtime`: `host_status()` reports it as `failed`.

`get-configuration` reads the cache from the volume with `podman unshare`, not from the
container, so the status shows while the container restarts. A cache line older than the
`added` time of an entry belongs to a host removed or renamed before, and is ignored.

```mermaid
flowchart TD
    A{"cache line for the host,<br/>newer than added?"} -- no --> N["status null<br/>Not checked yet"]
    A -- yes --> B{"status-ipv4 set?"}
    B -- yes --> G{"value"}
    G -- "good" --> U["Updated"]
    G -- "nochg" --> D["Up to date"]
    G -- "badauth, nohost..." --> R["provider error, red"]
    B -- no --> F{"atime > mtime?"}
    F -- yes --> X["failed, red"]
    F -- no --> K["unknown, gray"]
```

A host that `host_error()` rejects shows **Not updated** whatever its cache line says, since
it is not in the configuration.

## Forced update

`update-hosts` runs one ddclient pass inside the container, as `abc`, on the same cache as
the daemon. Two ddclient behaviors shape it:

- `--daemon=0` still loops every 60 seconds, so the pass uses a copy of the configuration
  without the `daemon=` line. The copy is read from the module state through stdin: right
  after a restart, `/config/ddclient.conf` is still owned by root until the image init
  fixes it.
- A pass with `--host` rewrites the cache with only those hosts. The pass always covers all
  hosts.

`--timeout=20` limits each provider request. `update.lock` keeps two passes from writing
the cache at the same time.

```mermaid
sequenceDiagram
    actor Admin
    participant Act as update-hosts
    participant App as ddclient-app container
    participant P as DNS providers
    participant C as cache volume
    Admin->>Act: Update now
    Act->>Act: wait until ddclient-app is active, take update.lock
    Act->>App: podman exec -i --user abc, ddclient.conf on stdin
    App->>App: copy without daemon=, ddclient --force --timeout=20
    loop every valid host
        App->>P: send the current address
        P-->>App: good, nochg, badauth...
    end
    App->>C: rewrite the cache, all hosts
    Act->>C: read the cache
    Act-->>Admin: status of each host, ddclient output in the task log
```

## Install, update, restore

- `create-module` writes an empty host list and secrets file. It sets no default in
  `environment`: `clone-module` copies only the variables the new instance lacks, so a
  default would override the source settings on a move.
- `update-module.d/10porkbun_keys` repairs porkbun setups from 1.1.x.
  `15multi_host` sets the missing global defaults and moves a 1.x single host to
  `hosts.json` with `migrate_if_needed()`, then removes the old variables. `20restart`
  restarts the services.
- `restore-module/06copyenv` copies the global settings from the backup, `20migrate_hosts`
  migrates a 1.2.x backup the same way, and `50configure-module` applies the settings.
- `clone-module/50configure-module` calls `configure-module` with the copied settings.

`migrate_if_needed()` decides from the data, not from the presence of `hosts.json`, and
writes the new secrets before it removes the old ones, so an interrupted update can run
again.

```mermaid
flowchart TD
    S["1.2.x state<br/>DDCLIENT_HOST, LOGIN, PROTOCOL...<br/>DDCLIENT_PASSWORD"] --> M{"legacy host in the data?"}
    M -- no --> Clean["remove the legacy variables"]
    M -- yes --> W1["password.env: old and new keys<br/>DDCLIENT_PASSWORD + DDCLIENT_PASSWORD_ID"]
    W1 --> W2["hosts.json: one entry with a new id"]
    W2 --> W3["password.env: new keys only"]
    W3 --> Clean
    Clean --> R["restart: conf rendered from hosts.json"]
```

## UI

The UI in [ui/](../ui/) is Vue 2 with ns8-ui-lib. Its pages are Status, Hosts, Settings and
About. [hostState.js](../ui/src/hostState.js) maps a host status to a color, and is shared by
Hosts and Status so both agree on which hosts are in error. The strings live in
`ui/public/i18n/<lang>/translation.json`.

## Tests

The suite in [tests/](../tests/) uses Robot Framework. Shared keywords and variables are in
`ddclient.resource`, and each numbered file covers one topic: install, rendering, update
hooks, hosts, backup and restore, UI screenshots, provider requests, uninstall.

The runner lives in `ns8-github-actions`, shared by every module. Install it once:

```sh
curl -o /tmp/run-ns8-tests https://raw.githubusercontent.com/NethServer/ns8-github-actions/v1/scripts/test-module.sh
install -m 0755 -Z /tmp/run-ns8-tests ~/.local/bin
```

Then, from this directory:

```sh
run-ns8-tests <NODE_ADDR> ghcr.io/stephdl/ddclient:latest
run-ns8-tests <NODE_ADDR> ghcr.io/stephdl/ddclient:latest -v SCENARIO:update
```

The second line runs the update scenario: it installs the release from the stephdl forge
first. Add `RUN_UI_TESTS=true` in front to also run the cases tagged `ui`, which capture the
module pages in `tests/outputs/browser/screenshot/`.

## Debug

`runagent -m ddclient1` opens a shell with the module environment, in the state directory:

```sh
runagent -m ddclient1 cat config/ddclient.conf
runagent -m ddclient1 podman exec ddclient-app cat /config/ddclient.conf
```

To see what ddclient sends to a provider, run one pass by hand. `-debug` prints the secrets,
so do not share the output:

```sh
runagent -m ddclient1 podman exec ddclient-app sh -c 'sed /^daemon=/d /config/ddclient.conf > /tmp/t.conf && chmod 600 /tmp/t.conf && ddclient -foreground -force -verbose -debug -file /tmp/t.conf -cache /tmp/t.cache; rm -f /tmp/t.conf /tmp/t.cache'
```
