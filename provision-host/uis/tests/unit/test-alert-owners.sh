#!/bin/bash
# Who is told when an app is in trouble (urb-agents#3133).
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/test-framework.sh"
if [[ -d "/mnt/urbalurbadisk/provision-host/uis" ]]; then
    UIS="/mnt/urbalurbadisk/provision-host/uis"; ROOT=/mnt/urbalurbadisk
else
    UIS="$(cd "$SCRIPT_DIR/../.." && pwd)"; ROOT="$(cd "$UIS/../.." && pwd)"
fi
if ! python3 -c 'import yaml' 2>/dev/null; then echo "SKIP: no PyYAML"; exit 0; fi
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
export ALERT_OWNERS_DIR="$WORK"
source "$UIS/lib/alert-owners.sh"
log_error() { echo "$*"; }
cmd_deploy() { echo "deployed" >>"$WORK/deploys"; }
_alerts_k() { return 0; }
render() { python3 "$UIS/lib/alert-owners.py" "$ROOT/manifests/030-prometheus-config.yaml" "$WORK/alert-owners.conf" 2>/dev/null; }
q() { render | python3 -c "import yaml,sys; d=yaml.safe_load(sys.stdin); c=d['alertmanager']['config'] if d else None; print($1)"; }

print_test_section "the commands"
start_test "set writes the owner once, and applies"
cmd_alerts owner set shop --telegram 11 >/dev/null; cmd_alerts owner set shop --telegram 22 >/dev/null
[[ "$(cat "$WORK/alert-owners.conf")" == "shop 22" && -s "$WORK/deploys" ]] && pass_test || fail_test "$(cat "$WORK"/*)"
start_test "a wrong chat id or name is refused"
cmd_alerts owner set shop --telegram abc >/dev/null 2>&1 || cmd_alerts owner set 'a b' --telegram 1 >/dev/null 2>&1 \
    && fail_test "accepted" || pass_test
start_test "without a bot nothing is written"
( _alerts_k() { return 1; }; cmd_alerts owner set other --telegram 1 >/dev/null 2>&1 )
grep -q other "$WORK/alert-owners.conf" && fail_test "written" || pass_test

print_test_section "the route"
start_test "the owner's route comes first, by namespace, for the app's own alerts"
[[ "$(q "c['route']['routes'][1]['receiver'], c['route']['routes'][1]['group_by']")" == "owner-shop ['namespace']" ]] \
    && [[ "$(q "c['route']['routes'][0]['matchers'][0]")" == 'namespace = "shop"' ]] && pass_test || fail_test "$(render)"
start_test "a test has a route of its own, before it"
[[ "$(q "c['route']['routes'][0]['group_by'], c['route']['routes'][0]['matchers'][1]")" == "['namespace', 'testid'] test = \"true\"" ]] && pass_test || fail_test "$(render)"
start_test "for an owner, one crash is one message: 'unavailable' is held back"
[[ "$(q "sum('DeploymentReplicasUnavailable' in str(r['target_matchers']) and 'shop' in str(r['source_matchers']) for r in c['inhibit_rules']), len(c['inhibit_rules'])")" == "1 3" ]] && pass_test || fail_test "$(render)"
start_test "without an owner the new memory alert goes to nobody"
python3 -c "import yaml,sys; c=yaml.safe_load(open(sys.argv[1]))['alertmanager']['config']; assert c['route']['routes'][0]=={'matchers':['alertname =~ \"PodOOMKilled|PodForceStopped\"'],'receiver':'nobody'}; assert {'name':'nobody'} in c['receivers']" "$ROOT/manifests/030-prometheus-config.yaml" && pass_test || fail_test "it reaches the operator"
start_test "a crash silences 'not ready' for the same pod only"
grep -q 'equal: \[namespace, pod\]' "$ROOT/manifests/030-prometheus-config.yaml" && pass_test || fail_test "wider"
start_test "the operator's receiver and critical route are still there"
[[ "$(q "[r['name'] for r in c['receivers']], c['route']['routes'][-1]['receiver']")" == "['nobody', 'telegram', 'owner-shop'] telegram" ]] \
    && pass_test || fail_test "$(render)"
start_test "a bad line is left out, not passed on"
echo "shop2 not-a-number" >>"$WORK/alert-owners.conf"
[[ "$(q "len(c['receivers'])")" == 3 ]] && pass_test || fail_test "$(render)"
start_test "no owners, no change"
cmd_alerts owner remove shop >/dev/null; : >"$WORK/alert-owners.conf"
[[ "$(q c)" == None ]] && pass_test || fail_test "$(render)"
print_summary
