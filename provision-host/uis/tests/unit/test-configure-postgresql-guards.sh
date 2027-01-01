#!/bin/bash
# configure must not change the password of a role that is not this app's
# (urb-agents#3091). No cluster: _pg_exec answers from stubs.
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/test-framework.sh"
if [[ -d "/mnt/urbalurbadisk/provision-host/uis" ]]; then
    UIS_LIB="/mnt/urbalurbadisk/provision-host/uis/lib"
else
    UIS_LIB="$(cd "$SCRIPT_DIR/../../lib" && pwd)"
fi
source "$UIS_LIB/logging.sh"
source "$UIS_LIB/configure-postgresql.sh"

_pg_exec() {
    [[ "$STUB_RC" -ne 0 ]] && return "$STUB_RC"
    case "$1" in
        *rolsuper*)      echo "$STUB_SUPER" ;;
        *pg_get_userbyid*) echo "$STUB_OWNER" ;;
        *string_agg*)    echo "$STUB_OTHERS" ;;
    esac
}
_reset() { STUB_RC=0; STUB_SUPER=""; STUB_OWNER=""; STUB_OTHERS=""; }
refused() { [[ -n "$(_pg_refusal "$1" "$2" pw "${3:-false}")" ]]; }

print_test_section "refused"
_reset
start_test "the postgres superuser";   refused postgres postgres_db && pass_test || fail_test "allowed"
start_test "a pg_ role";               refused pg_monitor x_db && pass_test || fail_test "allowed"
start_test "the template1 database";   refused app template1 && pass_test || fail_test "allowed"
_reset; STUB_SUPER=t
start_test "any other superuser";      refused admin admin_db && pass_test || fail_test "allowed"
_reset; STUB_OWNER=authentik
start_test "another role's database";  refused app authentik && pass_test || fail_test "allowed"
_reset; STUB_OTHERS=authentik
start_test "a role that owns another database"; refused authentik authentik_db && pass_test || fail_test "allowed"
_reset; STUB_RC=2
start_test "PostgreSQL does not answer"; refused app app_db && pass_test || fail_test "allowed"

print_test_section "allowed"
_reset
start_test "a new app";                        refused app app_db && fail_test "refused" || pass_test
_reset; STUB_SUPER=f; STUB_OWNER=app
start_test "a re-run on the app's own database"; refused app app_db && fail_test "refused" || pass_test
_reset; STUB_SUPER=f
start_test "a role left behind by a removed database"; refused app app_db && fail_test "refused" || pass_test
_reset; STUB_OTHERS=app_old
start_test "a second database with --rotate";  refused app app_db true && fail_test "refused" || pass_test

print_test_section "configure_service stops before changing anything"
_reset; SQL_LOG="$(mktemp)"
_pg_get_admin_password() { echo pw; }
_pg_exec() { echo "$1" >> "$SQL_LOG"; }
start_test "--app postgres issues no SQL that changes anything"
configure_service postgresql postgres "" "" false >/dev/null 2>&1; rc=$?
[[ $rc -ne 0 ]] && ! grep -qE '^(ALTER|CREATE|GRANT|DROP)' "$SQL_LOG" && pass_test || fail_test "rc=$rc: $(cat "$SQL_LOG")"

print_summary
