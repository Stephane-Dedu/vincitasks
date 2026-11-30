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

## Jour 3 – Sécurité dans le pipeline (secrets, SAST, SCA)

## Jour 4 – DAST, non-régression, performance du pipeline
