#!/usr/bin/env bash
# Démo de soutenance (environ 1 minute) : rejoue en direct trois preuves du projet.
#   1. les en-têtes de sécurité ajoutés après le scan ZAP (Jour 4, étape 2) ;
#   2. le test IAST : échec sur le code de départ, succès sur le code actuel (Jour 4, étape 3) ;
#   3. le hook pre-commit Semgrep refuse le motif qui a bloqué la PR #42 (Jour 4, étape 6).
#
# Le dépôt n'est jamais modifié : les étapes 2 et 3 travaillent dans des copies jetables
# (git worktree), supprimées à la fin, même en cas d'erreur ou de Ctrl+C.
#
# Usage :
#   bash scripts/demo.sh --verifier   à lancer avant la soutenance, avec du réseau : vérifie
#                                     les prérequis et met en cache les règles Semgrep
#   bash scripts/demo.sh              la démo, étape par étape (Entrée pour avancer)
#   DEMO_AUTO=1 bash scripts/demo.sh  sans pause, pour la répéter ; code retour 0 si tout est conforme
#   DEMO_HORS_LIGNE=1 …               simule l'absence de réseau (règles Semgrep lues dans le cache)
# Les fonctions de contrôle et de nettoyage sont appelées indirectement (controle, trap)
# shellcheck disable=SC2329
set -euo pipefail

RACINE="$(git rev-parse --show-toplevel)"
VENV="$RACINE/.venv/bin"
COMMIT_DEPART="39c4f30"   # code de départ du TP, avant toute correction
PORT="${DEMO_PORT:-8765}"
CACHE="${XDG_CACHE_HOME:-$HOME/.cache}/vincitasks-demo"
REGLES="$CACHE/semgrep-github-actions.yml"
URL_REGLES="https://semgrep.dev/c/p/github-actions"

if [ -t 1 ]; then
  COULEUR=always; GRAS=$'\e[1m'; VERT=$'\e[32m'; ROUGE=$'\e[31m'; GRIS=$'\e[2m'; RAZ=$'\e[0m'
else
  COULEUR=never; GRAS=""; VERT=""; ROUGE=""; GRIS=""; RAZ=""
fi

titre()   { printf '\n%s== %s ==%s\n' "$GRAS" "$1" "$RAZ"; }
montrer() { printf '%s$ %s%s\n' "$GRIS" "$1" "$RAZ"; }
ok()      { printf '%s✔ %s%s\n' "$VERT" "$1" "$RAZ"; }
ko()      { printf '%s✘ %s%s\n' "$ROUGE" "$1" "$RAZ"; }
pause()   { if [ "${DEMO_AUTO:-0}" != 1 ]; then read -r -p "${GRIS}  (Entrée)${RAZ}" _ || true; fi; }

# ---------------------------------------------------------------------------
# Vérification des prérequis, à faire avant la soutenance
# ---------------------------------------------------------------------------
python_ok()  { [ -x "$VENV/python" ] && "$VENV/python" -c "import pytest, gunicorn" 2>/dev/null; }
hook_ok()    { [ -x "$VENV/pre-commit" ] && [ -f "$(git -C "$RACINE" rev-parse --path-format=absolute --git-common-dir)/hooks/pre-commit" ]; }
depart_ok()  { git -C "$RACINE" cat-file -e "$COMMIT_DEPART^{commit}" 2>/dev/null; }
port_libre() { ! curl -s --max-time 2 -o /dev/null "http://127.0.0.1:$PORT/"; }
regles_ok()  {
  mkdir -p "$CACHE"
  if curl -fsSL --max-time 10 -o "$REGLES.tmp" "$URL_REGLES"; then
    mv "$REGLES.tmp" "$REGLES"
  else
    rm -f "$REGLES.tmp"
  fi
  [ -s "$REGLES" ]
}
# Installe aussi l'environnement du hook s'il manque (téléchargement à faire avant la soutenance)
semgrep_ok() { (cd "$RACINE" && "$VENV/pre-commit" run semgrep --files .github/workflows/dast.yml >/dev/null 2>&1); }

erreurs=0
controle() {  # controle "message si conforme" "message sinon" commande…
  local si_ok="$1" si_ko="$2"
  shift 2
  if "$@"; then ok "$si_ok"; else ko "$si_ko"; erreurs=1; fi
}

verifier() {
  controle "environnement Python (.venv avec pytest et gunicorn)" \
    "environnement Python : installer requirements-dev.txt dans .venv" python_ok
  controle "hook pre-commit installé" "hook pre-commit : lancer .venv/bin/pre-commit install" hook_ok
  controle "commit de départ $COMMIT_DEPART présent" "commit de départ $COMMIT_DEPART introuvable" depart_ok
  controle "port $PORT libre" "port $PORT occupé : en choisir un autre avec DEMO_PORT" port_libre
  controle "règles Semgrep en cache pour une démo hors ligne ($REGLES)" \
    "règles Semgrep : ni réseau ni cache" regles_ok
  controle "hook Semgrep opérationnel" "le hook Semgrep ne passe pas sur dast.yml" semgrep_ok
  if [ "$erreurs" = 0 ]; then ok "prêt pour la démo"; else ko "corriger les points ci-dessus avant la démo"; fi
  return "$erreurs"
}

if [ "${1:-}" = "--verifier" ]; then
  verifier
  exit $?
fi

# ---------------------------------------------------------------------------
# Démo
# ---------------------------------------------------------------------------
TMP="$(mktemp -d "${TMPDIR:-/tmp}/vincitasks-demo.XXXXXX")"
PID_APP=""
nettoyer() {
  [ -n "$PID_APP" ] && kill "$PID_APP" 2>/dev/null || true
  for wt in depart piege; do
    [ -d "$TMP/$wt" ] && git -C "$RACINE" worktree remove --force "$TMP/$wt" 2>/dev/null || true
  done
  git -C "$RACINE" worktree prune
  rm -rf "$TMP"
}
trap nettoyer EXIT
trap 'exit 130' INT TERM

