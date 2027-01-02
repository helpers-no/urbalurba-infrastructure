#!/bin/bash
# The database an app declares is made, once, and only for a registered app.
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/test-framework.sh"
if [[ -d "/mnt/urbalurbadisk/provision-host/uis" ]]; then
    UIS="/mnt/urbalurbadisk/provision-host/uis"
else
    UIS="$(cd "$SCRIPT_DIR/../.." && pwd)"
fi
if ! command -v jq >/dev/null; then echo "SKIP: no jq"; exit 0; fi
source "$UIS/lib/database-declarations.sh"
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT

cm() { printf '{"items":[{"metadata":{"namespace":"%s","name":"database"},"data":%s}]}' "$1" "${2:-null}"; }
_db_k() {
    case "$1 $2" in
        "get configmap")   case "$3" in uis-database-lock) date -u +%Y-%m-%dT%H:%M:%SZ ;; *) echo "$LIST" ;; esac ;;
        "get application") case "$*" in *repoURL*) echo https://example.org/shop.git ;; *) echo "$APP" ;; esac ;;
        "create configmap") [[ -z "$LOCKED" ]] ;;
        "get secret")      echo "$SECRET" ;;
        "annotate configmap") echo "$6" >"$WORK/status" ;;
    esac
}
_db_configure() { echo "$1 $2" >>"$WORK/made"; echo "$3" >"$WORK/repo"; [[ -z "$FAIL" ]] || { echo "$FAIL"; return 1; }; }
run() { rm -f "$WORK/made" "$WORK/status"; _db_tried=(); database_watch_once >/dev/null; }
LIST="$(cm shop)"; APP="shop shop"; SECRET=""; FAIL=""

print_test_section "made"
run
start_test "a declared database is made, with DB as the prefix"
[[ "$(cat "$WORK/made")" == "shop DB" && "$(cat "$WORK/status")" == *"=Ready"* ]] && pass_test || fail_test "$(cat "$WORK"/*)"
SECRET='{"data":{"DB_URL":"x"}}'; run
start_test "one that is there is left alone"
[[ ! -f "$WORK/made" ]] && pass_test || fail_test "configured again"

print_test_section "not made"
SECRET=""; APP="default shop"; run
start_test "not for an app in a shared project"
[[ ! -f "$WORK/made" && "$(cat "$WORK/status")" == *"Not made"* ]] && pass_test || fail_test "made"
APP=""; run
start_test "not for a namespace with no app"
[[ ! -f "$WORK/made" ]] && pass_test || fail_test "made"
APP="shop shop"; LIST="$(cm shop '{"envPrefix":"a b"}')"; run
start_test "a wrong prefix is said"
[[ ! -f "$WORK/made" && "$(cat "$WORK/status")" == *envPrefix* ]] && pass_test || fail_test "made"
LIST="$(cm shop)"; FAIL="role owned by another"; run
start_test "a refusal is written, and not asked again at once"
database_watch_once >/dev/null
[[ "$(wc -l <"$WORK/made")" == 1 && "$(cat "$WORK/status")" == *"role owned by another"* ]] && pass_test || fail_test "$(cat "$WORK"/*)"
FAIL=""; LOCKED=yes; run
start_test "another container working on the app: left alone"
[[ ! -f "$WORK/made" ]] && pass_test || fail_test "made"
LOCKED=""; run
start_test "the repository goes with the request"
[[ "$(cat "$WORK/repo")" == https://example.org/shop.git ]] && pass_test || fail_test "$(cat "$WORK/repo")"

print_test_section "a database that is there from before"
source "$UIS/lib/configure-postgresql.sh"
_pg_database_exists() { return 0; }
_pg_exec() { echo "uis-repo:https://example.org/shop.git"; }
start_test "the same repository gets it back"
[[ -z "$(_PG_FOR_REPO=https://example.org/shop.git _pg_repo_refusal shop_db pw "")" ]] && pass_test || fail_test "refused"
start_test "another repository does not"
[[ -n "$(_PG_FOR_REPO=https://example.org/other.git _pg_repo_refusal shop_db pw "")" ]] && pass_test || fail_test "given"
start_test "with the Secret in place, or by hand, no question"
[[ -z "$(_PG_FOR_REPO=x _pg_repo_refusal shop_db pw stored)$(_pg_repo_refusal shop_db pw "")" ]] && pass_test || fail_test "refused"
print_summary
