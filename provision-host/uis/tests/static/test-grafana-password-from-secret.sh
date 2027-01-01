#!/bin/bash
# Grafana's admin password must come from urbalurba-secrets, never from the repository (urb-agents#3077).
set -u
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)"
VALUES="$ROOT/manifests/034-grafana-config.yaml"
PLAY="$ROOT/ansible/playbooks/034-setup-grafana.yml"
fail=0
check() { if eval "$2"; then echo "PASS: $1"; else echo "FAIL: $1"; fail=1; fi; }

check "values file sets no literal adminPassword" "! grep -qE '^adminPassword:' '$VALUES'"
check "values file reads the login from urbalurba-secrets" "grep -qE '^  existingSecret: urbalurba-secrets' '$VALUES'"
check "playbook has no literal password after -u" "! grep -qE -- '-u \"?admin:' '$PLAY'"
check "playbook resets the stored password" "grep -q 'reset-admin-password' '$PLAY'"
exit $fail
