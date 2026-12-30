# Admin guide

**English** · [Français](fr/admin-guide.md) · [Español](es/admin-guide.md) · [Italiano](it/admin-guide.md) · [Deutsch](de/admin-guide.md)

This guide is for the NS8 administrator who sets up dynamic DNS from cluster-admin. For the
same tasks from the command line, see the [API guide](api.md).

## Install

Install ddclient from the Software center, or on the leader node:

```sh
add-module ghcr.io/stephdl/ddclient:latest 1
```

The module opens no port and needs no domain name of its own. It only makes outgoing HTTPS
requests: one to find the public address, one to each provider when the address changes.

## Settings

The Settings page holds what all hosts share.

- **Renewal interval**: how often ddclient checks the public address, from 5 minutes to
  1 hour. It does not call the providers that often: it sends an update only when the
  address changed.
- **Detect the public IP with a web service**: ddclient asks `api.ipify.org` for IPv4 and
  `api6.ipify.org` for IPv6. You can enter other services that answer with the bare
  address. An empty field goes back to the default.
- **Use a static IP address**: ddclient publishes the address you enter. The IPv4 address is
  required, the IPv6 one is used only by hosts that publish IPv6. Choose this when the
  server sits behind a router with a fixed public address, or to point names at another
  machine.

## Add a host

On the Hosts page, click **Add host**.

- **Host**: the full dynamic name to update, like `home.example.org`. A name can be used
  once per instance.
- **Protocol**: what the provider speaks. The form then shows only the fields that protocol
  uses.
- **Server**: the provider API. Leave it empty to use the default of the protocol.
- **Login**, **Password**, **API key**, **Secret API key**: the credentials. Some providers
  call the password a token or an update key.
- **Root domain**: for Porkbun only, see below.
- **IPv6**: also publish the IPv6 address of the server.

Save, then click **Update now** to send the address at once. The Status column tells whether
the provider accepted the credentials.

| Protocol | Default server | Fields |
| --- | --- | --- |
| `changeip` | `nic.changeip.com` | login, password |
| `dslreports1` | `www.dslreports.com` | login, password |
| `duckdns` | `www.duckdns.org` | password (the token) |
| `dyndns1`, `dyndns2` | `members.dyndns.org` | login, password |
| `easydns` | `api.cp.easydns.com` | login, password |
| `namecheap` | `dynamicdns.park-your-domain.com` | login, password |
| `porkbun` | `api.porkbun.com` | API key, secret API key, root domain (optional) |
| `zoneedit1` | `dynamic.zoneedit.com` | login, password |

Many providers speak `dyndns2` with their own server. Dynu, for example: protocol `dyndns2`,
server `api.dynu.com`, the account name as login, and the account password or an IP update
password as password.

For Porkbun, create the API keys first and enable API access on the domain, see
[Getting started with the Porkbun API](https://kb.porkbun.com/article/190-getting-started-with-the-porkbun-api).
Fill the root domain when the host is not directly under it, like `home.example.org` in
`example.org`. When the host has a single dot, like `example.org`, and the root domain is
empty, the host itself is used.

## Edit or delete a host

Use the menu at the end of the row. When you edit a host, the secret fields are empty: leave
them empty to keep the stored values. If you change the protocol, the stored secrets are
cleared, since a password for one provider must not be sent to another. Enter the new ones.

Each change restarts ddclient, which checks the hosts again.

## Read the status

The Hosts page shows, for each host, the address last published, the time of the last
successful update and the status of the last attempt:

- **Updated**: the provider accepted a new address.
- **Up to date**: the provider already had this address.
- **Failed**: the last attempt failed. The address and time shown are from the last success.
- **Not checked yet**: ddclient has not tried this host yet, for example right after you
  added it.
- **Unknown**: ddclient tried, but left no clear status.
- **Not updated**: the host is not written in the ddclient configuration. The tag tooltip
  tells why, for example an empty required field. Edit the host to fix it. The other hosts
  are still updated.

Other statuses come straight from the provider, like `badauth` for wrong credentials. The
Status page counts the hosts and those in error.

**Update now** sends the current address of every host, even when it did not change. It
waits up to 20 seconds for each provider. Use it after a change of credentials, or to check
that a provider works.

## Update from 1.x

From 1.2.x, the update moves the single host to the host list, with its password. The
interval is kept, and the address keeps coming from `api.ipify.org`. A backup taken with
1.2.x is moved the same way on restore.

From 1.1.x, protocols with a login and a password need no action. A few cases change:

- `porkbun` could not work before. The update moves keys typed in the old login and password
  fields to the API key fields, when they start with `pk1_` and `sk1_`, and clears the
  `porkbun.com` server, which ddclient 4 rejects. Otherwise the host shows **Not updated**
  and asks for the API keys.
- `googledomains`, `dnspark` and `nsupdate` are kept but show **Not updated**. ddclient 4
  removed the first two, and would send their credentials to `members.dyndns.org` instead.
  Choose another protocol and save.
- A password with a space broke the whole entry before. It is now passed whole, with no
  action needed.
- A backup taken with 1.1.x cannot be restored: the restore installs 1.1.x again, which sends
  a setting with the wrong type. Take a new backup after the update.

## Backup, restore and move

The cluster backup keeps the hosts, the secrets and the settings. Restoring it, or moving the
instance to another node, gives the same hosts with the same credentials. The status cache is
not saved: the Status column fills again after the next update.

The backup holds the provider passwords and API keys. Anyone with the cluster backup password
can read them.

## Uninstall

Remove the instance from the Software center, or:

```sh
remove-module --no-preserve ddclient1
```

The DNS records stay at the provider with the last address sent.

## Troubleshooting

ddclient logs to the module journal, under the instance name. Each attempt logs a `SUCCESS`
or `FAILED` line:

```sh
journalctl -t ddclient1 | grep -E "SUCCESS|FAILED"
```

A host missing from the configuration is logged with the reason:

```sh
journalctl -t ddclient1 | grep "is not updated"
```

**Update now** also writes the whole ddclient output in the task log, which you can open from
the notification.

- `badauth`: wrong login, password or key. Some providers want an update password, not the
  account password.
- `nohost`: the provider does not know this host in your account.
- A timeout: the server is wrong or does not answer. Check the server, or leave it empty for
  the default of the protocol.
- No host is updated and the journal says ddclient cannot determine the address: the server
  cannot reach the web service. Check the outgoing connection, or switch to a static address.
