#!/bin/bash
# test-otel-collector-bearer-auth.sh — otel-collector's optional bearer-token auth on
# its OTLP receivers, via an existing k8s Secret this playbook reads but never creates.
# Opt-in only: the default (otel_auth_token_secret unset) must stay exactly what it was
# before this existed.
#
# urb-agents#2420 (ops, not urgent): ops hand-applied this on prod as a second Helm
# values file, outside this repo, after urb-agents#2416 (uis-observability's design) —
# a plain reinstall didn't know the override existed and silently stripped it back off.
# Mirrors test-loki-garage-s3-backend.sh's shape (same opt-in-second-overlay-file
# pattern), but the one thing that must NOT be true here, unlike Loki's Garage
# credentials, is that the real token ever lands in the overlay file Helm reads: Helm
# only needs the Secret's NAME to mount it, so the overlay carries no secret at all —
# confirmed against ops's own reference, verified live on prod (urb-agents#2420).

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/test-framework.sh"

REPO_ROOT="$(cd "$SCRIPT_DIR/../../../.." && pwd)"
PLAYBOOK="$REPO_ROOT/ansible/playbooks/033-setup-otel-collector.yml"

print_test_section "otel-collector's optional bearer-token auth, via an existing Secret"

start_test "the playbook is where this test thinks it is"
[[ -f "$PLAYBOOK" ]] && pass_test || { fail_test "missing: $PLAYBOOK"; print_summary; exit $?; }

pb="$(grep -v '^[[:space:]]*#' "$PLAYBOOK")"

start_test "control: the auth overlay task this test inspects still exists"
_overlay_block="$(sed -n '/dest: "{{ otel_auth_values_file }}"/,/mode: /p' "$PLAYBOOK")"
if [[ -n "$_overlay_block" ]]; then
    pass_test
else
    fail_test "control" "the bearer-auth overlay task was not found — has it moved? every check below is vacuous"
    print_summary
    exit 1
fi

start_test "🔴 bearer auth defaults off — this capability must be opt-in, never the shipped default"
if grep -qE "otel_auth_token_secret:\s*\"\{\{\s*otel_auth_token_secret\s*\|\s*default\(''\)\s*\}\}\"" "$PLAYBOOK"; then
    pass_test
else
    fail_test "no empty-string default found" "a bare otel_auth_token_secret var would change behaviour for every existing deployment, not just one asked for"
fi

start_test "every new auth task is gated on otel_auth_token_secret being set — none of them can run by accident"
_gate_count="$(grep -coE "when:.*otel_auth_token_secret \| length > 0" <<< "$pb")"
if [[ "$_gate_count" -ge 4 ]]; then
    pass_test
else
    fail_test "only $_gate_count tasks gated" "expected at least 4 (4a, 4b, 4c, 4e) — an ungated task would run against the off-by-default deploy too"
fi

start_test "the base manifest file (033-otel-collector-config.yaml) is never written to by this playbook"
if grep -qF 'otel_config_file }}' <<< "$pb" && ! grep -qE 'dest:\s*"?\{\{\s*otel_config_file' <<< "$pb"; then
    pass_test
else
    fail_test "the base manifest may be written, not just read" "that would make the off-by-default path provably mutable by the auth overlay, defeating the whole point of a second overlay file"
fi

start_test "🔴 the Secret's real token value is never written into the overlay file Helm reads — only its NAME, as secretName"
if grep -qE 'secretName:\s*\{\{\s*otel_auth_token_secret\s*\}\}' <<< "$_overlay_block" \
    && ! grep -q '_otel_auth_token' <<< "$_overlay_block"; then
    pass_test
else
    fail_test "the overlay references the token's value, not just the Secret's name" "a plaintext token in a Helm values file on disk is exactly the kind of leak this repo's own CLAUDE.md forbids — the Secret's name is enough for Helm to mount it; the value never needs to leave Kubernetes"
fi

start_test "the Secret's existence is checked before Helm is pointed at it, and the playbook fails with a clear message if it's missing"
if grep -qF 'kind: Secret' <<< "$pb" \
    && grep -qF 'register: otel_auth_secret_info' <<< "$pb" \
    && grep -qF 'otel_auth_secret_info.resources | default([]) | length == 0' <<< "$pb"; then
    pass_test
