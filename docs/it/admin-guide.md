# Guida per l'amministratore

[English](../admin-guide.md) · [Français](../fr/admin-guide.md) · [Español](../es/admin-guide.md) · **Italiano** · [Deutsch](../de/admin-guide.md)

Questa guida è per l'amministratore NS8 che configura il DNS dinamico da cluster-admin. Per le
stesse operazioni dalla riga di comando, consultare la [guida all'API](api.md).

## Installazione

Installare ddclient dal Software center, oppure sul nodo leader:

```sh
add-module ghcr.io/stephdl/ddclient:latest 1
```

Il modulo non apre alcuna porta e non richiede un proprio nome di dominio. Effettua solo
richieste HTTPS in uscita: una per trovare l'indirizzo pubblico, una verso ciascun provider
quando l'indirizzo cambia.

## Impostazioni

La pagina Impostazioni contiene ciò che è comune a tutti gli host.

- **Intervallo di rinnovo**: con quale frequenza ddclient controlla l'indirizzo pubblico, da 5
  minuti a 1 ora. Non chiama i provider con la stessa frequenza: invia un aggiornamento solo
  quando l'indirizzo è cambiato.
- **Rileva l'IP pubblico con un servizio web**: ddclient interroga `api.ipify.org` per IPv4 e
  `api6.ipify.org` per IPv6. Si possono indicare altri servizi che rispondono con il solo
  indirizzo. Un campo vuoto torna al valore predefinito.
- **Usa un indirizzo IP statico**: ddclient pubblica l'indirizzo inserito. L'indirizzo IPv4 è
  obbligatorio, quello IPv6 è usato solo dagli host che pubblicano IPv6. Scegliere questa
  opzione quando il server si trova dietro un router con un indirizzo pubblico fisso, oppure
  per far puntare i nomi a un'altra macchina.

## Aggiungere un host

Nella pagina Host, fare clic su **Aggiungi host**.

- **Nome di dominio dinamico (FQDN)**: il nome dinamico completo da aggiornare, come
  `home.example.org`. Un nome può essere usato una sola volta per istanza.
- **Protocollo ddclient**: quello che il provider supporta. La finestra mostra quindi solo i
  campi usati da quel protocollo.
- **FQDN del server del provider**: l'API del provider. Lasciare vuoto per usare quella
  predefinita del protocollo.
- **Login ddclient**, **Password ddclient**, **Chiave API**, **Chiave API segreta**: le
  credenziali. Alcuni provider chiamano la password token o chiave di aggiornamento.
- **Dominio radice**: solo per Porkbun, vedere sotto.
- **Abilita aggiornamento automatico IPv6**: pubblica anche l'indirizzo IPv6 del server.

Salvare, poi fare clic su **Aggiorna ora** per inviare subito l'indirizzo. La colonna Stato
indica se il provider ha accettato le credenziali.

| Protocollo | Server predefinito | Campi |
| --- | --- | --- |
| `changeip` | `nic.changeip.com` | login, password |
| `dslreports1` | `www.dslreports.com` | login, password |
| `duckdns` | `www.duckdns.org` | password (il token) |
| `dyndns1`, `dyndns2` | `members.dyndns.org` | login, password |
| `easydns` | `api.cp.easydns.com` | login, password |
| `namecheap` | `dynamicdns.park-your-domain.com` | login, password |
| `porkbun` | `api.porkbun.com` | chiave API, chiave API segreta, dominio radice (facoltativo) |
| `zoneedit1` | `dynamic.zoneedit.com` | login, password |

Molti provider usano `dyndns2` con un proprio server. Dynu, per esempio: protocollo
`dyndns2`, server `api.dynu.com`, il nome dell'account come login, e la password dell'account
o una password per l'aggiornamento dell'IP come password.

Per Porkbun, creare prima le chiavi API e abilitare l'accesso API sul dominio, vedere
[Getting started with the Porkbun API](https://kb.porkbun.com/article/190-getting-started-with-the-porkbun-api)
(in inglese). Compilare il dominio radice quando l'host non è direttamente sotto di esso, come
`home.example.org` in `example.org`. Quando l'host ha un solo punto, come `example.org`, e il
dominio radice è vuoto, viene usato l'host stesso.

## Modificare o eliminare un host

Usare il menu alla fine della riga. Quando si modifica un host, i campi segreti sono vuoti:
lasciarli vuoti per mantenere i valori salvati. Se si cambia il protocollo, i segreti salvati
vengono cancellati, poiché la password di un provider non deve essere inviata a un altro.
Inserire quelli nuovi.

Ogni modifica riavvia ddclient, che controlla di nuovo gli host.

## Leggere lo stato

La pagina Host mostra, per ogni host, l'ultimo indirizzo pubblicato, l'ora dell'ultimo
aggiornamento riuscito e lo stato dell'ultimo tentativo:

- **Aggiornato**: il provider ha accettato un nuovo indirizzo.
- **Già aggiornato**: il provider aveva già questo indirizzo.
- **Non riuscito**: l'ultimo tentativo è fallito. L'indirizzo e l'ora mostrati sono quelli
  dell'ultimo successo.
- **Non ancora verificato**: ddclient non ha ancora provato questo host, per esempio subito
  dopo che è stato aggiunto.
- **Sconosciuto**: ddclient ha fatto un tentativo, ma non ha lasciato uno stato chiaro.
- **Non aggiornato**: l'host non è scritto nella configurazione di ddclient. Il suggerimento
  dell'etichetta spiega il motivo, per esempio un campo obbligatorio vuoto. Modificare l'host
  per correggerlo. Gli altri host vengono comunque aggiornati.

Gli altri stati provengono direttamente dal provider, come `badauth` per credenziali errate.
La pagina Stato conta gli host e quelli in errore.

**Aggiorna ora** invia l'indirizzo attuale di tutti gli host, anche se non è cambiato. Attende
fino a 20 secondi per ogni provider. Usarlo dopo una modifica delle credenziali, o per
verificare che un provider funzioni.

## Aggiornare da 1.x

Da 1.2.x, l'aggiornamento sposta l'host singolo nell'elenco degli host, con la sua password.
L'intervallo viene mantenuto e l'indirizzo continua a provenire da `api.ipify.org`. Un backup
creato con 1.2.x viene spostato allo stesso modo al momento del ripristino.

Da 1.1.x, i protocolli con un login e una password non richiedono alcuna azione. Alcuni casi
cambiano:

- `porkbun` prima non poteva funzionare. L'aggiornamento sposta le chiavi digitate nei vecchi
  campi login e password nei campi delle chiavi API, quando iniziano con `pk1_` e `sk1_`, e
  cancella il server `porkbun.com`, che ddclient 4 rifiuta. Altrimenti l'host mostra **Non
  aggiornato** e richiede le chiavi API.
- `googledomains`, `dnspark` e `nsupdate` vengono mantenuti ma mostrano **Non aggiornato**.
  ddclient 4 ha rimosso i primi due, e invierebbe invece le loro credenziali a
  `members.dyndns.org`. Scegliere un altro protocollo e salvare.
- Una password con uno spazio prima rompeva l'intera voce. Ora viene passata per intero, senza
  alcuna azione richiesta.
- Un backup creato con 1.1.x non può essere ripristinato: il ripristino installa di nuovo
  1.1.x, che invia un'impostazione con il tipo errato. Creare un nuovo backup dopo
  l'aggiornamento.

## Backup, ripristino e spostamento

Il backup del cluster conserva gli host, i segreti e le impostazioni. Ripristinandolo, o
spostando l'istanza su un altro nodo, si ottengono gli stessi host con le stesse credenziali.
La cache dello stato non viene salvata: la colonna Stato si riempie di nuovo dopo
l'aggiornamento successivo.

Il backup contiene le password e le chiavi API dei provider. Chiunque possieda la password di
backup del cluster può leggerle.

## Disinstallazione

Rimuovere l'istanza dal Software center, oppure:

```sh
remove-module --no-preserve ddclient1
```

I record DNS restano presso il provider con l'ultimo indirizzo inviato.

## Risoluzione dei problemi

ddclient scrive i log nel journal del modulo, sotto il nome dell'istanza. Ogni tentativo
registra una riga `SUCCESS` o `FAILED`:

```sh
journalctl -t ddclient1 | grep -E "SUCCESS|FAILED"
```

Un host mancante dalla configurazione viene registrato nel log con il motivo:

```sh
journalctl -t ddclient1 | grep "is not updated"
```

**Aggiorna ora** scrive anche l'intero output di ddclient nel log del task, che si può aprire
dalla notifica.

- `badauth`: login, password o chiave errati. Alcuni provider vogliono una password di
  aggiornamento, non la password dell'account.
- `nohost`: il provider non conosce questo host nel proprio account.
- Un timeout: il server è errato o non risponde. Controllare il server, oppure lasciarlo vuoto
  per usare quello predefinito del protocollo.
- Nessun host viene aggiornato e il journal dice che ddclient non riesce a determinare
  l'indirizzo: il server non riesce a raggiungere il servizio web. Controllare la connessione
  in uscita, oppure passare a un indirizzo statico.
