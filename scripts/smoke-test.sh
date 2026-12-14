#!/usr/bin/env bash
# Smoke test d'une API deployee : /api/health doit renvoyer 200 {"status":"UP"}
# et /api/products doit renvoyer 200 avec un tableau JSON.
#
# Usage : BASE_URL=http://localhost:8080 API_KEY=... ./scripts/smoke-test.sh
#   BASE_URL : URL de l'API (demo locale, CI ou vrai serveur), sans slash final
#   API_KEY  : cle envoyee en "Authorization: Bearer" sur /api/products (jamais affichee)
set -euo pipefail

BASE_URL="${BASE_URL:-http://localhost:8080}"
BASE_URL="${BASE_URL%/}"

# reessais : l'API peut encore demarrer (connexion refusee, 502/503...)
CURL_OPTS=(-sS --retry 10 --retry-delay 3 --retry-connrefused --max-time 10)

tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT

fail() {
  echo "ECHEC [$BASE_URL] : $1" >&2
  exit 1
}

echo "Smoke test sur $BASE_URL"

# 1) sante
code=$(curl "${CURL_OPTS[@]}" -o "$tmp" -w '%{http_code}' "$BASE_URL/api/health") || fail "/api/health injoignable"
[ "$code" = "200" ] || fail "/api/health a renvoye HTTP $code"
grep -Eq '"status" *: *"UP"' "$tmp" || fail "/api/health ne contient pas status UP : $(head -c 200 "$tmp")"
echo "  OK  GET /api/health -> 200 $(head -c 100 "$tmp")"

# 2) liste des produits (la cle API est passee si elle existe)
auth=()
if [ -n "${API_KEY:-}" ]; then
  auth=(-H "Authorization: Bearer ${API_KEY}")
fi
code=$(curl "${CURL_OPTS[@]}" -o "$tmp" -w '%{http_code}' -H 'Accept: application/json' "${auth[@]}" "$BASE_URL/api/products") \
  || fail "/api/products injoignable"
[ "$code" = "200" ] || fail "/api/products a renvoye HTTP $code"

# tableau JSON : jq si disponible (runners GitHub), sinon premier caractere non blanc
if command -v jq > /dev/null 2>&1; then
  jq -e 'type == "array"' "$tmp" > /dev/null || fail "/api/products ne renvoie pas un tableau JSON"
  count=$(jq 'length' "$tmp")
else
  first=$(tr -d ' \t\r\n' < "$tmp" | head -c 1)
  [ "$first" = "[" ] || fail "/api/products ne renvoie pas un tableau JSON"
  count="?"
fi
echo "  OK  GET /api/products -> 200, tableau JSON ($count elements)"

echo "Smoke test reussi pour $BASE_URL"
