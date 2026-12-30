# API-Handbuch

[English](../api.md) · [Français](../fr/api.md) · [Español](../es/api.md) · [Italiano](../it/api.md) · **Deutsch**

Dieses Handbuch ist für Skripte und Automatisierungen gedacht, die das Modul mit `api-cli` auf
dem Leader-Knoten steuern. Die Beispiele verwenden die Instanz `ddclient1`. Jede Action prüft
ihre Eingabe gegen die `validate-input.json` neben ihr in
[imageroot/actions/](../../imageroot/actions/).

## Globale Einstellungen

`configure-module` legt fest, was alle Hosts gemeinsam haben. Es ersetzt den gesamten Satz: Ein
ausgelassenes Feld fällt auf seinen Standard zurück.

| Feld | Bedeutung |
| --- | --- |
| `ddclient_daemon` | Sekunden zwischen zwei Prüfungen der öffentlichen Adresse, wie `"300"`. Erforderlich |
| `ddclient_ip_source` | `web` fragt einen Webdienst, `static` verwendet die Adressen unten. Standard `web` |
| `ddclient_webv4`, `ddclient_webv6` | Webdienste für die Quelle `web`. Leer wählt `api.ipify.org` und `api6.ipify.org` |
| `ddclient_staticv4`, `ddclient_staticv6` | Adressen für die Quelle `static`. IPv4 ist dabei erforderlich |

```sh
api-cli run module/ddclient1/configure-module --data '{"ddclient_daemon": "300", "ddclient_ip_source": "web"}'
api-cli run module/ddclient1/configure-module --data '{"ddclient_daemon": "600", "ddclient_ip_source": "static", "ddclient_staticv4": "203.0.113.10"}'
```

## Hosts

`add-host` fügt einen Host hinzu und gibt seine `id` zurück, acht Hexadezimalzeichen:

| Feld | Bedeutung |
| --- | --- |
| `host` | Vollständiger Hostname, der aktualisiert werden soll. Erforderlich, eindeutig in der Instanz, Groß- und Kleinschreibung wird ignoriert |
| `protocol` | Ein Schlüssel aus [protocols.json](../../imageroot/etc/protocols.json). Erforderlich |
| `server` | API des Anbieters. Leer wählt den Standard des Protokolls |
| `login` | Anmeldename, für die Protokolle, die ihn verwenden |
| `password` | Passwort oder Token, für die Protokolle, die es verwenden |
| `apikey`, `secretapikey` | API-Schlüssel, für `porkbun` |
| `root_domain` | Stammdomain von `host`, für `porkbun`. Optional |
| `ipv6` | Auch die IPv6-Adresse veröffentlichen. Standard `false` |

```sh
api-cli run module/ddclient1/add-host --data '{"host": "home.example.org", "protocol": "dyndns2", "server": "api.dynu.com", "login": "alice", "password": "secret", "ipv6": false}'
{"id": "a1b2c3d4"}
```

```sh
api-cli run module/ddclient1/add-host --data '{"host": "home.example.com", "protocol": "porkbun", "apikey": "pk1_XXXX", "secretapikey": "sk1_XXXX", "root_domain": "example.com"}'
```

`alter-host` erwartet `id`, `host` und `protocol` sowie jedes weitere zu ändernde Feld. Ein
ausgelassenes Feld behält seinen gespeicherten Wert. Ein leeres oder fehlendes Geheimnis
behält das gespeicherte, außer wenn sich das Protokoll ändert: Dann werden alle gespeicherten
Geheimnisse gelöscht.

```sh
api-cli run module/ddclient1/alter-host --data '{"id": "a1b2c3d4", "host": "home.example.org", "protocol": "dyndns2", "login": "bob"}'
```

`remove-host` erwartet nur die `id` und löscht auch die Geheimnisse des Hosts:

```sh
api-cli run module/ddclient1/remove-host --data '{"id": "a1b2c3d4"}'
```

Die drei Actions starten ddclient neu, wenn sie erfolgreich sind. Eine abgelehnte Anfrage
schlägt mit `validation-failed` und einer Liste von Fehlern fehl, jeder mit `field`,
`parameter`, `value` und `error`:

| `error` | Ursache |
| --- | --- |
| `host_exists` | Ein anderer Host hat diesen Namen |
| `host_not_found` | Kein Host mit dieser `id` |
| `entry_required` | Ein Feld, das das Protokoll benötigt, ist leer |
| `entry_invalid` | Ein Anmeldename oder eine Stammdomain enthält `#` oder einen Zeilenumbruch |
| `entry_root_domain` | `host` endet nicht mit `root_domain` |
| `entry_unsupported_protocol` | Das Protokoll wird nicht angeboten |

`configure-module` lehnt die Quelle `static` ohne `ddclient_staticv4` ab, mit dem Fehler
`required` für dieses Feld.

## Eine Aktualisierung erzwingen

`update-hosts` erwartet keine Eingabe. Es sendet sofort die aktuelle Adresse aller Hosts, in einem
einzigen ddclient-Durchlauf, und gibt dann den Status jedes Hosts zurück. Es wartet bis zu 20
Sekunden auf jeden Anbieter und insgesamt 300 Sekunden. Die Ausgabe von ddclient geht in das
Task-Log.

```sh
api-cli run module/ddclient1/update-hosts --data '{}'
{"hosts": [{"id": "a1b2c3d4", "host": "home.example.org", "status": {"state": "good", ...}}]}
```

Die Action ist auch dann erfolgreich, wenn ein Anbieter eine Aktualisierung ablehnt: Lesen Sie
`state` für jeden Host.

## Die Konfiguration lesen

`get-configuration` gibt die globalen Einstellungen und die Hosts zurück. Es ruft keinen
externen Dienst auf.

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

Geheimnisse werden nie zurückgesendet. `stored_secrets` listet diejenigen auf, die einen Wert
haben.

`entry_error` ist `null` oder nennt den Grund, aus dem der Host nicht in die
ddclient-Konfiguration geschrieben ist, zum Beispiel
`{"error": "required", "field": "password"}`. Die anderen Hosts werden weiterhin aktualisiert.

`status` stammt aus dem Cache von ddclient:

- `state`: die Antwort auf den letzten IPv4-Versuch, wie `good`, `nochg` oder `badauth`.
  `failed`, wenn der Versuch ohne Antwort fehlschlug, `unknown`, wenn ddclient keinen Status
  hinterlassen hat.
- `state_ipv6`: dasselbe für IPv6, leer, wenn der Host es nicht veröffentlicht.
- `ipv4`, `ipv6`, `mtime`: die Adressen und die Unix-Zeit der letzten erfolgreichen
  Aktualisierung. `mtime` ist `0`, wenn nie eine Aktualisierung gelungen ist.
- `atime`: Unix-Zeit des letzten Versuchs.

`status` ist `null`, bis ddclient den Host versucht, zum Beispiel direkt nach `add-host` oder
einer Umbenennung, und wenn der Cache nicht gelesen werden kann.
