#!/bin/bash
# test-loki-garage-s3-backend.sh — Loki's optional Garage (S3) storage backend, via a
# dedicated key, not Garage's own bootstrap key. Opt-in only: the default
# (loki_storage_backend=filesystem) must stay exactly what it was before this existed.
#
# urb-agents#2401 (Terje's idea, raised while ops built the production observability
# stack — #2396, proceeding on local-path PVCs, unaffected by this). Mirrors
# test-epinio-garage-s3-backend.sh, the proven reference for this exact shape
# (PLAN-service-epinio-004-object-storage): the bootstrap key (GARAGE_ACCESS_KEY/
# SECRET_KEY) is denied create-bucket permission right after Garage's own setup
# (047-setup-garage.yml, urb-agents#1802) - by design, so no second consumer can mint
# itself a bucket with it. Loki's own LOKI_GARAGE_ACCESS_KEY/SECRET_KEY must be
# imported as a NEW key instead, scoped to its own bucket.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/test-framework.sh"

REPO_ROOT="$(cd "$SCRIPT_DIR/../../../.." && pwd)"
PLAYBOOK="$REPO_ROOT/ansible/playbooks/032-setup-loki.yml"

print_test_section "Loki's optional S3 backend is Garage, via its own dedicated key"

start_test "the playbook is where this test thinks it is"
[[ -f "$PLAYBOOK" ]] && pass_test || { fail_test "missing: $PLAYBOOK"; print_summary; exit $?; }

start_test "control: the Garage overlay task this test inspects still exists"
_values_block="$(sed -n '/dest: "{{ loki_garage_values_file }}"/,/mode: /p' "$PLAYBOOK")"
if [[ -n "$_values_block" ]]; then
    pass_test
else
    fail_test "control" "the Garage values overlay task was not found — has it moved? every check below is vacuous"
    print_summary
    exit 1
fi

start_test "🔴 the backend defaults to filesystem — this capability must be opt-in, never the shipped default"
if grep -qE "_loki_storage_backend:\s*\"\{\{\s*loki_storage_backend\s*\|\s*default\('filesystem'\)\s*\}\}\"" "$PLAYBOOK"; then
    pass_test
else
    fail_test "no filesystem default found" "a bare loki_storage_backend var (or one defaulting to garage) would change behaviour for every existing deployment, not just one asked for"
fi

start_test "🔴 the vars: entry does not self-reference loki_storage_backend (urb-agents#2420/#2539: a vars: entry reading its OWN name with | default(...) recurses — 'Recursive loop detected in template string' — on ansible-core 2.17.14, which is what this image's own unpinned pip install actually resolves to, whenever the var isn't also passed via -e, i.e. on this flag's own documented default path)"
if grep -qE '^\s*loki_storage_backend:\s*"\{\{\s*loki_storage_backend\s*\|' "$PLAYBOOK"; then
    fail_test "a self-referencing vars: entry is back" "loki_storage_backend: \"{{ loki_storage_backend | default(...) }}\" recurses on ansible-core 2.17.14 whenever -e isn't passed — read it into a differently-named fact instead (_loki_storage_backend, same as _target), never shadow the extra-var's own name"
else
    pass_test
fi

start_test "every new task is gated on _loki_storage_backend == 'garage' — none of them can run by accident"
pb="$(grep -v '^[[:space:]]*#' "$PLAYBOOK")"
_gate_count="$(grep -coE "when:.*_loki_storage_backend == 'garage'" <<< "$pb")"
if [[ "$_gate_count" -ge 9 ]]; then
    pass_test
else
    fail_test "only $_gate_count tasks gated" "expected at least 9 (4a through 4k) — an ungated task would run against the filesystem-default deploy too"
fi

start_test "the base manifest file (032-loki-config.yaml) is never written to by this playbook"
if grep -qF 'loki_config_file }}' <<< "$pb" && ! grep -qE 'dest:\s*"?\{\{\s*loki_config_file' <<< "$pb"; then
    pass_test
else
    fail_test "the base manifest may be written, not just read" "that would make the filesystem default provably mutable by the garage path, defeating the whole point of a second overlay file"
fi

