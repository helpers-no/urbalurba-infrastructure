#!/bin/bash
# Every openbao ClusterSecretStore must say which namespaces may use it (urb-agents#3088).
set -u
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)"
fail=0
for f in ansible/playbooks/027-setup-bao.yml \
         platforms/proxmox/ansible/playbooks/k3s-bao-ensure.yml \
         platforms/proxmox/ansible/playbooks/k3s-bao-simple-ensure.yml; do
    # a store that is applied has a spec; one being removed does not
    stores=$(grep -cE '^ +provider:$' "$ROOT/$f")
    limited=$(grep -A1 -E '^ +conditions:$' "$ROOT/$f" | grep -c 'namespaces: "{{ bao_store_namespaces }}"')
    if [[ "$stores" -ge 1 && "$stores" -eq "$limited" ]] && grep -q 'bao_store_outside' "$ROOT/$f"; then
        echo "PASS: $f"
    else
        echo "FAIL: $f (stores=$stores restricted=$limited)"; fail=1
    fi
done
exit $fail
