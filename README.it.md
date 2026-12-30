# ns8-ddclient

[English](README.md) · [Français](README.fr.md) · [Español](README.es.md) · **Italiano** · [Deutsch](README.de.md)

Un modulo [ddclient](https://ddclient.net) per [NethServer 8](https://github.com/NethServer/ns8-core).
Mantiene i nomi DNS dinamici allineati all'indirizzo pubblico del server, quando il provider
assegna un indirizzo che cambia. Una sola istanza aggiorna un numero qualsiasi di nomi host,
ciascuno con il proprio provider DNS e le proprie credenziali.

Il modulo aggiunge ciò che manca a ddclient da solo: una tabella degli host gestita
dall'interfaccia, lo stato reale di ogni host letto da ddclient, un pulsante per inviare
subito l'aggiornamento e i segreti tenuti fuori dal file di configurazione.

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

ddclient chiede l'indirizzo pubblico a un servizio web, oppure usa un indirizzo statico
indicato dall'utente. Invia l'indirizzo a ciascun provider solo quando cambia. Non viene
aperta alcuna porta in ingresso e non viene creata alcuna route di Traefik.

## Documentazione

- [Guida per l'amministratore](docs/it/admin-guide.md): configurare il modulo dall'interfaccia,
  aggiungere host, leggerne lo stato, aggiornare da 1.x, backup e ripristino, risoluzione dei
  problemi.
- [Guida all'API](docs/it/api.md): pilotare il modulo con `api-cli`, per script e automazione.
  Ogni azione con i suoi dati in ingresso e in uscita.
- [Architettura](docs/it/architecture.md): stato del modulo, come viene generata la
  configurazione di ddclient, segreti, cache dello stato, procedure di aggiornamento, test.

## Avvio rapido

```sh
add-module ghcr.io/stephdl/ddclient:latest 1
```

L'output del comando restituisce il nome dell'istanza, per esempio `ddclient1`. Aprire la sua
pagina Host e fare clic su **Aggiungi host**, oppure:

```sh
api-cli run module/ddclient1/add-host --data '{"host": "home.example.org", "protocol": "dyndns2", "server": "api.dynu.com", "login": "alice", "password": "secret"}'
```

Poi fare clic su **Aggiorna ora**, oppure eseguire `update-hosts`, per inviare subito
l'indirizzo e verificare le credenziali. La colonna Stato indica se il provider l'ha
accettato. Vedere [Aggiungere un host](docs/it/admin-guide.md#aggiungere-un-host).

## Limiti noti

- L'indirizzo pubblico proviene da un servizio web o da un valore statico. La lettura da
  un'interfaccia di rete non è prevista: il container vede la propria rete, non quella del
  nodo.
- La fonte dell'indirizzo è comune a tutti gli host. Ogni host sceglie solo se pubblicare
  anche l'indirizzo IPv6.
- `nsupdate` non è offerto: richiede un file di chiave TSIG dentro il container.
  `googledomains` e `dnspark` sono stati rimossi da ddclient 4.
- Un login o un dominio radice non può contenere `#` o un'interruzione di riga. ddclient
  legge tutto ciò che segue `#` come un commento, anche tra virgolette. Password e chiavi API
  possono contenerli, poiché non finiscono mai nel file di configurazione.
- **Aggiorna ora** invia tutti gli host in un solo passaggio, non un singolo host: ddclient
  dimentica lo stato degli host esclusi da un passaggio.
- La cache dello stato non è nel backup. Dopo un ripristino la colonna Stato resta vuota fino
  all'aggiornamento successivo.
- Un backup creato con la versione 1.1.x non può essere ripristinato. Creare un nuovo backup
  dopo l'aggiornamento.

## Test

I test unitari in [tests/unit/](tests/unit/) verificano le regole degli host, lo spostamento
di una vecchia configurazione a host singolo, lo stato di un host e il file `ddclient.conf`
generato, senza alcun segreto al suo interno, in pochi secondi. Richiedono solo podman e la CI
li esegue prima di ogni creazione dell'immagine:

```sh
tests/unit/run.sh
```

I test Robot Framework in [tests/](tests/) vengono eseguiti in CI su un nodo NS8 nuovo, un
file per argomento. Installano il modulo, configurano le impostazioni globali, aggiungono,
modificano e rimuovono host, e verificano la configurazione generata, il file dei segreti, gli
errori di convalida, l'aggiornamento forzato e lo stato dopo un riavvio. Un backup viene
ripristinato sul posto e deve conservare gli host, i segreti e le impostazioni. Poi rimuovono
il modulo.

Nessun test chiama un provider reale. I casi che eseguono ddclient impostano il server su
`ddns.example.invalid`, che non viene mai risolto, e verificano la richiesta costruita da
ddclient: URL, login, password e chiavi API.

La CI esegue la suite due volte. Lo scenario di installazione parte dall'immagine in prova. Lo
scenario di aggiornamento installa la release pubblicata nella forge stephdl, configura con
essa un host singolo, la aggiorna all'immagine in prova e verifica che l'host venga spostato
nell'elenco degli host con la sua password, prima di eseguire il resto della suite.

Per eseguire la suite sul proprio nodo, vedere [Test](docs/it/architecture.md#test).

## Traduzioni

L'interfaccia è tradotta in inglese, francese, italiano, tedesco, spagnolo, portoghese,
portoghese brasiliano, basco e arabo, in `ui/public/i18n/<lang>/translation.json`. Questo
README e le pagine di `docs/` sono tradotti in francese, spagnolo, italiano e tedesco, in
`README.<lang>.md` e `docs/<lang>/`.
