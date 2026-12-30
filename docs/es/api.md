# Guía de la API

[English](../api.md) · [Français](../fr/api.md) · **Español** · [Italiano](../it/api.md) · [Deutsch](../de/api.md)

Esta guía es para los scripts y la automatización que controlan el módulo con `api-cli` en el
nodo líder. Los ejemplos usan la instancia `ddclient1`. Cada acción valida su entrada contra el
`validate-input.json` situado junto a ella en [imageroot/actions/](../../imageroot/actions/).

## Ajustes globales

`configure-module` define lo que comparten todos los hosts. Sustituye el conjunto completo: un
campo omitido vuelve a su valor predeterminado.

| Campo | Significado |
| --- | --- |
| `ddclient_daemon` | Segundos entre dos comprobaciones de la dirección pública, como `"300"`. Obligatorio |
| `ddclient_ip_source` | `web` consulta un servicio web, `static` usa las direcciones de abajo. Valor predeterminado `web` |
| `ddclient_webv4`, `ddclient_webv6` | Servicios web para el origen `web`. Vacío selecciona `api.ipify.org` y `api6.ipify.org` |
| `ddclient_staticv4`, `ddclient_staticv6` | Direcciones para el origen `static`. Con él, la dirección IPv4 es obligatoria |

```sh
api-cli run module/ddclient1/configure-module --data '{"ddclient_daemon": "300", "ddclient_ip_source": "web"}'
api-cli run module/ddclient1/configure-module --data '{"ddclient_daemon": "600", "ddclient_ip_source": "static", "ddclient_staticv4": "203.0.113.10"}'
```

## Hosts

`add-host` añade un host y devuelve su `id`, ocho caracteres hexadecimales:

| Campo | Significado |
| --- | --- |
| `host` | Nombre de host completo que se actualiza. Obligatorio, único en la instancia, sin distinguir mayúsculas y minúsculas |
| `protocol` | Una clave de [protocols.json](../../imageroot/etc/protocols.json). Obligatorio |
| `server` | API del proveedor. Vacío selecciona la predeterminada del protocolo |
| `login` | Login, para los protocolos que lo usan |
| `password` | Contraseña o token, para los protocolos que lo usan |
| `apikey`, `secretapikey` | Claves API, para `porkbun` |
| `root_domain` | Dominio raíz de `host`, para `porkbun`. Opcional |
| `ipv6` | Publicar también la dirección IPv6. Valor predeterminado `false` |

```sh
api-cli run module/ddclient1/add-host --data '{"host": "home.example.org", "protocol": "dyndns2", "server": "api.dynu.com", "login": "alice", "password": "secret", "ipv6": false}'
{"id": "a1b2c3d4"}
```

```sh
api-cli run module/ddclient1/add-host --data '{"host": "home.example.com", "protocol": "porkbun", "apikey": "pk1_XXXX", "secretapikey": "sk1_XXXX", "root_domain": "example.com"}'
```

`alter-host` recibe el `id`, `host` y `protocol`, además de cualquier otro campo que se quiera
cambiar. Un campo omitido conserva su valor guardado. Un secreto vacío o ausente conserva el
guardado, salvo que cambie el protocolo: entonces se borran todos los secretos guardados.

```sh
api-cli run module/ddclient1/alter-host --data '{"id": "a1b2c3d4", "host": "home.example.org", "protocol": "dyndns2", "login": "bob"}'
```

`remove-host` solo recibe el `id`, y borra también los secretos del host:

```sh
api-cli run module/ddclient1/remove-host --data '{"id": "a1b2c3d4"}'
```

Las tres acciones reinician ddclient cuando tienen éxito. Una petición rechazada falla con
`validation-failed` y una lista de errores, cada uno con `field`, `parameter`, `value` y
`error`:

| `error` | Causa |
| --- | --- |
| `host_exists` | Otro host tiene este nombre |
| `host_not_found` | No hay ningún host con este `id` |
| `entry_required` | Un campo que el protocolo necesita está vacío |
| `entry_invalid` | Un login o un dominio raíz contiene `#` o un salto de línea |
| `entry_root_domain` | `host` no termina con `root_domain` |
| `entry_unsupported_protocol` | El protocolo no se ofrece |

`configure-module` rechaza el origen `static` sin `ddclient_staticv4`, con el error `required`
en ese campo.

## Forzar una actualización

`update-hosts` no recibe ninguna entrada. Envía ahora la dirección actual de todos los hosts, en
una sola pasada de ddclient, y después devuelve el estado de cada host. Espera hasta 20 segundos
a cada proveedor y 300 segundos en total. La salida de ddclient va al registro de la tarea.

```sh
api-cli run module/ddclient1/update-hosts --data '{}'
{"hosts": [{"id": "a1b2c3d4", "host": "home.example.org", "status": {"state": "good", ...}}]}
```

La acción tiene éxito incluso cuando un proveedor rechaza una actualización: lea `state` para
cada host.

## Leer la configuración

`get-configuration` devuelve los ajustes globales y los hosts. No llama a ningún servicio
externo.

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

Los secretos nunca se devuelven. `stored_secrets` enumera los que tienen un valor.

`entry_error` es `null`, o indica por qué el host no se escribe en la configuración de
ddclient, por ejemplo `{"error": "required", "field": "password"}`. Los demás hosts se siguen
actualizando.

`status` procede de la caché de ddclient:

- `state`: la respuesta al último intento IPv4, como `good`, `nochg` o `badauth`. `failed`
  cuando el intento falló sin respuesta, `unknown` cuando ddclient no dejó ningún estado.
- `state_ipv6`: lo mismo para IPv6, vacío cuando el host no la publica.
- `ipv4`, `ipv6`, `mtime`: las direcciones y la hora Unix de la última actualización correcta.
  `mtime` es `0` si ninguna actualización ha tenido nunca éxito.
- `atime`: hora Unix del último intento.

`status` es `null` hasta que ddclient prueba el host, por ejemplo justo después de `add-host` o
de un cambio de nombre, y cuando no se puede leer la caché.
