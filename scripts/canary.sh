#!/usr/bin/env bash
# Pilotage du canary de l'API Express (exercice 2).
#
#   ./scripts/canary.sh start          demarre stable + canary, 90 % / 10 % du trafic
#   ./scripts/canary.sh check [N]      envoie N requetes (200 par defaut) et compte stable / canary / erreurs
#   ./scripts/canary.sh promote        la version canary devient la version stable (100 %)
#   ./scripts/canary.sh rollback       tout le trafic revient sur la version stable, canary arrete
#   ./scripts/canary.sh auto [N]       check puis promote ou rollback selon le taux d'erreur du canary
#   ./scripts/canary.sh stop           arrete tout (docker compose down)
#
# Variables : CANARY_FRONT_PORT (8088), MAX_ERROR_RATE en % (1), API_KEY (lue dans canary/.env sinon),
#             CANARY_PROJECT (nom du projet compose), STABLE_WEIGHT (9), CANARY_WEIGHT (1).
# Limite : demo locale. Un vrai canary en production demande une plateforme (Kubernetes + Argo Rollouts,
# service mesh, load balancer manage...) avec des metriques reelles, ce qui depasse ce lab.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DIR="$ROOT/canary"
COMPOSE=(docker compose -f "$DIR/docker-compose.canary.yml")
if [ -n "${CANARY_PROJECT:-}" ]; then
  COMPOSE+=(-p "$CANARY_PROJECT")
fi

# valeurs de canary/.env (sans ecraser les variables deja definies)
env_value() {
  local name="$1"
  if [ -n "${!name:-}" ]; then
    printf '%s' "${!name}"
  elif [ -f "$DIR/.env" ]; then
    grep -E "^${name}=" "$DIR/.env" | tail -1 | cut -d= -f2- | tr -d '\r'
  fi
}

PORT="$(env_value CANARY_FRONT_PORT)"
PORT="${PORT:-8088}"
URL="http://localhost:${PORT}"
MAX_ERROR_RATE="${MAX_ERROR_RATE:-1}"
STABLE_WEIGHT="${STABLE_WEIGHT:-9}"
CANARY_WEIGHT="${CANARY_WEIGHT:-1}"

# ecrit la configuration nginx : avec canary (poids) ou 100 % stable
write_conf() {
  local mode="$1" line
  if [ "$mode" = "canary" ]; then
    line="    server express-canary:3000 weight=${CANARY_WEIGHT};"
  else
    line="    # canary retire : 100 % du trafic sur la version stable"
  fi
  sed -e "s/__STABLE_WEIGHT__/${STABLE_WEIGHT}/" -e "s|__CANARY_LINE__|${line}|" \
    "$DIR/nginx/upstream.conf.tmpl" > "$DIR/nginx/conf.d/default.conf"
}

reload_front() {
  "${COMPOSE[@]}" exec -T front nginx -t -q
  "${COMPOSE[@]}" exec -T front nginx -s reload
  sleep 1
}

cmd_start() {
  write_conf canary
  "${COMPOSE[@]}" up -d --wait --wait-timeout 180
  # si le front tournait deja, il faut recharger nginx pour prendre les nouveaux poids
  reload_front
  echo "Canary demarre : ${STABLE_WEIGHT}/${CANARY_WEIGHT} (stable/canary) sur $URL"
}

# envoie N requetes sur /api/products et calcule la repartition et le taux d'erreur du canary
cmd_check() {
  local n="${1:-200}" key i out code version
  key="$(env_value API_KEY)"
  local stable=0 canary=0 stable_err=0 canary_err=0 other=0
  for ((i = 1; i <= n; i++)); do
    out=$(curl -s -o /dev/null -H "Authorization: Bearer ${key}" \
      -w '%{http_code} %header{x-app-version}' "$URL/api/products" || echo "000 none")
    code="${out%% *}"
    version="${out#* }"
    case "$version" in
      stable)
        stable=$((stable + 1))
        if [ "$code" -ge 400 ]; then stable_err=$((stable_err + 1)); fi
        ;;
      canary)
        canary=$((canary + 1))
        if [ "$code" -ge 400 ]; then canary_err=$((canary_err + 1)); fi
        ;;
      *) other=$((other + 1)) ;;
    esac
  done
  CHECK_CANARY="$canary"
  CHECK_CANARY_RATE=$(awk -v e="$canary_err" -v t="$canary" 'BEGIN { if (t == 0) print "0.00"; else printf "%.2f", 100 * e / t }')
  echo "Requetes envoyees : $n sur $URL/api/products"
  echo "  stable : $stable ($(awk -v a="$stable" -v n="$n" 'BEGIN { printf "%.1f", 100 * a / n }') %), erreurs : $stable_err"
  echo "  canary : $canary ($(awk -v a="$canary" -v n="$n" 'BEGIN { printf "%.1f", 100 * a / n }') %), erreurs : $canary_err"
  echo "  sans version (front injoignable) : $other"
  echo "  taux d'erreur du canary : ${CHECK_CANARY_RATE} % (seuil ${MAX_ERROR_RATE} %)"
}

cmd_promote() {
  local stable_img canary_img
  stable_img="$(env_value EXPRESS_STABLE_IMAGE)"; stable_img="${stable_img:-express-api:stable}"
  canary_img="$(env_value EXPRESS_CANARY_IMAGE)"; canary_img="${canary_img:-express-api:canary}"
  echo "Promotion : $canary_img devient $stable_img"
  docker tag "$canary_img" "$stable_img"
  # la version stable est recreee avec la nouvelle image, puis le canary est retire
  "${COMPOSE[@]}" up -d --wait --no-deps --force-recreate express-stable
  write_conf stable
  reload_front
  "${COMPOSE[@]}" stop express-canary
  echo "Promotion terminee : 100 % du trafic sur la nouvelle version"
}

cmd_rollback() {
  echo "Rollback : 100 % du trafic sur la version stable"
  write_conf stable
  reload_front
  "${COMPOSE[@]}" stop express-canary
  echo "Rollback termine"
}

cmd_auto() {
  cmd_check "${1:-200}"
  if [ "$CHECK_CANARY" -gt 0 ] && awk -v r="$CHECK_CANARY_RATE" -v m="$MAX_ERROR_RATE" 'BEGIN { exit !(r <= m) }'; then
    echo "Decision : taux d'erreur acceptable, promotion"
    cmd_promote
  else
    echo "Decision : canary en echec (ou sans trafic), rollback"
    cmd_rollback
    return 1
  fi
}

case "${1:-}" in
  start) cmd_start ;;
  check) cmd_check "${2:-200}" ;;
  promote) cmd_promote ;;
  rollback) cmd_rollback ;;
  auto) cmd_auto "${2:-200}" ;;
  stop) "${COMPOSE[@]}" down ;;
  *)
    sed -n '2,13p' "$0"
    exit 2
    ;;
esac
