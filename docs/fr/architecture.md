# Architecture

[English](../architecture.md) · **Français** · [Español](../es/architecture.md) · [Italiano](../it/architecture.md) · [Deutsch](../de/architecture.md)

Cette page s'adresse aux développeurs qui modifient le module. Pour l'utilisation
quotidienne, voir le [guide de l'administrateur](admin-guide.md) et le
[guide de l'API](api.md).

## Vue d'ensemble

Le module est rootless. Son pod `ddclient.service` contient un seul conteneur,
`ddclient-app`, issu de l'image `linuxserver/ddclient` épinglée dans
[build-images.sh](../../build-images.sh). L'image exécute ddclient 4.0.0 avec l'utilisateur
`abc`, en mode démon, avec `/config/ddclient.conf` et le cache
`/run/ddclient-cache/ddclient.cache`. ddclient écrit dans le journal avec le nom de
l'instance comme étiquette.

Le module ne modifie jamais `ddclient.conf` à la main. Les actions écrivent l'état du module,
et `bin/write-ddclient-conf` génère la configuration à partir de cet état à chaque démarrage
du conteneur.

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

Le pod n'ouvre aucun port. Toutes les connexions partent du conteneur.

## État du module

| Fichier | Contenu | Dans la sauvegarde |
| --- | --- | --- |
| `environment` | Paramètres globaux : `DDCLIENT_DAEMON`, `DDCLIENT_IP_SOURCE`, `DDCLIENT_WEBV4`, `DDCLIENT_WEBV6`, `DDCLIENT_STATICV4`, `DDCLIENT_STATICV6` | oui |
| `hosts.json` | Les hôtes, sans les secrets : `id`, `host`, `protocol`, `server`, `login`, `root_domain`, `ipv6`, `added` | oui |
| `password.env` | Une ligne par secret et par hôte : `DDCLIENT_PASSWORD_<ID>`, `DDCLIENT_APIKEY_<ID>`, `DDCLIENT_SECRETAPIKEY_<ID>`. Mode 600 | oui |
| `config/ddclient.conf` | Configuration générée, copiée dans le conteneur | non, générée à nouveau |
| volume `cache` | cache de ddclient, l'état de chaque hôte | non |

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

Les secrets ne passent jamais par `agent.set_env()`, qui les stockerait dans Redis.
`password.env` parvient au conteneur avec `--env-file`, et la configuration désigne chaque
secret avec `password_env=`, `apikey_env=` ou `secretapikey_env=`. Un secret peut ainsi
contenir n'importe quel caractère.

[pypkg/ddclient_protocols.py](../../imageroot/pypkg/ddclient_protocols.py) contient le code
commun : lecture et écriture de l'état, validation, migration depuis la 1.x et analyse du
cache. Les actions sur les hôtes prennent `hosts.lock` avec `flock`, car NS8 exécute les
tâches d'un module en parallèle et le dernier à écrire gagnerait.

## Protocoles

[etc/protocols.json](../../imageroot/etc/protocols.json) liste les protocoles que le module peut
configurer, avec le serveur par défaut et les variables de chacun, tirés de la table
`%protocols` de ddclient 4.0.0. L'interface construit le formulaire d'hôte à partir de ce
fichier, et `write-ddclient-conf` n'écrit que les variables utilisées par un protocole. Pour
proposer un nouveau protocole, ajoutez-le là et vérifiez ses variables dans `ddclient.in`.

Une entrée d'hôte est ignorée, avec une ligne dans le journal, quand `host_error()` trouve un
problème : un protocole inconnu, un champ obligatoire vide, un `#` ou un saut de ligne dans un
champ écrit en clair, ou un domaine racine qui ne correspond pas. Les autres entrées sont tout
de même écrites. `get-configuration` renvoie le résultat de la même vérification dans
`entry_error`.

## Génération de la configuration

`write-ddclient-conf` s'exécute dans `ExecStartPre` de `ddclient-app.service`. Il écrit :

- les lignes globales : `daemon=`, puis `usev4=webv4, webv4=<url>` pour la source web ou
  `usev4=ipv4, ipv4=<address>` pour la source fixe ;
- une entrée par hôte valide, avec son protocole, son serveur, son identifiant et les
  références des secrets. Un hôte avec `ipv6` ajoute à sa propre entrée
  `usev6=webv6, webv6=<url>` ou `usev6=ipv6, ipv6=<address>`.

`ExecStartPost` copie le fichier dans le conteneur. Chaque action sur un hôte se termine par
`80restart`, qui exécute `systemctl --user try-restart` sur les unités : la nouvelle
configuration est générée et ddclient vérifie à nouveau les hôtes.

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

## Cache d'état

Le volume de cache conserve le cache de ddclient entre les redémarrages. Un redémarrage ne
renvoie donc pas tous les hôtes, et l'état est conservé. ddclient garde une ligne par nom
d'hôte avec `ipv4`, `mtime` (dernière réussite), `atime` (dernière tentative) et
`status-ipv4`. Une tentative en échec retire `status-ipv4` et laisse `atime` plus récent que
`mtime` : `host_status()` le signale comme `failed`.

`get-configuration` lit le cache dans le volume avec `podman unshare`, pas depuis le
conteneur. L'état s'affiche donc pendant le redémarrage du conteneur. Une ligne du cache plus
ancienne que l'heure `added` d'une entrée appartient à un hôte supprimé ou renommé auparavant,
et elle est ignorée.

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

Un hôte que `host_error()` rejette affiche **Non mis à jour** quelle que soit sa ligne de
cache, puisqu'il n'est pas dans la configuration.

## Mise à jour forcée

`update-hosts` exécute une passe de ddclient dans le conteneur, avec l'utilisateur `abc`, sur le même cache
que le démon. Deux comportements de ddclient la déterminent :

- `--daemon=0` boucle quand même toutes les 60 secondes. La passe utilise donc une copie de la
  configuration sans la ligne `daemon=`. La copie est lue depuis l'état du module par
  l'entrée standard : juste après un redémarrage, `/config/ddclient.conf` appartient encore à
  root jusqu'à ce que l'initialisation de l'image le corrige.
- Une passe avec `--host` réécrit le cache avec ces seuls hôtes. La passe couvre toujours
  tous les hôtes.

`--timeout=20` limite chaque requête à un fournisseur. `update.lock` empêche deux passes
d'écrire le cache en même temps.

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

## Installation, mise à jour, restauration

- `create-module` écrit une liste d'hôtes et un fichier de secrets vides. Il ne définit aucune
  valeur par défaut dans `environment` : `clone-module` ne copie que les variables qui
  manquent à la nouvelle instance. Une valeur par défaut écraserait donc les paramètres de la
  source lors d'un déplacement.
- `update-module.d/10porkbun_keys` répare les configurations porkbun de la 1.1.x.
  `15multi_host` définit les valeurs globales par défaut manquantes et déplace un hôte unique
  de la 1.x dans `hosts.json` avec `migrate_if_needed()`, puis supprime les anciennes
  variables. `20restart` redémarre les services.
- `restore-module/06copyenv` copie les paramètres globaux depuis la sauvegarde,
  `20migrate_hosts` migre de la même façon une sauvegarde 1.2.x, et `50configure-module`
  applique les paramètres.
- `clone-module/50configure-module` appelle `configure-module` avec les paramètres copiés.

`migrate_if_needed()` décide à partir des données, pas de la présence de `hosts.json`, et
écrit les nouveaux secrets avant de supprimer les anciens. Une mise à jour interrompue peut
donc être relancée.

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

## Interface

L'interface dans [ui/](../../ui/) est en Vue 2 avec ns8-ui-lib. Ses pages sont Statut, Hôtes,
Paramètres et À propos. [hostState.js](../../ui/src/hostState.js) associe une couleur à l'état
d'un hôte, et il est partagé par les pages Hôtes et Statut pour qu'elles désignent les mêmes
hôtes en erreur. Les textes sont dans `ui/public/i18n/<lang>/translation.json`.

## Tests

La suite de [tests/](../../tests/) utilise Robot Framework. Les mots-clés et les variables
communs sont dans `ddclient.resource`, et chaque fichier numéroté couvre un sujet :
installation, génération de la configuration, scripts de mise à jour, hôtes, sauvegarde et
restauration, captures d'écran de l'interface, requêtes aux fournisseurs, désinstallation.

Le lanceur se trouve dans `ns8-github-actions`, partagé par tous les modules. Installez-le une
fois :

```sh
curl -o /tmp/run-ns8-tests https://raw.githubusercontent.com/NethServer/ns8-github-actions/v1/scripts/test-module.sh
install -m 0755 -Z /tmp/run-ns8-tests ~/.local/bin
```

Ensuite, depuis ce répertoire :

```sh
run-ns8-tests <NODE_ADDR> ghcr.io/stephdl/ddclient:latest
run-ns8-tests <NODE_ADDR> ghcr.io/stephdl/ddclient:latest -v SCENARIO:update
```

La seconde ligne exécute le scénario de mise à jour : il installe d'abord la version publiée
par la forge stephdl. Ajoutez `RUN_UI_TESTS=true` devant pour exécuter aussi les cas étiquetés
`ui`, qui capturent les pages du module dans `tests/outputs/browser/screenshot/`.

## Débogage

`runagent -m ddclient1` ouvre un shell avec l'environnement du module, dans le répertoire
d'état :

```sh
runagent -m ddclient1 cat config/ddclient.conf
runagent -m ddclient1 podman exec ddclient-app cat /config/ddclient.conf
```

Pour voir ce que ddclient envoie à un fournisseur, lancez une passe à la main. `-debug`
affiche les secrets. Ne partagez donc pas la sortie :

```sh
runagent -m ddclient1 podman exec ddclient-app sh -c 'sed /^daemon=/d /config/ddclient.conf > /tmp/t.conf && chmod 600 /tmp/t.conf && ddclient -foreground -force -verbose -debug -file /tmp/t.conf -cache /tmp/t.cache; rm -f /tmp/t.conf /tmp/t.cache'
```
