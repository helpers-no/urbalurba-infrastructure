#!/bin/bash
# register takes an optional folder, and only a folder inside the repository (urb-agents#3096).
set -u
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)"
P="$ROOT/ansible/playbooks/argocd-register-app.yml"
C="$ROOT/provision-host/uis/manage/uis-cli.sh"
fail=0
check() { if eval "$2"; then echo "PASS: $1"; else echo "FAIL: $1"; fail=1; fi; }
check "the command passes the folder on" "grep -qF -- '-e \"app_folder=\$app_folder\"' '$C'"
check "the Application uses the given folder" "grep -qF 'app_path: \"{{ app_folder | default(' '$P'"
check "a path out of the repository is refused" "grep -qF \"or '..' in app_folder.split('/'))\" '$P'"
check "a folder that is not there is refused" "grep -q '8e3. Fail if the given folder is not there' '$P'"
exit $fail