export PYTHONDONTWRITEBYTECODE=1
conforme=0

# 1. En-têtes de sécurité -----------------------------------------------------
titre "1/3  Les en-têtes ajoutés après le scan ZAP"
VINCITASKS_DB="$TMP/demo.db" APP_VERSION=demo \
  "$VENV/gunicorn" --chdir "$RACINE" -b "127.0.0.1:$PORT" -w 1 wsgi:app >"$TMP/app.log" 2>&1 &
PID_APP=$!
for _ in $(seq 1 50); do
  curl -s -o /dev/null "http://127.0.0.1:$PORT/health" && break
  sleep 0.2
done
montrer "curl -sI http://127.0.0.1:$PORT/tasks"
entetes="$(curl -sI "http://127.0.0.1:$PORT/tasks" | tr -d '\r')"
printf '%s\n' "$entetes" \
  | grep -iE '^(HTTP|x-content-type-options|content-security-policy|cache-control|cross-origin-resource-policy)'
if [ "$(printf '%s\n' "$entetes" \
  | grep -ciE '^(x-content-type-options|content-security-policy|cache-control|cross-origin-resource-policy):')" = 4 ]; then
  ok "les 4 en-têtes sont présents, sur toutes les réponses (ZAP : 0 FAIL)"
else
  ko "en-têtes incomplets"; conforme=1
fi
pause

# 2. IAST ---------------------------------------------------------------------
titre "2/3  Le test IAST détecte l'injection SQL du code de départ"
git -C "$RACINE" worktree add --quiet --detach "$TMP/depart" "$COMMIT_DEPART"
cp "$RACINE/tests/test_iast.py" "$TMP/depart/tests/"
montrer "pytest tests/test_iast.py   # code de départ ($COMMIT_DEPART)"
if (cd "$TMP/depart" && "$VENV/python" -m pytest -q --no-header -p no:cacheprovider --tb=line tests/test_iast.py \
  >"$TMP/iast.log" 2>&1); then
  cat "$TMP/iast.log"
  ko "le test aurait dû échouer sur le code de départ"; conforme=1
else
  # Seulement l'essentiel : la progression, la requête SQL qui contient le marqueur, le bilan
  grep -E '\[100%\]|^E +AssertionError|^[0-9]+ (failed|passed)' "$TMP/iast.log" | sed -E 's/^E +AssertionError: /  /'
  ok "échec attendu : la recherche place la saisie dans le texte SQL"
fi
montrer "pytest tests/test_iast.py   # code actuel"
if (cd "$RACINE" && "$VENV/python" -m pytest -q --no-header -p no:cacheprovider tests/test_iast.py); then
  ok "succès : la saisie ne circule plus que dans les paramètres de la requête"
else
  ko "le test devrait passer sur le code actuel"; conforme=1
fi
pause

# 3. Hook Semgrep ---------------------------------------------------------------
titre "3/3  Le motif de la PR #42 est refusé avant le commit"
git -C "$RACINE" worktree add --quiet --detach "$TMP/piege" HEAD
cd "$TMP/piege"
if [ "${DEMO_HORS_LIGNE:-0}" = 1 ] || ! curl -fsS --max-time 3 -o /dev/null "$URL_REGLES"; then
  if [ -s "$REGLES" ]; then
    # Copie jetable uniquement : sans réseau, le hook lit les règles mises en cache par --verifier
    "$VENV/python" -c 'import sys; p = sys.argv[1]; s = open(p).read(); open(p, "w").write(s.replace("p/github-actions", sys.argv[2]))' \
      .pre-commit-config.yaml "$REGLES"
    printf '%s(hors ligne : règles Semgrep lues dans le cache)%s\n' "$GRIS" "$RAZ"
  else
    ko "pas de réseau et pas de règles en cache : lancer --verifier avant la soutenance"
  fi
fi
# On réintroduit le checkout du commit déclencheur dans le workflow déclenché par workflow_run
"$VENV/python" - .github/workflows/dast.yml <<'PY'
import sys
p = sys.argv[1]
s = open(p, encoding="utf-8").read()
ligne = "          persist-credentials: false\n"
s = s.replace(ligne, ligne + "          ref: ${{ github.event.workflow_run.head_sha }}\n", 1)
open(p, "w", encoding="utf-8").write(s)
PY
montrer "git diff .github/workflows/dast.yml"
git --no-pager diff -U1 --color="$COULEUR" .github/workflows/dast.yml | tail -n +5
montrer "git commit -am 'ci: DAST sur le commit déployé'"
avant="$(git rev-parse HEAD)"
if git -c commit.gpgsign=false commit -qam "ci: DAST sur le commit déployé" >"$TMP/hook.log" 2>&1; then
  ko "le commit aurait dû être refusé"; conforme=1
else
  grep -E 'semgrep|workflow-run-target-code-checkout|Code Finding|Blocking' "$TMP/hook.log" || cat "$TMP/hook.log"
  if [ "$(git rev-parse HEAD)" = "$avant" ] && grep -q workflow-run-target-code-checkout "$TMP/hook.log"; then
    ok "commit refusé par le hook Semgrep : le motif n'arrive même pas jusqu'à la CI"
  else
    ko "refus inattendu (voir ci-dessus)"; conforme=1
  fi
fi
cd "$RACINE"

titre "Fin"
if [ "$conforme" = 0 ]; then ok "les trois preuves sont conformes"; else ko "au moins une étape n'est pas conforme"; fi
exit "$conforme"
