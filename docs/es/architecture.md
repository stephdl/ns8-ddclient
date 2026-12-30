# Arquitectura

[English](../architecture.md) · [Français](../fr/architecture.md) · **Español** · [Italiano](../it/architecture.md) · [Deutsch](../de/architecture.md)

Esta página es para los desarrolladores que modifican el módulo. Para el uso diario, véanse la
[Guía del administrador](admin-guide.md) y la [Guía de la API](api.md).

## Visión general

El módulo es rootless. Su pod `ddclient.service` contiene un contenedor, `ddclient-app`, de la
imagen `linuxserver/ddclient` fijada en [build-images.sh](../../build-images.sh). La imagen ejecuta
ddclient 4.0.0 como el usuario `abc`, en modo demonio, con `/config/ddclient.conf` y la caché
`/run/ddclient-cache/ddclient.cache`. ddclient escribe en el journal con el nombre de la
instancia como etiqueta.

El módulo nunca edita `ddclient.conf` a mano. Las acciones escriben el estado del módulo, y
`bin/write-ddclient-conf` genera a partir de él la configuración cada vez que arranca el
contenedor.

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

El pod no abre ningún puerto. Todas las conexiones salen del contenedor.

## Estado del módulo

| Archivo | Contenido | En la copia de seguridad |
| --- | --- | --- |
| `environment` | Ajustes globales: `DDCLIENT_DAEMON`, `DDCLIENT_IP_SOURCE`, `DDCLIENT_WEBV4`, `DDCLIENT_WEBV6`, `DDCLIENT_STATICV4`, `DDCLIENT_STATICV6` | sí |
| `hosts.json` | Los hosts, sin secretos: `id`, `host`, `protocol`, `server`, `login`, `root_domain`, `ipv6`, `added` | sí |
| `password.env` | Una línea por secreto y host: `DDCLIENT_PASSWORD_<ID>`, `DDCLIENT_APIKEY_<ID>`, `DDCLIENT_SECRETAPIKEY_<ID>`. Modo 600 | sí |
| `config/ddclient.conf` | Configuración generada, copiada en el contenedor | no, se genera de nuevo |
| volumen `cache` | caché de ddclient, el estado de cada host | no |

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

Los secretos nunca pasan por `agent.set_env()`, que los guardaría en Redis. `password.env` llega
al contenedor con `--env-file`, y la configuración hace referencia a cada secreto con
`password_env=`, `apikey_env=` o `secretapikey_env=`. Así, un secreto puede contener cualquier
carácter.

[pypkg/ddclient_protocols.py](../../imageroot/pypkg/ddclient_protocols.py) contiene el código
compartido: lectura y escritura del estado, validación, la migración desde 1.x y el analizador
de la caché. Las acciones de hosts toman `hosts.lock` con `flock`, ya que NS8 ejecuta las tareas
de un módulo en paralelo y ganaría la última que escribiera.

## Protocolos

[etc/protocols.json](../../imageroot/etc/protocols.json) enumera los protocolos que el módulo puede
configurar, con el servidor predeterminado y las variables de cada uno, tomados de la tabla
`%protocols` de ddclient 4.0.0. La interfaz construye el formulario de host a partir de él, y
`write-ddclient-conf` escribe solo las variables que usa un protocolo. Para ofrecer un protocolo
nuevo, añádalo ahí y compruebe sus variables en `ddclient.in`.

Una entrada de host se omite, con una línea en el journal, cuando `host_error()` encuentra un
problema: un protocolo desconocido, un campo obligatorio vacío, un `#` o un salto de línea en un
campo escrito en claro, o un dominio raíz que no coincide. Las demás entradas se escriben
igualmente. `get-configuration` devuelve la misma comprobación como `entry_error`.

## Generación de la configuración

`write-ddclient-conf` se ejecuta en `ExecStartPre` de `ddclient-app.service`. Escribe:

- las líneas globales: `daemon=`, después `usev4=webv4, webv4=<url>` para el origen web o
  `usev4=ipv4, ipv4=<address>` para el estático;
- una entrada por cada host válido, con su protocolo, servidor, login y referencias a los
  secretos. Un host con `ipv6` añade `usev6=webv6, webv6=<url>` o `usev6=ipv6, ipv6=<address>`
  a su propia entrada.

`ExecStartPost` copia el archivo en el contenedor. Cada acción de hosts termina con
`80restart`, que ejecuta `systemctl --user try-restart` en las unidades: se genera la nueva
configuración y ddclient vuelve a comprobar los hosts.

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

## Caché de estado

El volumen de caché conserva la caché de ddclient entre reinicios, de modo que un reinicio no
vuelve a enviar todos los hosts, y el estado sobrevive. ddclient mantiene una línea por nombre
de host con `ipv4`, `mtime` (último éxito), `atime` (último intento) y `status-ipv4`. Un intento
fallido elimina `status-ipv4` y deja `atime` más reciente que `mtime`: `host_status()` lo
notifica como `failed`.

