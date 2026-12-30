# ns8-ddclient

[English](README.md) · [Français](README.fr.md) · [Español](README.es.md) · [Italiano](README.it.md) · **Deutsch**

Ein [ddclient](https://ddclient.net)-Modul für [NethServer 8](https://github.com/NethServer/ns8-core).
Es sorgt dafür, dass dynamische DNS-Namen auf die öffentliche Adresse Ihres Servers zeigen,
wenn Ihr Anbieter Ihnen eine wechselnde Adresse gibt. Eine Instanz aktualisiert beliebig viele
Hostnamen, jeden mit eigenem DNS-Anbieter und eigenen Zugangsdaten.

Das Modul ergänzt, was einem reinen ddclient fehlt: eine in der Oberfläche verwaltete
Host-Tabelle, den echten Status jedes Hosts, aus ddclient gelesen, eine Schaltfläche, um die
Aktualisierung sofort zu senden, und Geheimnisse, die aus der Konfigurationsdatei
herausgehalten werden.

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

ddclient fragt bei einem Webdienst nach der öffentlichen Adresse oder verwendet eine statische
Adresse, die Sie angeben. Er sendet die Adresse nur dann an die einzelnen Anbieter, wenn sie
sich ändert. Es wird kein eingehender Port geöffnet und keine Traefik-Route angelegt.

## Dokumentation

- [Administrationshandbuch](docs/de/admin-guide.md): das Modul über die Oberfläche
  konfigurieren, Hosts hinzufügen, ihren Status lesen, von 1.x aktualisieren, Backup und
  Wiederherstellung, Fehlerbehebung.
- [API-Handbuch](docs/de/api.md): das Modul mit `api-cli` steuern, für Skripte und
  Automatisierung. Jede Action mit ihrer Ein- und Ausgabe.
- [Architektur](docs/de/architecture.md): Zustand des Moduls, wie die ddclient-Konfiguration
  erzeugt wird, Geheimnisse, der Status-Cache, Update-Hooks, Tests.

## Schnellstart

```sh
add-module ghcr.io/stephdl/ddclient:latest 1
```

Die Ausgabe des Befehls liefert den Namen der Instanz, zum Beispiel `ddclient1`. Öffnen Sie
ihre Seite Hosts und klicken Sie auf **Host hinzufügen**, oder:

```sh
api-cli run module/ddclient1/add-host --data '{"host": "home.example.org", "protocol": "dyndns2", "server": "api.dynu.com", "login": "alice", "password": "secret"}'
```

Klicken Sie dann auf **Jetzt aktualisieren**, oder führen Sie `update-hosts` aus, um die
Adresse sofort zu senden und die Zugangsdaten zu prüfen. Die Spalte Status zeigt, ob der
Anbieter sie angenommen hat. Siehe [Einen Host hinzufügen](docs/de/admin-guide.md#einen-host-hinzufügen).

## Bekannte Einschränkungen

- Die öffentliche Adresse stammt von einem Webdienst oder aus einem statischen Wert. Das
  Auslesen aus einer Netzwerkschnittstelle wird nicht angeboten: Der Container sieht sein
  eigenes Netzwerk, nicht das des Knotens.
- Die Adressquelle gilt für alle Hosts gemeinsam. Jeder Host legt nur fest, ob er auch die
  IPv6-Adresse veröffentlicht.
- `nsupdate` wird nicht angeboten: Es benötigt eine TSIG-Schlüsseldatei im Container.
  `googledomains` und `dnspark` wurden aus ddclient 4 entfernt.
- Ein Anmeldename oder eine Stammdomain darf weder `#` noch einen Zeilenumbruch enthalten.
  ddclient liest alles nach `#` als Kommentar, auch innerhalb von Anführungszeichen.
  Passwörter und API-Schlüssel dürfen das, da sie nie in die Konfigurationsdatei gelangen.
- **Jetzt aktualisieren** sendet alle Hosts in einem Durchlauf, nicht nur einen: ddclient
  vergisst den Status der Hosts, die in einem Durchlauf ausgelassen werden.
- Der Status-Cache ist nicht im Backup. Nach einer Wiederherstellung ist die Spalte Status bis
  zur nächsten Aktualisierung leer.
- Ein mit 1.1.x erstelltes Backup kann nicht wiederhergestellt werden. Erstellen Sie nach dem
  Update ein neues Backup.

## Tests

Die Unit-Tests in [tests/unit/](tests/unit/) prüfen die Host-Regeln, die Übernahme einer alten
Einrichtung mit einem einzigen Host, den Status eines Hosts und die erzeugte `ddclient.conf`,
ohne Geheimnisse darin, in wenigen Sekunden. Sie benötigen nur podman, und die CI führt sie
vor jedem Image-Build aus:

```sh
tests/unit/run.sh
```

Die Robot-Framework-Tests in [tests/](tests/) laufen in der CI auf einem frischen NS8-Knoten,
eine Datei pro Thema. Sie installieren das Modul, konfigurieren die globalen Einstellungen,
fügen Hosts hinzu, ändern und entfernen sie und prüfen die erzeugte Konfiguration, die Datei
mit den Geheimnissen, die Validierungsfehler, die erzwungene Aktualisierung und den Status
nach einem Neustart. Ein Backup wird an Ort und Stelle wiederhergestellt und muss die Hosts,
die Geheimnisse und die Einstellungen behalten. Dann entfernen sie das Modul.

Kein Test ruft einen echten Anbieter auf. Die Testfälle, die ddclient ausführen, setzen den
Server auf `ddns.example.invalid`, das nie aufgelöst wird, und prüfen die Anfrage, die
ddclient aufbaut: URL, Anmeldename, Passwort und API-Schlüssel.

Die CI führt die Suite zweimal aus. Das Installationsszenario beginnt mit dem zu testenden
Image. Das Update-Szenario installiert das in der Forge von stephdl veröffentlichte Release,
konfiguriert damit einen einzelnen Host, aktualisiert auf das zu testende Image und prüft,
dass der Host mit seinem Passwort in die Host-Liste übernommen wurde, bevor der Rest der Suite
läuft.

Um die Suite auf Ihrem eigenen Knoten auszuführen, siehe
[Tests](docs/de/architecture.md#tests).

## Übersetzungen

Die Oberfläche ist ins Englische, Französische, Italienische, Deutsche, Spanische,
Portugiesische, brasilianische Portugiesisch, Baskische und Arabische übersetzt, in
`ui/public/i18n/<lang>/translation.json`. Diese README und die Seiten in `docs/` sind ins
Französische, Spanische, Italienische und Deutsche übersetzt, in `README.<lang>.md` und
`docs/<lang>/`.
