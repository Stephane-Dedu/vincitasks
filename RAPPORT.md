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

Revue : PR approuvée par `itsaam` [à compléter : commentaire laissé par le relecteur]

### Premier pipeline CI (TP 1B)

Le workflow `.github/workflows/ci.yml` (PR [#4](https://github.com/Stephane-Dedu/vincitasks/pull/4)) se déclenche sur chaque push vers `main` et chaque PR qui cible `main`. Il tourne avec `permissions: contents: read` pour que le jeton du job ne puisse rien modifier dans le dépôt, puis enchaîne installation des dépendances, `ruff check .` et `pytest --junitxml=rapport-tests.xml`.

**Étape 8 – durées du premier run (sans cache)**

| Mesure | Valeur |
|---|---|
| Durée totale du job `test` | **12 s** |
| Étape `pip install -r requirements-dev.txt` | **5 s** (5,4 s d'après les horodatages des logs) |
| Run complet, de sa création au résultat | 18 s (dont ~5 s d'attente d'un runner) |

`pip install` représente donc à lui seul près de la moitié du job, alors que `ruff` et `pytest` prennent moins d'une seconde chacun : c'est l'étape à optimiser en priorité (cache au TP 1C).

![Run du job test dans l'onglet Actions](docs/captures/etape8-run-actions.png)

![Durée du job et de chaque étape](docs/captures/etape8-durees-etapes.png)

**Étape 9 – test cassé volontairement**

J'ai modifié `test_health` pour attendre `"status" == "ko"` (commit `34ee985`), ce qui a mis la PR en échec. Dans les logs de l'étape `pytest`, la ligne qui donne la cause est :

```
E       AssertionError: assert 'ok' == 'ko'
```

pointée par `tests/test_tasks.py:4` et résumée par `FAILED tests/test_tasks.py::test_health`. J'ai ensuite annulé avec `git revert HEAD` (commit `f02c7cb`) et la PR est repassée au vert (job en 16 s).

![Étape pytest en échec dans Actions](docs/captures/etape9-run-echec.png)

![Check en échec et cause dans les logs](docs/captures/etape9-cause-echec.png)

![Historique de la PR : vert, rouge, puis vert après le revert](docs/captures/etape9-pr-rouge-puis-vert.png)

Petite observation au passage : la CI a lancé 9 tests alors que ma branche n'en contenait que 6. Sur une PR, GitHub teste en effet le résultat de la fusion avec `main` (qui avait entre-temps reçu les 3 tests « priorité ») et non la branche seule, ce qui est justement ce qu'on veut vérifier avant de fusionner.

**Combien de temps entre le push et le moment où j'ai su que le test échouait ?**

| Événement | Heure (UTC) | Depuis le push |
|---|---|---|
| `git push` | 13:49:41 | 0 s |
| Run créé par GitHub | 13:49:48 | +7 s |
| Job démarré sur le runner | 13:49:51 | +10 s |
| Étape `pytest` en échec | 13:50:06 | +25 s |
| Run marqué en échec (croix rouge sur la PR) | 13:50:10 | **+29 s** |

J'ai donc su en une trentaine de secondes que mon commit cassait un test. Cette durée est importante pour l'équipe car c'est la boucle de feedback : tant qu'elle est courte, le développeur est encore dans son contexte et corrige tout de suite, pour presque rien. Si le pipeline mettait 20 minutes, on passerait à autre chose entre-temps, on regrouperait plusieurs changements par push (et il deviendrait plus dur de savoir lequel casse), voire on serait tenté de fusionner sans attendre le résultat. Avec un seul petit job aujourd'hui le délai est excellent, mais il va grandir avec les tests et la matrice : d'où l'intérêt du cache et de l'annulation des runs obsolètes au TP 1C.

### Durée du pipeline avant / après cache

- sans cache (étape 8) : `pip install` 5 s, job 12 s
- avec cache : [à compléter : TP 1C, premier et second passage]

### Difficultés rencontrées

- seul Python 3.14 était installé sur mon poste alors que le sujet demande 3.11 ou 3.12, j'ai donc installé Python 3.12 via Homebrew pour travailler avec la même version que la CI.
- j'ai d'abord créé le dépôt sous un autre nom (`CICDSDV`), puis je l'ai recréé sous le nom demandé par le sujet (`vincitasks`) et j'ai rejoué l'historique dessus.
- point d'attention : `app/config.py` du code de départ contient des identifiants en dur (`SECRET_KEY`, clés de stockage). Ce sont des valeurs factices fournies avec le sujet, mais elles sont désormais dans un dépôt public ; je les laisse en l'état pour l'instant car elles seront traitées au Jour 3 (secrets).
- chaque run remonte un warning : `actions/checkout@v4` et `actions/setup-python@v5` ciblent Node.js 20, déprécié, et GitHub les force à tourner sur Node.js 24. J'ai gardé les versions imposées par le sujet, mais il faudra passer aux versions majeures suivantes de ces actions.
- en mesurant le délai de l'étape 9, mon premier `gh run watch` a suivi le run précédent (le nouveau n'était pas encore créé quelques secondes après le push), donc j'ai filtré les runs sur le SHA du commit poussé pour suivre le bon.

## Jour 2 – Build, versionnement et déploiement continu

## Jour 3 – Sécurité dans le pipeline (secrets, SAST, SCA)

## Jour 4 – DAST, non-régression, performance du pipeline