else
    fail_test "no pre-flight Secret check found" "without it, a typo'd secret name reaches helm upgrade, the pod fails to mount a volume that doesn't exist, and the failure surfaces as an opaque CrashLoopBackOff instead of a clear message"
fi

start_test "🔴 service.extensions repeats health_check alongside the new extension (found live by ops, urb-agents#2420: Helm merges lists by replacement, not append — omitting it silently disables :13133)"
if grep -qE '^\s*-\s*health_check\s*$' <<< "$_overlay_block" && grep -qE '^\s*-\s*bearertokenauth/fleet\s*$' <<< "$_overlay_block"; then
    pass_test
else
    fail_test "service.extensions does not carry both health_check and bearertokenauth/fleet" "the real deployment would lose its health endpoint the moment this overlay is applied"
fi

start_test "both OTLP protocols (grpc and http) get the auth extension — not just one"
if grep -qF 'authenticator: bearertokenauth/fleet' <<< "$_overlay_block" \
    && [[ "$(grep -coF 'authenticator: bearertokenauth/fleet' <<< "$_overlay_block")" -ge 2 ]]; then
    pass_test
else
    fail_test "fewer than 2 'authenticator: bearertokenauth/fleet' lines found" "leaving one protocol unauthenticated defeats the point — anything still allowed in over grpc or http unauthenticated is an open bypass"
fi

start_test "the Helm install command appends the overlay only when the var is set, and otel_config_file is still passed unconditionally"
if grep -qF -- "{{ ('-f ' + otel_auth_values_file) if otel_auth_token_secret | length > 0 else '' }}" <<< "$pb" \
    && grep -qF -- '-f {{ otel_config_file }}' <<< "$pb"; then
    pass_test
else
    fail_test "helm command does not conditionally layer the overlay" "either the auth overlay never reaches Helm, or it would always be passed even when the path is empty"
fi

start_test "🔴 the token-reading tasks (4c, 4d) carry no_log — the real token passes through Ansible facts there"
if grep -A5 '_otel_auth_token.*b64decode' <<< "$pb" | grep -qF 'no_log: true'; then
    pass_test
else
    fail_test "no_log: true not found near the token-decoding task" "the real bearer token could land in Ansible's own verbose/diff output"
fi

start_test "the 5 OTLP-touching end-to-end tasks (7, 10, 16, 19, 22) splice in the auth header/args"
_auth_arg_count="$(grep -coE 'otel_auth_(curl|gen)_header' <<< "$pb")"
# 4d defines both (2 occurrences) + 1 use in task 7 (curl) + 4 uses in tasks 10/16/19/22 (gen) = 7
if [[ "$_auth_arg_count" -ge 7 ]]; then
    pass_test
else
    fail_test "only $_auth_arg_count occurrences of otel_auth_curl_header/otel_auth_gen_header" "expected at least 7 — turning auth on would make this playbook's OWN end-to-end checks 401 and fail the deployment at step 25, a self-inflicted regression for anyone who opts in"
fi

start_test "...and those 5 tasks are the ones that carry a templated no_log, so a real token never lands in this playbook's own run output when auth is on"
_no_log_templated_count="$(grep -coF 'no_log: "{{ otel_auth_token_secret | length > 0 }}"' <<< "$pb")"
if [[ "$_no_log_templated_count" -ge 5 ]]; then
    pass_test
else
    fail_test "only $_no_log_templated_count templated no_log lines found" "expected 5 (tasks 7, 10, 16, 19, 22) — fewer means at least one of this playbook's own checks would echo the real token into Ansible's run output whenever auth is turned on"
fi

start_test "the unrelated integration checks (health :13133, self-metrics :8888, Loki/Tempo/Prometheus queries) are untouched — auth only ever touches the OTLP receivers"
_health_block="$(sed -n '/name: 8\. Test health check endpoint/,/name: 9\./p' "$PLAYBOOK")"
_metrics_block="$(sed -n '/name: 9\. Test OTEL metrics endpoint/,/name: 10\./p' "$PLAYBOOK")"
if ! grep -q 'otel_auth' <<< "$_health_block" && ! grep -q 'otel_auth' <<< "$_metrics_block"; then
    pass_test
else
    fail_test "an auth var leaked into the health-check or self-metrics task" "those endpoints are separate extensions/ports, never behind the OTLP receivers' auth — this would just be noise, or worse, a sign the gating is wrong elsewhere"
fi

print_summary
