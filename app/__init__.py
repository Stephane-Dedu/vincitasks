"""VinciTasks : API de gestion de tâches (fil rouge du module CI/CD M1)."""
from flask import Flask

from app.config import Config
from app.db import init_db
from app.routes import bp


def create_app(test_config=None):
    app = Flask(__name__)
    app.config.from_object(Config)
    if test_config:
        app.config.update(test_config)
    init_db(app)
    app.register_blueprint(bp)

    @app.after_request
    def en_tetes_de_securite(response):
        """En-têtes de sécurité sur toutes les réponses, y compris les erreurs (DAST)."""
        # Interdit au navigateur de deviner le type : une réponse JSON reste du JSON
        response.headers["X-Content-Type-Options"] = "nosniff"
        # Une API JSON n'a besoin d'aucun contenu actif ni d'être affichée dans un cadre ;
        # form-action et base-uri ne se rabattent pas sur default-src (ZAP 10055)
        response.headers["Content-Security-Policy"] = (
            "default-src 'none'; frame-ancestors 'none'; form-action 'none'; base-uri 'none'"
        )
        # Les données des tâches ne doivent pas rester dans un cache (navigateur, proxy)
        response.headers["Cache-Control"] = "no-store"
        # Réponses lisibles uniquement par une page de la même origine
        response.headers["Cross-Origin-Resource-Policy"] = "same-origin"
        return response

    return app
