#!/bin/bash
# database-declarations.sh - make the database an app asks for.
#
# An app asks with a ConfigMap labelled uis.sovereignsky.no/database=postgresql
# among the files ArgoCD applies. The existing 'configure postgresql' does the
# work. Nothing here ever deletes a database.

DB_LABEL="uis.sovereignsky.no/database"
DB_STATUS="uis.sovereignsky.no/database-status"
DB_RETRY_SECONDS="${DB_RETRY_SECONDS:-300}"
declare -gA _db_tried=()

_db_k() {
    kubectl --kubeconfig=/mnt/urbalurbadisk/.uis.secrets/generated/kubeconfig/kubeconf-all "$@"
}

# Written on the declaration, where ArgoCD shows it to the developer.
_db_say() {
    local ns="$1" name="$2" old="$3" new="$4"
    [[ "$old" == "$new" ]] && return 0
    echo "database for '$ns': $new"
    _db_k annotate configmap "$name" -n "$ns" "$DB_STATUS=$new" --overwrite >/dev/null 2>&1 || true
}

# The output holds the password: only the reason for a failure leaves here.
_db_configure() {
    local ns="$1" prefix="$2" cli out
    cli="$(dirname "${BASH_SOURCE[0]}")/../manage/uis-cli.sh"
    if out=$("$cli" configure postgresql --app "$ns" --namespace "$ns" \
            --secret-name-prefix "$ns" --env-prefix "$prefix" --json 2>/dev/null); then
        return 0
    fi
    printf '%s\n' "$out" | grep '^{' | tail -1 | jq -r '.detail // .message // empty' 2>/dev/null | head -c 300
    return 1
}

database_watch_once() {
    local list ns name prefix said registered have reason
    list=$(_db_k get configmap -A -l "$DB_LABEL=postgresql" -o json 2>/dev/null) || return 0
    # One per namespace: an app has one database.
    while IFS=$'\x1f' read -r ns name prefix said; do
        [[ -n "$ns" ]] || continue
        # Only an app that 'register' made: its own project, its own namespace.
        registered=$(_db_k get application "$ns" -n argocd \
            -o jsonpath='{.spec.project} {.spec.destination.namespace}' 2>/dev/null)
        if [[ "$registered" != "$ns $ns" ]]; then
            _db_say "$ns" "$name" "$said" "Not made: only an app added with 'uis argocd register' gets a database this way"
            continue
        fi
        if [[ ! "$prefix" =~ ^[A-Z][A-Z0-9_]{0,40}$ ]]; then
            _db_say "$ns" "$name" "$said" "Not made: envPrefix must be capital letters, digits and _"
            continue
        fi
        have=$(_db_k get secret "$ns-db" -n "$ns" -o json 2>/dev/null \
            | jq -r --arg k "${prefix}_URL" '.data[$k] // empty')
        if [[ -n "$have" ]]; then
            _db_say "$ns" "$name" "$said" "Ready: secret $ns-db, variables ${prefix}_*"
            continue
        fi
        # A refusal does not go away by asking every half minute.
        if (( SECONDS - ${_db_tried[$ns]:--DB_RETRY_SECONDS} < DB_RETRY_SECONDS )); then continue; fi
        _db_tried[$ns]=$SECONDS
        echo "database for '$ns': making it"
        if reason=$(_db_configure "$ns" "$prefix"); then
            _db_say "$ns" "$name" "$said" "Ready: secret $ns-db, variables ${prefix}_*"
        else
            _db_say "$ns" "$name" "$said" "Not made: ${reason:-is PostgreSQL deployed? ./uis deploy postgresql}"
        fi
    done < <(jq -r --arg s "$DB_STATUS" '[.items[]] | unique_by(.metadata.namespace)[]
        | [.metadata.namespace, .metadata.name, (.data.envPrefix // "DB"), (.metadata.annotations[$s] // "")]
        | join("\u001f")' <<<"$list")
}
