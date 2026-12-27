#!/bin/sh
# End-to-end demo: starts the server, drives it with curl, restarts it to prove SQLite persistence.
cd "$(dirname "$0")"
rm -f webhooks.db webhooks.db.work webhooks.db-*
B=http://127.0.0.1:8787
req() { # method path [json]
  if [ -n "$3" ]; then
    curl -sS -X "$1" -H 'content-type: application/json' -d "$3" -w '  [HTTP %{http_code}]\n' "$B$2"
  else
    curl -sS -X "$1" -w '  [HTTP %{http_code}]\n' "$B$2"
  fi
}
start() {
  ./blood_webhook_poc > server.log 2>&1 &
  PID=$!
  i=0; until curl -sS -o /dev/null "$B/health" 2>/dev/null; do i=$((i+1)); [ $i -gt 50 ] && { echo "server did not start"; cat server.log; exit 1; }; sleep 0.1; done
}
stop() {
  kill -TERM "$PID"; wait "$PID"; rc=$?; echo "SIGTERM sent; server exited with status $rc"
}

blood build || exit 1
start
echo '$ curl GET /health';                                   req GET /health
echo '$ curl POST /webhooks  evt_1';                         req POST /webhooks '{"idempotency_key":"evt_1","payload":{"type":"run.created","km":12.4}}'
echo '$ curl POST /webhooks  evt_1 again (replay)';          req POST /webhooks '{"idempotency_key":"evt_1","payload":{"type":"run.created","km":12.4}}'
echo '$ curl POST /webhooks  evt_2 (delivery fails)';        req POST /webhooks '{"idempotency_key":"evt_2","payload":{"type":"race.updated","fail":true}}'
echo '$ curl POST /webhooks  missing key';                   req POST /webhooks '{"idempotency_key":"","payload":{}}'
echo '$ curl POST /webhooks  bad json';                      req POST /webhooks 'not json'
echo '$ curl POST /webhooks/process  (evt_1)';               req POST /webhooks/process
echo '$ curl POST /webhooks/process  (evt_2, attempt 1)';    req POST /webhooks/process
echo '$ curl POST /webhooks/process  (evt_2, attempt 2)';    req POST /webhooks/process
echo '$ curl POST /webhooks/process  (evt_2, attempt 3)';    req POST /webhooks/process
echo '$ curl POST /webhooks/process  (nothing queued)';      req POST /webhooks/process
echo '$ curl POST /webhooks  evt_3 (left queued)';           req POST /webhooks '{"idempotency_key":"evt_3","payload":{"type":"plan.updated"}}'
echo '$ curl GET /webhooks';                                 req GET /webhooks
stop

echo '--- restart ---'
start
echo '$ curl GET /webhooks  (after restart)';                req GET /webhooks
echo '$ curl POST /webhooks  evt_1 replay after restart';    req POST /webhooks '{"idempotency_key":"evt_1","payload":{"type":"run.created"}}'
stop
echo '--- server.log ---'; cat server.log
ls -la webhooks.db*
if command -v sqlite3 >/dev/null; then echo '--- sqlite3 webhooks.db ---'; sqlite3 webhooks.db 'select id, idempotency_key, status, attempts, received_at_ms from webhooks order by id'; fi
