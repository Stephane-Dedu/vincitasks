# syntax=docker/dockerfile:1

# ---------------------------------------------------------------------------
# Étape build : installe les dépendances Python dans /install
# ---------------------------------------------------------------------------
FROM python:3.12-slim AS build

WORKDIR /build
# requirements.txt seul d'abord : tant qu'il ne change pas, cette couche
# (la plus longue) reste en cache, même si le code de l'application change.
COPY requirements.txt .
RUN pip install --no-cache-dir --prefix=/install -r requirements.txt

# ---------------------------------------------------------------------------
# Image finale : uniquement Python, les dépendances installées et le code
# ---------------------------------------------------------------------------
FROM python:3.12-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    VINCITASKS_DB=/tmp/vincitasks.db

# Correctifs de sécurité Debian publiés depuis la construction de l'image de base
# (par exemple libzstd1, CVE-2026-124851) : PSSI R3 et R5
RUN apt-get update \
    && apt-get upgrade -y --no-install-recommends \
    && rm -rf /var/lib/apt/lists/*

# Utilisateur applicatif non root (UID/GID 10001), sans shell ni home
RUN groupadd --gid 10001 vincitasks \
    && useradd --uid 10001 --gid 10001 --no-create-home --shell /usr/sbin/nologin vincitasks

COPY --from=build /install /usr/local

WORKDIR /app
COPY wsgi.py .
COPY app/ app/

# La version est déclarée le plus tard possible : en changer n'invalide pas
# le cache des couches précédentes (dépendances, code).
ARG APP_VERSION=dev
ENV APP_VERSION=${APP_VERSION}

USER 10001:10001
EXPOSE 8000

# slim ne contient pas curl : on interroge /health avec Python
HEALTHCHECK --interval=30s --timeout=3s --start-period=10s --retries=3 \
    CMD ["python", "-c", "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/health', timeout=2)"]

CMD ["gunicorn", "-b", "0.0.0.0:8000", "-w", "2", "wsgi:app"]
