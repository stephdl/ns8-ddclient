# ns8-ddclient

DDclient is a dynamic DNS (DDNS) update client. It automatically updates your domain's DNS records to reflect changes in your IP address, 
allowing you to access your network or services remotely even if your IP address is not static. 
This is especially useful for home users or small businesses using dynamic IP addresses provided by their ISPs.

## Install

Instantiate the module with:

    add-module ghcr.io/stephdl/ddclient:latest 1

The output of the command will return the instance name.
Output example:

    {"module_id": "ddclient1", "image_name": "ddclient", "image_url": "ghcr.io/stephdl/ddclient:latest"}

## Configure

Let's assume that the ddclient instance is named `ddclient1`. One instance
updates any number of host names, each with its own provider.

### Global settings

`configure-module` sets what all hosts share:
- `ddclient_daemon`: seconds between two checks of the public address
- `ddclient_ip_source`: `web` asks a web service for the public address,
  `static` uses the addresses given below. Default `web`
- `ddclient_webv4`, `ddclient_webv6`: web services for the `web` source. An
  empty string selects `api.ipify.org` and `api6.ipify.org`
- `ddclient_staticv4`, `ddclient_staticv6`: addresses for the `static`
  source. The IPv4 one is required with it

```
api-cli run configure-module --agent module/ddclient1 --data - <<EOF
{
    "ddclient_daemon": "300",
    "ddclient_ip_source": "web",
    "ddclient_webv4": "",
    "ddclient_webv6": ""
}
EOF
```

### Hosts

`add-host` adds a host name and returns its `id`:
- `host`: fully qualified host name to update
- `protocol`: protocol of the provider, one of the keys of `imageroot/etc/protocols.json`
- `server`: FQDN of the provider API. An empty string selects the protocol default
- `login`: login to the provider, for the protocols that use it
- `password`: password or token for the provider, for the protocols that use it
- `apikey`, `secretapikey`: API keys, for `porkbun`
- `root_domain`: root domain of `host`, for `porkbun`. Optional
- `ipv6`: also publish the IPv6 address of the server

Only `host` and `protocol` are required. A host name can be used once.

```
api-cli run add-host --agent module/ddclient1 --data - <<EOF
{
    "host": "domain.dynu.net",
    "protocol": "dyndns2",
    "server": "api.dynu.net",
    "login": "username",
    "password": "XXXXXXX",
    "ipv6": false
}
EOF
```

Porkbun example. Create the API keys first, see
https://kb.porkbun.com/article/190-getting-started-with-the-porkbun-api,
and enable API access on the domain:

```
api-cli run add-host --agent module/ddclient1 --data - <<EOF
{
    "host": "home.example.com",
    "protocol": "porkbun",
    "apikey": "pk1_XXXXXXX",
    "secretapikey": "sk1_XXXXXXX",
    "root_domain": "example.com"
}
EOF
```

`alter-host` takes the same fields plus the `id`. An empty or missing secret
keeps the stored value. `remove-host` takes only the `id`:

```
api-cli run remove-host --agent module/ddclient1 --data '{"id": "a1b2c3d4"}'
```

Each change restarts ddclient with the new configuration.

### Force an update

ddclient sends an address only when it changes. `update-hosts` sends the
current address of every host now, which is handy to check new credentials:

```
api-cli run update-hosts --agent module/ddclient1 --data '{}'
```

The ddclient output is in the task log, and the result lists the status of
each host. All hosts go in one pass: ddclient forgets the status of the
hosts left out of a pass.

## Protocols

The module runs ddclient 4.0.0. `imageroot/etc/protocols.json` lists the
protocols the module can configure, with the default server and the
variables of each one, as declared in the `%protocols` table of
`ddclient.in`. Both the UI and `bin/write-ddclient-conf` read it, so a
host entry carries only the variables its protocol uses.

Secrets are stored in `state/password.env`, passed to the container with
`--env-file`, and referenced in `ddclient.conf` as `password_env=`,
`apikey_env=`, `secretapikey_env=`. They never appear in the configuration
file, so a password like `pa#ss word` reaches the provider whole. The other
fields, like the login or the root domain, are written in the file: a `#`
or a line break in them is refused, since ddclient strips everything after
`#` as a comment, even inside quotes.

Fields used by each protocol:

| Protocol | Default server | Fields |
|---|---|---|
| `changeip` | `nic.changeip.com` | login, password |
| `dslreports1` | `www.dslreports.com` | login, password |
| `duckdns` | `www.duckdns.org` | password (the token) |
| `dyndns1`, `dyndns2` | `members.dyndns.org` | login, password |
| `easydns` | `api.cp.easydns.com` | login, password |
| `namecheap` | `dynamicdns.park-your-domain.com` | login, password |
| `porkbun` | `api.porkbun.com` | apikey, secretapikey, root-domain (optional) |
| `zoneedit1` | `dynamic.zoneedit.com` | login, password |

`add-host` and `alter-host` refuse a protocol whose required fields are empty.
If the stored setup is still incomplete, for example after an update, the
host entry is not written, the reason is logged in the module journal and
the Settings page shows it. The other hosts are still updated.

Secrets belong to the protocol they were given for: switching protocol
clears them. With the same protocol, an empty secret keeps the stored one.

For `porkbun`, when the host has a single dot, like `example.com`, and no
root domain is given, the host itself is used as root domain.

`googledomains` and `dnspark` are no longer offered because ddclient 4
removed them. `nsupdate` is not offered because it needs a TSIG key file
inside the container, which the module cannot provide. An instance
still configured with one of them keeps its settings, but the host entry is
not written. For the first two, ddclient 4 would silently replace the
unknown protocol with `dyndns2` and send the credentials to
`members.dyndns.org`. The UI shows a warning until another protocol is
saved.

