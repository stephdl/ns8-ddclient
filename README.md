# ns8-ddclient

**English** · [Français](README.fr.md) · [Español](README.es.md) · [Italiano](README.it.md) · [Deutsch](README.de.md)

A [ddclient](https://ddclient.net) module for [NethServer 8](https://github.com/NethServer/ns8-core).
It keeps dynamic DNS names pointed at the public address of your server, when your provider
gives you an address that changes. One instance updates any number of host names, each with
its own DNS provider and credentials.

The module adds what a bare ddclient lacks: a table of hosts managed from the UI, the real
status of each host read from ddclient, a button to send the update now, and secrets kept
out of the configuration file.

```mermaid
flowchart LR
    A[Admin browser] -- "cluster-admin" --> M
    subgraph NS8["NS8 node"]
        M["Module actions"] --> S[("hosts.json<br/>password.env")]
        S --> D["ddclient 4<br/>rootless container"]
        D --- C[("cache volume<br/>status per host")]
    end
    D -- "what is my IP?" --> W["api.ipify.org"]
    D -- "update" --> P["DNS providers<br/>dyndns2, porkbun..."]
```

ddclient asks a web service for the public address, or uses a static address you give. It
sends the address to each provider only when it changes. No inbound port is opened and no
Traefik route is created.

## Documentation

- [Admin guide](docs/admin-guide.md): configure the module from the UI, add hosts, read
  their status, update from 1.x, backup and restore, troubleshooting.
- [API guide](docs/api.md): drive the module with `api-cli`, for scripts and automation.
  Every action with its input and output.
- [Architecture](docs/architecture.md): module state, how the ddclient configuration is
  rendered, secrets, the status cache, update hooks, tests.

## Quick start

```sh
add-module ghcr.io/stephdl/ddclient:latest 1
```

The output of the command returns the instance name, for example `ddclient1`. Open its
Hosts page and click **Add host**, or:

```sh
api-cli run module/ddclient1/add-host --data '{"host": "home.example.org", "protocol": "dyndns2", "server": "api.dynu.com", "login": "alice", "password": "secret"}'
```

Then click **Update now**, or run `update-hosts`, to send the address at once and check the
credentials. The Status column tells whether the provider accepted it. See
[Add a host](docs/admin-guide.md#add-a-host).

## Known limits

- The public address comes from a web service or a static value. Reading it from a network
  interface is not offered: the container sees its own network, not the one of the node.
- The address source is shared by all hosts. Each host only chooses whether it also
  publishes the IPv6 address.
- `nsupdate` is not offered: it needs a TSIG key file inside the container. `googledomains`
  and `dnspark` were removed from ddclient 4.
- A login or root domain cannot contain `#` or a line break. ddclient reads everything after
  `#` as a comment, even inside quotes. Passwords and API keys can, since they never go in
  the configuration file.
- **Update now** sends every host in one pass, not one host alone: ddclient forgets the
  status of the hosts left out of a pass.
- The status cache is not in the backup. After a restore the Status column is empty until
  the next update.
- A backup taken with 1.1.x cannot be restored. Take a new backup after the update.

## Testing

The unit tests in [tests/unit/](tests/unit/) check the host rules, the move of an old
single host setup, the status of a host and the generated `ddclient.conf`, with no secret in
it, in a few seconds. They need only podman, and the CI runs them before each image build:

```sh
tests/unit/run.sh
```

The Robot Framework tests in [tests/](tests/) run in CI on a fresh NS8 node, one file per
topic. They install the module, configure the global settings, add, change and remove hosts,
and check the generated configuration, the secrets file, the validation errors, the forced
update and the status after a restart. A backup is restored in place and must keep the
hosts, the secrets and the settings. Then they remove the module.

No test calls a real provider. The cases that run ddclient set the server to
`ddns.example.invalid`, which never resolves, and check the request ddclient builds: URL,
login, password and API keys.

CI runs the suite twice. The install scenario starts from the image under test. The update
scenario installs the release published in the stephdl forge, configures a single host with
it, updates it to the image under test, and checks the host is moved to the host list with
its password before the rest of the suite runs.

To run the suite on your own node, see [Tests](docs/architecture.md#tests).

## Translations

The UI is translated into English, French, Italian, German, Spanish, Portuguese, Brazilian
Portuguese, Basque and Arabic, in `ui/public/i18n/<lang>/translation.json`. This README and the
pages of `docs/` are translated into French, Spanish, Italian and German, in `README.<lang>.md`
and `docs/<lang>/`.
