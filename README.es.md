# ns8-ddclient

[English](README.md) · [Français](README.fr.md) · **Español** · [Italiano](README.it.md) · [Deutsch](README.de.md)

Un módulo de [ddclient](https://ddclient.net) para [NethServer 8](https://github.com/NethServer/ns8-core).
Mantiene los nombres DNS dinámicos apuntando a la dirección pública de su servidor, cuando su
proveedor le asigna una dirección que cambia. Una instancia actualiza cualquier número de
nombres de host, cada uno con su propio proveedor DNS y sus credenciales.

El módulo añade lo que le falta a un ddclient por sí solo: una tabla de hosts gestionada desde
la interfaz, el estado real de cada host leído de ddclient, un botón para enviar la
actualización ahora y secretos que no aparecen en el archivo de configuración.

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

ddclient pregunta a un servicio web cuál es la dirección pública, o usa una dirección estática
que usted indica. Envía la dirección a cada proveedor solo cuando cambia. No se abre ningún
puerto de entrada y no se crea ninguna ruta de Traefik.

## Documentación

- [Guía del administrador](docs/es/admin-guide.md): configurar el módulo desde la interfaz, añadir
  hosts, leer su estado, actualizar desde 1.x, copia de seguridad y restauración, resolución de
  problemas.
- [Guía de la API](docs/es/api.md): controlar el módulo con `api-cli`, para scripts y
  automatización. Cada acción con sus entradas y salidas.
- [Arquitectura](docs/es/architecture.md): estado del módulo, cómo se genera la configuración de
  ddclient, secretos, la caché de estado, hooks de actualización, pruebas.

## Inicio rápido

```sh
add-module ghcr.io/stephdl/ddclient:latest 1
```

La salida del comando devuelve el nombre de la instancia, por ejemplo `ddclient1`. Abra su
página Hosts y pulse **Añadir host**, o bien:

```sh
api-cli run module/ddclient1/add-host --data '{"host": "home.example.org", "protocol": "dyndns2", "server": "api.dynu.com", "login": "alice", "password": "secret"}'
```

Después, pulse **Actualizar ahora**, o ejecute `update-hosts`, para enviar la dirección de
inmediato y comprobar las credenciales. La columna Estado indica si el proveedor la ha
aceptado. Véase [Añadir un host](docs/es/admin-guide.md#añadir-un-host).

## Limitaciones conocidas

- La dirección pública procede de un servicio web o de un valor estático. No se ofrece leerla de
  una interfaz de red: el contenedor ve su propia red, no la del nodo.
- El origen de la dirección es común a todos los hosts. Cada host solo elige si publica también
  la dirección IPv6.
- No se ofrece `nsupdate`: necesita un archivo de clave TSIG dentro del contenedor.
  `googledomains` y `dnspark` se eliminaron de ddclient 4.
- Un login o un dominio raíz no puede contener `#` ni un salto de línea. ddclient lee todo lo
  que sigue a `#` como un comentario, incluso entre comillas. Las contraseñas y las claves API
  sí pueden contenerlos, ya que nunca van en el archivo de configuración.
- **Actualizar ahora** envía todos los hosts en una sola pasada, no un host por separado:
  ddclient olvida el estado de los hosts que quedan fuera de una pasada.
- La caché de estado no está en la copia de seguridad. Después de una restauración, la columna
  Estado permanece vacía hasta la siguiente actualización.
- Una copia de seguridad hecha con 1.1.x no se puede restaurar. Haga una nueva copia de
  seguridad después de la actualización.

## Pruebas

Las pruebas unitarias de [tests/unit/](tests/unit/) comprueban las reglas de los hosts, el
traslado de una antigua configuración de un solo host, el estado de un host y el
`ddclient.conf` generado, sin ningún secreto en él, en pocos segundos. Solo necesitan podman, y
la CI las ejecuta antes de cada construcción de la imagen:

```sh
tests/unit/run.sh
```

Las pruebas de Robot Framework de [tests/](tests/) se ejecutan en la CI en un nodo NS8 nuevo,
un archivo por tema. Instalan el módulo, configuran los ajustes globales, añaden, cambian y
eliminan hosts, y comprueban la configuración generada, el archivo de secretos, los errores de
validación, la actualización forzada y el estado después de un reinicio. Una copia de seguridad
se restaura en el mismo lugar y debe conservar los hosts, los secretos y los ajustes. Después,
eliminan el módulo.

Ninguna prueba llama a un proveedor real. Los casos que ejecutan ddclient ponen como servidor
`ddns.example.invalid`, que nunca se resuelve, y comprueban la petición que construye
ddclient: URL, login, contraseña y claves API.

La CI ejecuta el conjunto dos veces. El escenario de instalación parte de la imagen que se está
probando. El escenario de actualización instala la versión publicada en la forja de stephdl,
configura con ella un solo host, la actualiza a la imagen que se está probando y comprueba que
el host se traslada a la lista de hosts con su contraseña, antes de ejecutar el resto del
conjunto.

Para ejecutar el conjunto en su propio nodo, véase [Pruebas](docs/es/architecture.md#pruebas).

## Traducciones

La interfaz está traducida al inglés, francés, italiano, alemán, español, portugués, portugués
de Brasil, euskera y árabe, en `ui/public/i18n/<lang>/translation.json`. Este README y las
páginas de `docs/` están traducidos al francés, español, italiano y alemán, en
`README.<lang>.md` y `docs/<lang>/`.
