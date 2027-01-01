#!/bin/bash
# Each registered app gets its own restricted ArgoCD project (urb-agents#3091).
set -u
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)"
R="$ROOT/ansible/playbooks/argocd-register-app.yml"
D="$ROOT/ansible/playbooks/argocd-remove-app.yml"
fail=0
check() { if eval "$2"; then echo "PASS: $1"; else echo "FAIL: $1"; fail=1; fi; }

check "the Application is not in the default project" "! grep -qE '^ +project: default$' '$R'"
check "the Application uses its own project" "grep -qE '^ +project: \"\\{\\{ app_name \\}\\}\"$' '$R'"
check "the project allows nothing cluster-wide" "grep -qE '^ +clusterResourceWhitelist: \\[\\]$' '$R'"
check "the namespace enforces pod security" "grep -q 'pod-security.kubernetes.io/enforce: baseline' '$R'"
check "a failed registration removes nothing" "! sed -n '/^      rescue:/,\$p' '$R' | grep -q 'state: absent'"
check "remove deletes the project" "grep -q 'kind: AppProject' '$D'"
exit $fail
