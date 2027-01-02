#!/bin/bash
# A kubeconfig handed in survives loading configure.sh (urb-agents#3151).
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/test-framework.sh"
if [[ -d "/mnt/urbalurbadisk/provision-host/uis" ]]; then
    UIS="/mnt/urbalurbadisk/provision-host/uis"
else
    UIS="$(cd "$SCRIPT_DIR/../.." && pwd)"
fi
print_test_section "one cluster for a whole round"
start_test "the given kubeconfig is kept"
got=$(KUBECONF=/tmp/round bash -c 'source "$1/lib/configure.sh" >/dev/null 2>&1; echo "$KUBECONF"' _ "$UIS")
[[ "$got" == /tmp/round ]] && pass_test || fail_test "$got"
start_test "without one, the shared file"
got=$(env -u KUBECONF bash -c 'source "$1/lib/configure.sh" >/dev/null 2>&1; echo "$KUBECONF"' _ "$UIS")
[[ "$got" == */kubeconf-all ]] && pass_test || fail_test "$got"
print_summary
