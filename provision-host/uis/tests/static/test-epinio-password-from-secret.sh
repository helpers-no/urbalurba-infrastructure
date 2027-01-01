#!/bin/bash
# Epinio must not keep the chart's default login (urb-agents#3090 no. 6).
set -u
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)"
P="$ROOT/ansible/playbooks/625-setup-epinio.yml"
T="$ROOT/provision-host/uis/templates/secrets-templates/00-master-secrets.yml.template"
fail=0
check() { if eval "$2"; then echo "PASS: $1"; else echo "FAIL: $1"; fail=1; fi; }
check "the admin password is set" "grep -qF 'adminPassword: {{ epinio_admin_password | to_json }}' '$P'"
check "the epinio user has its own password" "grep -qF 'epinioPassword: {{ epinio_user_secret.resources[0].data.password | b64decode | to_json }}' '$P'"
check "the deploy refuses without it" "grep -q 'when: epinio_admin_password | length == 0' '$P'"
check "the secret in namespace epinio carries it" "awk '/^  namespace: epinio\$/{f=1} f&&/^---/{exit} f' '$T' | grep -q EPINIO_ADMIN_PASSWORD"
exit $fail
