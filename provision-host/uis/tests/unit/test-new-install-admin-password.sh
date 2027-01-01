#!/bin/bash
# A new install gets an admin password of its own; an existing one keeps its
# password (the owner's decision, urb-agents#3091).
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/test-framework.sh"
if [[ -d "/mnt/urbalurbadisk/provision-host/uis" ]]; then
    UIS="/mnt/urbalurbadisk/provision-host/uis"
else
    UIS="$(cd "$SCRIPT_DIR/../.." && pwd)"
fi
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT

# Run in a shell of its own, with the secrets folder pointed at a scratch one.
in_uis() {
    ( source "$UIS/lib/logging.sh"; source "$UIS/lib/first-run.sh"; source "$UIS/lib/secrets-management.sh"
      TEMPLATES_DIR="$UIS/templates"; SECRETS_DIR="$WORK/$1"
      get_user_secrets_dir() { echo "$SECRETS_DIR"; }
      shift; "$@" )
}
cfg() { echo "$WORK/$1/secrets-config/00-common-values.env.template"; }
password() { in_uis "$1" show_secret DEFAULT_ADMIN_PASSWORD; }

print_test_section "a new install"
in_uis a copy_secrets_templates >/dev/null 2>&1
in_uis b copy_secrets_templates >/dev/null 2>&1
start_test "the password is none of the public ones, and long"
p="$(password a)"
[[ ${#p} -ge 20 && "$p" != LocalDev@123 && "$p" != TestPassword@123 ]] && pass_test || fail_test "got '${p}'"
start_test "it has a capital, a small letter, a digit and a symbol, and nothing a shell eats"
[[ "$p" =~ [A-Z] && "$p" =~ [a-z] && "$p" =~ [0-9] && "$p" == *-* && "$p" =~ ^[A-Za-z0-9-]+$ ]] && pass_test || fail_test "$p"
start_test "two installs get two passwords"
[[ "$p" != "$(password b)" ]] && pass_test || fail_test "the same"
start_test "one place to change it: the other lines refer to it"
grep -qx 'ADMIN_PASSWORD=${DEFAULT_ADMIN_PASSWORD}' "$(cfg a)" \
    && grep -q '^OPENMETADATA_ADMIN_PASSWORD=${DEFAULT_ADMIN_PASSWORD}' "$(cfg a)" && pass_test \
    || fail_test "$(grep ADMIN_PASSWORD "$(cfg a)")"
start_test "no admin line keeps a public password of its own"
left="$(grep -E '^[A-Z_]*ADMIN_PASSWORD=' "$(cfg a)" | grep -vE '^DEFAULT_ADMIN_PASSWORD=|=\$\{DEFAULT_ADMIN_PASSWORD\}')"
[[ -z "$left" ]] && pass_test || fail_test "$left"
start_test "show prints the password and the user names"
out="$(in_uis a show_secret)"; [[ "$out" == *"$p"* && "$out" == *akadmin* ]] && pass_test || fail_test "$out"
start_test "show refuses a name that is not one"
in_uis a show_secret 'x;id' >/dev/null 2>&1 && fail_test "accepted" || pass_test

print_test_section "an existing install"
sed -i 's/^DEFAULT_ADMIN_PASSWORD=.*/DEFAULT_ADMIN_PASSWORD=Mine-1aB/' "$(cfg a)"
in_uis a copy_secrets_templates >/dev/null 2>&1
start_test "keeps its password"
[[ "$(password a)" == Mine-1aB ]] && pass_test || fail_test "$(password a)"

print_summary
