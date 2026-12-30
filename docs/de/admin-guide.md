# Administrationshandbuch

[English](../admin-guide.md) · [Français](../fr/admin-guide.md) · [Español](../es/admin-guide.md) · [Italiano](../it/admin-guide.md) · **Deutsch**

Dieses Handbuch richtet sich an den NS8-Administrator, der dynamisches DNS über cluster-admin
einrichtet. Für dieselben Aufgaben über die Befehlszeile siehe das [API-Handbuch](api.md).

## Installation

Installieren Sie ddclient aus dem SoftwareCenter, oder auf dem Leader-Knoten:

```sh
add-module ghcr.io/stephdl/ddclient:latest 1
```

Das Modul öffnet keinen Port und benötigt keinen eigenen Domainnamen. Es stellt nur ausgehende
HTTPS-Anfragen: eine, um die öffentliche Adresse zu ermitteln, und eine an jeden Anbieter, wenn
sich die Adresse ändert.

## Einstellungen

Die Seite Einstellungen enthält, was alle Hosts gemeinsam haben.

- **Wählen Sie das Erneuerungsintervall**: wie oft ddclient die öffentliche Adresse prüft, von
  5 Minuten bis 1 Stunde. Er ruft die Anbieter nicht so oft auf: Er sendet nur dann eine
  Aktualisierung, wenn sich die Adresse geändert hat.
- **Öffentliche IP über einen Webdienst ermitteln**: ddclient fragt `api.ipify.org` nach IPv4
  und `api6.ipify.org` nach IPv6. Sie können andere Dienste eintragen, die mit der reinen
  Adresse antworten. Ein leeres Feld greift wieder auf den Standard zurück.
- **Statische IP-Adresse verwenden**: ddclient veröffentlicht die von Ihnen eingetragene
  Adresse. Die IPv4-Adresse ist erforderlich, die IPv6-Adresse wird nur von Hosts verwendet,
  die IPv6 veröffentlichen. Wählen Sie dies, wenn der Server hinter einem Router mit fester
  öffentlicher Adresse steht, oder um Namen auf eine andere Maschine zeigen zu lassen.

## Einen Host hinzufügen

Klicken Sie auf der Seite Hosts auf **Host hinzufügen**.

- **Dynamischer Domainname (FQDN)**: der vollständige dynamische Name, der aktualisiert werden
  soll, wie `home.example.org`. Ein Name kann pro Instanz nur einmal verwendet werden.
- **Protokoll auswählen**: was der Anbieter spricht. Das Formular zeigt dann nur die Felder,
  die dieses Protokoll verwendet.
- **FQDN des Anbieterservers**: die API des Anbieters. Leer lassen, um den Standard des
  Protokolls zu verwenden.
- **ddclient Login**, **ddclient Passwort**, **API-Schlüssel**,
  **Geheimer API-Schlüssel**: die Zugangsdaten. Manche Anbieter nennen das Passwort Token oder
  Update-Schlüssel.
- **Stammdomain**: nur für Porkbun, siehe unten.
- **Automatische IPv6-Aktualisierung aktivieren**: auch die IPv6-Adresse des Servers
  veröffentlichen.

Speichern Sie und klicken Sie dann auf **Jetzt aktualisieren**, um die Adresse sofort zu
senden. Die Spalte Status zeigt, ob der Anbieter die Zugangsdaten angenommen hat.

| Protokoll | Standardserver | Felder |
| --- | --- | --- |
| `changeip` | `nic.changeip.com` | Anmeldename, Passwort |
| `dslreports1` | `www.dslreports.com` | Anmeldename, Passwort |
| `duckdns` | `www.duckdns.org` | Passwort (das Token) |
| `dyndns1`, `dyndns2` | `members.dyndns.org` | Anmeldename, Passwort |
| `easydns` | `api.cp.easydns.com` | Anmeldename, Passwort |
| `namecheap` | `dynamicdns.park-your-domain.com` | Anmeldename, Passwort |
| `porkbun` | `api.porkbun.com` | API-Schlüssel, geheimer API-Schlüssel, Stammdomain (optional) |
| `zoneedit1` | `dynamic.zoneedit.com` | Anmeldename, Passwort |

Viele Anbieter sprechen `dyndns2` mit ihrem eigenen Server. Dynu zum Beispiel: Protokoll
`dyndns2`, Server `api.dynu.com`, der Kontoname als Anmeldename und das Kontopasswort oder ein
Passwort für IP-Updates als Passwort.

