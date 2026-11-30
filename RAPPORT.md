# Rapport de TP – CI/CD M1

Nom(s) : Stéphane Dedu (seul)
Dépôt : https://github.com/Stephane-Dedu/vincitasks

## Jour 1 – Contrôle des changements et premier pipeline

### Règles de protection choisies et justification

Tout d'abord, j'ai posé les règles de contribution via une PR ([#1](https://github.com/Stephane-Dedu/vincitasks/pull/1)) : un fichier `.github/CODEOWNERS` qui me désigne propriétaire de tout le dépôt et en particulier de `/.github/workflows/` (le pipeline décide de ce qui peut être fusionné, c'est donc la partie la plus sensible), ainsi qu'un modèle de PR qui oblige chaque contribution à dire pourquoi, quoi, comment tester et quel est son impact sécurité.

Ensuite, `main` est protégée par un ruleset « Protection de main » (cible : branche par défaut, statut Active) :

| Règle | Réglage | Risque couvert |
|---|---|---|
| Restrict deletions | activé | empêche de supprimer `main`, et donc de perdre la branche de référence et son historique, par erreur ou volontairement. |
| Block force pushes | activé | empêche de réécrire l'historique déjà publié, ce qui ferait disparaître des commits relus et testés. |
| Require a pull request before merging | activé | aucun code n'arrive sur `main` sans passer par une PR visible et relisible, alors que c'est justement le push direct de code non testé qui a causé les deux incidents de production. |
| Approbations obligatoires | 0 | je suis seul sur le dépôt et GitHub interdit d'approuver sa propre PR, donc je compense par la relecture d'un voisin en commentaire (voir PR #2). |
| Dismiss stale pull request approvals when new commits are pushed | activé | une approbation ne vaut que pour le code relu, un commit poussé après coup ne peut donc pas passer sous le radar. |
| Require review from Code Owners | désactivé | étant le seul code owner, cette règle bloquerait toutes mes PR puisque je ne peux pas m'approuver moi-même ; elle est à activer dès qu'on travaille en binôme. |
| Require conversation resolution before merging | activé | on ne peut pas fusionner en laissant un commentaire de revue sans réponse. |
| Bypass list | vide | personne, pas même moi en tant qu'admin, ne peut contourner les règles (sinon la protection ne vaut pas grand-chose). |

Configuration vérifiée via l'API GitHub :

![Ruleset « Protection de main »](docs/captures/etape3-ruleset-main.png)

### Preuve du refus de push direct (capture)

J'ai tenté de pousser un commit directement sur `main` et le verdict est clair : le serveur refuse le push (`GH013: Repository rule violations`, « Changes must be made through a pull request »). J'ai ensuite annulé le commit local avec `git reset --hard origin/main`.

![Push direct sur main refusé](docs/captures/etape4-push-direct-refuse.png)

### PR « priorité »

PR [#2](https://github.com/Stephane-Dedu/vincitasks/pull/2), en Conventional Commits :

- `feat: ajout du champ priorite` : colonne `priority TEXT NOT NULL DEFAULT 'normale'`, validation des valeurs (`basse`, `normale`, `haute`, sinon 400) et ajout dans `_to_dict`
- `test: ajout des tests du champ priorite` : priorité par défaut, priorité invalide refusée (400), priorité valide
- `docs: documentation du champ priority dans le README`

Revue : [à compléter : relecteur et commentaire laissé]

### Durée du pipeline avant / après cache

[à compléter : TP 1B / 1C]

### Difficultés rencontrées

- seul Python 3.14 était installé sur mon poste alors que le sujet demande 3.11 ou 3.12, j'ai donc installé Python 3.12 via Homebrew pour travailler avec la même version que la CI.
- j'ai d'abord créé le dépôt sous un autre nom (`CICDSDV`), puis je l'ai recréé sous le nom demandé par le sujet (`vincitasks`) et j'ai rejoué l'historique dessus.
- point d'attention : `app/config.py` du code de départ contient des identifiants en dur (`SECRET_KEY`, clés de stockage). Ce sont des valeurs factices fournies avec le sujet, mais elles sont désormais dans un dépôt public ; je les laisse en l'état pour l'instant car elles seront traitées au Jour 3 (secrets).

## Jour 2 – Build, versionnement et déploiement continu

## Jour 3 – Sécurité dans le pipeline (secrets, SAST, SCA)

## Jour 4 – DAST, non-régression, performance du pipeline