start_test "🔴 s3.accessKeyId/secretAccessKey read loki_garage_access_key/secret_key, never the raw GARAGE_ACCESS_KEY/SECRET_KEY fact names"
if grep -qE 'accessKeyId:\s*"\{\{\s*loki_garage_access_key\s*\}\}"' <<< "$_values_block" \
    && grep -qE 'secretAccessKey:\s*"\{\{\s*loki_garage_secret_key\s*\}\}"' <<< "$_values_block"; then
    pass_test
else
    fail_test "s3 credentials not wired to the dedicated fact" "using the bootstrap key's own fact names here would reuse the account-wide credential Garage's setup explicitly narrows"
fi

start_test "schemaConfig.object_store and compactor.delete_request_store both say s3, not just storage.type"
if grep -qE '^\s*object_store:\s*s3\s*$' <<< "$_values_block" && grep -qE '^\s*delete_request_store:\s*s3\s*$' <<< "$_values_block"; then
    pass_test
else
    fail_test "schema/compactor object store not set to s3" "the chart renders schemaConfig and compactor.delete_request_store verbatim from their own values - setting storage.type alone leaves them pointed at filesystem, a silent mismatch"
fi

start_test "the Garage-overlay task carries no_log (the rendered content includes a real secret)"
grep -qE '^\s*no_log:\s*true\s*$' "$PLAYBOOK" \
    && pass_test \
    || fail_test "no_log: true not found anywhere in the playbook" "the secret value could land in Ansible's own verbose/diff output"

start_test "the dedicated key is imported via 'garage key import' (never 'garage key new', which would discard the pre-generated secret)"
grep -qF '/garage key import' <<< "$pb" \
    && pass_test \
    || fail_test "garage key import not found" "loki_garage_secret_key would never actually reach Garage"

start_test "key import is guarded by an existence check on the key ID (idempotent, and correct after the ID rotates)"
if grep -qF 'when: _loki_storage_backend == '"'"'garage'"'"' and loki_garage_access_key not in loki_garage_key_list.stdout' <<< "$pb"; then
    pass_test
else
    fail_test "import not guarded by ID" "a name check skips importing a ROTATED key ID whenever an old key still carries the name, leaving the configured key unknown to Garage (same bug class as urb-agents#2057)"
fi

start_test "...and the guard does NOT compare the key name"
if grep -qF 'loki_garage_key_name not in loki_garage_key_list' <<< "$pb"; then
    fail_test "name-based guard present" "after an ID rotation the old key keeps the name, so the new ID would never be imported and every write would fail with a 403"
else
    pass_test
fi

start_test "the key is granted read+write on its OWN bucket only (--key + a bucket name, not account-wide)"
if grep -qE '/garage bucket allow\s*$' <<< "$pb" && grep -qF -- '--key {{ loki_garage_access_key }} --read --write {{ loki_garage_bucket }}' <<< "$pb"; then
    pass_test
else
    fail_test "bucket allow not scoped correctly" "the key could end up with no access, or with account-wide rights — or, granted by name, hit the wrong key once two share it"
fi

start_test "🔴 the bucket-allow grant is guarded by an existence check (found live by ops, urb-agents#2406: unconditional + changed_when: true reports 'changed' on every re-run)"
if grep -qF "when: _loki_storage_backend == 'garage' and loki_garage_access_key not in loki_garage_bucket_info.stdout" <<< "$pb"; then
    pass_test
else
    fail_test "grant not guarded" "every re-run would report changed even when nothing actually changed"
fi

start_test "🔴 bucketNames carries BOTH chunks and ruler (found live by ops, urb-agents#2406: the single-binary chart's statefulset template hard-requires ruler even with the component disabled)"
if grep -qE 'chunks:\s*"\{\{\s*loki_garage_bucket\s*\}\}"' <<< "$_values_block" \
    && grep -qE 'ruler:\s*"\{\{\s*loki_garage_bucket\s*\}\}"' <<< "$_values_block"; then
    pass_test
else
    fail_test "bucketNames.ruler missing" "helm upgrade fails outright: 'Please define loki.storage.bucketNames.ruler', confirmed live on the TEST cluster"
fi

print_summary