Erstellen Sie für Porkbun zuerst die API-Schlüssel und aktivieren Sie den API-Zugriff für die
Domain, siehe
[Getting started with the Porkbun API](https://kb.porkbun.com/article/190-getting-started-with-the-porkbun-api).
Füllen Sie die Stammdomain aus, wenn der Host nicht direkt darunter liegt, wie
`home.example.org` in `example.org`. Hat der Host nur einen Punkt, wie `example.org`, und ist
die Stammdomain leer, wird der Host selbst verwendet.

## Einen Host bearbeiten oder löschen

Verwenden Sie das Menü am Ende der Zeile. Beim Bearbeiten eines Hosts sind die geheimen Felder
leer: Lassen Sie sie leer, um die gespeicherten Werte zu behalten. Wenn Sie das Protokoll
ändern, werden die gespeicherten Geheimnisse gelöscht, da ein Passwort für einen Anbieter
nicht an einen anderen gesendet werden darf. Geben Sie die neuen ein.

Jede Änderung startet ddclient neu, der die Hosts erneut prüft.

## Den Status lesen

Die Seite Hosts zeigt für jeden Host die zuletzt veröffentlichte Adresse, den Zeitpunkt der
letzten erfolgreichen Aktualisierung und den Status des letzten Versuchs:

- **Aktualisiert**: Der Anbieter hat eine neue Adresse angenommen.
- **Aktuell**: Der Anbieter hatte diese Adresse bereits.
- **Fehlgeschlagen**: Der letzte Versuch ist fehlgeschlagen. Die angezeigte Adresse und
  Uhrzeit stammen vom letzten Erfolg.
- **Noch nicht geprüft**: ddclient hat diesen Host noch nicht versucht, zum Beispiel direkt
  nachdem Sie ihn hinzugefügt haben.
- **Unbekannt**: ddclient hat es versucht, aber keinen eindeutigen Status hinterlassen.
- **Nicht aktualisiert**: Der Host ist nicht in die ddclient-Konfiguration geschrieben. Der
  Tooltip der Markierung nennt den Grund, zum Beispiel ein leeres Pflichtfeld. Bearbeiten Sie
  den Host, um das zu beheben. Die anderen Hosts werden weiterhin aktualisiert.

Andere Status kommen direkt vom Anbieter, wie `badauth` bei falschen Zugangsdaten. Die
Statusseite zählt die Hosts und die fehlerhaften.

**Jetzt aktualisieren** sendet die aktuelle Adresse aller Hosts, auch wenn sie sich nicht
geändert hat. Es wartet bis zu 20 Sekunden auf jeden Anbieter. Verwenden Sie es nach einer
Änderung der Zugangsdaten oder um zu prüfen, dass ein Anbieter funktioniert.

## Update von 1.x

Beim Update von 1.2.x wird der einzelne Host mit seinem Passwort in die Host-Liste übernommen.
Das Intervall bleibt erhalten, und die Adresse stammt weiterhin von `api.ipify.org`. Ein mit 1.2.x
erstelltes Backup wird bei der Wiederherstellung auf dieselbe Weise übernommen.

Beim Update von 1.1.x ist bei Protokollen mit Anmeldename und Passwort nichts zu tun. Einige Fälle ändern
sich:

- `porkbun` konnte vorher nicht funktionieren. Das Update verschiebt Schlüssel, die in die
  alten Felder für Anmeldename und Passwort eingetragen wurden, in die Felder für die
  API-Schlüssel, wenn sie mit `pk1_` und `sk1_` beginnen, und löscht den Server
  `porkbun.com`, den ddclient 4 ablehnt. Andernfalls zeigt der Host **Nicht aktualisiert** und
  verlangt die API-Schlüssel.
- `googledomains`, `dnspark` und `nsupdate` bleiben erhalten, zeigen aber
  **Nicht aktualisiert**. ddclient 4 hat die ersten beiden entfernt und würde ihre
  Zugangsdaten stattdessen an `members.dyndns.org` senden. Wählen Sie ein anderes Protokoll
  und speichern Sie.
- Ein Passwort mit einem Leerzeichen hat vorher den ganzen Eintrag unbrauchbar gemacht. Es
  wird nun vollständig übergeben, ohne dass etwas zu tun ist.
- Ein mit 1.1.x erstelltes Backup kann nicht wiederhergestellt werden: Die Wiederherstellung
  installiert erneut 1.1.x, das eine Einstellung mit dem falschen Typ sendet. Erstellen Sie
  nach dem Update ein neues Backup.

## Backup, Wiederherstellung und Verschieben

Das Cluster-Backup enthält die Hosts, die Geheimnisse und die Einstellungen. Seine
Wiederherstellung oder das Verschieben der Instanz auf einen anderen Knoten ergibt dieselben
Hosts mit denselben Zugangsdaten. Der Status-Cache wird nicht gesichert: Die Spalte Status
füllt sich nach der nächsten Aktualisierung wieder.

Das Backup enthält die Passwörter und API-Schlüssel der Anbieter. Jeder, der das Passwort des
Cluster-Backups kennt, kann sie lesen.

## Deinstallation

Entfernen Sie die Instanz aus dem SoftwareCenter, oder:

```sh
remove-module --no-preserve ddclient1
```

Die DNS-Einträge bleiben beim Anbieter mit der zuletzt gesendeten Adresse bestehen.

## Fehlerbehebung

ddclient protokolliert in das Journal des Moduls, unter dem Namen der Instanz. Jeder Versuch
protokolliert eine Zeile `SUCCESS` oder `FAILED`:

```sh
journalctl -t ddclient1 | grep -E "SUCCESS|FAILED"
```

Ein in der Konfiguration fehlender Host wird mit dem Grund protokolliert:

```sh
journalctl -t ddclient1 | grep "is not updated"
```

**Jetzt aktualisieren** schreibt außerdem die gesamte Ausgabe von ddclient in das Task-Log,
das Sie über die Benachrichtigung öffnen können.

- `badauth`: falscher Anmeldename, falsches Passwort oder falscher Schlüssel. Manche Anbieter
  verlangen ein Update-Passwort, nicht das Kontopasswort.
- `nohost`: Der Anbieter kennt diesen Host in Ihrem Konto nicht.
- Eine Zeitüberschreitung: Der Server ist falsch oder antwortet nicht. Prüfen Sie den Server,
  oder lassen Sie ihn leer für den Standard des Protokolls.
- Kein Host wird aktualisiert, und das Journal meldet, dass ddclient die Adresse nicht
  ermitteln kann: Der Server erreicht den Webdienst nicht. Prüfen Sie die ausgehende
  Verbindung, oder wechseln Sie zu einer statischen Adresse.
