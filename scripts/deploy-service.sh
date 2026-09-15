#!/usr/bin/env bash
set -Eeuo pipefail

cd "$(dirname "$0")/.."

service="${1:-}"
if [[ "$service" != "main" && "$service" != "admin" ]]; then
  echo "사용법: $0 main|admin" >&2
  exit 1
fi

./scripts/validate-env.sh
./scripts/build-apps.sh "$service"

docker compose build "$service"
docker compose up -d --no-deps "$service"

# 컨테이너 교체로 upstream IP가 바뀔 수 있으므로 Nginx가 이름을 다시 해석하게 합니다.
docker compose exec nginx nginx -t
docker compose exec nginx nginx -s reload

docker compose ps "$service"
docker compose logs --tail=100 "$service"
