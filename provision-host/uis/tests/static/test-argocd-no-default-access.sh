#!/bin/bash
# An ArgoCD login sees nothing unless a rule gives it (urb-agents#3126).
set -u
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)"
f="$ROOT/manifests/220-argocd-config.yaml"
fail=0
if grep -qE '^ +policy\.default: ""$' "$f"; then echo "PASS: no default role"; else echo "FAIL: a default role"; fail=1; fi
if grep -qE '^ +server\.rbac\.log\.enforce\.enable: "true"$' "$f"; then echo "PASS: logs need a rule"; else echo "FAIL: logs open"; fail=1; fi
exit $fail
