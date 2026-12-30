# Guida all'API

[English](../api.md) · [Français](../fr/api.md) · [Español](../es/api.md) · **Italiano** · [Deutsch](../de/api.md)

Questa guida è per gli script e l'automazione che pilotano il modulo con `api-cli` sul nodo
leader. Gli esempi usano l'istanza `ddclient1`. Ogni azione convalida i propri dati in
ingresso rispetto al file `validate-input.json` che si trova accanto a essa in
[imageroot/actions/](../../imageroot/actions/).

## Impostazioni globali

`configure-module` imposta ciò che è comune a tutti gli host. Sostituisce l'intero insieme: un
campo omesso torna al valore predefinito.

| Campo | Significato |
| --- | --- |
| `ddclient_daemon` | Secondi tra due controlli dell'indirizzo pubblico, come `"300"`. Obbligatorio |
| `ddclient_ip_source` | `web` interroga un servizio web, `static` usa gli indirizzi qui sotto. Predefinito `web` |
| `ddclient_webv4`, `ddclient_webv6` | Servizi web per la fonte `web`. Se vuoti, vengono scelti `api.ipify.org` e `api6.ipify.org` |
| `ddclient_staticv4`, `ddclient_staticv6` | Indirizzi per la fonte `static`. Con essa IPv4 è obbligatorio |

```sh
api-cli run module/ddclient1/configure-module --data '{"ddclient_daemon": "300", "ddclient_ip_source": "web"}'
api-cli run module/ddclient1/configure-module --data '{"ddclient_daemon": "600", "ddclient_ip_source": "static", "ddclient_staticv4": "203.0.113.10"}'
```

## Host

`add-host` aggiunge un host e ne restituisce l'`id`, otto caratteri esadecimali:

| Campo | Significato |
| --- | --- |
| `host` | Nome host completo da aggiornare. Obbligatorio, univoco nell'istanza, maiuscole e minuscole ignorate |
| `protocol` | Una chiave di [protocols.json](../../imageroot/etc/protocols.json). Obbligatorio |
| `server` | API del provider. Se vuoto, viene scelto il valore predefinito del protocollo |
| `login` | Login, per i protocolli che lo usano |
| `password` | Password o token, per i protocolli che li usano |
| `apikey`, `secretapikey` | Chiavi API, per `porkbun` |
| `root_domain` | Dominio radice di `host`, per `porkbun`. Facoltativo |
| `ipv6` | Pubblica anche l'indirizzo IPv6. Predefinito `false` |

```sh
api-cli run module/ddclient1/add-host --data '{"host": "home.example.org", "protocol": "dyndns2", "server": "api.dynu.com", "login": "alice", "password": "secret", "ipv6": false}'
{"id": "a1b2c3d4"}
```

```sh
api-cli run module/ddclient1/add-host --data '{"host": "home.example.com", "protocol": "porkbun", "apikey": "pk1_XXXX", "secretapikey": "sk1_XXXX", "root_domain": "example.com"}'
```

`alter-host` richiede `id`, `host` e `protocol`, più qualsiasi altro campo da modificare. Un
campo omesso mantiene il valore salvato. Un segreto vuoto o mancante mantiene quello salvato,
a meno che il protocollo cambi: in tal caso tutti i segreti salvati vengono cancellati.

```sh
api-cli run module/ddclient1/alter-host --data '{"id": "a1b2c3d4", "host": "home.example.org", "protocol": "dyndns2", "login": "bob"}'
```

`remove-host` richiede solo l'`id`, ed elimina anche i segreti dell'host:

```sh
api-cli run module/ddclient1/remove-host --data '{"id": "a1b2c3d4"}'
```

Le tre azioni riavviano ddclient quando riescono. Una richiesta rifiutata fallisce con
`validation-failed` e un elenco di errori, ciascuno con `field`, `parameter`, `value` e
`error`:

| `error` | Causa |
| --- | --- |
| `host_exists` | Un altro host ha questo nome |
| `host_not_found` | Nessun host con questo `id` |
| `entry_required` | Un campo richiesto dal protocollo è vuoto |
| `entry_invalid` | Un login o un dominio radice contiene `#` o un'interruzione di riga |
| `entry_root_domain` | `host` non termina con `root_domain` |
| `entry_unsupported_protocol` | Il protocollo non è offerto |

`configure-module` rifiuta la fonte `static` senza `ddclient_staticv4`, con l'errore
`required` su quel campo.

## Forzare un aggiornamento

`update-hosts` non richiede dati in ingresso. Invia subito l'indirizzo attuale di tutti gli
host, in un solo passaggio di ddclient, poi restituisce lo stato di ogni host. Attende fino a
20 secondi per ogni provider e 300 secondi in totale. L'output di ddclient va nel log del
task.

```sh
api-cli run module/ddclient1/update-hosts --data '{}'
{"hosts": [{"id": "a1b2c3d4", "host": "home.example.org", "status": {"state": "good", ...}}]}
```

L'azione riesce anche quando un provider rifiuta un aggiornamento: leggere `state` per ogni
host.

## Leggere la configurazione

`get-configuration` restituisce le impostazioni globali e gli host. Non chiama alcun servizio
esterno.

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

I segreti non vengono mai restituiti. `stored_secrets` elenca quelli che hanno un valore.

`entry_error` è `null`, oppure spiega perché l'host non è scritto nella configurazione di
ddclient, per esempio `{"error": "required", "field": "password"}`. Gli altri host vengono
comunque aggiornati.

`status` proviene dalla cache di ddclient:

- `state`: la risposta all'ultimo tentativo IPv4, come `good`, `nochg` o `badauth`. `failed`
  quando il tentativo è fallito senza risposta, `unknown` quando ddclient non ha lasciato
  alcuno stato.
- `state_ipv6`: lo stesso per IPv6, vuoto quando l'host non lo pubblica.
- `ipv4`, `ipv6`, `mtime`: gli indirizzi e il tempo Unix dell'ultimo aggiornamento riuscito.
  `mtime` è `0` se nessun aggiornamento è mai riuscito.
- `atime`: tempo Unix dell'ultimo tentativo.

`status` è `null` finché ddclient non prova l'host, per esempio subito dopo `add-host` o dopo
una ridenominazione, e quando la cache non può essere letta.
