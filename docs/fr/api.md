# Guide de l'API

[English](../api.md) · **Français** · [Español](../es/api.md) · [Italiano](../it/api.md) · [Deutsch](../de/api.md)

Ce guide concerne les scripts et l'automatisation qui pilotent le module avec `api-cli`
sur le nœud leader. Les exemples utilisent l'instance `ddclient1`. Chaque action valide son
entrée avec le fichier `validate-input.json` placé à côté d'elle dans
[imageroot/actions/](../../imageroot/actions/).

## Paramètres globaux

`configure-module` définit ce que tous les hôtes partagent. Elle remplace l'ensemble : un champ
omis revient à sa valeur par défaut.

| Champ | Signification |
| --- | --- |
| `ddclient_daemon` | Secondes entre deux vérifications de l'adresse publique, comme `"300"`. Obligatoire |
| `ddclient_ip_source` | `web` interroge un service web, `static` utilise les adresses ci-dessous. Par défaut `web` |
| `ddclient_webv4`, `ddclient_webv6` | Services web pour la source `web`. Vide sélectionne `api.ipify.org` et `api6.ipify.org` |
| `ddclient_staticv4`, `ddclient_staticv6` | Adresses pour la source `static`. IPv4 est obligatoire avec elle |

```sh
api-cli run module/ddclient1/configure-module --data '{"ddclient_daemon": "300", "ddclient_ip_source": "web"}'
api-cli run module/ddclient1/configure-module --data '{"ddclient_daemon": "600", "ddclient_ip_source": "static", "ddclient_staticv4": "203.0.113.10"}'
```

## Hôtes

`add-host` ajoute un hôte et renvoie son `id`, huit caractères hexadécimaux :

| Champ | Signification |
| --- | --- |
| `host` | Nom d'hôte complet à mettre à jour. Obligatoire, unique dans l'instance, casse ignorée |
| `protocol` | Une clé de [protocols.json](../../imageroot/etc/protocols.json). Obligatoire |
| `server` | API du fournisseur. Vide sélectionne le serveur par défaut du protocole |
| `login` | Identifiant, pour les protocoles qui l'utilisent |
| `password` | Mot de passe ou token, pour les protocoles qui l'utilisent |
| `apikey`, `secretapikey` | Clés API, pour `porkbun` |
| `root_domain` | Domaine racine de `host`, pour `porkbun`. Facultatif |
| `ipv6` | Publier aussi l'adresse IPv6. Par défaut `false` |

```sh
api-cli run module/ddclient1/add-host --data '{"host": "home.example.org", "protocol": "dyndns2", "server": "api.dynu.com", "login": "alice", "password": "secret", "ipv6": false}'
{"id": "a1b2c3d4"}
```

```sh
api-cli run module/ddclient1/add-host --data '{"host": "home.example.com", "protocol": "porkbun", "apikey": "pk1_XXXX", "secretapikey": "sk1_XXXX", "root_domain": "example.com"}'
```

`alter-host` prend l'`id`, `host` et `protocol`, plus tout autre champ à modifier. Un champ
omis garde sa valeur enregistrée. Un secret vide ou absent garde celui qui est enregistré,
sauf si le protocole change : tous les secrets enregistrés sont alors effacés.

```sh
api-cli run module/ddclient1/alter-host --data '{"id": "a1b2c3d4", "host": "home.example.org", "protocol": "dyndns2", "login": "bob"}'
```

`remove-host` prend uniquement l'`id`, et supprime aussi les secrets de l'hôte :

```sh
api-cli run module/ddclient1/remove-host --data '{"id": "a1b2c3d4"}'
```

Les trois actions redémarrent ddclient quand elles réussissent. Une requête refusée échoue
avec `validation-failed` et une liste d'erreurs, chacune avec `field`, `parameter`, `value` et
`error` :

| `error` | Cause |
| --- | --- |
| `host_exists` | Un autre hôte porte ce nom |
| `host_not_found` | Aucun hôte avec cet `id` |
| `entry_required` | Un champ nécessaire au protocole est vide |
| `entry_invalid` | Un identifiant ou un domaine racine contient `#` ou un saut de ligne |
| `entry_root_domain` | `host` ne se termine pas par `root_domain` |
| `entry_unsupported_protocol` | Le protocole n'est pas proposé |

`configure-module` refuse la source `static` sans `ddclient_staticv4`, avec l'erreur
`required` sur ce champ.

## Forcer une mise à jour

`update-hosts` ne prend aucune entrée. Elle envoie immédiatement l'adresse actuelle de tous
les hôtes, en une seule passe de ddclient, puis renvoie l'état de chaque hôte. Elle attend
jusqu'à 20 secondes par fournisseur et 300 secondes au total. La sortie de ddclient va dans le
journal de la tâche.

```sh
api-cli run module/ddclient1/update-hosts --data '{}'
{"hosts": [{"id": "a1b2c3d4", "host": "home.example.org", "status": {"state": "good", ...}}]}
```

L'action réussit même quand un fournisseur refuse une mise à jour : lisez `state` pour chaque
hôte.

## Lire la configuration

`get-configuration` renvoie les paramètres globaux et les hôtes. Elle n'appelle aucun service
externe.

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

Les secrets ne sont jamais renvoyés. `stored_secrets` liste ceux qui ont une valeur.

`entry_error` vaut `null`, ou indique pourquoi l'hôte n'est pas écrit dans la configuration
de ddclient, par exemple `{"error": "required", "field": "password"}`. Les autres hôtes sont
toujours mis à jour.

`status` vient du cache de ddclient :

- `state` : la réponse à la dernière tentative IPv4, comme `good`, `nochg` ou `badauth`.
  `failed` quand la tentative a échoué sans réponse, `unknown` quand ddclient n'a laissé aucun
  état.
- `state_ipv6` : la même chose pour IPv6, vide quand l'hôte ne la publie pas.
- `ipv4`, `ipv6`, `mtime` : les adresses et l'heure Unix de la dernière mise à jour réussie.
  `mtime` vaut `0` si aucune mise à jour n'a jamais réussi.
- `atime` : heure Unix de la dernière tentative.

`status` vaut `null` tant que ddclient n'a pas essayé l'hôte, par exemple juste après
`add-host` ou un renommage, et quand le cache ne peut pas être lu.
