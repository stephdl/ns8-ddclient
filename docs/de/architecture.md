# Architektur

[English](../architecture.md) · [Français](../fr/architecture.md) · [Español](../es/architecture.md) · [Italiano](../it/architecture.md) · **Deutsch**

Diese Seite richtet sich an Entwickler, die das Modul ändern. Für die tägliche Nutzung siehe
das [Administrationshandbuch](admin-guide.md) und das [API-Handbuch](api.md).

## Überblick

Das Modul ist rootless. Sein Pod `ddclient.service` enthält einen Container, `ddclient-app`,
aus dem Image `linuxserver/ddclient`, das in [build-images.sh](../../build-images.sh) festgelegt
ist. Das Image führt ddclient 4.0.0 als Benutzer `abc` im Daemon-Modus aus, mit
`/config/ddclient.conf` und dem Cache `/run/ddclient-cache/ddclient.cache`. ddclient
protokolliert in das Journal, mit dem Instanznamen als Tag.

Das Modul bearbeitet `ddclient.conf` nie von Hand. Actions schreiben den Zustand des Moduls,
und `bin/write-ddclient-conf` erzeugt daraus die Konfiguration bei jedem Start des Containers.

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

Der Pod öffnet keinen Port. Jede Verbindung geht vom Container nach außen.

## Zustand des Moduls

| Datei | Inhalt | Im Backup |
| --- | --- | --- |
| `environment` | Globale Einstellungen: `DDCLIENT_DAEMON`, `DDCLIENT_IP_SOURCE`, `DDCLIENT_WEBV4`, `DDCLIENT_WEBV6`, `DDCLIENT_STATICV4`, `DDCLIENT_STATICV6` | ja |
| `hosts.json` | Die Hosts, ohne Geheimnisse: `id`, `host`, `protocol`, `server`, `login`, `root_domain`, `ipv6`, `added` | ja |
| `password.env` | Eine Zeile pro Geheimnis und Host: `DDCLIENT_PASSWORD_<ID>`, `DDCLIENT_APIKEY_<ID>`, `DDCLIENT_SECRETAPIKEY_<ID>`. Modus 600 | ja |
| `config/ddclient.conf` | Erzeugte Konfiguration, in den Container kopiert | nein, wird neu erzeugt |
| Volume `cache` | ddclient-Cache, der Status jedes Hosts | nein |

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

Geheimnisse gehen nie durch `agent.set_env()`, das sie in Redis speichern würde. `password.env`
erreicht den Container mit `--env-file`, und die Konfiguration verweist mit `password_env=`,
`apikey_env=` oder `secretapikey_env=` auf jedes Geheimnis. Ein Geheimnis kann dadurch jedes
beliebige Zeichen enthalten.

[pypkg/ddclient_protocols.py](../../imageroot/pypkg/ddclient_protocols.py) enthält den gemeinsamen
Code: Lesen und Schreiben des Zustands, Validierung, die Migration von 1.x und den
Cache-Parser. Die Host-Actions belegen `hosts.lock` mit `flock`, da NS8 Tasks eines Moduls
parallel ausführt und der letzte Schreiber gewinnen würde.

## Protokolle

[etc/protocols.json](../../imageroot/etc/protocols.json) listet die Protokolle auf, die das Modul
konfigurieren kann, mit dem Standardserver und den Variablen jedes einzelnen, entnommen aus der
Tabelle `%protocols` von ddclient 4.0.0. Die Oberfläche baut daraus das Host-Formular, und
`write-ddclient-conf` schreibt nur die Variablen, die ein Protokoll verwendet. Um ein neues
Protokoll anzubieten, fügen Sie es dort hinzu und prüfen Sie seine Variablen in
`ddclient.in`.

Ein Host-Eintrag wird mit einer Zeile im Journal übersprungen, wenn `host_error()` ein Problem
findet: ein unbekanntes Protokoll, ein leeres Pflichtfeld, ein `#` oder ein Zeilenumbruch in
einem im Klartext geschriebenen Feld oder eine nicht passende Stammdomain. Die anderen Einträge
werden trotzdem geschrieben. `get-configuration` gibt dieselbe Prüfung als `entry_error`
zurück.

## Erzeugung der Konfiguration

`write-ddclient-conf` läuft in `ExecStartPre` von `ddclient-app.service`. Es schreibt:

- die globalen Zeilen: `daemon=`, dann `usev4=webv4, webv4=<url>` für die Web-Quelle oder
  `usev4=ipv4, ipv4=<address>` für die statische;
- einen Eintrag pro gültigem Host, mit Protokoll, Server, Anmeldename und Verweisen auf die
  Geheimnisse. Ein Host mit `ipv6` fügt seinem eigenen Eintrag `usev6=webv6, webv6=<url>` oder
  `usev6=ipv6, ipv6=<address>` hinzu.

`ExecStartPost` kopiert die Datei in den Container. Jede Host-Action endet mit `80restart`,
das `systemctl --user try-restart` auf den Units ausführt: Die neue Konfiguration wird erzeugt,
und ddclient prüft die Hosts erneut.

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

## Status-Cache

Das Cache-Volume behält den ddclient-Cache über Neustarts hinweg, sodass ein Neustart nicht
jeden Host erneut sendet und der Status erhalten bleibt. ddclient führt eine Zeile pro
Hostname mit `ipv4`, `mtime` (letzter Erfolg), `atime` (letzter Versuch) und `status-ipv4`.
Ein fehlgeschlagener Versuch entfernt `status-ipv4` und lässt `atime` neuer als `mtime`
zurück: `host_status()` meldet ihn als `failed`.

