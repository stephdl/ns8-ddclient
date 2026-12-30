# Guide de l'administrateur

[English](../admin-guide.md) · **Français** · [Español](../es/admin-guide.md) · [Italiano](../it/admin-guide.md) · [Deutsch](../de/admin-guide.md)

Ce guide s'adresse à l'administrateur NS8 qui configure le DNS dynamique depuis
cluster-admin. Pour les mêmes tâches en ligne de commande, voir le [guide de l'API](api.md).

## Installation

Installez ddclient depuis le Software center (centre logiciel), ou sur le nœud leader :

```sh
add-module ghcr.io/stephdl/ddclient:latest 1
```

Le module n'ouvre aucun port et n'a besoin d'aucun nom de domaine propre. Il n'effectue que
des requêtes HTTPS sortantes : une pour trouver l'adresse publique, une vers chaque
fournisseur quand l'adresse change.

## Paramètres

La page Paramètres contient ce que tous les hôtes partagent.

- **Sélectionner l'intervalle de renouvellement** : la fréquence à laquelle ddclient vérifie
  l'adresse publique, de 5 minutes à 1 heure. Il n'appelle pas les fournisseurs aussi souvent :
  il n'envoie une mise à jour que lorsque l'adresse a changé.
- **Détecter l'IP publique avec un service web** : ddclient interroge `api.ipify.org` pour
  IPv4 et `api6.ipify.org` pour IPv6. Vous pouvez saisir d'autres services qui répondent avec
  l'adresse seule. Un champ vide revient à la valeur par défaut.
- **Utiliser une adresse IP fixe** : ddclient publie l'adresse que vous saisissez. L'adresse
  IPv4 est obligatoire. L'adresse IPv6 n'est utilisée que par les hôtes qui publient IPv6.
  Choisissez cette option quand le serveur est derrière un routeur avec une adresse publique
  fixe, ou pour faire pointer des noms vers une autre machine.

## Ajouter un hôte

Sur la page Hôtes, cliquez sur **Ajouter un hôte**.

- **Nom de domaine dynamique (FQDN)** : le nom dynamique complet à mettre à jour, comme
  `home.example.org`. Un nom ne peut être utilisé qu'une fois par instance.
- **Protocole ddclient** : le protocole que parle le fournisseur. Le formulaire n'affiche alors que les
  champs utilisés par ce protocole.
- **FQDN du serveur fournisseur** : l'API du fournisseur. Laissez vide pour utiliser le
  serveur par défaut du protocole.
- **Identifiant ddclient**, **Mot de passe ddclient**, **Clé API**, **Clé API secrète** : les
  identifiants. Certains fournisseurs appellent le mot de passe un token ou une clé de mise à
  jour.
- **Domaine racine** : pour Porkbun uniquement, voir ci-dessous.
- **Activer la mise à jour automatique IPv6** : publier aussi l'adresse IPv6 du serveur.

Sauvegardez, puis cliquez sur **Mettre à jour maintenant** pour envoyer l'adresse
immédiatement. La colonne Statut indique si le fournisseur a accepté les identifiants.

| Protocole | Serveur par défaut | Champs |
| --- | --- | --- |
| `changeip` | `nic.changeip.com` | identifiant, mot de passe |
| `dslreports1` | `www.dslreports.com` | identifiant, mot de passe |
| `duckdns` | `www.duckdns.org` | mot de passe (le token) |
| `dyndns1`, `dyndns2` | `members.dyndns.org` | identifiant, mot de passe |
| `easydns` | `api.cp.easydns.com` | identifiant, mot de passe |
| `namecheap` | `dynamicdns.park-your-domain.com` | identifiant, mot de passe |
| `porkbun` | `api.porkbun.com` | clé API, clé API secrète, domaine racine (facultatif) |
| `zoneedit1` | `dynamic.zoneedit.com` | identifiant, mot de passe |

De nombreux fournisseurs parlent `dyndns2` avec leur propre serveur. Dynu, par exemple :
protocole `dyndns2`, serveur `api.dynu.com`, le nom du compte comme identifiant, et le mot de
passe du compte ou un mot de passe de mise à jour d'IP comme mot de passe.

Pour Porkbun, créez d'abord les clés API et activez l'accès API sur le domaine, voir
[Getting started with the Porkbun API](https://kb.porkbun.com/article/190-getting-started-with-the-porkbun-api).
Remplissez le domaine racine quand l'hôte n'est pas directement sous celui-ci, comme
`home.example.org` dans `example.org`. Quand l'hôte contient un seul point, comme
`example.org`, et que le domaine racine est vide, l'hôte lui-même est utilisé.

## Modifier ou supprimer un hôte

Utilisez le menu au bout de la ligne. Quand vous modifiez un hôte, les champs secrets sont
vides : laissez-les vides pour garder les valeurs enregistrées. Si vous changez le protocole,
les secrets enregistrés sont effacés, car un mot de passe destiné à un fournisseur ne doit pas
être envoyé à un autre. Saisissez les nouveaux.

Chaque changement redémarre ddclient, qui vérifie à nouveau les hôtes.

## Lire l'état

La page Hôtes affiche, pour chaque hôte, la dernière adresse publiée, l'heure de la dernière
mise à jour réussie et l'état de la dernière tentative :

- **Mis à jour** : le fournisseur a accepté une nouvelle adresse.
- **À jour** : le fournisseur avait déjà cette adresse.
- **Échec** : la dernière tentative a échoué. L'adresse et l'heure affichées sont celles de la
  dernière réussite.
- **Pas encore vérifié** : ddclient n'a pas encore essayé cet hôte, par exemple juste après
  son ajout.
- **Inconnu** : ddclient a essayé, mais n'a laissé aucun état clair.
- **Non mis à jour** : l'hôte n'est pas écrit dans la configuration de ddclient. L'infobulle
  de l'étiquette dit pourquoi, par exemple un champ obligatoire vide. Modifiez l'hôte pour
  corriger. Les autres hôtes sont toujours mis à jour.

Les autres états viennent directement du fournisseur, comme `badauth` pour de mauvais
identifiants. La page Statut compte les hôtes et ceux qui sont en erreur.

**Mettre à jour maintenant** envoie l'adresse actuelle de tous les hôtes, même quand elle n'a
pas changé. L'action attend jusqu'à 20 secondes par fournisseur. Utilisez-la après un
changement d'identifiants, ou pour vérifier qu'un fournisseur fonctionne.

## Mise à jour depuis la 1.x

Depuis la 1.2.x, la mise à jour déplace l'unique hôte dans la liste des hôtes, avec son mot de
passe. L'intervalle est conservé, et l'adresse vient toujours de `api.ipify.org`. Une
sauvegarde faite avec la 1.2.x est migrée de la même façon à la restauration.

Depuis la 1.1.x, les protocoles avec un identifiant et un mot de passe ne demandent aucune
action. Quelques cas changent :

- `porkbun` ne pouvait pas fonctionner auparavant. La mise à jour déplace les clés saisies
  dans les anciens champs identifiant et mot de passe vers les champs de clés API, quand elles
  commencent par `pk1_` et `sk1_`, et efface le serveur `porkbun.com`, que ddclient 4 refuse.
  Sinon, l'hôte affiche **Non mis à jour** et demande les clés API.
- `googledomains`, `dnspark` et `nsupdate` sont conservés mais affichent **Non mis à jour**.
  ddclient 4 a retiré les deux premiers, et enverrait leurs identifiants à
  `members.dyndns.org` à la place. Choisissez un autre protocole et sauvegardez.
- Un mot de passe contenant une espace cassait auparavant toute l'entrée. Il est maintenant
  transmis en entier, sans aucune action.
- Une sauvegarde faite avec la 1.1.x ne peut pas être restaurée : la restauration réinstalle
  la 1.1.x, qui envoie un paramètre du mauvais type. Faites une nouvelle sauvegarde après la
  mise à jour.

## Sauvegarde, restauration et déplacement

La sauvegarde du cluster conserve les hôtes, les secrets et les paramètres. La restaurer, ou
déplacer l'instance vers un autre nœud, donne les mêmes hôtes avec les mêmes identifiants. Le
cache d'état n'est pas enregistré : la colonne Statut se remplit à nouveau après la mise à
jour suivante.

La sauvegarde contient les mots de passe et les clés API des fournisseurs. Toute personne qui
possède le mot de passe de sauvegarde du cluster peut les lire.

## Désinstallation

Supprimez l'instance depuis le Software center, ou exécutez :

```sh
remove-module --no-preserve ddclient1
```

Les enregistrements DNS restent chez le fournisseur avec la dernière adresse envoyée.

## Dépannage

ddclient écrit dans le journal du module, sous le nom de l'instance. Chaque tentative écrit
une ligne `SUCCESS` ou `FAILED` :

```sh
journalctl -t ddclient1 | grep -E "SUCCESS|FAILED"
```

Un hôte absent de la configuration est journalisé avec la raison :

```sh
journalctl -t ddclient1 | grep "is not updated"
```

**Mettre à jour maintenant** écrit aussi toute la sortie de ddclient dans le journal de la
tâche, que vous pouvez ouvrir depuis la notification.

- `badauth` : identifiant, mot de passe ou clé erronés. Certains fournisseurs demandent un
  mot de passe de mise à jour, pas le mot de passe du compte.
- `nohost` : le fournisseur ne connaît pas cet hôte dans votre compte.
- Un délai dépassé : le serveur est faux ou ne répond pas. Vérifiez le serveur, ou laissez-le
  vide pour le serveur par défaut du protocole.
- Aucun hôte n'est mis à jour et le journal indique que ddclient ne peut pas déterminer
  l'adresse : le serveur ne peut pas atteindre le service web. Vérifiez la connexion
  sortante, ou passez à une adresse fixe.