## Get the configuration
You can retrieve the configuration with

```
api-cli run get-configuration --agent module/ddclient1
```

It returns the global settings and a `hosts` list. Secrets are never sent
back: `stored_secrets` lists the ones that have a stored value, for example
`["apikey", "secretapikey"]`. `entry_error` tells why a host entry is not
written, or is `null`.

`status` comes from the ddclient cache, kept in the `cache` volume:
`state` is the ddclient status of the last attempt (`good`, `nochg`...), or
`failed` when it failed. `ipv4`, `ipv6` and `mtime` describe the last
successful update, `atime` the last attempt. `status` is `null` before the
first attempt or when the container is down. No external service is called.

## Update from 1.2.x

The update moves the single host to the host list, with its secrets. The
IPv4 address keeps coming from `api.ipify.org`. Backups taken with 1.2.x are
moved the same way on restore.

## Update from 1.1.x

The update needs no action for protocols that use a login and a password:
the host entry is written again with the same values.

- `porkbun` could not work before. The update moves keys typed in the old
  login and password fields to the API key fields, when they start with
  `pk1_` and `sk1_`, and clears the `porkbun.com` server, which ddclient 4
  rejects. Otherwise the Settings page asks for the API keys.
- `googledomains` and `dnspark` were removed from ddclient 4. `nsupdate`
  still exists in ddclient 4, but it needs a TSIG key file that the module
  cannot provide. None of them could update the domain name with 1.1.x
  either. Their settings are kept, the Settings page shows a warning:
  choose another protocol and save.
- A password with a space broke the whole host entry before. With
  `pa#ss word`, 1.1.x made ddclient update the host `word` with the login
  set to the real host name. After the update the password is passed whole
  and the right host is updated, with no action needed.
- Restoring a backup taken with 1.1.x fails, since the restore reinstalls
  the version saved in the backup and that version sends the IPv6 setting
  with the wrong type. Take a new backup after the update.

## Uninstall

To uninstall the instance:

    remove-module --no-preserve ddclient1

## Smarthost setting discovery

Some configuration settings, like the smarthost setup, are not part of the
`configure-module` action input: they are discovered by looking at some
Redis keys.  To ensure the module is always up-to-date with the
centralized [smarthost
setup](https://nethserver.github.io/ns8-core/core/smarthost/) every time
ddclient starts, the command `bin/discover-smarthost` runs and refreshes
the `state/smarthost.env` file with fresh values from Redis.

Furthermore if smarthost setup is changed when ddclient is already
running, the event handler `events/smarthost-changed/10reload_services`
restarts the main module service.

See also the `systemd/user/ddclient.service` file.

This setting discovery is just an example to understand how the module is
expected to work: it can be rewritten or discarded completely.

## Debug

some CLI are needed to debug

- The module runs under an agent that initiate a lot of environment variables (in /home/ddclient1/.config/state), it could be nice to verify them
on the root terminal

    `runagent -m ddclient1 env`

- you can become runagent for testing scripts and initiate all environment variables
  
    `runagent -m ddclient1`

 the path become : 
```
    echo $PATH
    /home/ddclient1/.config/bin:/usr/local/agent/pyenv/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/usr/
```

- if you want to debug a container or see environment inside
 `runagent -m ddclient1`

```
podman ps
```

you can see what environment variable is inside the container
```
podman exec  ddclient-app env
```

you can run a shell inside the container

```
podman exec -ti   ddclient-app sh
/ # 
```

- ddclient messages go to the journal under the instance name, like the
  rest of the module. Each update attempt logs a `SUCCESS` or `FAILED` line:

```
journalctl -t ddclient1 | grep -E "SUCCESS|FAILED"
```

- the generated configuration is `config/ddclient.conf` in the state
  directory. If the host entry is missing, the journal says why:

```
journalctl -t ddclient1 | grep -E "is required|not supported|cannot contain"
```

- to see what ddclient sends to the provider, run one update pass by hand
  in the container. `-force` sends an update even if the address did not
  change, and `-debug` prints the secrets, so do not share the output:

```
runagent -m ddclient1 podman exec ddclient-app sh -c 'sed /^daemon=/d /config/ddclient.conf > /tmp/t.conf && chmod 600 /tmp/t.conf && ddclient -foreground -force -verbose -debug -file /tmp/t.conf -cache /tmp/t.cache; rm -f /tmp/t.conf /tmp/t.cache'
```
## Testing

The runner lives in `ns8-github-actions`, shared by every module. Install it once:

    curl -o /tmp/run-ns8-tests https://raw.githubusercontent.com/NethServer/ns8-github-actions/v1/scripts/test-module.sh
    install -m 0755 -Z /tmp/run-ns8-tests ~/.local/bin

Then, from this directory:

    run-ns8-tests <NODE_ADDR> ghcr.io/stephdl/ddclient:latest

Add `RUN_UI_TESTS=true` to also run the cases tagged `ui`, which capture the
module pages of cluster-admin in `tests/outputs/browser/screenshot/`.

The tests are made using [Robot Framework](https://robotframework.org/)

No test calls a real provider. The cases that run ddclient set the server
to `ddns.example.invalid`, which never resolves, and check the request
ddclient builds from the generated configuration: URL, login, password and
API keys.

## UI translation

Translated with [Weblate](https://hosted.weblate.org/projects/ns8/).

To setup the translation process:

- add [GitHub Weblate app](https://docs.weblate.org/en/latest/admin/continuous.html#github-setup) to your repository
- add your repository to [hosted.weblate.org]((https://hosted.weblate.org) or ask a NethServer developer to add it to ns8 Weblate project
