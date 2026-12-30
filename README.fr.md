# ns8-ddclient

[English](README.md) · **Français** · [Español](README.es.md) · [Italiano](README.it.md) · [Deutsch](README.de.md)

Un module [ddclient](https://ddclient.net) pour
[NethServer 8](https://github.com/NethServer/ns8-core).
Il garde des noms DNS dynamiques pointés vers l'adresse publique de votre serveur, quand votre
fournisseur vous donne une adresse qui change. Une instance met à jour autant de noms d'hôte
que nécessaire, chacun avec son propre fournisseur DNS et ses propres identifiants.

Le module ajoute ce qui manque à un ddclient seul : un tableau des hôtes géré depuis
l'interface, l'état réel de chaque hôte lu dans ddclient, un bouton pour envoyer la mise à
jour immédiatement, et des secrets tenus hors du fichier de configuration.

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

ddclient demande l'adresse publique à un service web, ou utilise une adresse fixe que vous
indiquez. Il envoie l'adresse à chaque fournisseur uniquement quand elle change. Aucun port
entrant n'est ouvert et aucune route Traefik n'est créée.

## Documentation

- [Guide de l'administrateur](docs/fr/admin-guide.md) : configurer le module depuis l'interface,
  ajouter des hôtes, lire leur état, mettre à jour depuis la 1.x, sauvegarde et restauration,
  dépannage.
- [Guide de l'API](docs/fr/api.md) : piloter le module avec `api-cli`, pour les scripts et
  l'automatisation. Chaque action avec son entrée et sa sortie.
- [Architecture](docs/fr/architecture.md) : état du module, génération de la configuration de
  ddclient, secrets, cache d'état, scripts de mise à jour, tests.

## Démarrage rapide

```sh
add-module ghcr.io/stephdl/ddclient:latest 1
```

La commande renvoie le nom de l'instance, par exemple `ddclient1`. Ouvrez sa page Hôtes et
cliquez sur **Ajouter un hôte**, ou exécutez :

```sh
api-cli run module/ddclient1/add-host --data '{"host": "home.example.org", "protocol": "dyndns2", "server": "api.dynu.com", "login": "alice", "password": "secret"}'
```

Cliquez ensuite sur **Mettre à jour maintenant**, ou lancez `update-hosts`, pour envoyer
l'adresse immédiatement et vérifier les identifiants. La colonne Statut indique si le
fournisseur l'a acceptée. Voir [Ajouter un hôte](docs/fr/admin-guide.md#ajouter-un-hôte).

## Limites connues

- L'adresse publique vient d'un service web ou d'une valeur fixe. Sa lecture sur une interface
  réseau n'est pas proposée : le conteneur voit son propre réseau, pas celui du nœud.
- La source de l'adresse est commune à tous les hôtes. Chaque hôte choisit seulement s'il
  publie aussi l'adresse IPv6.
- `nsupdate` n'est pas proposé : il a besoin d'un fichier de clé TSIG dans le conteneur.
  `googledomains` et `dnspark` ont été retirés de ddclient 4.
- Un identifiant ou un domaine racine ne peut pas contenir `#` ni de saut de ligne. ddclient
  lit tout ce qui suit `#` comme un commentaire, même entre guillemets. Les mots de passe et
  les clés API peuvent en contenir, puisqu'ils ne vont jamais dans le fichier de
  configuration.
- **Mettre à jour maintenant** envoie tous les hôtes en une seule passe, pas un seul hôte :
  ddclient oublie l'état des hôtes exclus d'une passe.
- Le cache d'état n'est pas dans la sauvegarde. Après une restauration, la colonne Statut est
  vide jusqu'à la prochaine mise à jour.
- Une sauvegarde faite avec la 1.1.x ne peut pas être restaurée. Faites une nouvelle
  sauvegarde après la mise à jour.

## Tests

Les tests unitaires de [tests/unit/](tests/unit/) vérifient en quelques secondes les règles
des hôtes, la migration d'une ancienne configuration à un seul hôte, l'état d'un hôte et le
`ddclient.conf` généré, qui ne contient aucun secret. Ils ne nécessitent que podman, et la CI
les exécute avant chaque construction d'image :

```sh
tests/unit/run.sh
```

Les tests Robot Framework de [tests/](tests/) s'exécutent dans la CI sur un nœud NS8 vierge,
avec un fichier par sujet. Ils installent le module, configurent les paramètres globaux,
ajoutent, modifient et suppriment des hôtes, et vérifient la configuration générée, le fichier
des secrets, les erreurs de validation, la mise à jour forcée et l'état après un redémarrage.
Une sauvegarde est restaurée sur place et doit conserver les hôtes, les secrets et les
paramètres. Ensuite, ils suppriment le module.

Aucun test n'appelle un vrai fournisseur. Les cas qui exécutent ddclient définissent le
serveur sur `ddns.example.invalid`, qui n'est jamais résolu, et vérifient la requête
construite par ddclient : URL, identifiant, mot de passe et clés API.

La CI exécute la suite deux fois. Le scénario d'installation part de l'image à tester. Le
scénario de mise à jour installe la version publiée dans la forge stephdl, configure un seul
hôte avec elle, la met à jour vers l'image à tester, et vérifie que l'hôte est déplacé dans la
liste des hôtes avec son mot de passe avant l'exécution du reste de la suite.

Pour lancer la suite sur votre propre nœud, voir [Tests](docs/fr/architecture.md#tests).

## Traductions

L'interface est traduite en anglais, français, italien, allemand, espagnol, portugais,
portugais du Brésil, basque et arabe, dans `ui/public/i18n/<lang>/translation.json`. Ce README
et les pages de `docs/` sont traduits en français, espagnol, italien et allemand, dans
`README.<lang>.md` et `docs/<lang>/`.
