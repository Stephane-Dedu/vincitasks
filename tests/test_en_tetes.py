"""Test de non-régression du DAST : en-têtes de sécurité sur toutes les réponses.

Reprend les alertes ZAP corrigées (10021, 10038, 10055, 90004) et le Cache-Control
demandé, sur des réponses de natures différentes : succès, erreur de l'API,
et page 404 HTML de Flask (celle que ZAP a signalée sur /robots.txt).
"""

import pytest


@pytest.mark.parametrize(
    "methode, url, corps, statut",
    [
        ("get", "/health", None, 200),
        ("get", "/tasks", None, 200),
        ("post", "/tasks", {"title": "Tâche"}, 201),
        ("post", "/tasks", {"title": " "}, 400),
        ("get", "/tasks/search?q=tache", None, 200),
        ("get", "/tasks/999", None, 404),
        ("get", "/robots.txt", None, 404),
    ],
)
def test_en_tetes_de_securite(client, methode, url, corps, statut):
    appel = getattr(client, methode)
    resp = appel(url, json=corps) if corps is not None else appel(url)
    assert resp.status_code == statut
    assert resp.headers.get("X-Content-Type-Options") == "nosniff"
    csp = resp.headers.get("Content-Security-Policy", "")
    # form-action et base-uri ne se rabattent pas sur default-src (ZAP 10055)
    for directive in ("default-src 'none'", "frame-ancestors 'none'", "form-action 'none'",
                      "base-uri 'none'"):
        assert directive in csp, f"CSP sans {directive}"
    assert "no-store" in resp.headers.get("Cache-Control", "")
    assert resp.headers.get("Cross-Origin-Resource-Policy") == "same-origin"
