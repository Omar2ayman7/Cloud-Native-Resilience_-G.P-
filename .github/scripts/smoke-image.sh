#!/usr/bin/env bash
set -euo pipefail

: "${IMAGE:?IMAGE is required}"
: "${SERVICE_PORT:?SERVICE_PORT is required}"
: "${HEALTH_PATH:?HEALTH_PATH is required}"

# Isolated startup check: these are dummy values, never project credentials.
# No Supabase or Stripe operation is performed by this check.
cleanup() {
  result=$?
  trap - EXIT
  if [ "$result" -ne 0 ]; then docker logs ci-smoke || true; fi
  docker rm -f ci-smoke >/dev/null 2>&1 || true
  exit "$result"
}
trap cleanup EXIT

docker run --detach --name ci-smoke \
  --publish "127.0.0.1:18080:$SERVICE_PORT" \
  --env "PORT=$SERVICE_PORT" \
  --env JWT_SECRET=ci-only-not-a-real-secret \
  --env SUPABASE_URL=http://127.0.0.1:9 \
  --env SUPABASE_SERVICE_ROLE_KEY=ci-only-not-a-real-key \
  --env FRONTEND_ORIGIN=http://localhost:4200 \
  --env PAYMENT_PROVIDER=mock \
  "$IMAGE"

ready=false
for attempt in $(seq 1 30); do
  if [ "$(docker inspect --format '{{.State.Running}}' ci-smoke)" != true ]; then
    echo 'Container exited before becoming ready.'
    exit 1
  fi
  if curl --fail --silent --show-error --max-time 3 \
    "http://127.0.0.1:18080$HEALTH_PATH" -o /tmp/ci-smoke-response; then
    ready=true
    break
  fi
  sleep 2
done
test "$ready" = true || { echo 'Container readiness timed out.'; exit 1; }

if [ "$HEALTH_PATH" = /health ]; then
  node -e 'const fs=require("fs"); const body=JSON.parse(fs.readFileSync("/tmp/ci-smoke-response","utf8")); if(body.status!=="ok") process.exit(1);'
else
  grep -qi '<app-root' /tmp/ci-smoke-response
fi

# Regression check for the CORS issue observed during the local trial.
if [ "$SERVICE_PORT" = 3000 ]; then
  curl --fail --silent --show-error --max-time 5 -X OPTIONS \
    http://127.0.0.1:18080/api/v1/auth/signup \
    -H 'Origin: http://localhost:4200' \
    -H 'Access-Control-Request-Method: POST' \
    -H 'Access-Control-Request-Headers: content-type' \
    -D /tmp/ci-cors-headers -o /dev/null
  tr -d '\r' < /tmp/ci-cors-headers | grep -qi '^access-control-allow-origin: http://localhost:4200$'
fi