`get-configuration` lee la caché del volumen con `podman unshare`, no del contenedor, así el
estado se muestra mientras el contenedor se reinicia. Una línea de caché anterior a la hora
`added` de una entrada pertenece a un host eliminado o renombrado antes, y se ignora.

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

Un host que `host_error()` rechaza muestra **No actualizado**, diga lo que diga su línea de
caché, ya que no está en la configuración.

## Actualización forzada

`update-hosts` ejecuta una pasada de ddclient dentro del contenedor, como `abc`, sobre la misma
caché que el demonio. Dos comportamientos de ddclient determinan su forma:

- `--daemon=0` sigue repitiéndose cada 60 segundos, así que la pasada usa una copia de la
  configuración sin la línea `daemon=`. La copia se lee del estado del módulo a través de stdin:
  justo después de un reinicio, `/config/ddclient.conf` todavía pertenece a root hasta que la
  inicialización de la imagen lo corrige.
- Una pasada con `--host` reescribe la caché solo con esos hosts. La pasada siempre abarca todos
  los hosts.

`--timeout=20` limita cada petición a un proveedor. `update.lock` impide que dos pasadas
escriban la caché al mismo tiempo.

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

## Instalación, actualización, restauración

- `create-module` escribe una lista de hosts y un archivo de secretos vacíos. No define ningún
  valor predeterminado en `environment`: `clone-module` copia solo las variables que le faltan a
  la instancia nueva, así que un valor predeterminado sustituiría los ajustes del origen en un
  traslado.
- `update-module.d/10porkbun_keys` repara las configuraciones de porkbun de 1.1.x.
  `15multi_host` define los valores globales predeterminados que faltan y traslada un host único
  de 1.x a `hosts.json` con `migrate_if_needed()`, y después elimina las variables antiguas.
  `20restart` reinicia los servicios.
- `restore-module/06copyenv` copia los ajustes globales de la copia de seguridad,
  `20migrate_hosts` migra una copia de 1.2.x de la misma forma, y `50configure-module` aplica
  los ajustes.
- `clone-module/50configure-module` llama a `configure-module` con los ajustes copiados.

`migrate_if_needed()` decide a partir de los datos, no de la presencia de `hosts.json`, y
escribe los secretos nuevos antes de eliminar los antiguos, así una actualización interrumpida
puede ejecutarse de nuevo.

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

## Interfaz

La interfaz de [ui/](../../ui/) es Vue 2 con ns8-ui-lib. Sus páginas son Estado, Hosts,
Configuraciones y Acerca de. [hostState.js](../../ui/src/hostState.js) asigna un color al estado de
un host, y lo comparten Hosts y Estado para que ambas coincidan en qué hosts tienen error. Las
cadenas están en `ui/public/i18n/<lang>/translation.json`.

## Pruebas

El conjunto de pruebas de [tests/](../../tests/) usa Robot Framework. Las palabras clave y las
variables compartidas están en `ddclient.resource`, y cada archivo numerado cubre un tema:
instalación, generación de la configuración, hooks de actualización, hosts, copia de seguridad y
restauración, capturas de pantalla de la interfaz, peticiones a los proveedores y
desinstalación.

El ejecutor está en `ns8-github-actions`, compartido por todos los módulos. Instálelo una vez:

```sh
curl -o /tmp/run-ns8-tests https://raw.githubusercontent.com/NethServer/ns8-github-actions/v1/scripts/test-module.sh
install -m 0755 -Z /tmp/run-ns8-tests ~/.local/bin
```

Después, desde este directorio:

```sh
run-ns8-tests <NODE_ADDR> ghcr.io/stephdl/ddclient:latest
run-ns8-tests <NODE_ADDR> ghcr.io/stephdl/ddclient:latest -v SCENARIO:update
```

La segunda línea ejecuta el escenario de actualización: instala primero la versión de la forja
de stephdl. Añada `RUN_UI_TESTS=true` delante para ejecutar también los casos con la etiqueta
`ui`, que capturan las páginas del módulo en `tests/outputs/browser/screenshot/`.

## Depuración

`runagent -m ddclient1` abre un shell con el entorno del módulo, en el directorio de estado:

```sh
runagent -m ddclient1 cat config/ddclient.conf
runagent -m ddclient1 podman exec ddclient-app cat /config/ddclient.conf
```

Para ver lo que ddclient envía a un proveedor, ejecute una pasada a mano. `-debug` muestra los
secretos, así que no comparta la salida:

```sh
runagent -m ddclient1 podman exec ddclient-app sh -c 'sed /^daemon=/d /config/ddclient.conf > /tmp/t.conf && chmod 600 /tmp/t.conf && ddclient -foreground -force -verbose -debug -file /tmp/t.conf -cache /tmp/t.cache; rm -f /tmp/t.conf /tmp/t.cache'
```
