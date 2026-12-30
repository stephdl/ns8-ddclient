# Guía del administrador

[English](../admin-guide.md) · [Français](../fr/admin-guide.md) · **Español** · [Italiano](../it/admin-guide.md) · [Deutsch](../de/admin-guide.md)

Esta guía es para el administrador de NS8 que configura el DNS dinámico desde cluster-admin.
Para hacer las mismas tareas desde la línea de comandos, véase la [Guía de la API](api.md).

## Instalación

Instale ddclient desde el Centro de Software, o en el nodo líder:

```sh
add-module ghcr.io/stephdl/ddclient:latest 1
```

El módulo no abre ningún puerto y no necesita un nombre de dominio propio. Solo hace peticiones
HTTPS salientes: una para averiguar la dirección pública y una a cada proveedor cuando la
dirección cambia.

## Ajustes

La página Configuraciones contiene lo que comparten todos los hosts.

- **Intervalo de renovación**: con qué frecuencia ddclient comprueba la dirección pública, de 5
  minutos a 1 hora. No llama a los proveedores con esa frecuencia: solo envía una actualización
  cuando la dirección ha cambiado.
- **Detectar la IP pública con un servicio web**: ddclient pregunta a `api.ipify.org` por IPv4
  y a `api6.ipify.org` por IPv6. Puede indicar otros servicios que respondan con la dirección
  sola. Un campo vacío vuelve al valor predeterminado.
- **Usar una dirección IP estática**: ddclient publica la dirección que usted indica. La
  dirección IPv4 es obligatoria, y la IPv6 la usan solo los hosts que publican IPv6. Elija esta
  opción cuando el servidor está detrás de un router con una dirección pública fija, o para
  apuntar nombres a otra máquina.

## Añadir un host

En la página Hosts, pulse **Añadir host**.

- **Nombre de dominio dinámico (FQDN)**: el nombre dinámico completo que se va a actualizar, como `home.example.org`. Un
  nombre solo se puede usar una vez por instancia.
- **Protocolo ddclient**: el que habla el proveedor. El formulario muestra entonces solo los
  campos que usa ese protocolo.
- **FQDN del servidor proveedor**: la API del proveedor. Déjelo vacío para usar el predeterminado del protocolo.
- **Login ddclient**, **Contraseña ddclient**, **Clave API**, **Clave API secreta**: las credenciales. Algunos
  proveedores llaman a la contraseña token o clave de actualización.
- **Dominio raíz**: solo para Porkbun, véase más abajo.
- **Habilitar actualización automática IPv6**: publicar también la dirección IPv6 del servidor.

Guarde y después pulse **Actualizar ahora** para enviar la dirección de inmediato. La columna
Estado indica si el proveedor ha aceptado las credenciales.

| Protocolo | Servidor predeterminado | Campos |
| --- | --- | --- |
| `changeip` | `nic.changeip.com` | login, contraseña |
| `dslreports1` | `www.dslreports.com` | login, contraseña |
| `duckdns` | `www.duckdns.org` | contraseña (el token) |
| `dyndns1`, `dyndns2` | `members.dyndns.org` | login, contraseña |
| `easydns` | `api.cp.easydns.com` | login, contraseña |
| `namecheap` | `dynamicdns.park-your-domain.com` | login, contraseña |
| `porkbun` | `api.porkbun.com` | clave API, clave API secreta, dominio raíz (opcional) |
| `zoneedit1` | `dynamic.zoneedit.com` | login, contraseña |

Muchos proveedores hablan `dyndns2` con su propio servidor. Dynu, por ejemplo: protocolo
`dyndns2`, servidor `api.dynu.com`, el nombre de la cuenta como login, y la contraseña de la
cuenta o una contraseña de actualización de IP como contraseña.