`get-configuration` liest den Cache mit `podman unshare` aus dem Volume, nicht aus dem
Container, sodass der Status auch während eines Container-Neustarts angezeigt wird. Eine
Cache-Zeile, die älter als die Zeit `added` eines Eintrags ist, gehört zu einem zuvor
entfernten oder umbenannten Host und wird ignoriert.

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

Ein Host, den `host_error()` ablehnt, zeigt **Nicht aktualisiert**, unabhängig davon, was seine
Cache-Zeile sagt, da er nicht in der Konfiguration steht.

## Erzwungene Aktualisierung

`update-hosts` führt einen ddclient-Durchlauf im Container aus, als `abc`, auf demselben Cache
wie der Daemon. Zwei Verhaltensweisen von ddclient prägen ihn:

- `--daemon=0` läuft trotzdem alle 60 Sekunden in einer Schleife, daher verwendet der
  Durchlauf eine Kopie der Konfiguration ohne die Zeile `daemon=`. Die Kopie wird über stdin
  aus dem Zustand des Moduls gelesen: Direkt nach einem Neustart gehört
  `/config/ddclient.conf` noch root, bis die Initialisierung des Images das korrigiert.
- Ein Durchlauf mit `--host` schreibt den Cache mit nur diesen Hosts neu. Der Durchlauf umfasst
  immer alle Hosts.

`--timeout=20` begrenzt jede Anfrage an einen Anbieter. `update.lock` verhindert, dass zwei
Durchläufe gleichzeitig den Cache schreiben.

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

## Installation, Update, Wiederherstellung

- `create-module` schreibt eine leere Host-Liste und eine leere Datei für die Geheimnisse. Es
  setzt keinen Standard in `environment`: `clone-module` kopiert nur die Variablen, die der
  neuen Instanz fehlen, ein Standard würde also bei einem Verschieben die Einstellungen der
  Quelle überschreiben.
- `update-module.d/10porkbun_keys` repariert porkbun-Einrichtungen von 1.1.x.
  `15multi_host` setzt die fehlenden globalen Standards und überführt mit
  `migrate_if_needed()` einen einzelnen 1.x-Host nach `hosts.json`, dann entfernt es die
  alten Variablen. `20restart` startet die Dienste neu.
- `restore-module/06copyenv` kopiert die globalen Einstellungen aus dem Backup,
  `20migrate_hosts` migriert ein 1.2.x-Backup auf dieselbe Weise, und `50configure-module`
  wendet die Einstellungen an.
- `clone-module/50configure-module` ruft `configure-module` mit den kopierten Einstellungen
  auf.

`migrate_if_needed()` entscheidet anhand der Daten, nicht anhand des Vorhandenseins von
`hosts.json`, und schreibt die neuen Geheimnisse, bevor es die alten entfernt, sodass ein
unterbrochenes Update erneut laufen kann.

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

## Oberfläche

Die Oberfläche in [ui/](../../ui/) ist Vue 2 mit ns8-ui-lib. Ihre Seiten sind Status, Hosts,
Einstellungen und Über. [hostState.js](../../ui/src/hostState.js) ordnet einem Host-Status eine
Farbe zu und wird von Hosts und Status gemeinsam verwendet, damit beide darin übereinstimmen,
welche Hosts fehlerhaft sind. Die Zeichenketten liegen in
`ui/public/i18n/<lang>/translation.json`.

## Tests

Die Suite in [tests/](../../tests/) verwendet Robot Framework. Gemeinsame Keywords und Variablen
stehen in `ddclient.resource`, und jede nummerierte Datei behandelt ein Thema: Installation,
Erzeugung der Konfiguration, Update-Hooks, Hosts, Backup und Wiederherstellung,
Screenshots der Oberfläche, Anfragen an Anbieter, Deinstallation.

Der Runner liegt in `ns8-github-actions`, das sich alle Module teilen. Installieren Sie ihn
einmal:

```sh
curl -o /tmp/run-ns8-tests https://raw.githubusercontent.com/NethServer/ns8-github-actions/v1/scripts/test-module.sh
install -m 0755 -Z /tmp/run-ns8-tests ~/.local/bin
```

Dann, aus diesem Verzeichnis:

```sh
run-ns8-tests <NODE_ADDR> ghcr.io/stephdl/ddclient:latest
run-ns8-tests <NODE_ADDR> ghcr.io/stephdl/ddclient:latest -v SCENARIO:update
```

Die zweite Zeile führt das Update-Szenario aus: Sie installiert zuerst das Release aus der
Forge von stephdl. Setzen Sie `RUN_UI_TESTS=true` davor, um auch die mit `ui` markierten
Testfälle auszuführen, die die Modulseiten in `tests/outputs/browser/screenshot/` aufnehmen.

## Debugging

`runagent -m ddclient1` öffnet eine Shell mit der Umgebung des Moduls, im Zustandsverzeichnis:

```sh
runagent -m ddclient1 cat config/ddclient.conf
runagent -m ddclient1 podman exec ddclient-app cat /config/ddclient.conf
```

Um zu sehen, was ddclient an einen Anbieter sendet, führen Sie einen Durchlauf von Hand aus.
`-debug` gibt die Geheimnisse aus, geben Sie die Ausgabe also nicht weiter:

```sh
runagent -m ddclient1 podman exec ddclient-app sh -c 'sed /^daemon=/d /config/ddclient.conf > /tmp/t.conf && chmod 600 /tmp/t.conf && ddclient -foreground -force -verbose -debug -file /tmp/t.conf -cache /tmp/t.cache; rm -f /tmp/t.conf /tmp/t.cache'
```
