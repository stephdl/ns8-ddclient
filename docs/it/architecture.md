# Architettura

[English](../architecture.md) · [Français](../fr/architecture.md) · [Español](../es/architecture.md) · **Italiano** · [Deutsch](../de/architecture.md)

Questa pagina è per gli sviluppatori che modificano il modulo. Per l'uso quotidiano,
consultare la [guida per l'amministratore](admin-guide.md) e la [guida all'API](api.md).

## Panoramica

Il modulo è rootless. Il suo pod `ddclient.service` contiene un solo container,
`ddclient-app`, dall'immagine `linuxserver/ddclient` fissata in
[build-images.sh](../../build-images.sh). L'immagine esegue ddclient 4.0.0 come utente `abc`, in
modalità demone, con `/config/ddclient.conf` e la cache
`/run/ddclient-cache/ddclient.cache`. ddclient scrive i log nel journal con il nome
dell'istanza come tag.

Il modulo non modifica mai `ddclient.conf` a mano. Le azioni scrivono lo stato del modulo, e
`bin/write-ddclient-conf` genera da esso la configurazione a ogni avvio del container.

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

Il pod non apre alcuna porta. Tutte le connessioni escono dal container.

## Stato del modulo

| File | Contenuto | Nel backup |
| --- | --- | --- |
| `environment` | Impostazioni globali: `DDCLIENT_DAEMON`, `DDCLIENT_IP_SOURCE`, `DDCLIENT_WEBV4`, `DDCLIENT_WEBV6`, `DDCLIENT_STATICV4`, `DDCLIENT_STATICV6` | sì |
| `hosts.json` | Gli host, senza segreti: `id`, `host`, `protocol`, `server`, `login`, `root_domain`, `ipv6`, `added` | sì |
| `password.env` | Una riga per segreto e host: `DDCLIENT_PASSWORD_<ID>`, `DDCLIENT_APIKEY_<ID>`, `DDCLIENT_SECRETAPIKEY_<ID>`. Permessi 600 | sì |
| `config/ddclient.conf` | Configurazione generata, copiata nel container | no, generata di nuovo |
| volume `cache` | cache di ddclient, lo stato di ogni host | no |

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

I segreti non passano mai da `agent.set_env()`, che li salverebbe in Redis. `password.env`
raggiunge il container con `--env-file`, e la configurazione fa riferimento a ogni segreto con
`password_env=`, `apikey_env=` o `secretapikey_env=`. Un segreto può quindi contenere
qualsiasi carattere.

[pypkg/ddclient_protocols.py](../../imageroot/pypkg/ddclient_protocols.py) contiene il codice
comune: lettura e scrittura dello stato, convalida, migrazione da 1.x e analisi della cache.
Le azioni sugli host acquisiscono `hosts.lock` con `flock`, poiché NS8 esegue in parallelo i
task di un modulo e l'ultimo a scrivere prevarrebbe.

## Protocolli

[etc/protocols.json](../../imageroot/etc/protocols.json) elenca i protocolli che il modulo può
configurare, con il server predefinito e le variabili di ciascuno, ricavati dalla tabella
`%protocols` di ddclient 4.0.0. L'interfaccia costruisce da esso la maschera di inserimento
dell'host, e `write-ddclient-conf` scrive solo le variabili usate da un protocollo. Per
offrire un nuovo protocollo, aggiungerlo lì e verificarne le variabili in `ddclient.in`.

La voce di un host viene saltata, con una riga nel journal, quando `host_error()` trova un
problema: un protocollo sconosciuto, un campo obbligatorio vuoto, un `#` o un'interruzione di
riga in un campo scritto in chiaro, oppure un dominio radice che non corrisponde. Le altre
voci vengono comunque scritte. `get-configuration` restituisce la stessa verifica come
`entry_error`.

## Generazione della configurazione

`write-ddclient-conf` viene eseguito in `ExecStartPre` di `ddclient-app.service`. Scrive:

- le righe globali: `daemon=`, poi `usev4=webv4, webv4=<url>` per la fonte web oppure
  `usev4=ipv4, ipv4=<address>` per quella statica;
- una voce per ogni host valido, con il suo protocollo, server, login e riferimenti ai
  segreti. Un host con `ipv6` aggiunge alla propria voce `usev6=webv6, webv6=<url>` oppure
  `usev6=ipv6, ipv6=<address>`.

`ExecStartPost` copia il file nel container. Ogni azione sugli host termina con `80restart`,
che esegue `systemctl --user try-restart` sulle unità: la nuova configurazione viene generata
e ddclient controlla di nuovo gli host.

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

## Cache dello stato

Il volume della cache conserva la cache di ddclient tra un riavvio e l'altro, così un riavvio
non invia di nuovo tutti gli host e lo stato sopravvive. ddclient mantiene una riga per ogni
nome host con `ipv4`, `mtime` (ultimo successo), `atime` (ultimo tentativo) e `status-ipv4`.
Un tentativo fallito elimina `status-ipv4` e lascia `atime` più recente di `mtime`:
`host_status()` lo riporta come `failed`.

