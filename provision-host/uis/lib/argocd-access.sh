#!/bin/bash
# argocd-access.sh - access to ONE app: its state, its logs, a restart.
#
# It is a role in the app's own ArgoCD project, and a token for that role.
# 'remove' deletes the project, so a token never reaches a later app of the
# same name.

ARGOCD_ACCESS_ROLE="developer"

_argocd_k() {
    kubectl --kubeconfig=/mnt/urbalurbadisk/.uis.secrets/generated/kubeconfig/kubeconf-all -n argocd "$@"
}

# The three things, and nothing else.
_argocd_access_role_json() {
    local app="$1" sub="proj:$1:$ARGOCD_ACCESS_ROLE"
    jq -cn --arg name "$ARGOCD_ACCESS_ROLE" --arg s "$sub" --arg o "$app/$app" '{
        name: $name,
        description: "Read the state and logs of this app, and restart it",
        policies: [
            "p, \($s), applications, get, \($o), allow",
            "p, \($s), logs, get, \($o), allow",
            "p, \($s), applications, action/apps/Deployment/restart, \($o), allow"
        ]}'
}

# The app must have a project of its own: a role in 'default' would be shared.
_argocd_access_check() {
    local app="$1" project
    if [[ ! "$app" =~ ^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$ ]]; then
        log_error "Not an app name: '$app'"; return 1
    fi
    if ! project=$(_argocd_k get application "$app" -o jsonpath='{.spec.project}' 2>/dev/null); then
        log_error "No app named '$app'. See: ./uis argocd list"; return 1
    fi
    if [[ "$project" != "$app" ]]; then
        log_error "'$app' is in the ArgoCD project '$project', which other apps share."
        echo "It was registered before each app got its own. Register it again first:" >&2
        echo "  ./uis argocd remove $app && ./uis argocd register $app <repo-url>" >&2
        echo "That stops the app and starts it again. With a database, also run the app's" >&2
        echo "'./uis configure postgresql ...' line again: remove deletes its login." >&2
        return 1
    fi
}

# Set the role in the project, or take it away ($2: give | take). Other roles stay.
_argocd_access_set_role() {
    local app="$1" what="$2" roles patch
    roles=$(_argocd_k get appproject "$app" -o json | jq -c --arg n "$ARGOCD_ACCESS_ROLE" '.spec.roles // []') || return 1
    if [[ "$what" == give ]]; then
        # Already there: leave it, the tokens given earlier are recorded in it.
        jq -e --arg n "$ARGOCD_ACCESS_ROLE" 'any(.[]; .name == $n)' <<<"$roles" >/dev/null && return 0
        patch=$(jq -cn --argjson r "$roles" --argjson new "$(_argocd_access_role_json "$app")" '{spec: {roles: ($r + [$new])}}')
    else
        # The record of given tokens goes too, or a role made again revives them.
        patch=$(jq -cn --argjson r "$roles" --arg n "$ARGOCD_ACCESS_ROLE" \
            '{spec: {roles: [$r[] | select(.name != $n)]}, status: {jwtTokensByRole: {($n): null}}}')
    fi
    _argocd_k patch appproject "$app" --type=merge -p "$patch" >/dev/null
}

# Ask ArgoCD for a token. Only ArgoCD can sign one.
_argocd_access_token() {
    local app="$1" seconds="$2" pf out port="" password session token rc=1 i
    out=$(mktemp)
    _argocd_k port-forward svc/argocd-server :80 >"$out" 2>&1 &
    pf=$!
    for i in $(seq 1 50); do
        port=$(sed -n 's/^Forwarding from 127\.0\.0\.1:\([0-9]*\) .*/\1/p' "$out" | head -1)
        [[ -n "$port" ]] && break
        sleep 0.2
    done
    password=$(_argocd_k get secret urbalurba-secrets -o jsonpath='{.data.ARGOCD_ADMIN_PASSWORD}' | base64 -d)
    if [[ -n "$port" ]]; then
        # Passed on standard input, never on a command line.
        session=$(printf '%s' "$password" | jq -Rs '{username: "admin", password: .}' \
            | curl -sf -H 'Content-Type: application/json' --data-binary @- \
                "http://127.0.0.1:$port/api/v1/session" | jq -r '.token // empty')
        if [[ -n "$session" ]]; then
            token=$(jq -cn --argjson s "$seconds" '{expiresIn: $s}' \
                | curl -sf -H 'Content-Type: application/json' -H @<(printf 'Authorization: Bearer %s\n' "$session") \
                    --data-binary @- "http://127.0.0.1:$port/api/v1/projects/$app/roles/$ARGOCD_ACCESS_ROLE/token" \
                | jq -r '.token // empty')
            [[ -n "$token" ]] && { printf '%s\n' "$token"; rc=0; }
        fi
    fi
    kill "$pf" 2>/dev/null; wait "$pf" 2>/dev/null
    rm -f "$out"
    return $rc
}

# uis argocd access give|take|list <app> [--days N]
argocd_access() {
    local what="${1:-}" app="${2:-}" days=30
    if [[ "${3:-}" == "--days" ]]; then days="${4:-}"; fi
    if [[ ! "$what" =~ ^(give|take|list)$ || -z "$app" || ! "$days" =~ ^[1-9][0-9]{0,2}$ ]]; then
        log_error "Usage: uis argocd access give <app> [--days 1-999] | list <app> | take <app>"
        return 1
    fi
    _argocd_access_check "$app" || return 1

    case "$what" in
        give)
            _argocd_access_set_role "$app" give || { log_error "Could not add the role to '$app'"; return 1; }
            local token
            if ! token=$(_argocd_access_token "$app" $((days * 86400))); then
                log_error "ArgoCD gave no token. Is it running? ./uis argocd list"
                return 1
            fi
            echo "Access to '$app' for $days days: its state, its logs, a restart. Nothing else."
            echo "The token is shown once. Give it to one person or agent, not in a chat or a file in git."
            echo
            echo "$token"
            echo
            echo "To use it (https://uis.sovereignsky.no/docs/developing/app-access):"
            echo "  export ARGOCD_SERVER=<ArgoCD's address> ARGOCD_AUTH_TOKEN=<the token>"
            echo "  argocd app get $app --grpc-web"
            echo
            echo "Take it away again: ./uis argocd access take $app"
            ;;
        take)
            _argocd_access_set_role "$app" take || { log_error "Could not change '$app'"; return 1; }
            echo "No token for '$app' works any more."
            ;;
        list)
            _argocd_k get appproject "$app" -o json | jq -r --arg n "$ARGOCD_ACCESS_ROLE" '
                (.status.jwtTokensByRole[$n].items // []) as $t
                | if ($t | length) == 0 then "Nobody has been given access."
                  else $t[] | "given \(.iat | todate), runs out \(if .exp then (.exp | todate) else "never" end)" end'
            ;;
    esac
}
