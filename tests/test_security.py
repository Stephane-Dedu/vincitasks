"""Tests de non-régression de sécurité (TP Jour 3, partie C).

Chaque test reproduit une faille détectée par Bandit et Semgrep : il échoue sur
l'ancien code et passe une fois la faille corrigée.
"""

import ast
from pathlib import Path

import yaml

RACINE = Path(__file__).resolve().parent.parent
WSGI = RACINE / "wsgi.py"
DEPENDABOT = RACINE / ".github" / "dependabot.yml"


def test_recherche_injection_sql_ne_renvoie_rien(client):
    """B608 / tainted-sql-string : `q` ne doit jamais être interprété comme du SQL."""
    client.post("/tasks", json={"title": "Tâche confidentielle"})
    client.post("/tasks", json={"title": "Autre tâche"})
    resp = client.get("/tasks/search", query_string={"q": "' OR '1'='1"})
    assert resp.status_code == 200
    assert resp.get_json() == []


def test_import_yaml_refuse_les_objets_python(client):
    """B506 / avoid-pyyaml-load : un document YAML ne doit pas pouvoir exécuter de code.

    Sur l'ancien code (yaml.load), la commande est réellement exécutée sur le serveur :
    on utilise donc la commande inoffensive `true`.
    """
    document = '!!python/object/apply:os.system ["true"]'
    resp = client.post("/tasks/import", data=document, content_type="application/x-yaml")
    assert resp.status_code == 400
    assert client.get("/tasks").get_json() == []


def test_serveur_de_dev_sans_debug_ni_ecoute_sur_toutes_les_interfaces():
    """B104 / avoid_app_run_with_bad_host : `python wsgi.py` ne doit ni activer le
    débogueur (exécution de code à distance) ni écouter sur toutes les interfaces."""
    arbre = ast.parse(WSGI.read_text())
    appels = [
        n for n in ast.walk(arbre)
        if isinstance(n, ast.Call) and getattr(n.func, "attr", None) == "run"
    ]
    assert appels, "app.run() introuvable dans wsgi.py"
    for appel in appels:
        options = {k.arg: k.value for k in appel.keywords}
        hote = options.get("host", appel.args[0] if appel.args else None)
        debug = options.get("debug")
        assert not (isinstance(debug, ast.Constant) and debug.value is True), "debug=True"
        assert not (isinstance(hote, ast.Constant) and hote.value == "0.0.0.0"), "host=0.0.0.0"


def test_dependabot_attend_avant_de_proposer_une_nouvelle_version():
    """Semgrep dependabot-missing-cooldown : une version publiée il y a une heure ne doit
    pas être proposée tout de suite (les paquets piégés sont souvent retirés en quelques jours)."""
    config = yaml.safe_load(DEPENDABOT.read_text())
    for maj in config["updates"]:
        delai = maj.get("cooldown", {}).get("default-days", 0)
        assert delai >= 7, f"{maj['package-ecosystem']} : cooldown de {delai} jour(s)"
