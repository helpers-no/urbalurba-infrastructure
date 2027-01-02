#!/bin/bash
# Which stored password counts (urb-agents#3151).
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/test-framework.sh"
if [[ -d "/mnt/urbalurbadisk/provision-host/uis" ]]; then
    UIS="/mnt/urbalurbadisk/provision-host/uis"
else
    UIS="$(cd "$SCRIPT_DIR/../.." && pwd)"
fi
source "$UIS/lib/configure-postgresql.sh"
GOOD=Abcdefgh12345678
kubectl() { printf 'postgresql://shop:%s@h:5432/shop_db' "$SECRET" | base64; }
_pg_exec_db() { [[ "$4" == "$GOOD" || -n "$TRUSTS_ALL" ]]; }
get() { _pg_working_password ns shop-db shop shop_db; }

print_test_section "the stored password"
start_test "one that works is used"
SECRET=$GOOD TRUSTS_ALL=""; [[ "$(get)" == "$GOOD" ]] && pass_test || fail_test "not used"
start_test "one that does not work is not"
SECRET=Zzzzzzzz12345678; [[ -z "$(get)" ]] && pass_test || fail_test "used"
start_test "one with other characters is never read"
SECRET="x'; SELECT 1; --aaaaaaaa"; [[ -z "$(_pg_password_from_secret ns shop-db)" ]] && pass_test || fail_test "read"
start_test "a server that lets any password in proves nothing"
SECRET=$GOOD TRUSTS_ALL=1; [[ -z "$(get)" ]] && pass_test || fail_test "used"
print_summary