Para Porkbun, cree primero las claves API y active el acceso por API en el dominio, véase
[Getting started with the Porkbun API](https://kb.porkbun.com/article/190-getting-started-with-the-porkbun-api).
Rellene el dominio raíz cuando el host no está directamente bajo él, como `home.example.org` en
`example.org`. Cuando el host tiene un solo punto, como `example.org`, y el dominio raíz está
vacío, se usa el propio host.

## Editar o eliminar un host

Use el menú al final de la fila. Cuando edita un host, los campos secretos están vacíos:
déjelos vacíos para conservar los valores guardados. Si cambia el protocolo, los secretos
guardados se borran, ya que una contraseña de un proveedor no debe enviarse a otro. Introduzca
los nuevos.

Cada cambio reinicia ddclient, que vuelve a comprobar los hosts.

## Leer el estado

La página Hosts muestra, para cada host, la última dirección publicada, la hora de la última
actualización correcta y el estado del último intento:

- **Actualizado**: el proveedor ha aceptado una dirección nueva.
- **Al día**: el proveedor ya tenía esta dirección.
- **Error**: el último intento ha fallado. La dirección y la hora mostradas son las del último
  éxito.
- **Aún no comprobado**: ddclient todavía no ha probado este host, por ejemplo justo después de
  añadirlo.
- **Desconocido**: ddclient lo ha intentado, pero no ha dejado un estado claro.
- **No actualizado**: el host no se escribe en la configuración de ddclient. La descripción
  emergente de la etiqueta indica por qué, por ejemplo un campo obligatorio vacío. Edite el host
  para corregirlo. Los demás hosts se siguen actualizando.

Otros estados vienen directamente del proveedor, como `badauth` para credenciales erróneas. La
página Estado cuenta los hosts y los que tienen error.

**Actualizar ahora** envía la dirección actual de todos los hosts, aunque no haya cambiado.
Espera hasta 20 segundos a cada proveedor. Úselo después de cambiar las credenciales, o para
comprobar que un proveedor funciona.

## Actualizar desde 1.x

Desde 1.2.x, la actualización traslada el host único a la lista de hosts, con su
contraseña. El intervalo se conserva, y la dirección sigue procediendo de `api.ipify.org`. Una
copia de seguridad hecha con 1.2.x se traslada de la misma forma al restaurarla.

Al actualizar desde 1.1.x, los protocolos con login y contraseña no requieren ninguna acción.
Algunos casos cambian:

- `porkbun` no podía funcionar antes. La actualización traslada las claves escritas en los
  antiguos campos de login y contraseña a los campos de claves API, cuando empiezan por `pk1_` y
  `sk1_`, y borra el servidor `porkbun.com`, que ddclient 4 rechaza. En caso contrario, el host
  muestra **No actualizado** y pide las claves API.
- `googledomains`, `dnspark` y `nsupdate` se conservan, pero muestran **No actualizado**.
  ddclient 4 eliminó los dos primeros, y en su lugar enviaría sus credenciales a
  `members.dyndns.org`. Elija otro protocolo y guarde.
- Antes, una contraseña con un espacio rompía toda la entrada. Ahora se pasa entera, sin que
  haga falta ninguna acción.
- Una copia de seguridad hecha con 1.1.x no se puede restaurar: la restauración vuelve a
  instalar 1.1.x, que envía un ajuste con un tipo erróneo. Haga una nueva copia de seguridad
  después de la actualización.

## Copia de seguridad, restauración y traslado

La copia de seguridad del clúster conserva los hosts, los secretos y los ajustes. Restaurarla, o
trasladar la instancia a otro nodo, da los mismos hosts con las mismas credenciales. La caché de
estado no se guarda: la columna Estado se vuelve a rellenar después de la siguiente
actualización.

La copia de seguridad contiene las contraseñas y las claves API de los proveedores. Cualquiera
que tenga la contraseña de la copia de seguridad del clúster puede leerlas.

## Desinstalación

Elimine la instancia desde el Centro de Software, o:

```sh
remove-module --no-preserve ddclient1
```

Los registros DNS permanecen en el proveedor con la última dirección enviada.

## Resolución de problemas

ddclient escribe en el registro del módulo, con el nombre de la instancia. Cada intento registra
una línea `SUCCESS` o `FAILED`:

```sh
journalctl -t ddclient1 | grep -E "SUCCESS|FAILED"
```

Un host que falta en la configuración se registra con el motivo:

```sh
journalctl -t ddclient1 | grep "is not updated"
```

**Actualizar ahora** también escribe toda la salida de ddclient en el registro de la tarea, que
puede abrir desde la notificación.

- `badauth`: login, contraseña o clave erróneos. Algunos proveedores quieren una contraseña de
  actualización, no la contraseña de la cuenta.
- `nohost`: el proveedor no conoce este host en su cuenta.
- Un tiempo de espera agotado: el servidor es erróneo o no responde. Compruebe el servidor, o
  déjelo vacío para usar el predeterminado del protocolo.
- No se actualiza ningún host y el registro dice que ddclient no puede determinar la dirección:
  el servidor no puede llegar al servicio web. Compruebe la conexión saliente, o cambie a una
  dirección estática.
