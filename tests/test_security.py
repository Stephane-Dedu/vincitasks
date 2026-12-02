"""Tests de non-régression de sécurité (TP Jour 3, partie C).

Chaque test reproduit une faille détectée par Bandit et Semgrep : il échoue sur
l'ancien code et passe une fois la faille corrigée.
"""


def test_recherche_injection_sql_ne_renvoie_rien(client):
    """B608 / tainted-sql-string : `q` ne doit jamais être interprété comme du SQL."""
    client.post("/tasks", json={"title": "Tâche confidentielle"})
    client.post("/tasks", json={"title": "Autre tâche"})
    resp = client.get("/tasks/search", query_string={"q": "' OR '1'='1"})
    assert resp.status_code == 200
    assert resp.get_json() == []
