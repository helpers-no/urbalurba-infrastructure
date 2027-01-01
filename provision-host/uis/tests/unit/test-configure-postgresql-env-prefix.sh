#!/bin/bash
# --env-prefix writes the names a NAIS app reads, and a later run keeps them
# (urb-agents#3096). kubectl is a stub that records what it was asked to create.
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/test-framework.sh"
if [[ -d "/mnt/urbalurbadisk/provision-host/uis" ]]; then
    UIS_LIB="/mnt/urbalurbadisk/provision-host/uis/lib"
else
    UIS_LIB="$(cd "$SCRIPT_DIR/../../lib" && pwd)"
fi
source "$UIS_LIB/logging.sh"
source "$UIS_LIB/configure-postgresql.sh"

LOG="$(mktemp)"; STORED=""
kubectl() {
    case "$1 $2" in
        "get secret")    printf '%s' "$STORED" ;;
        "create secret") echo "$*" >> "$LOG" ;;
        "apply "*)       cat >/dev/null ;;
        *)               cat ;;
    esac
}
URL="postgresql://shop:pw123@db.example.svc:5432/shop_db"

print_test_section "--env-prefix"
start_test "the keys are made from the URL"
PG_ENV_PREFIX=DB; _pg_create_secret ns shop-db "$URL"
for k in "DB_HOST=db.example.svc " "DB_PORT=5432 " "DB_DATABASE=shop_db " "DB_USERNAME=shop " "DB_PASSWORD=pw123 " \
         "DB_JDBC_URL=jdbc:postgresql://db.example.svc:5432/shop_db?user=shop&password=pw123 " "DATABASE_URL=$URL "; do
    grep -qF -- "$k" "$LOG" || { fail_test "missing $k in: $(cat "$LOG")"; break; }
done && grep -qF DB_JDBC_URL "$LOG" && pass_test

start_test "a later run without the flag keeps them"
: > "$LOG"; PG_ENV_PREFIX=""; STORED=DB; _pg_create_secret ns shop-db "$URL"
grep -qF "DB_HOST=" "$LOG" && pass_test || fail_test "keys lost: $(cat "$LOG")"

start_test "without a prefix only DATABASE_URL is written"
: > "$LOG"; STORED=""; _pg_create_secret ns shop-db "$URL"
grep -qF "DATABASE_URL=" "$LOG" && ! grep -qF "_HOST=" "$LOG" && pass_test || fail_test "$(cat "$LOG")"

print_summary
