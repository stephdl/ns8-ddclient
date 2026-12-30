# API guide

**English** · [Français](fr/api.md) · [Español](es/api.md) · [Italiano](it/api.md) · [Deutsch](de/api.md)

This guide is for scripts and automation that drive the module with `api-cli` on the leader
node. The examples use the instance `ddclient1`. Each action validates its input against the
`validate-input.json` next to it in [imageroot/actions/](../imageroot/actions/).

## Global settings

`configure-module` sets what all hosts share. It replaces the whole set: a field left out
goes back to its default.

| Field | Meaning |
| --- | --- |
| `ddclient_daemon` | Seconds between two checks of the public address, like `"300"`. Required |
| `ddclient_ip_source` | `web` asks a web service, `static` uses the addresses below. Default `web` |
| `ddclient_webv4`, `ddclient_webv6` | Web services for the `web` source. Empty selects `api.ipify.org` and `api6.ipify.org` |
| `ddclient_staticv4`, `ddclient_staticv6` | Addresses for the `static` source. IPv4 is required with it |

```sh
api-cli run module/ddclient1/configure-module --data '{"ddclient_daemon": "300", "ddclient_ip_source": "web"}'
api-cli run module/ddclient1/configure-module --data '{"ddclient_daemon": "600", "ddclient_ip_source": "static", "ddclient_staticv4": "203.0.113.10"}'
```

## Hosts

`add-host` adds a host and returns its `id`, eight hex characters:

| Field | Meaning |
| --- | --- |
| `host` | Full host name to update. Required, unique in the instance, case ignored |
| `protocol` | A key of [protocols.json](../imageroot/etc/protocols.json). Required |
| `server` | Provider API. Empty selects the default of the protocol |
| `login` | Login, for the protocols that use it |
| `password` | Password or token, for the protocols that use it |
| `apikey`, `secretapikey` | API keys, for `porkbun` |
| `root_domain` | Root domain of `host`, for `porkbun`. Optional |
| `ipv6` | Also publish the IPv6 address. Default `false` |

```sh
api-cli run module/ddclient1/add-host --data '{"host": "home.example.org", "protocol": "dyndns2", "server": "api.dynu.com", "login": "alice", "password": "secret", "ipv6": false}'
{"id": "a1b2c3d4"}
```

```sh
api-cli run module/ddclient1/add-host --data '{"host": "home.example.com", "protocol": "porkbun", "apikey": "pk1_XXXX", "secretapikey": "sk1_XXXX", "root_domain": "example.com"}'
```

`alter-host` takes the `id`, `host` and `protocol`, plus any other field to change. A field
left out keeps its stored value. An empty or missing secret keeps the stored one, unless the
protocol changes: then all stored secrets are cleared.

```sh
api-cli run module/ddclient1/alter-host --data '{"id": "a1b2c3d4", "host": "home.example.org", "protocol": "dyndns2", "login": "bob"}'
```

`remove-host` takes only the `id`, and deletes the secrets of the host too:

```sh
api-cli run module/ddclient1/remove-host --data '{"id": "a1b2c3d4"}'
```

The three actions restart ddclient when they succeed. A refused request fails with
`validation-failed` and a list of errors, each with `field`, `parameter`, `value` and
`error`:

| `error` | Cause |
| --- | --- |
| `host_exists` | Another host has this name |
| `host_not_found` | No host with this `id` |
| `entry_required` | A field the protocol needs is empty |
| `entry_invalid` | A login or root domain contains `#` or a line break |
| `entry_root_domain` | `host` does not end with `root_domain` |
| `entry_unsupported_protocol` | The protocol is not offered |

`configure-module` refuses the `static` source without `ddclient_staticv4`, with the error
`required` on that field.

## Force an update

`update-hosts` takes no input. It sends the current address of every host now, in one
ddclient pass, then returns the status of each host. It waits up to 20 seconds for each
provider and 300 seconds in all. The ddclient output goes to the task log.

```sh
api-cli run module/ddclient1/update-hosts --data '{}'
{"hosts": [{"id": "a1b2c3d4", "host": "home.example.org", "status": {"state": "good", ...}}]}
```

The action succeeds even when a provider refuses an update: read `state` for each host.

## Read the configuration

`get-configuration` returns the global settings and the hosts. It calls no external service.

```json
{
  "ddclient_daemon": "300",
  "ddclient_ip_source": "web",
  "ddclient_webv4": "api.ipify.org",
  "ddclient_webv6": "api6.ipify.org",
  "ddclient_staticv4": "",
  "ddclient_staticv6": "",
  "hosts": [
    {
      "id": "a1b2c3d4",
      "host": "home.example.org",
      "protocol": "dyndns2",
      "server": "api.dynu.com",
      "login": "alice",
      "root_domain": "",
      "ipv6": false,
      "stored_secrets": ["password"],
      "entry_error": null,
      "status": {
        "state": "good",
        "state_ipv6": "",
        "ipv4": "203.0.113.10",
        "ipv6": "",
        "mtime": 1796636656,
        "atime": 1796636656
      }
    }
  ]
}
```

Secrets are never sent back. `stored_secrets` lists the ones that have a value.

`entry_error` is `null`, or tells why the host is not written in the ddclient configuration,
for example `{"error": "required", "field": "password"}`. The other hosts are still updated.

`status` comes from the ddclient cache:

- `state`: the answer to the last IPv4 attempt, like `good`, `nochg` or `badauth`. `failed`
  when the attempt failed with no answer, `unknown` when ddclient left no status.
- `state_ipv6`: the same for IPv6, empty when the host does not publish it.
- `ipv4`, `ipv6`, `mtime`: the addresses and Unix time of the last successful update. `mtime`
  is `0` if no update ever succeeded.
- `atime`: Unix time of the last attempt.

`status` is `null` until ddclient tries the host, for example right after `add-host` or a
rename, and when the cache cannot be read.
