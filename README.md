# VinciTasks

![CI](https://github.com/Stephane-Dedu/vincitasks/actions/workflows/ci.yml/badge.svg)

API de gestion de tâches utilisée comme fil rouge du module **CI/CD – M1** (Mastère DevOps, Sup de Vinci 2026-2027).

## Lancer en local

```bash
python -m venv .venv
source .venv/bin/activate        # Windows : .venv\Scripts\activate
pip install -r requirements-dev.txt
pre-commit install               # ruff, gitleaks et Semgrep (workflows) avant chaque commit
pytest                           # tests
ruff check .                     # analyse de style
python wsgi.py                   # API sur http://localhost:8000
```

## Points d'entrée

| Méthode | Route | Rôle |
|---|---|---|
| GET | /health | État et version de l'application |
| GET | /tasks | Liste des tâches |
| POST | /tasks | Crée une tâche `{"title": "...", "priority": "basse\|normale\|haute"}` (priorité par défaut : `normale`) |
| GET | /tasks/<id> | Détail d'une tâche |
| POST | /tasks/<id>/done | Marque une tâche comme terminée |
| GET | /tasks/search?q= | Recherche par titre |
| POST | /tasks/import | Import YAML d'une liste de titres |

## Démo de soutenance

`scripts/demo.sh` rejoue en une minute trois preuves du projet, sans modifier le dépôt (copies jetables avec `git worktree`) :

1. les en-têtes de sécurité ajoutés après le scan OWASP ZAP ;
2. le test IAST, en échec sur le code de départ (`39c4f30`) puis en succès sur le code actuel ;
3. le hook pre-commit Semgrep, qui refuse le motif ayant bloqué la PR #42.

```bash
bash scripts/demo.sh --verifier   # avant la soutenance, avec du réseau : prérequis et règles Semgrep en cache
bash scripts/demo.sh              # la démo, Entrée pour passer à l'étape suivante
DEMO_AUTO=1 bash scripts/demo.sh  # répétition sans pause (ajouter DEMO_HORS_LIGNE=1 pour simuler l'absence de réseau)
```
