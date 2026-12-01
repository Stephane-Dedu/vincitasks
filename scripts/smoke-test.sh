#!/usr/bin/env bash
set -euo pipefail
EXPECTED="$1"
for i in $(seq 1 20); do
  if BODY=$(curl -fsS http://localhost:8000/health 2>&1); then
    if echo "$BODY" | grep -q "\"version\":\"${EXPECTED}\""; then
      echo "OK : version ${EXPECTED} en ligne (essai ${i}/20)"
      exit 0
    fi
    echo "Version inattendue : $BODY"; exit 1
  fi
  echo "Essai ${i}/20 : l'application ne répond pas encore (${BODY}), nouvel essai dans 2 s"
  sleep 2
done
echo "L'application ne répond pas après 20 essais"; exit 1
