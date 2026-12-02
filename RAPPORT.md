# Rapport de TP – CI/CD M1

Nom(s) : Stéphane Dedu (seul)
Dépôt : https://github.com/Stephane-Dedu/vincitasks

## Jour 1 – Contrôle des changements et premier pipeline

### Règles de protection choisies et justification

Tout d'abord, j'ai posé les règles de contribution via une PR ([#1](https://github.com/Stephane-Dedu/vincitasks/pull/1)) : un fichier `.github/CODEOWNERS` qui me désigne propriétaire de tout le dépôt et en particulier de `/.github/workflows/` (le pipeline décide de ce qui peut être fusionné, c'est donc la partie la plus sensible), ainsi qu'un modèle de PR qui oblige chaque contribution à dire pourquoi, quoi, comment tester et quel est son impact sécurité.

Les deux fichiers sont réellement utilisés. GitHub valide le `CODEOWNERS` (l'API `codeowners/errors` ne remonte aucune erreur). Quant au modèle, il a été rempli dans toutes les PR du dépôt, de la [#1](https://github.com/Stephane-Dedu/vincitasks/pull/1) à la [#12](https://github.com/Stephane-Dedu/vincitasks/pull/12), y compris les cases « Impact sécurité ».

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
| Require status checks to pass : `Lint (ruff)`, `Tests (Python 3.11)`, `Tests (Python 3.12)` | activé (TP 1C) | une PR dont le lint ou les tests échouent, sur l'une ou l'autre version de Python, ne peut plus être fusionnée : la CI devient un contrôle obligatoire et plus seulement une indication. |
| Require branches to be up to date before merging | activé (TP 1C) | les checks doivent avoir tourné sur une branche à jour avec `main`, sinon deux PR vertes chacune de leur côté peuvent casser `main` une fois combinées. |
| Require signed commits | activé (bonus) | chaque commit fusionné sur `main` doit porter une signature vérifiée par GitHub, ce qui garantit qu'il vient bien de son auteur et n'a pas été modifié en route (voir la section bonus). |

Configuration vérifiée via l'API GitHub (état au TP 1A, les checks obligatoires sont ajoutés à l'étape 12) :

![Ruleset « Protection de main »](docs/captures/etape3-ruleset-main.png)

### Preuve du refus de push direct (capture)

J'ai tenté de pousser un commit directement sur `main` et le verdict est clair : le serveur refuse le push (`GH013: Repository rule violations`, « Changes must be made through a pull request »). J'ai ensuite annulé le commit local avec `git reset --hard origin/main`.

![Push direct sur main refusé](docs/captures/etape4-push-direct-refuse.png)

### PR « priorité »

PR [#2](https://github.com/Stephane-Dedu/vincitasks/pull/2), en Conventional Commits :

- `feat: ajout du champ priorite` : colonne `priority TEXT NOT NULL DEFAULT 'normale'`, validation des valeurs (`basse`, `normale`, `haute`, sinon 400) et ajout dans `_to_dict`
- `test: ajout des tests du champ priorite` : priorité par défaut, priorité invalide refusée (400), priorité valide
- `docs: documentation du champ priority dans le README`

Revue : la PR a été relue et approuvée par `itsaam`, qui a laissé le commentaire « good ! ». Comme je suis seul sur le dépôt, son approbation ne compte pas dans les règles (0 approbation obligatoire), mais elle tient lieu de relecture par un pair, comme le prévoit le sujet.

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

### Industrialisation du pipeline (TP 1C)

**Étape 10 – deux jobs, une matrice et un artefact**

Le workflow (PR [#6](https://github.com/Stephane-Dedu/vincitasks/pull/6)) contient maintenant deux jobs :

- `Lint (ruff)` tourne en premier, car c'est le contrôle le moins cher : si le code ne passe même pas le lint, inutile de mobiliser deux runners pour les tests.
- `Tests (Python ${{ matrix.python-version }})` dépend du lint (`needs: lint`) et tourne en matrice sur 3.11 et 3.12. Le projet cible 3.11 (`target-version = "py311"` dans `ruff.toml`) alors que la CI ne testait jusque-là que la 3.12. J'ai mis `fail-fast: false` pour voir le résultat de chaque version, même si l'autre échoue.
- le rapport JUnit est archivé avec `actions/upload-artifact@v4` et `if: always()`, donc il est publié même quand les tests échouent, c'est-à-dire quand on en a le plus besoin. Il y a un artefact par version de Python (`rapport-tests-python-3.11` / `3.12`) car la v4 refuse deux artefacts du même nom dans un run.

![Lint puis matrice de tests, et les deux artefacts JUnit](docs/captures/etape10-jobs-matrice-artefacts.png)

**Étape 11 – cache pip : sans cache, premier passage, second passage**

J'ai mesuré la durée de `pip install` à la milliseconde près, à partir des horodatages des logs, dans les trois jobs. Le run sans cache et le second passage ont chacun été lancés deux fois, car les runners partagés de GitHub sont assez bruités :

| Job | Sans cache (run 1 / run 2) | Cache, premier passage | Cache, second passage (run 1 / run 2) |
|---|---|---|---|
| `Lint (ruff)` (3.12) | 3,95 s / 7,49 s | 4,33 s (cache vide, sauvegardé à la fin) | 2,74 s / 3,45 s |
| `Tests (Python 3.11)` | 7,58 s / 2,99 s | 3,83 s (cache vide, sauvegardé à la fin) | 2,12 s / 2,47 s |
| `Tests (Python 3.12)` | 3,33 s / 4,04 s | 3,54 s (cache déjà restauré, voir plus bas) | 2,11 s / 2,61 s |
| **Médiane** | **4,0 s** | **3,8 s** | **2,5 s** |

Durée des jobs (Lint / Tests 3.11 / Tests 3.12) : sans cache 11 s / 17 s / 12 s, premier passage 12 s / 11 s / 23 s, second passage 9 s / 8 s / 11 s.

![pip install sans cache, premier et second passage, et comportement du cache](docs/captures/etape11-cache-pip.png)

Ce que j'en retiens :

- au premier passage il n'y a logiquement aucun gain, car le cache est vide : pip télécharge tout, puis l'étape `Post Run actions/setup-python` sauvegarde le cache (environ 15 Mo). Petite subtilité : le job `Tests (Python 3.12)` a déjà trouvé un cache, celui que `Lint (ruff)` venait de sauvegarder, car même Python et même `requirements-dev.txt` donnent la même clé. Mais sa restauration a pris 6,3 s sur ce runner, ce qui en fait le job le plus lent de toutes mes mesures.
- au second passage les trois jobs trouvent le cache et `pip install` passe d'environ 4,0 s à 2,5 s (−37 %). Cependant, la restauration du cache se paie dans l'étape `setup-python`, qui passe de 0,2–0,5 s sans cache à 0,9–1,7 s, donc le gain net sur un job tourne autour d'une seconde.
- le gain reste modeste car le cache de `setup-python` ne stocke que les paquets téléchargés : pip doit toujours résoudre et installer toutes les dépendances. Or ici elles sont petites et se téléchargent en environ 1 s depuis le réseau de GitHub. Les deux pics à 7,5 s sans cache (job 3.11 du run 1, Lint du run 2) viennent du démarrage de pip. Dans les deux cas, il s'écoule environ 5 s avant la première ligne `Collecting`, puis seulement 2,4 s pour tout télécharger et installer, et le cache n'y change rien.
- sur un projet avec des dépendances lourdes (paquets à compiler, centaines de Mo), le gain serait bien plus visible. Pour aller plus loin, on pourrait mettre en cache tout l'environnement virtuel, indexé sur le hash des requirements, ou passer à `uv`.
- limite de la mesure : peu d'échantillons, sur des runners partagés (±1 à 3 s de bruit), d'où les médianes. Autre détail : `cache-dependency-path` ne pointe que sur `requirements-dev.txt`, qui inclut `requirements.txt` via `-r` sans que son contenu entre dans la clé. Ce n'est pas bloquant (pip retéléchargerait juste ce qui manque), mais `requirements*.txt` serait plus juste.

**Étape 12 – rendre le pipeline obligatoire**

J'ai fusionné le nouveau workflow sur `main` d'abord (un check n'est proposé qu'après avoir tourné au moins une fois). Ensuite, j'ai ajouté au ruleset de `main` les checks obligatoires `Lint (ruff)`, `Tests (Python 3.11)` et `Tests (Python 3.12)`, avec l'obligation d'être à jour avec `main` :

![Checks obligatoires dans le ruleset](docs/captures/etape12-ruleset-checks.png)

Pour vérifier, j'ai ouvert la PR [#7](https://github.com/Stephane-Dedu/vincitasks/pull/7) avec `test_priority_default` volontairement faux. Le verdict est clair : les deux jobs de tests échouent, la PR est en `mergeStateStatus: BLOCKED` et la tentative de fusion est refusée. L'API GitHub donne la raison exacte : « Repository rule violations found – 2 of 3 required status checks are failing ».

La règle « branche à jour » s'est aussi appliquée en conditions réelles : après la fusion de la PR #10, la PR #11 n'était plus à jour avec `main`. Elle a donc dû être mise à jour (commit `Merge branch 'main' into ci/gitlab-ci`) et repasser la CI avant de pouvoir être fusionnée.

![Fusion refusée pour la PR avec un test cassé](docs/captures/etape12-merge-refuse.png)

![PR avec le test cassé](docs/captures/etape12-pr-test-casse.png)

Côté interface, le bouton **Merge pull request** est grisé avec le message « Merging is blocked due to failing merge requirements », et les trois checks sont marqués *Required* :

![Bouton Merge grisé sur la PR #7](docs/captures/etape12-bouton-merge-grise.png)

**Étape 13 – badge et annulation des exécutions obsolètes**

Le badge CI est en haut du README (PR [#8](https://github.com/Stephane-Dedu/vincitasks/pull/8)) :

![Badge CI passing sur la page du dépôt](docs/captures/etape13-badge.png)

Pour le bloc `concurrency` (groupe `ci-${{ github.ref }}`, `cancel-in-progress: true`), j'ai vérifié l'annulation en conditions réelles. J'ai poussé un premier commit (run créé à 14:17:41), puis un second 10 s plus tard, pendant que le premier tournait encore. GitHub a annulé le premier run (« Canceling since a higher priority waiting request for ci-refs/pull/8/merge exists ») et seul le second est allé au bout :

![Le premier run est annulé par le second](docs/captures/etape13-concurrency.png)

![Run annulé dans l'onglet Actions](docs/captures/etape13-run-annule.png)

Deux remarques sur ce comportement :

- l'étape d'archivage JUnit s'est quand même exécutée sur les deux jobs de tests annulés, puisque `if: always()` inclut l'annulation. Le job 3.11, coupé pendant `pip install`, n'avait rien à archiver. Le job 3.12, lui, a été coupé pendant `pytest` et a publié un rapport potentiellement incomplet. `if: success() || failure()` garderait l'artefact en cas d'échec tout en l'ignorant sur un run annulé.
- le groupe `ci-${{ github.ref }}` s'applique aussi à `main` : deux fusions rapprochées annuleraient le run du premier commit, qui resterait donc sans statut. On pourrait limiter l'annulation aux PR avec `cancel-in-progress: ${{ github.event_name == 'pull_request' }}`.

### Durée du pipeline avant / après cache

- premier pipeline, un seul job, sans cache (étape 8) : `pip install` 5 s, job 12 s
- pipeline industrialisé, `pip install` en médiane sur les trois jobs (étape 11) : **sans cache 4,0 s, premier passage 3,8 s, second passage 2,5 s**

### Bonus

**Hook pre-commit qui lance ruff avant chaque commit**

PR [#10](https://github.com/Stephane-Dedu/vincitasks/pull/10) : un `.pre-commit-config.yaml` qui utilise le hook officiel `astral-sh/ruff-pre-commit` en `v0.7.4`, la même version que `requirements-dev.txt`, pour que le poste et la CI rendent exactement le même verdict. J'ai aussi ajouté `pre-commit==4.6.2` aux dépendances de dev et `pre-commit install` dans le README.

Pour tester, j'ai ajouté un `import os` inutilisé dans `app/routes.py` : le commit est refusé (`F401`, `I001`) et `HEAD` ne bouge pas. Le retour arrive en moins d'une seconde, sur mon poste, au lieu d'une trentaine de secondes via la CI. Cependant, un hook local se contourne avec `git commit --no-verify` : il complète la CI obligatoire mais ne la remplace pas.

![Le hook pre-commit refuse un commit qui ne passe pas ruff](docs/captures/bonus-precommit.png)

**Commits signés (clé SSH)**

J'ai configuré la signature SSH pour ce dépôt (`gpg.format ssh`, `user.signingkey`, `commit.gpgsign true`) avec ma clé ed25519, ajoutée sur GitHub comme clé de signature. Ensuite, j'ai activé la règle « Require signed commits » dans le ruleset de `main`.

Pour vérifier, j'ai pris la PR #10, dont les commits n'étaient pas encore signés : la fusion est refusée avec « Commits must have verified signatures ». Après un `git rebase --gpg-sign` sur `main` (ce qui la remettait aussi à jour), les trois commits sont vus comme `verified=true` par GitHub et la PR redevient fusionnable. Les commits de fusion créés par GitHub sont signés par sa propre clé, ils passent donc la règle sans rien faire de plus.

![Commits non signés : fusion refusée](docs/captures/bonus-signature-refus.png)

![Commits re-signés : vérifiés par GitHub, PR fusionnable](docs/captures/bonus-signature-ok.png)

![Badges Verified sur les commits de la PR #10](docs/captures/bonus-signature-verified.png)

Limites : j'utilise la même clé pour m'authentifier et pour signer, alors qu'une clé dédiée à la signature serait plus propre. De plus, la règle ne s'applique qu'aux nouveaux commits, donc l'historique antérieur reste non signé.

**Équivalent GitLab CI**

PR [#11](https://github.com/Stephane-Dedu/vincitasks/pull/11) : un `.gitlab-ci.yml` qui reproduit le pipeline GitHub Actions, poussé sur le projet https://gitlab.com/Pir4a/vincitask (MR !1). Comparaison des deux syntaxes :

| Notion | GitHub Actions | GitLab CI |
|---|---|---|
| Fichier | `.github/workflows/*.yml`, plusieurs workflows possibles | un `.gitlab-ci.yml` à la racine (plus des `include:`) |
| Déclencheurs | `on: push / pull_request` | `workflow: rules:` sur `$CI_PIPELINE_SOURCE` et `$CI_COMMIT_BRANCH` |
| Ordre des jobs | tout en parallèle, sauf `needs:` | `stages:` exécutés dans l'ordre, `needs:` pour s'en affranchir |
| Environnement | `runs-on: ubuntu-latest` + `actions/setup-python` | `image: python:3.12-slim`, chaque job tourne dans un conteneur |
| Matrice | `strategy: matrix:` | `parallel: matrix:` |
| Réutilisation | actions du Marketplace (`uses:`) | gabarits `extends:` (job caché `.python`), `include:` |
| Cache pip | `cache: pip` dans `setup-python`, clé calculée par l'action | `cache: key: files:` + `paths:` explicites, avec `PIP_CACHE_DIR` |
| Rapport JUnit | `actions/upload-artifact` + `if: always()` | `artifacts: when: always` + `reports: junit`, résultats affichés dans la MR |
| Annulation des runs obsolètes | `concurrency: cancel-in-progress` | `workflow: auto_cancel: on_new_commit` + `interruptible: true` |
| Droits du jeton | `permissions: contents: read` dans le YAML | `CI_JOB_TOKEN` réglé dans les paramètres du projet, pas dans le YAML |
| Checks obligatoires | ruleset « Require status checks » | « Pipelines must succeed » dans les paramètres des MR |

En conclusion, GitHub Actions assemble des briques toutes faites (`setup-python` cache la logique du cache, par exemple), alors que GitLab CI est plus explicite : on choisit l'image, le dossier de cache et la clé soi-même. GitLab intègre aussi nativement les résultats JUnit dans la MR, là où GitHub demande une action supplémentaire pour les afficher. À l'inverse, GitHub garde les droits du jeton dans le YAML, donc relus en PR comme le reste du code.

Exécution : le pipeline a bien été déclenché par la MR, mais GitLab a refusé de lancer les jobs (« Identity verification is required in order to run CI jobs ») tant que le compte n'est pas vérifié. C'est sa protection contre l'abus des runners gratuits. Le YAML est valide d'après l'API GitLab (`yamlErrors: false`). [à compléter : résultat et durées du pipeline GitLab une fois le compte vérifié]

### Difficultés rencontrées

- seul Python 3.14 était installé sur mon poste alors que le sujet demande 3.11 ou 3.12, j'ai donc installé Python 3.12 via Homebrew pour travailler avec la même version que la CI.
- j'ai d'abord créé le dépôt sous un autre nom (`CICDSDV`), puis je l'ai recréé sous le nom demandé par le sujet (`vincitasks`) et j'ai rejoué l'historique dessus.
- point d'attention : `app/config.py` du code de départ contient des identifiants en dur (`SECRET_KEY`, clés de stockage). Ce sont des valeurs factices fournies avec le sujet, mais elles sont désormais dans un dépôt public ; je les laisse en l'état pour l'instant car elles seront traitées au Jour 3 (secrets).
- chaque run remonte un warning : `actions/checkout@v4` et `actions/setup-python@v5` ciblent Node.js 20, déprécié, et GitHub les force à tourner sur Node.js 24. J'ai gardé les versions imposées par le sujet, mais il faudra passer aux versions majeures suivantes de ces actions.
- en mesurant le délai de l'étape 9, mon premier `gh run watch` a suivi le run précédent (le nouveau n'était pas encore créé quelques secondes après le push), donc j'ai filtré les runs sur le SHA du commit poussé pour suivre le bon.

## Jour 2 – Build, versionnement et déploiement continu

### Construire et publier l'image (TP 2A)

**Étape 1 – Dockerfile et `.dockerignore`**

Le `Dockerfile` (PR [#13](https://github.com/Stephane-Dedu/vincitasks/pull/13)) répond à chaque exigence du sujet :

| Exigence | Mise en œuvre |
|---|---|
| Multi-stage | étape `build` qui fait `pip install --prefix=/install`, l'image finale ne copie que `/install` et le code (`app/`, `wsgi.py`) |
| Image slim | `python:3.12-slim` pour les deux étapes |
| Non root | utilisateur et groupe `vincitasks` (UID/GID 10001), `USER 10001:10001` en numérique pour que Kubernetes puisse vérifier `runAsNonRoot` |
| gunicorn | `gunicorn -b 0.0.0.0:8000 -w 2 wsgi:app` |
| `APP_VERSION` | `ARG APP_VERSION` recopié dans `ENV APP_VERSION`, lu par l'application et renvoyé par `/health` |
| Base SQLite | `VINCITASKS_DB=/tmp/vincitasks.db`, un dossier où l'utilisateur non root a le droit d'écrire |
| Healthcheck | `HEALTHCHECK` qui appelle `/health` avec Python (`slim` ne contient pas `curl`) |

Côté cache, j'ai suivi l'indice du sujet : `requirements.txt` est copié et installé **avant** le code, donc tant que les dépendances ne changent pas, la couche `pip install` (la plus longue) reste en cache. J'ai aussi déclaré `ARG APP_VERSION` le plus tard possible, juste avant `USER`. Changer de version n'invalide alors aucune couche lourde, ce que j'ai vérifié en reconstruisant avec une autre version : le `pip install` et la copie des dépendances sont restés `CACHED`.

Le `.dockerignore` exclut `.git`, `.venv`, `tests`, `*.db` comme demandé, mais aussi l'outillage, la CI, la documentation et les caches. Dans l'image, `/app` ne contient donc que `app/` et `wsgi.py`, qui appartiennent à root : l'application peut les lire mais pas les modifier.

J'ai ensuite comparé mon travail au corrigé fourni : toutes les exigences y sont et mon `.dockerignore` couvre le sien. J'en ai repris un point qui m'avait échappé, les **2 workers gunicorn** (`-w 2`) : avec un seul worker synchrone, une requête lente bloque toutes les autres, y compris le healthcheck.

**Étape 2 – test en local et taille de l'image**

L'image répond `{"status":"ok","version":"0.0.1-local"}`, tourne sous `uid=10001(vincitasks)` et passe `healthy` :

![Test de l'image en local](docs/captures/jour2-etape2-test-local.png)

| Image de base | Taille de l'image VinciTasks |
|---|---|
| `python:3.12-slim` | **157 Mo** (157 266 374 octets) |
| `python:3.12` (complète) | **1,14 Go** (1 136 065 930 octets) |

L'image slim est donc environ 7 fois plus légère. L'historique des couches montre que nos dépendances ne pèsent que 12,7 Mo : la quasi-totalité de l'écart vient de l'image de base. La version complète embarque compilateurs, en-têtes et outils système dont l'application n'a pas besoin à l'exécution. Ce sont autant de Mo à transférer à chaque déploiement, et autant de paquets susceptibles de porter des vulnérabilités.

![Comparaison des tailles et couches de l'image](docs/captures/jour2-etape2-tailles-images.png)

**Étape 3 – publication depuis le pipeline**

`.github/workflows/cd.yml` se déclenche sur chaque push dans `main` et chaque tag `v*.*.*`. Le workflow démarre avec `permissions: {}` (aucun droit par défaut) et le job `image` ne reçoit que `contents: read` et `packages: write`. Le job enchaîne :
- Buildx ;
- la connexion à `ghcr.io` avec le `GITHUB_TOKEN` éphémère du job ;
- le calcul des tags avec `docker/metadata-action` (`type=sha` et `type=semver,pattern={{version}}`) ;
- le build et le push avec `APP_VERSION` en build-arg et le cache `type=gha`.

`metadata-action` ajoute aussi les labels OCI (commit, dépôt, version) et le tag `latest` à chaque version semver. Sur le build du tag `v1.0.0`, le cache a joué : 8 couches `CACHED`, importées du cache GitHub Actions.

**Étape 4 – première version `v1.0.0`**

Après la fusion de la PR #13, j'ai posé le tag annoté `v1.0.0` et je l'ai poussé. Le package `vincitasks` sur GHCR porte bien les tags `1.0.0` et `sha-cdfa8b5` (plus `latest`). Il est déjà public (lisible sans authentification), je n'ai donc pas eu à changer sa visibilité.

**Digest de l'image 1.0.0 : `sha256:dce16e9ca9e80bca540cfb43bc90bfb96226bf5ecf05a1e12cfad8f53d86a1e9`**

![Package GHCR et ses tags](docs/captures/jour2-etape4-package-ghcr.png)

![Tag v1.0.0, tags et digests](docs/captures/jour2-etape4-tag-digests.png)

**Tag ou digest ?** Un tag (`1.0.0`, `sha-cdfa8b5`, `latest`) est une étiquette lisible mais mobile : on peut la réattribuer à une autre image. Un digest (`sha256:…`) est l'empreinte calculée à partir du contenu même de l'image : il ne peut désigner qu'une seule image, et garantit qu'on déploie exactement ce qui a été construit et testé.

J'en ai eu un exemple concret pendant le TP. Le push sur `main` a d'abord publié `sha-cdfa8b5` avec le digest `sha256:745d949a…`. Quand le tag `v1.0.0` a reconstruit **le même commit** avec `APP_VERSION=1.0.0`, `sha-cdfa8b5` s'est retrouvé sur `sha256:dce16e9c…`. Le tag a donc bougé alors que le code n'avait pas changé, ce qui explique pourquoi on déploie par digest.

Pour finir, j'ai tiré l'image **par son digest** et je l'ai lancée en local : elle répond bien `"version":"1.0.0"`, et ses labels OCI la relient au commit `cdfa8b5`. Mon Mac étant en arm64 et l'image construite pour l'architecture du runner (amd64), il a fallu `--platform linux/amd64`.

![Image 1.0.0 tirée et lancée par digest](docs/captures/jour2-etape4-image-1.0.0.png)

### Déploiement continu en recette et en production (TP 2B)

**Étape 5 – environnements**

| Environnement | Règles de protection | Branches autorisées |
|---|---|---|
| `recette` | aucune | `main` et tags `v*` |
| `production` | **Required reviewers : moi-même** (seul sur le dépôt) | `main` et tags `v*` |

« Prevent self-review » est désactivé. Seul sur le dépôt, je suis à la fois celui qui fusionne et le seul approbateur possible : cette option rendrait tout déploiement en production impossible. En binôme, il faudrait l'activer, pour que celui qui pousse ne puisse pas approuver son propre déploiement. La restriction aux branches `main` et tags `v*` empêche, elle, de déployer depuis une branche de travail.

![Environnements recette et production](docs/captures/jour2-etape5-environnements.png)

**Étape 6 – jobs de déploiement**

Tout d'abord, le `.gitattributes` force les fins de ligne LF sur `*.sh`. `deploy.sh` reprend le contenu du sujet. `smoke-test.sh` en garde la logique : jusqu'à 20 essais espacés de 2 s, succès si `/health` renvoie la version attendue, échec si la version diffère ou si l'application ne répond jamais. J'en ai seulement rendu les messages explicites.

Dans les logs de la CI, le script d'origine laissait passer l'erreur brute de `curl` pendant que gunicorn démarrait (`Connection reset by peer`), puis ne disait plus rien en cas de succès : un test réussi avait donc l'air d'un échec. Il affiche maintenant chaque essai en attente, puis « OK : version … en ligne ». Je l'ai testé en local dans les trois cas : bonne version (code 0, au deuxième essai), mauvaise version (code 1, « Version inattendue ») et application absente (code 1 après 20 essais).

![Scripts testés en local](docs/captures/jour2-etape6-scripts-local.png)

Le job `image` expose deux sorties : la `version` et la référence immuable `ghcr.io/stephane-dedu/vincitasks@sha256:…`, construite à partir de la sortie `digest` de `build-push-action`. `deploy-recette` (`needs: image`) puis `deploy-production` (`needs: [image, deploy-recette]`) :
- se connectent à GHCR ;
- déploient **cette référence par digest** ;
- lancent le test de fumée sur la version attendue.

La production écrit en plus un résumé dans `$GITHUB_STEP_SUMMARY` : image, version, commit, auteur. Chaque environnement a son groupe de `concurrency` (sans annulation) : deux déploiements ne peuvent jamais se chevaucher sur le même environnement. Enfin, les valeurs issues d'expressions `${{ }}` sont toujours passées aux scripts par `env:`, jamais interpolées dans le code shell, pour éviter toute injection.

**Étape 7 – processus complet**

J'ai fusionné la PR [#14](https://github.com/Stephane-Dedu/vincitasks/pull/14). Le pipeline a construit l'image (25 s), l'a déployée en recette (13 s, test de fumée OK), puis s'est arrêté sur l'environnement `production` en attendant l'approbation :

![Attente d'approbation pour la production](docs/captures/jour2-etape7-attente-approbation.png)

Une fois le déploiement approuvé, la production a été déployée en 10 s par digest (`sha256:d570bdf2…`), et le test de fumée a vérifié la version `sha-916ac87` :

![Pipeline complet après approbation](docs/captures/jour2-etape7-pipeline-approuve.png)

![Job de production : déploiement par digest, test de fumée et valeurs du résumé](docs/captures/jour2-etape7-resume-deploiement.png)

### Release versionnée et retour arrière (TP 2C)

**Étape 8 – release automatique et `v1.1.0`**

Le job `release` (PR [#15](https://github.com/Stephane-Dedu/vincitasks/pull/15)) ne tourne que sur les tags (`if: startsWith(github.ref, 'refs/tags/v')`), après `deploy-production`, avec la seule permission `contents: write`. Il lance `gh release create "$GITHUB_REF_NAME" --generate-notes --verify-tag`. Sur le run de `main`, il apparaît bien comme ignoré. Sur le tag `v1.1.0`, il a créé la [release v1.1.0](https://github.com/Stephane-Dedu/vincitasks/releases/tag/v1.1.0) une fois la production déployée et approuvée, avec des notes générées à partir des PR fusionnées :

![Run du tag v1.1.0 : image, recette, production, release](docs/captures/jour2-etape8-run-v1.1.0.png)

![Release v1.1.0](docs/captures/jour2-etape8-release-v1.1.0.png)

**Pourquoi un incrément mineur ?** En versionnement sémantique, on incrémente le MINEUR quand on ajoute une fonctionnalité **rétrocompatible**. Le champ priorité en est l'exemple type : il est optionnel et a une valeur par défaut, donc un client existant qui n'envoie que `title` continue de fonctionner et reçoit simplement un champ de plus. Ce n'est pas un correctif (PATCH), et ça ne casse rien (pas de MAJOR).

Petite nuance honnête : dans mon dépôt, l'ordre des TP fait que le champ priorité avait déjà été fusionné avant le tag `v1.0.0`. La 1.1.0 apporte donc surtout de nouvelles capacités de livraison (commits `feat:` du déploiement continu, release automatique, retour arrière), sans aucun changement cassant de l'API. C'est encore un incrément mineur, ce que confirment les Conventional Commits : des `feat:`, aucun `BREAKING CHANGE`.

**Étape 9 – workflow de retour arrière**

`.github/workflows/rollback.yml` (« Rollback production ») se déclenche par `workflow_dispatch` avec une entrée `version` obligatoire, et s'exécute dans l'environnement `production`, donc avec approbation. Le workflow :
- refuse toute version qui n'est pas au format `X.Y.Z` ;
- tire `ghcr.io/stephane-dedu/vincitasks:<version>` et **échoue explicitement si l'image n'existe pas** ;
- redéploie l'image **par digest**, puis lance le test de fumée sur cette version.

Il partage le groupe de concurrence de `deploy-production` : un retour arrière et un déploiement ne peuvent jamais se croiser. J'ai testé sa logique en local avant de la fusionner : `1.0` est refusé (format), `9.9.9` échoue avec « l'image n'existe pas », `1.0.0` est résolu par son digest.

**Étape 10 – exercice d'incident**

Scénario : la 1.1.0 est déclarée défectueuse et il faut revenir à la 1.0.0.

| Événement | Heure (UTC) | Depuis la décision |
|---|---|---|
| Décision de revenir à la 1.0.0 | 14:43:51 | 0 s |
| Run « Rollback production » créé (`gh workflow run rollback.yml -f version=1.0.0`, l'équivalent en ligne de commande de « Run workflow ») | 14:43:54 | +3 s |
| Déploiement en attente d'approbation | 14:43:57 | +6 s |
| Approbation | 14:46:57 | +3 min 06 s |
| Image 1.0.0 tirée (`sha256:dce16e9c…`, le digest publié à l'étape 4) | 14:47:03 | +3 min 12 s |
| Conteneur redéployé | 14:47:06 | +3 min 15 s |
| **Test de fumée réussi (version 1.0.0)** | **14:47:08** | **+3 min 17 s** |

**Temps de restauration mesuré : 3 min 17 s.** Le verdict est clair : la partie technique ne prend qu'environ 17 s (6 s pour arriver à l'approbation, 11 s pour tirer, redéployer et tester). Les 3 minutes restantes, soit plus de 90 % du total, sont de l'attente humaine : le temps que l'approbateur voie la demande et la valide.

![Chronologie de l'incident](docs/captures/jour2-etape10-incident.png)

![Run du retour arrière approuvé](docs/captures/jour2-etape10-rollback-run.png)

Deux idées pour réduire ce temps :

- **réduire l'attente d'approbation**, qui pèse le plus lourd. On peut notifier immédiatement les approbateurs (alerte Slack ou notification mobile sur un déploiement en attente) et désigner plusieurs approbateurs d'astreinte, dont un seul suffit. On peut aussi prévoir un chemin de retour arrière pré-autorisé : la 1.0.0 a déjà été validée en recette et approuvée en production lors de sa sortie, donc revenir à une version déjà passée en production pourrait se faire sans nouvelle approbation, voire automatiquement quand le test de fumée ou la supervision échoue après un déploiement.
- **réduire le temps technique** en gardant la version précédente prête à servir (déploiement blue/green) : l'ancienne image est déjà tirée et son conteneur déjà démarré, le retour arrière se résume à rebasculer le trafic. On supprime ainsi le pull et le démarrage, et on ramène la restauration à quelques secondes.

Ma mesure a cependant une limite : elle part de la décision. Le temps de détection (entre le début du problème et le moment où le support le signale) n'est pas compté, alors qu'en vrai c'est souvent lui qui domine.

### Permissions et secrets

| Workflow / job | Droits du `GITHUB_TOKEN` | Pourquoi |
|---|---|---|
| `cd.yml` et `rollback.yml` (par défaut) | `{}` (aucun) | chaque job déclare explicitement ses besoins |
| `image` | `contents: read`, `packages: write` | lire le code, pousser l'image sur GHCR |
| `deploy-recette`, `deploy-production`, `rollback` | `contents: read`, `packages: read` | récupérer les scripts de déploiement, tirer l'image |
| `release` | `contents: write` | créer la release |

Le seul jeton utilisé est le `GITHUB_TOKEN`, généré pour chaque job et révoqué à la fin : aucun secret n'est écrit dans le dépôt. Par rapport au sujet, qui ne mentionnait que `packages: read`, j'ai ajouté `contents: read` aux jobs de déploiement : sans lui, ils ne pourraient pas récupérer les scripts `deploy.sh` et `smoke-test.sh`.

### Difficultés rencontrées (Jour 2)

- les PR #13 (image) et #14 (déploiement) étaient empilées. En supprimant la branche de la #13 après sa fusion, GitHub a **fermé** la #14 au lieu de la recibler sur `main`. J'ai dû recréer la branche, rouvrir la PR, la recibler, puis supprimer la branche : une PR empilée se recible **avant** de supprimer sa base.
- l'image n'est construite que pour `linux/amd64` (le runner), alors que mon Mac est en arm64 : il faut `--platform linux/amd64` pour la lancer en local. Un build multi-architecture (`platforms: linux/amd64,linux/arm64` avec QEMU) réglerait ça, au prix d'un build plus long.
- le `bash` de macOS (3.2) ne connaît pas `${VAR,,}`, utilisé pour mettre le nom du dépôt en minuscules : j'ai testé la logique du retour arrière avec un bash 5, comme sur le runner Ubuntu.
- chaque fusion dans `main` déclenche un déploiement en production qui attend une approbation. Quand j'ai fusionné la PR #15 puis posé le tag `v1.1.0` sur le même commit, la production du tag a dû attendre que celle de `main` soit approuvée, à cause du groupe de concurrence partagé : deux approbations pour un seul changement. Ne déployer en production que les tags, et s'arrêter à la recette pour `main`, éviterait ce doublon.

## Jour 3 – Sécurité dans le pipeline (secrets, SAST, SCA)

### Partie A – Chasse aux secrets et durcissement

**Étape 1 – inventaire des secrets**

J'ai lancé `gitleaks git -v --redact` à la racine du dépôt : il analyse les 41 commits de l'historique, et `--redact` évite de recopier les valeurs dans les logs et dans ce rapport. Puis j'ai lancé `bandit -r app wsgi.py`.

| Fichier et ligne | Règle gitleaks | Vrai secret ou faux positif ? | Justification |
|---|---|---|---|
| `app/config.py:10` (commit initial `39c4f30`) | `generic-api-key` | **Vrai secret** | `STORAGE_SECRET_ACCESS_KEY` est une clé secrète de 40 caractères au format d'une clé AWS, qui donne accès au stockage. C'est exactement ce que la règle R1 interdit. La valeur est fictive (fournie avec le sujet), mais je la traite comme réelle. |
| `app/config.py:9` (commit initial `39c4f30`) | `aws-access-token` (seulement avec gitleaks 8.24.3, en CI) | **Vrai secret** (identifiant de clé) | `STORAGE_ACCESS_KEY_ID` (`AKIA…`) seul n'est qu'un identifiant, mais associé à la clé de la ligne 10, il donne accès au compte. gitleaks 8.30.1 (mon poste) ne le détecte plus : sa règle n'accepte que l'alphabet base32 des vraies clés AWS, et cette valeur fictive contient des 0 et des 1. |
| `app/config.py:8` (commit initial `39c4f30`) | aucune | **Vrai secret, non détecté par gitleaks** (faux négatif) | `SECRET_KEY` est la clé qui signe les cookies de session Flask : la connaître, c'est pouvoir forger des sessions. C'est une phrase lisible, d'entropie trop faible pour la règle générique de gitleaks. Bandit, lui, la signale. |

Aucun faux positif, donc, mais un vrai secret qui passe sous le radar de gitleaks : le verdict est clair, un seul outil ne suffit pas.

![gitleaks sur tout l'historique](docs/captures/jour3a-etape1-gitleaks.png)

Bandit remonte deux alertes **B105** (`hardcoded_password_string`), sur `config.py:8` (`SECRET_KEY`) et `config.py:10` (`STORAGE_SECRET_ACCESS_KEY`). Il en remonte aussi trois autres, de gravité moyenne, qui ne concernent pas les secrets : une injection SQL possible (`B608`, `routes.py:72`), un `yaml.load` non sûr (`B506`, `routes.py:80`) et une écoute sur toutes les interfaces (`B104`, `wsgi.py:6`).

![bandit sur le code applicatif](docs/captures/jour3a-etape1-bandit.png)

**Les deux outils trouvent-ils les mêmes choses ?** Non, et c'est logique, car ils ne cherchent pas de la même façon :

- gitleaks analyse le **contenu** : des formats de secrets connus (regex), l'entropie et des mots-clés, sur **tout l'historique Git** et tous les types de fichiers. Il trouve la ligne 10 (et la ligne 9 dans sa version 8.24.3), mais pas `SECRET_KEY`, trop lisible.
- bandit analyse le **code Python actuel**, sans l'historique. La règle B105 se fonde sur le **nom** de la variable (`password`, `secret`, `token`…). Il trouve donc les lignes 8 et 10, mais pas la ligne 9, dont le nom ne contient aucun de ces mots. Il ne verrait pas non plus un secret dans un `.env` commité ou dans un ancien commit.

Seule l'union des deux couvre les trois secrets : les outils sont complémentaires, et une relecture humaine reste nécessaire.

**Étape 2 – procédure de remédiation (si ces secrets étaient réels)**

Le dépôt étant public, un secret poussé doit être considéré comme compromis dès le push : des robots parcourent GitHub en continu à la recherche de clés. La procédure part donc de ce principe.

1. **Révoquer d'abord, dans l'heure**, alors que la règle R1 donne au maximum 24 h. Il faut désactiver la clé d'accès au stockage chez le fournisseur et générer une nouvelle `SECRET_KEY`, ce qui invalide toutes les sessions signées avec l'ancienne. On commence par là car c'est la seule action qui arrête réellement le risque : tant que la clé est valide, retirer le code ne protège rien.
2. **Remplacer** : créer les nouvelles valeurs directement dans le gestionnaire de secrets (ici, les secrets de l'environnement `production`), redéployer, puis vérifier avec le test de fumée que le service fonctionne.
3. **Nettoyer le code** : sortir les secrets du code (étape 3) et ajouter la détection automatique en CI et en pre-commit (étape 4), pour éviter la récidive.
4. **Enquêter** sur un éventuel usage frauduleux, puis rédiger un court retour d'expérience.

**Qui prévenir :**
- le **RSSI** immédiatement, car c'est un incident de sécurité au sens de la R1 ;
- le **propriétaire du compte de stockage** (équipe cloud), qui révoque et surveille ;
- **l'équipe de développement**, qui doit utiliser la nouvelle configuration ;
- si des données personnelles ont pu être lues, le **DPO**, qui jugera d'une notification à la CNIL (72 h).

**Vérifier qu'aucun usage frauduleux n'a eu lieu**, sur toute la fenêtre d'exposition, du premier push (30/11) à la révocation :
- les journaux d'accès du fournisseur pour cet identifiant de clé (par exemple CloudTrail chez AWS) : adresses IP inconnues, régions inhabituelles, appels jamais faits par l'application ;
- les journaux du stockage (lectures, suppressions ou créations d'objets) et la facturation (pic de consommation) ;
- pour `SECRET_KEY`, les journaux applicatifs : sessions anormales ou comptes utilisés depuis des origines inhabituelles.

**Faut-il réécrire l'historique Git ?**
- **Avantages** : le secret disparaît du dépôt pour les futurs clones, les analyses complètes de gitleaks n'ont plus besoin d'exception, et on respecte la lettre de la R1 (« ni dans l'historique »).
- **Risques** :
  - il faut un push forcé sur `main`, que notre ruleset interdit : il faudrait une dérogation (R8), validée par le RSSI et limitée dans le temps ;
  - tous les SHA changent : les tags `v1.0.0` et `v1.1.0`, les releases, les images `sha-…` et leurs labels `revision` ne correspondraient plus à l'historique ;
  - chaque poste doit recloner, et les commits doivent être signés à nouveau.
- **Ce que ça ne résout pas** : le secret est déjà sorti. Clones, forks, caches et robots l'ont peut-être déjà récupéré. GitHub garde même les anciens commits accessibles par leur SHA (via les PR) tant que son support ne les purge pas.

En conclusion, réécrire l'historique ne remplace jamais la révocation. Ici, je ne réécris pas : les secrets sont considérés comme révoqués, et documentés comme tels dans `.gitleaksignore` avec leur date (étape 4).

**Étape 3 – externaliser les secrets**

PR [#18](https://github.com/Stephane-Dedu/vincitasks/pull/18) :
- `app/config.py` lit désormais `SECRET_KEY`, `STORAGE_ACCESS_KEY_ID` et `STORAGE_SECRET_ACCESS_KEY` avec `os.environ.get("NOM", "")` ;
- `scripts/deploy.sh` lance le conteneur avec `-e SECRET_KEY` : Docker reprend la valeur dans l'environnement du job, sans qu'elle apparaisse dans la ligne de commande ni dans les logs ;
- les jobs `deploy-production` et `rollback` reçoivent `SECRET_KEY: ${{ secrets.SECRET_KEY }}` par `env:`. Le secret vit dans l'environnement GitHub `production`, donc seuls les jobs qui s'exécutent dans cet environnement, après approbation, peuvent le lire.

La valeur est une chaîne aléatoire de 64 caractères, générée par `openssl rand -hex 32` et envoyée directement à `gh secret set SECRET_KEY --env production` : elle n'a jamais été écrite dans un fichier ni dans le dépôt. gitleaks ne trouve donc rien, et c'est normal : le dépôt ne contient que la référence `${{ secrets.SECRET_KEY }}`, que gitleaks ignore car c'est un nom et non une valeur. Je l'ai vérifié : la même valeur écrite en dur (`SECRET_KEY = "<64 caractères hexadécimaux>"`) serait bien détectée.

Je n'ai en revanche **pas** créé de secret pour la clé de stockage (`STORAGE_ACCESS_KEY_ID` et `STORAGE_SECRET_ACCESS_KEY`), et c'est volontaire : l'application ne l'utilise nulle part. `config.py` la déclare, mais aucune ligne de code ne la lit. Distribuer un secret dont personne n'a besoin irait contre le moindre privilège (R7). Si VinciTasks utilisait réellement un stockage AWS, le mieux serait de n'avoir **aucune clé statique** : le pipeline obtiendrait des identifiants temporaires via OIDC (`id-token: write` et un rôle IAM), et l'application tournerait avec un rôle attaché à son hôte. Il n'y aurait alors plus rien à fuiter ni à révoquer. Quant à l'ancienne clé, elle reste dans l'historique et sa révocation est ici simulée : la valeur est fictive (elle ne respecte même pas le format AWS), il n'existe donc aucun compte où la désactiver. Les 9 tests passent toujours, bandit ne remonte plus d'alerte B105 et `gitleaks dir app` ne trouve plus rien. En local, j'ai vérifié que le conteneur reçoit bien la variable quand elle est définie, et que rien n'est transmis sans elle, ce qui est le cas de la recette.

Après la fusion de la PR #18 et mon approbation, le premier déploiement en production avec le secret a réussi. Dans le log, GitHub remplace automatiquement la valeur par `***`. L'image est déployée par digest et le test de fumée confirme la version `sha-96397fa` :

![Déploiement en production avec SECRET_KEY masquée](docs/captures/jour3a-etape3-secret-production.png)

Ma solution a cependant une limite : avec la valeur par défaut `""`, l'application démarre même si le secret manque. En production, il vaudrait mieux qu'elle refuse de démarrer sans `SECRET_KEY` (fail fast). De plus, la recette devrait avoir sa propre clé, différente de celle de la production.

**Étape 4 – gitleaks en CI et en pre-commit**

Le job « Secrets (gitleaks) » de `.github/workflows/security.yml` (PR [#19](https://github.com/Stephane-Dedu/vincitasks/pull/19)) tourne sur chaque PR, sur `main`, à la demande, et chaque lundi pour une analyse complète.

**Le job échoue-t-il alors que les secrets ont été retirés ?** Tout dépend de ce qu'il analyse :

- **sur une PR, il passe** : gitleaks-action n'analyse que les commits de la PR (`--log-opts … <sha>^..<sha>`, 1 commit sur la PR #19), et aucun n'ajoute de secret ;
- **en analyse complète, il échoue** (`workflow_dispatch`, et le lundi via `schedule`) : 45 commits analysés, 2 secrets trouvés dans le commit initial `39c4f30`. Retirer un secret du code ajoute seulement un nouveau commit : l'ancien, avec le secret, reste dans l'historique, et `fetch-depth: 0` donne à gitleaks tout cet historique.
- **sur un push dans `main`, il passe… sans rien analyser** : le log indique « 0 commits scanned ». gitleaks-action exclut les commits de fusion (`--no-merges`) et ne suit que le premier parent (`--first-parent`). Or, sur `main`, tout arrive par fusion de PR. La protection repose donc en réalité sur l'analyse des PR et sur l'analyse complète du lundi. Ça reste solide tant que tout passe par une PR, ce que le ruleset de `main` impose, mais ce job « vert » sur `main` ne prouve rien à lui seul.

![Analyse complète en échec](docs/captures/jour3a-etape4-scan-complet-run.png)

![Les deux secrets trouvés dans l'historique](docs/captures/jour3a-etape4-scan-complet-echec.png)

J'ai donc ajouté un `.gitleaksignore` (PR [#20](https://github.com/Stephane-Dedu/vincitasks/pull/20)) qui liste les **empreintes** des deux secrets révoqués (`commit:fichier:règle:ligne`), avec leur date de révocation (2026-12-02). Seules ces occurrences précises sont ignorées : un nouveau secret, même identique, sur une autre ligne ou dans un autre commit, reste détecté. Après cela, l'analyse complète passe (48 commits, `no leaks found`) :

![Analyse complète après .gitleaksignore](docs/captures/jour3a-etape4-scan-complet-ok.png)

Au passage, la CI utilisait gitleaks 8.24.3 et mon poste la 8.30.1. Ces deux versions ne rendent pas le même verdict, puisque la ligne 9 n'est détectée que par la 8.24.3. J'ai donc figé la même version partout : `GITLEAKS_VERSION: "8.24.3"` dans la CI, et `rev: v8.24.3` pour le hook pre-commit.

Le hook `gitleaks` s'ajoute à `ruff` dans `.pre-commit-config.yaml`. J'ai tenté de commiter un faux jeton `ghp_` suivi de 36 caractères aléatoires : le commit est refusé (règle `github-pat`) et `HEAD` ne bouge pas. Le jeton est généré dans une variable et masqué par `--redact`, il n'apparaît nulle part.

![Commit refusé par le hook gitleaks](docs/captures/jour3a-etape4-precommit-refus.png)

Petite surprise pendant ce test : mon premier faux jeton, une suite triviale (`ghp_1234567890abc…xyz`), **n'a pas été détecté**, et le commit est passé (je l'ai aussitôt supprimé, sans le pousser). gitleaks n'a pas retenu cette valeur (sans doute parce qu'une suite aussi régulière ressemble à un exemple), alors qu'il détecte bien un jeton aléatoire de même format. Pour tester un outil de détection, il faut donc des valeurs réalistes.

Enfin, le secret scanning et la push protection de GitHub sont **déjà activés** (par défaut sur un dépôt public), mais ne lèvent **aucune alerte** : GitHub ne signale que des secrets au format exact d'un fournisseur, et la fausse clé `AKIA…` ne respecte pas le format AWS. Un troisième outil, donc un troisième résultat.

![Secret scanning et push protection](docs/captures/jour3a-etape4-secret-scanning.png)

**Étape 5 – durcir les workflows**

PR [#21](https://github.com/Stephane-Dedu/vincitasks/pull/21), appliquée aux 4 workflows (`ci.yml`, `cd.yml`, `rollback.yml`, `security.yml`) :

- **`permissions: {}` au niveau du workflow**, puis les droits nécessaires job par job. `ci.yml` avait encore `contents: read` en global, je l'ai déplacé sur les jobs `lint` et `test`. Ainsi, un job ajouté plus tard n'hérite d'aucun droit par défaut.
- **`persist-credentials: false` sur les 7 `actions/checkout`** : aucun job ne pousse dans le dépôt. Sans cette option, le jeton reste dans la configuration Git du runner, où n'importe quelle étape ou action compromise peut le lire.
- **toutes les actions épinglées par SHA de commit complet**, avec la version en commentaire (8 actions, 18 utilisations), et pas seulement `checkout` et `setup-python`. Un tag comme `v4` peut être déplacé vers un autre code : c'est ce qui s'est passé en mars 2025 avec `tj-actions/changed-files`, dont les tags ont été redirigés vers un commit qui affichait les secrets des pipelines dans les logs. Un SHA désigne un code immuable. J'ai vérifié que chaque SHA est bien un commit de l'action, et la CI comme le CD fonctionnent avec ces versions épinglées.
- **aucune commande `run:` n'utilise `${{ github.event… }}`** : sur les 17 étapes `run:`, aucune n'interpole d'expression. La seule utilisation de `github.event` (le nom de l'auteur du commit, que n'importe qui peut choisir) passe par `env:`, ce qui empêche toute injection de commande.

![Audit des workflows durcis](docs/captures/jour3a-etape5-durcissement.png)

**Étape 6 – Dependabot**

`.github/dependabot.yml` (PR [#22](https://github.com/Stephane-Dedu/vincitasks/pull/22)) couvre `pip`, `github-actions` et `docker` en hebdomadaire, avec des messages au format Conventional Commits (`chore(deps): …`). Dependabot a aussitôt ouvert **13 PR**, que je n'ai pas fusionnées comme demandé :

![PR ouvertes par Dependabot](docs/captures/jour3a-etape6-dependabot-ui.png)

![Liste des PR Dependabot et état de leurs checks](docs/captures/jour3a-etape6-dependabot.png)

Ce que j'en retiens :

- **pip** : 5 PR, la limite par défaut de PR ouvertes par écosystème. Flask, gunicorn, pytest et ruff sont eux aussi en retard, mais attendront qu'une place se libère. Trois de ces PR corrigent des **vulnérabilités connues** d'après pip-audit : Werkzeug 3.0.3 (#34), Jinja2 3.1.4 (#32) et requests 2.31.0 (#31). Ce sont elles qu'il faudra traiter en premier pour respecter la R3.
- **github-actions** : 7 PR, toutes des **montées de version majeure** (par exemple `checkout` de v4 à v7). Elles mettent à jour le SHA et le commentaire de version (`# v4.4.0` → `# v7.0.1`), et régleraient au passage l'avertissement Node.js 20 vu depuis le Jour 1, puisque ces nouvelles versions tournent sur Node.js 24.
- **docker** : `python:3.12-slim` vers `3.15-slim`, un changement de version de Python qui mérite une vraie revue.
- toutes les PR passent la CI et gitleaks. Cependant, **vert ne veut pas dire sûr** : notre CI de PR ne construit pas l'image Docker et n'exécute pas les actions `docker/*`, qui ne tournent que dans le CD. Les PR #23 (image de base) et #25, #28, #29, #30 (actions `docker/*`) ne sont donc pas réellement testées avant fusion, contrairement à #24, #26 et #27, dont les actions tournent dans la CI. Il faudrait ajouter un build de l'image (sans push) sur les PR.

### Règles de la PSSI couvertes par la partie A

| Règle | Ce qui est en place |
|---|---|
| R1 – aucun secret dans le code ni l'historique | secrets retirés du code, détection gitleaks en CI (PR, `main`, analyse complète hebdomadaire) et en pre-commit, push protection GitHub, procédure de révocation. **Écart** : les secrets révoqués restent dans l'historique, documentés dans `.gitleaksignore`. C'est un choix argumenté (étape 2) qui relèverait d'une dérogation R8. |
| R3 – pas de vulnérabilité haute ou critique corrigeable | Dependabot hebdomadaire. Les correctifs de Werkzeug, Jinja2 et requests sont proposés mais pas encore fusionnés : à traiter. |
| R7 – moindre privilège et coffre à secrets | `permissions: {}` partout et droits job par job, `persist-credentials: false`, `SECRET_KEY` dans les secrets de l'environnement `production`. |

### Partie B – Pipeline de sécurité

**Étape 7 – compléter `security.yml`**

`security.yml` (PR [#37](https://github.com/Stephane-Dedu/vincitasks/pull/37)) se déclenchait déjà sur un push dans `main`, sur les PR vers `main`, chaque lundi (`cron: "0 6 * * 1"`) et à la demande. J'y ai ajouté quatre jobs, qui tournent **en parallèle** du job `secrets` (aucun `needs`) :

| Job | Outil et configuration | Bloquant | Règle PSSI |
|---|---|---|---|
| `sast` – SAST (Semgrep) | conteneur `semgrep/semgrep`, `semgrep scan --config p/python --config p/owasp-top-ten --sarif --output semgrep.sarif`, puis `upload-sarif` vers Code scanning | non (rapport) | R4 |
| `bandit` – SAST (Bandit) | `bandit -r app wsgi.py --severity-level medium` | **oui** | R4 |
| `sca` – SCA (pip-audit, Trivy) | `pip-audit -r requirements.txt`, puis Trivy `fs` en `HIGH,CRITICAL`, `ignore-unfixed: true`, `exit-code: "1"` | **oui** | R3 |
| `image` – Image (Trivy, SBOM) | `docker build`, Trivy sur l'image (mêmes seuils), puis SBOM CycloneDX archivé avec `upload-artifact` (`retention-days: 90`) | **oui** | R5, R6, R10 |

J'ai appliqué les mêmes règles de durcissement qu'à l'étape 5 :
- chaque job n'a que `contents: read`, et seul `sast` reçoit en plus `security-events: write`, nécessaire pour publier le rapport SARIF ;
- les nouvelles actions (`codeql-action/upload-sarif`, `trivy-action`) sont épinglées par SHA de commit vérifié, et l'image Semgrep l'est par digest ;
- `bandit` et `pip-audit` sont installés en version figée ;
- aucune commande `run:` n'utilise d'expression `${{ }}` : l'image est construite avec la variable `GITHUB_SHA`.

Le job `sast` n'est pas bloquant car `semgrep scan` sans `--error` renvoie 0 même s'il trouve des problèmes. Le rapport est quand même envoyé dans Code scanning, même si l'analyse plante (`success() || failure()`).

Côté `image`, le SBOM est produit et archivé **même si l'analyse Trivy échoue** : l'inventaire d'une image bloquée reste utile. Sur le code actuel, il recense 104 composants (CycloneDX 1.6) : 87 paquets Debian, 16 paquets Python et le système. On y retrouve les versions vulnérables listées plus bas, et c'est tout l'intérêt d'un SBOM : répondre en une minute à « sommes-nous concernés par telle CVE ? ». L'artefact expire le 2027-03-02, soit 90 jours après sa création (R6 et R10).

**Étape 8 – rendre les contrôles obligatoires**

J'ai ajouté `Secrets (gitleaks)`, `SAST (Bandit)`, `SCA (pip-audit, Trivy)` et `Image (Trivy, SBOM)` aux checks obligatoires du ruleset de `main`. Ils s'ajoutent aux trois de la CI, soit 7 checks, toujours sans contournement possible et avec obligation d'être à jour avec `main` :

![Checks obligatoires de main](docs/captures/jour3b-etape8-checks-requis.png)

J'ai ensuite lancé le workflow sur le code actuel de `main`. Le verdict est clair : il **échoue**. `SAST (Bandit)`, `SCA (pip-audit, Trivy)` et `Image (Trivy, SBOM)` sont en échec ; `Secrets (gitleaks)` et `SAST (Semgrep)` passent.

![Workflow Sécurité en échec sur main](docs/captures/jour3b-etape8-run-echec.png)

![Problèmes détectés par chaque outil](docs/captures/jour3b-etape8-problemes.png)

Liste des problèmes détectés :

| Outil | Règle ou CVE | Fichier | Sévérité |
|---|---|---|---|
| Bandit | `B608` hardcoded_sql_expressions (injection SQL) | `app/routes.py:72` | Medium |
| Bandit | `B506` yaml_load (`yaml.load` non sûr) | `app/routes.py:80` | Medium |
| Bandit | `B104` hardcoded_bind_all_interfaces (écoute sur `0.0.0.0`) | `wsgi.py:6` | Medium |
| pip-audit | Werkzeug 3.0.3 : 7 vulnérabilités, dont CVE-2024-49766, CVE-2024-49767, CVE-2025-66221, CVE-2026-21860, CVE-2026-27199, CVE-2026-102598 (corrigées en 3.1.9) | `requirements.txt` | Medium |
| pip-audit | Jinja2 3.1.4 : CVE-2024-56201, CVE-2024-56326, CVE-2025-27516 (corrigées en 3.1.6) | `requirements.txt` | Medium |
| pip-audit | requests 2.31.0 : CVE-2024-35195, CVE-2024-47081, CVE-2026-25645 (corrigées en 2.33.0) | `requirements.txt` | Medium |
| pip-audit | Flask 3.0.3 : CVE-2026-27205 (corrigée en 3.1.3) | `requirements.txt` | Low |
| Trivy (image) | `CVE-2026-124851`, `libzstd1` 1.5.7+dfsg-1 (corrigée en 1.5.7+dfsg-1+deb13u1) | image de base `python:3.12-slim` (Debian 13.8) | **High** |
| Semgrep (non bloquant) | `tainted-sql-string` | `app/routes.py:72` | error |
| Semgrep (non bloquant) | `avoid-pyyaml-load` | `app/routes.py:80` | error |
| Semgrep (non bloquant) | `avoid_app_run_with_bad_host` | `wsgi.py:6` | warning |
| Semgrep (non bloquant) | `dependabot-missing-cooldown` (×3) | `.github/dependabot.yml:6, 15, 24` | warning |

Les sévérités des dépendances viennent de Trivy, car pip-audit n'en affiche pas. Trivy `fs`, lui, ne trouve **aucune** vulnérabilité HIGH ou CRITICAL corrigeable : son étape passe, et c'est pip-audit qui fait échouer le job `sca`.

Ce que j'en retiens :

- **Bandit et Semgrep convergent sur les trois problèmes du code**, avec des règles différentes. Semgrep va plus loin sur l'injection SQL : son analyse de flux (`tainted-sql-string`) suit la donnée depuis le paramètre `q` de la requête jusqu'à la requête SQL. Ce n'est donc pas une alerte théorique, la faille est exploitable. Même chose pour `yaml.load` sur le corps de la requête, qui permet d'instancier des objets Python arbitraires. Ni l'un ni l'autre ne signale en revanche le `debug=True` de `wsgi.py`, alors que le débogueur de Werkzeug exposé, c'est une exécution de code à distance. Ce serveur de développement n'est heureusement pas celui de l'image, qui utilise gunicorn.
- **pip-audit et Trivy voient les mêmes vulnérabilités, mais n'appliquent pas la même politique.** Les 13 vulnérabilités connues des dépendances sont toutes MEDIUM ou LOW. Trivy, réglé sur la R3 (haute ou critique avec correctif), les laisse passer ; pip-audit n'a pas de seuil et bloque sur la moindre. Notre pipeline est donc plus strict que la PSSI. Je pense que c'est le bon choix tant que les correctifs sont de simples montées de version mineures, déjà proposées par Dependabot (#34, #32, #31). Assouplir pip-audit avec `--ignore-vuln` relèverait d'une dérogation R8.
- **La seule vulnérabilité HIGH vient de l'image de base**, pas de notre code : `libzstd1` dans Debian 13.8. Elle se corrige en reconstruisant sur une image `python:3.12-slim` à jour, ce qui est exactement l'objet de la règle R5 (« image de base minimale maintenue »).
- Semgrep apporte aussi un point inattendu sur la chaîne d'approvisionnement : sans `cooldown` dans `dependabot.yml`, une version publiée il y a une heure peut être proposée immédiatement, alors que la plupart des paquets piégés sont repérés et retirés en quelques jours.
- Dans Security › Code scanning, les 6 alertes Semgrep sont listées par fichier et par ligne (récupérées ici via l'API, la page n'étant visible qu'en étant connecté).

**Conséquence** : `main` est désormais « rouge » vis-à-vis des contrôles obligatoires. Plus aucune PR ne peut être fusionnée tant que ces problèmes ne sont pas corrigés, y compris celle de ce rapport ([#38](https://github.com/Stephane-Dedu/vincitasks/pull/38)), refusée avec « 3 of 7 required status checks are failing ». C'est exactement le rôle d'un contrôle bloquant.

![La PR du rapport bloquée par les contrôles obligatoires](docs/captures/jour3b-etape8-pr-bloquee.png)

### Règles de la PSSI couvertes par la partie B

| Règle | Ce qui est en place |
|---|---|
| R3 – pas de vulnérabilité haute ou critique corrigeable | `sca` (pip-audit et Trivy `fs`) et `image` (Trivy) bloquants et obligatoires. **Écart actuel** : `libzstd1` (HIGH) dans l'image de base. |
| R4 – analyse de sécurité automatisée, moyenne et plus bloquante | Bandit `--severity-level medium` bloquant et obligatoire ; Semgrep en rapport dans Code scanning. **Écart actuel** : 3 anomalies moyennes dans le code. |
| R5 – image minimale, non root, analysée avant publication | image `python:3.12-slim`, utilisateur 10001 (Jour 2), analyse Trivy à chaque PR. **Limite** : le CD publie encore l'image sur `main` sans attendre le job `image` de `security.yml`. Il faudrait faire dépendre la publication du scan. |
| R6 – SBOM conservé pour chaque version livrée | SBOM CycloneDX produit à chaque exécution et conservé 90 jours. **Limite** : il est rattaché au run de sécurité, pas à la version publiée. Le générer aussi dans le CD sur les tags et le joindre à la release GitHub répondrait pleinement à la règle. |
| R10 – journaux et preuves conservés 90 jours | SBOM et rapports archivés 90 jours. La rétention des journaux et artefacts du dépôt est réglée à 90 jours, le maximum autorisé (vérifié via l'API `artifact-and-log-retention`). |

### Partie C – Remédiation, non-régression et conformité

Toutes les corrections sont dans une seule PR ([#39](https://github.com/Stephane-Dedu/vincitasks/pull/39), branche `fix/securite`). Avec 7 checks obligatoires, une PR qui n'aurait corrigé que le code serait restée bloquée par `sca` et `image`, et inversement. J'ai donc tout regroupé, mais en commits séparés : un par faille et par étape.

**Étape 9 – corriger le code, le test d'abord**

Pour chaque faille, j'ai d'abord écrit un test dans `tests/test_security.py`, constaté qu'il échouait sur l'ancien code et commité ce test seul. Ensuite seulement, j'ai écrit la correction. L'historique de la branche garde cette trace : chaque commit `test:` en échec est suivi du commit `fix:` qui le fait passer.

| Faille (outils) | Test de non-régression | Échec sur l'ancien code | Correction |
|---|---|---|---|
| Injection SQL dans la recherche (Bandit B608, Semgrep `tainted-sql-string`) | `?q=' OR '1'='1` ne doit renvoyer aucune tâche | les 2 tâches sont renvoyées, dont la « Tâche confidentielle » | requête paramétrée : `LIKE ?` avec `f"%{q}%"` en paramètre |
| Import YAML non sûr (Bandit B506, Semgrep `avoid-pyyaml-load`) | un document `!!python/object/apply:os.system ["true"]` doit être refusé (400) | `201` : la commande est **exécutée** sur le serveur, puis le document est accepté | `yaml.safe_load`, puis 400 si le document est invalide ou n'est pas une liste |
| Serveur de développement (Bandit B104, Semgrep `avoid_app_run_with_bad_host`) | `app.run()` dans `wsgi.py` sans `debug=True` ni `host="0.0.0.0"` (analyse de l'AST) | `AssertionError: debug=True` | `app.run(host="127.0.0.1", port=8000)`, sans débogueur |
| Dependabot sans délai (Semgrep `dependabot-missing-cooldown`) | chaque écosystème a un `cooldown` d'au moins 7 jours | `pip : cooldown de 0 jour(s)` | `cooldown: default-days: 7` (les mises à jour de sécurité ne sont pas retardées) |

![Les tests échouent sur l'ancien code, puis passent après correction](docs/captures/jour3c-etape9-tdd.png)

Le test du serveur de développement ne peut pas passer par une requête HTTP : il lit le code de `wsgi.py` et inspecte les arguments de `app.run()`. J'ai aussi ajouté un test fonctionnel de l'import YAML (une liste de titres est bien importée), pour vérifier que la correction de sécurité ne casse pas la fonctionnalité. Au total, 14 tests passent. Enfin, j'ai vérifié les corrections sur la vraie image : l'injection renvoie `[]` et le document YAML malveillant reçoit un `400`.

**Étape 10 – mettre à jour les dépendances**

`requirements.txt` passe à Flask 3.1.3, Werkzeug 3.1.9, Jinja2 3.1.6, PyYAML 6.0.4 et requests 2.34.2. Ce sont les versions proposées par Dependabot, plus Flask, que pip-audit signalait mais que Dependabot n'avait pas encore proposé à cause de sa limite de 5 PR. Je n'ai pas changé gunicorn 22.0.0 : aucun outil ne le signalait, et j'ai vérifié qu'il n'a aucune vulnérabilité connue dans la base OSV. Les tests passent et **pip-audit ne remonte plus rien**. J'en ai profité pour auditer aussi `requirements-dev.txt` : pytest 8.3.3 avait une vulnérabilité, je l'ai passé en 9.2.0, même s'il n'est pas livré dans l'image. Après la fusion, Dependabot a fermé de lui-même ses PR #31 à #34, devenues inutiles.

![Dépendances mises à jour et pip-audit sans résultat](docs/captures/jour3c-etape10-dependances.png)

Restait la vulnérabilité HIGH de l'image. J'ai d'abord vérifié la dernière `python:3.12-slim` officielle, construite le 24/11 : elle contient toujours `libzstd1` vulnérable, alors que le correctif est publié chez Debian (`1.5.7+dfsg-1+deb13u1`). Attendre une nouvelle image officielle aurait laissé la faille ouverte. J'ai donc ajouté un `apt-get upgrade` dans l'image finale. Le compromis : la construction est un peu moins reproductible (les paquets installés dépendent du jour du build), mais les correctifs de sécurité arrivent sans attendre l'image officielle.

![Image corrigée : plus de vulnérabilité HIGH ou CRITICAL](docs/captures/jour3c-image-corrigee.png)

Résultat : la PR #39 passe **les 7 checks obligatoires**. Après sa fusion, `security.yml` est entièrement vert sur `main`, et GitHub a fermé de lui-même les **6 alertes de Code scanning**, qui passent en `fixed`. Le rapport de la partie B (PR #38), bloqué jusque-là, est redevenu fusionnable.

![PR des corrections : tous les checks passent](docs/captures/jour3c-pr-verte.png)

![Workflow Sécurité vert sur main](docs/captures/jour3c-main-run.png)

![main au vert et alertes Code scanning fermées](docs/captures/jour3c-main-vert.png)

**Étape 11 – documenter une exception**

Aucune vulnérabilité sans correctif applicable ne subsiste. Le `.trivyignore` contient donc une exception **fictive**, avec un identifiant inexistant (`CVE-0000-00000`) qui ne masque rien. Elle montre le format attendu : l'identifiant, la justification (pourquoi on ne corrige pas tout de suite et ce qui limite le risque), la validation par le RSSI et la date d'expiration, à 30 jours au plus (R8).

J'utilise le suffixe `exp:2027-01-01` de Trivy : passé cette date, l'exception ne s'applique plus et la vulnérabilité redevient bloquante, sans que personne ait à y penser. Je l'ai démontré sur l'image de base vulnérable. Sans exception, la CVE bloque ; avec une exception valide, elle est ignorée ; avec une exception expirée (`exp:2026-11-01`), elle **bloque de nouveau**.

![Une exception expirée redevient bloquante](docs/captures/jour3c-etape11-expiration.png)

**Étape 12 – matrice de conformité PSSI**

| Règle | Contrôle automatisé | Où dans le pipeline | Preuve produite | Limite ou risque résiduel |
|---|---|---|---|---|
| **R1** – aucun secret dans le code ni l'historique, révocation sous 24 h | gitleaks (8.24.3) sur les commits de chaque PR et sur tout l'historique (lundi et à la demande) ; hook pre-commit gitleaks ; secret scanning et push protection GitHub | `security.yml` › `secrets` (check obligatoire) ; `.pre-commit-config.yaml` ; paramètres du dépôt | logs du job (`no leaks found`), rapport SARIF archivé 90 jours, `.gitleaksignore` daté | les secrets révoqués restent dans l'historique (choix argumenté, qui demande une dérogation R8) ; sur `main`, gitleaks-action n'analyse aucun commit (fusions) ; faux négatifs (`SECRET_KEY` lisible, valeurs trop régulières) ; hook contournable (`--no-verify`) ; la révocation sous 24 h reste un processus humain |
| **R2** – revue par une personne distincte et approbation tracée avant déploiement | PR obligatoire, signée et vérifiée par la CI ; approbation obligatoire de l'environnement `production` | ruleset de `main` ; environnement `production` | historique des PR ; journal des approbations de déploiement (`approvals` de chaque run) | **partiellement couverte** : seul sur le dépôt, aucune approbation de PR n'est exigée et j'approuve moi-même la production (« Prevent self-review » désactivé). L'outil ne garantit donc pas une personne distincte. **Proposition** : en équipe, 1 approbation, revue des Code Owners et « Prevent self-review » activé en production ; d'ici là, dérogation R8 |
| **R3** – pas de vulnérabilité haute ou critique corrigeable en production | Trivy `fs` et image (HIGH, CRITICAL, corrigeables), pip-audit (toutes sévérités), Dependabot hebdomadaire | `security.yml` › `sca` et `image` (checks obligatoires) ; `dependabot.yml` | logs Trivy et pip-audit ; PR Dependabot | le CD reconstruit et publie sa propre image, qui n'est pas rescannée ; une CVE publiée après la livraison n'est vue qu'au prochain run, et le scan du lundi porte sur `main`, pas sur l'image en production ; alertes Dependabot désactivées. **Proposition** : scanner l'image publiée, par digest, dans le CD avant tout déploiement, et rescanner chaque semaine l'image en production |
| **R4** – analyse de sécurité à chaque modification, moyenne et plus bloquante | Bandit `--severity-level medium` (bloquant) ; Semgrep `p/python` et `p/owasp-top-ten` (rapport SARIF) | `security.yml` › `bandit` (obligatoire) et `sast` | logs Bandit ; alertes Code scanning (6 ouvertes en partie B, 6 `fixed` après correction) | Semgrep n'est pas bloquant : une anomalie qu'il serait seul à voir passerait. Aucun des outils n'a vu le `debug=True` (couvert depuis par un test). **Proposition** : Semgrep bloquant sur la sévérité ERROR, et une règle personnalisée qui interdit `debug=True` |
| **R5** – image minimale maintenue, non root, analysée avant publication | `python:3.12-slim` et `apt-get upgrade`, `USER 10001` ; Trivy sur l'image construite | `Dockerfile` ; `security.yml` › `image` (obligatoire) ; Dependabot `docker` | logs Trivy de l'image ; `id` dans le conteneur (Jour 2) | l'analyse « avant publication » n'a lieu que sur la PR : `cd.yml` reconstruit puis publie sans rescanner ; `apt-get upgrade` rend le build moins reproductible. **Proposition** : construire, scanner puis pousser dans le même job du CD |
| **R6** – SBOM produit et conservé pour chaque version livrée | SBOM CycloneDX (Trivy) de l'image | `security.yml` › `image` | artefact `sbom-cyclonedx`, conservé 90 jours (104 composants sur l'image analysée en partie B) | le SBOM est rattaché au run de sécurité, pas à la version livrée, et disparaît après 90 jours alors qu'une version vit souvent plus longtemps. **Proposition** : le générer dans le CD sur les tags et le joindre à la release GitHub, avec une attestation signée |
| **R7** – moindre privilège ; secrets dans un coffre | `permissions: {}` et droits par job, `persist-credentials: false`, actions épinglées par SHA, `GITHUB_TOKEN` éphémère ; `SECRET_KEY` dans les secrets de l'environnement `production` | les 4 workflows ; environnement `production` | fichiers de workflow versionnés, revus en PR ; `actionlint` | rien n'empêche un futur workflow de réintroduire des droits trop larges ; les secrets d'environnement GitHub forment un coffre minimal (pas de rotation automatique) ; un seul compte administrateur. **Proposition** : un linter de sécurité des workflows en CI (`zizmor`, `actionlint`), et OIDC plutôt que des secrets statiques |
| **R8** – dérogation justifiée, validée par le RSSI, 30 jours maximum | expiration des exceptions appliquée par Trivy (`exp:`) | `.trivyignore` (lu par `sca` et `image`) ; `.gitleaksignore` | fichiers d'exception versionnés et datés ; démonstration de l'expiration | **partiellement couverte** : la validation par le RSSI n'est qu'un commentaire, que rien ne vérifie ; `.gitleaksignore` et `pip-audit --ignore-vuln` n'ont pas d'expiration. **Proposition** : rendre le RSSI Code Owner de ces fichiers (revue obligatoire), et un check qui refuse toute exception sans date ou de plus de 30 jours |
| **R9** – tests de sécurité dynamiques (DAST) sur la recette avant la production | aucun | — | — | **non couverte**. **Proposition** : un job DAST (OWASP ZAP baseline ou API scan) dans `cd.yml` après `deploy-recette`, bloquant pour `deploy-production`, qui en dépendrait (`needs`) |
| **R10** – journaux et preuves conservés au moins 90 jours | rétention des journaux et artefacts réglée à 90 jours ; `retention-days: 90` sur le SBOM | paramètres du dépôt ; `security.yml` | API `artifact-and-log-retention` : 90 jours | 90 jours est à la fois le minimum exigé et le maximum de GitHub pour un dépôt public : tout disparaît au 91e jour, sans marge. **Proposition** : exporter rapports, SBOM et journaux vers un stockage d'archivage non modifiable (par exemple un bucket avec verrouillage des objets) |

En conclusion, le pipeline applique et prouve automatiquement R1, R3, R4, R5, R6, R7 et R10. R2 et R8 reposent encore en partie sur l'humain, et R9 n'est pas couverte. Le point le plus important à corriger : **l'image livrée n'est pas exactement celle qui a été analysée**, car le CD reconstruit la sienne. Faire publier par le CD l'image scannée, par digest, fermerait à la fois l'écart R3 et l'écart R5.

## Jour 4 – DAST, non-régression, performance du pipeline