`get-configuration` legge la cache dal volume con `podman unshare`, non dal container, quindi
lo stato è visibile mentre il container si riavvia. Una riga della cache più vecchia
dell'orario `added` di una voce appartiene a un host rimosso o rinominato in precedenza, e
viene ignorata.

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

Un host che `host_error()` rifiuta mostra **Non aggiornato** qualunque cosa dica la sua riga
nella cache, poiché non è nella configurazione.

## Aggiornamento forzato

`update-hosts` esegue un passaggio di ddclient dentro il container, come `abc`, sulla stessa
cache del demone. Due comportamenti di ddclient ne determinano il funzionamento:

- `--daemon=0` continua comunque a ripetersi ogni 60 secondi, quindi il passaggio usa una
  copia della configurazione senza la riga `daemon=`. La copia viene letta dallo stato del
  modulo tramite stdin: subito dopo un riavvio, `/config/ddclient.conf` appartiene ancora a
  root finché l'inizializzazione dell'immagine non lo corregge.
- Un passaggio con `--host` riscrive la cache solo con quegli host. Il passaggio comprende
  sempre tutti gli host.

`--timeout=20` limita ogni richiesta al provider. `update.lock` impedisce che due passaggi
scrivano la cache contemporaneamente.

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

## Installazione, aggiornamento, ripristino

- `create-module` scrive un elenco di host e un file dei segreti vuoti. Non imposta alcun
  valore predefinito in `environment`: `clone-module` copia solo le variabili che mancano alla
  nuova istanza, quindi un valore predefinito sovrascriverebbe le impostazioni dell'origine
  durante uno spostamento.
- `update-module.d/10porkbun_keys` ripara le configurazioni porkbun provenienti da 1.1.x.
  `15multi_host` imposta i valori predefiniti globali mancanti e sposta un host singolo 1.x in
  `hosts.json` con `migrate_if_needed()`, poi rimuove le vecchie variabili. `20restart`
  riavvia i servizi.
- `restore-module/06copyenv` copia le impostazioni globali dal backup, `20migrate_hosts` migra
  allo stesso modo un backup 1.2.x, e `50configure-module` applica le impostazioni.
- `clone-module/50configure-module` chiama `configure-module` con le impostazioni copiate.

`migrate_if_needed()` decide in base ai dati, non alla presenza di `hosts.json`, e scrive i
nuovi segreti prima di rimuovere quelli vecchi, così un aggiornamento interrotto può essere
eseguito di nuovo.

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

## Interfaccia

L'interfaccia in [ui/](../../ui/) usa Vue 2 con ns8-ui-lib. Le sue pagine sono Stato, Host,
Impostazioni e Informazioni. [hostState.js](../../ui/src/hostState.js) associa lo stato di un
host a un colore, ed è condiviso tra Host e Stato affinché entrambe concordino su quali host
sono in errore. Le stringhe si trovano in `ui/public/i18n/<lang>/translation.json`.

## Test

La suite in [tests/](../../tests/) usa Robot Framework. Le keyword e le variabili comuni sono in
`ddclient.resource`, e ogni file numerato copre un argomento: installazione, generazione della
configurazione, procedure di aggiornamento, host, backup e ripristino, schermate
dell'interfaccia, richieste ai provider, disinstallazione.

Il programma che esegue i test si trova in `ns8-github-actions`, comune a tutti i moduli.
Installarlo una sola volta:

```sh
curl -o /tmp/run-ns8-tests https://raw.githubusercontent.com/NethServer/ns8-github-actions/v1/scripts/test-module.sh
install -m 0755 -Z /tmp/run-ns8-tests ~/.local/bin
```

Poi, da questa directory:

```sh
run-ns8-tests <NODE_ADDR> ghcr.io/stephdl/ddclient:latest
run-ns8-tests <NODE_ADDR> ghcr.io/stephdl/ddclient:latest -v SCENARIO:update
```

La seconda riga esegue lo scenario di aggiornamento: installa prima la release dalla forge
stephdl. Aggiungere `RUN_UI_TESTS=true` all'inizio per eseguire anche i casi con il tag `ui`,
che catturano le pagine del modulo in `tests/outputs/browser/screenshot/`.

## Debug

`runagent -m ddclient1` apre una shell con l'ambiente del modulo, nella directory dello stato:

```sh
runagent -m ddclient1 cat config/ddclient.conf
runagent -m ddclient1 podman exec ddclient-app cat /config/ddclient.conf
```

Per vedere cosa invia ddclient a un provider, eseguire un passaggio a mano. `-debug` stampa i
segreti, quindi non condividere l'output:

```sh
runagent -m ddclient1 podman exec ddclient-app sh -c 'sed /^daemon=/d /config/ddclient.conf > /tmp/t.conf && chmod 600 /tmp/t.conf && ddclient -foreground -force -verbose -debug -file /tmp/t.conf -cache /tmp/t.cache; rm -f /tmp/t.conf /tmp/t.cache'
```
