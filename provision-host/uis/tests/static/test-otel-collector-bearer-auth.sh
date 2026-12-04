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
#
# ops then live-tested this on real prod and found two bugs in the first shipped
# version (still urb-agents#2420), both guarded against regressing below:
# 1. otel_auth_token_secret/_key were declared in vars: as self-referencing templates
#    ("{{ otel_auth_token_secret | default(...) }}") — recurses on this ansible-core
#    version whenever the var isn't passed via -e. Fixed by resolving both, once, in
#    a task (4a), from the bare extra-var into facts (_otel_auth_secret_name/_key) with
#    no vars: entry shadowing that name.
# 2. otel_auth_gen_header was built with a double-quoted outer Jinja literal; command's
#    own shlex-based arg splitting strips that quote pair before exec, which is correct
#    for curl's -H (bare header text) but wrong for telemetrygen's --otlp-header, whose
#    own parser requires the literal key="value" quote characters to survive into argv.
#    Fixed by inverting the quoting: a single-quoted outer word wrapping a literal,
#    un-escaped "value" pair.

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

start_test "🔴 no vars: block entry self-references otel_auth_token_secret or _key (found live by ops, urb-agents#2420: this recurses — \"Recursive loop detected in template\" — on this ansible-core version whenever the var isn't passed via -e)"
if grep -qE '^\s*otel_auth_token_secret(_key)?:\s*"\{\{\s*otel_auth_token_secret(_key)?\s*\|' "$PLAYBOOK"; then
    fail_test "a self-referencing vars: entry is back" "otel_auth_token_secret: \"{{ otel_auth_token_secret | default(...) }}\" recurses on this ansible-core version whenever -e isn't passed (the exact loki_storage_backend shape) — resolve it once via set_fact from the bare extra-var instead (task 4a), never shadow the name in vars:"
else
    pass_test
fi

start_test "🔴 bearer auth defaults off — task 4a resolves it from the (possibly-undefined) extra-var into a fact, never a self-referencing vars: entry"
if grep -qE "_otel_auth_secret_name:\s*\"\{\{\s*otel_auth_token_secret\s*\|\s*default\(''\)\s*\}\}\"" "$PLAYBOOK"; then
    pass_test
else
    fail_test "no empty-string default found" "a bare otel_auth_token_secret var would change behaviour for every existing deployment, not just one asked for"
fi

start_test "every new auth task is gated on _otel_auth_secret_name being set — none of them can run by accident"
_gate_count="$(grep -coE "when:.*_otel_auth_secret_name \| length > 0" <<< "$pb")"
if [[ "$_gate_count" -ge 4 ]]; then
    pass_test
else
    fail_test "only $_gate_count tasks gated" "expected at least 4 (4b, 4c, 4d, 4f) — an ungated task would run against the off-by-default deploy too"
fi

start_test "the base manifest file (033-otel-collector-config.yaml) is never written to by this playbook"
if grep -qF 'otel_config_file }}' <<< "$pb" && ! grep -qE 'dest:\s*"?\{\{\s*otel_config_file' <<< "$pb"; then
    pass_test
else
    fail_test "the base manifest may be written, not just read" "that would make the off-by-default path provably mutable by the auth overlay, defeating the whole point of a second overlay file"
fi

start_test "🔴 the Secret's real token value is never written into the overlay file Helm reads — only its NAME, as secretName"
if grep -qE 'secretName:\s*\{\{\s*_otel_auth_secret_name\s*\}\}' <<< "$_overlay_block" \
    && ! grep -q '_otel_auth_token\b' <<< "$_overlay_block"; then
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
if grep -qF -- "{{ ('-f ' + otel_auth_values_file) if _otel_auth_secret_name | length > 0 else '' }}" <<< "$pb" \
    && grep -qF -- '-f {{ otel_config_file }}' <<< "$pb"; then
    pass_test
else
    fail_test "helm command does not conditionally layer the overlay" "either the auth overlay never reaches Helm, or it would always be passed even when the path is empty"
fi

start_test "🔴 the token-reading task (4d) carries no_log — the real token passes through Ansible facts there"
if grep -A5 '_otel_auth_token.*b64decode' <<< "$pb" | grep -qF 'no_log: true'; then
    pass_test
else
    fail_test "no_log: true not found near the token-decoding task" "the real bearer token could land in Ansible's own verbose/diff output"
fi

start_test "🔴 otel_auth_gen_header preserves the literal quote characters telemetrygen's --otlp-header parser requires (found live by ops, urb-agents#2420: command's own shlex-based arg splitting strips a quote pair used only to group a shell word — exactly wrong for a flag whose value IS key=\"value\", quotes included)"
_gen_header_def="$(sed -n '/otel_auth_gen_header: |-/{n;p}' "$PLAYBOOK")"
if [[ "$_gen_header_def" == *'authorization="Bearer'* ]] && [[ "$_gen_header_def" != *'\"authorization=Bearer'* ]]; then
    pass_test
else
    fail_test "quote-preserving shape not found" "telemetrygen rejects --otlp-header outright unless the literal \" characters survive ansible's own shlex split — a double-quoted outer Jinja literal gets its quotes stripped before telemetrygen ever sees them, which is exactly the regression ops hit live"
fi

start_test "control: otel_auth_curl_header keeps the OPPOSITE (quote-stripping) shape — curl wants the bare header text, not literal quote characters"
if grep -qF -- "-H \\\"Authorization: Bearer" "$PLAYBOOK"; then
    pass_test
else
    fail_test "otel_auth_curl_header's own double-quoted shape changed" "curl's -H wants the bare header text with no literal quote characters — if this ever becomes the same single-quoted shape as otel_auth_gen_header, curl would receive literal quote characters in the Authorization header value and 401"
fi

start_test "the 5 OTLP-touching end-to-end tasks (7, 10, 16, 19, 22) splice in the auth header/args"
_auth_arg_count="$(grep -coE 'otel_auth_(curl|gen)_header' <<< "$pb")"
# 4e defines both (2 occurrences) + 1 use in task 7 (curl) + 4 uses in tasks 10/16/19/22 (gen) = 7
if [[ "$_auth_arg_count" -ge 7 ]]; then
    pass_test
else
    fail_test "only $_auth_arg_count occurrences of otel_auth_curl_header/otel_auth_gen_header" "expected at least 7 — turning auth on would make this playbook's OWN end-to-end checks 401 and fail the deployment at step 25, a self-inflicted regression for anyone who opts in"
fi

start_test "...and those 5 tasks are the ones that carry a templated no_log, so a real token never lands in this playbook's own run output when auth is on"
_no_log_templated_count="$(grep -coF 'no_log: "{{ _otel_auth_secret_name | length > 0 }}"' <<< "$pb")"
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
