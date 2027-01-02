#!/bin/bash
# configure-postgresql.sh — PostgreSQL handler for uis configure
#
# Creates a per-app database and user in the running PostgreSQL instance.
# Returns connection details as JSON.
#
# See: helpers-no/dev-templates INVESTIGATE-unified-template-system.md (2UIS, 7UIS)
# See: PLAN-001-uis-configure-expose.md Phase 3

# PostgreSQL connection details (inside the cluster)

# See pg-connection.sh — ALWAYS pass -h. The local socket does not exist on the
# proxied topology. Defined defensively here so this lib works even when sourced
# outside uis-cli.sh.
PG_PSQL_HOST="${PG_PSQL_HOST:-127.0.0.1}"

PG_ADMIN_USER="postgres"
PG_K8S_SVC="postgresql"
PG_NAMESPACE="default"
PG_INTERNAL_PORT=5432
PG_CLUSTER_HOST="postgresql.default.svc.cluster.local"

# Get the admin password from urbalurba-secrets
_pg_get_admin_password() {
    local kubeconf="${KUBECONF:-/mnt/urbalurbadisk/.uis.secrets/generated/kubeconfig/kubeconf-all}"
    kubectl get secret urbalurba-secrets \
        -n "$PG_NAMESPACE" \
        --kubeconfig="$kubeconf" \
        -o jsonpath='{.data.PGPASSWORD}' 2>/dev/null | base64 -d
}

# Find the postgresql pod name
_pg_get_pod() {
    local kubeconf="${KUBECONF:-/mnt/urbalurbadisk/.uis.secrets/generated/kubeconfig/kubeconf-all}"
    kubectl get pods -n "$PG_NAMESPACE" \
        --kubeconfig="$kubeconf" \
        -l app.kubernetes.io/name=postgresql \
        -o jsonpath='{.items[0].metadata.name}' 2>/dev/null
}

# Run psql command inside the postgresql pod
_pg_exec() {
    local sql="$1"
    local admin_pass="$2"
    local kubeconf="${KUBECONF:-/mnt/urbalurbadisk/.uis.secrets/generated/kubeconfig/kubeconf-all}"
    local pod
    pod=$(_pg_get_pod)

    if [[ -z "$pod" ]]; then
        return 1
    fi

    kubectl exec "$pod" \
        -n "$PG_NAMESPACE" \
        --kubeconfig="$kubeconf" \
        -- env PGPASSWORD="$admin_pass" psql -h "$PG_PSQL_HOST" -U "$PG_ADMIN_USER" -t -A -c "$sql"
}

# Run psql with a specific database
_pg_exec_db() {
    local sql="$1"
    local database="$2"
    local user="$3"
    local pass="$4"
    local kubeconf="${KUBECONF:-/mnt/urbalurbadisk/.uis.secrets/generated/kubeconfig/kubeconf-all}"
    local pod
    pod=$(_pg_get_pod)

    kubectl exec "$pod" \
        -n "$PG_NAMESPACE" \
        --kubeconfig="$kubeconf" \
        -- env PGPASSWORD="$pass" psql -h "$PG_PSQL_HOST" -U "$user" -d "$database" -t -A -c "$sql"
}

# A database made without a person looking (an app's declaration) is tied to the
# repository it was made for (_PG_FOR_REPO). Removing an app deletes its Secret;
# without this, another repository registered under the same name got the data.
_pg_repo_refusal() {
    local database="$1" admin_pass="$2" stored="$3" recorded
    [[ -n "${_PG_FOR_REPO:-}" && -z "$stored" ]] || return 0
    _pg_database_exists "$database" "$admin_pass" || return 0
    recorded=$(_pg_exec "SELECT shobj_description(oid, 'pg_database') FROM pg_database WHERE datname = '$database'" "$admin_pass" 2>/dev/null)
    [[ "$recorded" == "uis-repo:$_PG_FOR_REPO" ]] && return 0
    echo "The database '$database' is there from before and was not made for this repository. Nothing was changed. Only if this is the same app (it gets the old data), the operator runs: uis configure postgresql for it"
}

_pg_record_repo() {
    [[ -n "${_PG_FOR_REPO:-}" && "$_PG_FOR_REPO" != *"'"* ]] || return 0
    _pg_exec "COMMENT ON DATABASE \"$1\" IS 'uis-repo:$_PG_FOR_REPO'" "$2" >/dev/null 2>&1 \
        || echo "Could not record which repository '$1' belongs to." >&2
}

# Apply init file via stdin to a database
_pg_apply_init_file() {
    local database="$1"
    local user="$2"
    local pass="$3"
    local kubeconf="${KUBECONF:-/mnt/urbalurbadisk/.uis.secrets/generated/kubeconfig/kubeconf-all}"
    local pod
    pod=$(_pg_get_pod)

    # Read init file from stdin, pipe to psql with ON_ERROR_STOP
    kubectl exec -i "$pod" \
        -n "$PG_NAMESPACE" \
        --kubeconfig="$kubeconf" \
        -- env PGPASSWORD="$pass" psql -h "$PG_PSQL_HOST" -U "$user" -d "$database" \
           --set ON_ERROR_STOP=on -f - 2>&1
}

# Apply the init SQL, from stdin or from a file this container can read.
#
# 🔴 Until 1.6.176 only "-" was handled. `--init-file <path>` — the form the
# usage text advertises, and the form `dev-templates` and urb-agents-console
# both document — fell through every branch, and `configure` reported success
# having created a database with no tables in it.
#
# ⚠️ A path is resolved INSIDE the container. `uis` mounts only .uis.extend and
# .uis.secrets, so a path on the caller's machine is not visible here; that is
# why configure.sh refuses an unreadable one up front instead of reaching this
# function and silently doing nothing.
_pg_run_init() {
    local database="$1" user="$2" pass="$3" src="$4"
    if [[ "$src" == "-" ]]; then
        _pg_apply_init_file "$database" "$user" "$pass"
    else
        _pg_apply_init_file "$database" "$user" "$pass" < "$src"
    fi
}

# Escape a psql error for embedding in a JSON string. Same implementation the
# init_file path has used since 1.6.x, lifted into a function so the extension
# paths do not carry a third copy of it.
_pg_escape_json() {
    printf '%s' "$1" \
      | python3 -c 'import sys,json; print(json.dumps(sys.stdin.read().strip())[1:-1])' 2>/dev/null \
      || printf '%s' "$1" | tr '\n' ' ' | sed 's/"/\\"/g; s/\\/\\\\/g'
}

# ─── the extensions every UIS database gets ───────────────────────────────
#
# Terje, 2026-09-29: "i want the extensions activated so that they can be used
# by anyone that want the functionality."
#
# 🔴 They used to reach no application database at all. The CREATE EXTENSION
# statements lived only in the chart's initdb script, which runs once against
# `postgres`; an app database is cloned from template1, which never had them.
# So the eight extensions the documentation advertises were unreachable from
# every database this handler had ever created (atlas, urb-agents#1741).
#
# Two mechanisms, deliberately overlapping:
#   - 040-database-postgresql.yml seeds template1, so NEW databases inherit them
#   - this runs on both paths here, so a database that already exists is
#     retro-fitted by re-running `uis configure postgresql`
#
# ⚠️ As ADMIN. CREATE EXTENSION needs superuser, which is exactly why an app
# cannot do it through --init-file (urb-agents#1446) and why this exists.
_pg_extension_list() {
    local f="${UIS_BASE:-/mnt/urbalurbadisk}/provision-host/uis/lib/postgres-extensions.conf"
    [[ -r "$f" ]] || return 1
    grep -vE '^[[:space:]]*(#|$)' "$f" | tr -d '[:blank:]'
}

# Echoes nothing on success; on failure echoes psql's complaint.
_pg_ensure_extensions() {
    local database="$1" admin_pass="$2"
    local ext sql=""
    local -a wanted=()
    mapfile -t wanted < <(_pg_extension_list) || true
    if [[ ${#wanted[@]} -eq 0 ]]; then
        echo "no extension list found; refusing to guess" >&2
        return 1
    fi
    for ext in "${wanted[@]}"; do
        sql+="CREATE EXTENSION IF NOT EXISTS \"$ext\"; "
    done
    _pg_exec_db "$sql" "$database" "${PG_ADMIN_USER:-postgres}" "$admin_pass"
}

# Check if a database exists
_pg_database_exists() {
    local db_name="$1"
    local admin_pass="$2"
    local result
    result=$(_pg_exec "SELECT 1 FROM pg_database WHERE datname='$db_name'" "$admin_pass")
    [[ "$result" == "1" ]]
}

# Check if a user exists
_pg_user_exists() {
    local username="$1"
    local admin_pass="$2"
    local result
    result=$(_pg_exec "SELECT 1 FROM pg_roles WHERE rolname='$username'" "$admin_pass")
    [[ "$result" == "1" ]]
}

# Ensure the role exists AND its password is the one the caller is about to
# publish. Echoes "created" or "reset" on stdout; returns 1 with the psql text
# on stderr if it cannot make both true.
#
# 🔴 WHY THIS EXISTS. The create path used to run CREATE USER unconditionally
# and then swallow its failure whenever the role turned out to exist:
#
#     if [[ $create_user_rc -ne 0 ]] && ! _pg_user_exists ...; then ... fi
#
# That guard checks the role EXISTS. It does not check that its password is the
# one about to be written into a Secret and three consumers' connection strings.
# So `DROP DATABASE <app>` without `DROP ROLE <app>` — which is what happens
# whenever an operator removes an application without --purge — produced:
# CREATE USER fails, the error is discarded, CREATE DATABASE succeeds, and the
# install reports `status: ok` while publishing a password THAT WAS NEVER SET ON
# THE ROLE. The application installs cleanly and cannot authenticate.
#
# The correct branch already existed twice in this codebase: 360-setup-dagster
# task 13 ("Keep the role password in step with the secret") and
# configure-postgrest's `reconfigure-fresh-password` path. This is the third
# handler catching up, not a new idea.
#
# ⚠️ Resetting a pre-existing role's password invalidates any OTHER consumer of
# that role until its pods restart — the same hazard `--rotate` carries. It is
# still the right trade here: the alternative is publishing a credential that is
# guaranteed wrong for everyone, including the caller.
_pg_ensure_role() {
    local username="$1" password="$2" admin_pass="$3"
    local out rc=0

    if _pg_user_exists "$username" "$admin_pass"; then
        out=$(_pg_exec "ALTER USER \"$username\" WITH PASSWORD '$password'" "$admin_pass" 2>&1) || rc=$?
        if [[ $rc -ne 0 ]]; then
            echo "Could not reset the password of the existing role '$username' (psql exit $rc)" >&2
            [[ -n "$out" ]] && echo "  $out" >&2
            return 1
        fi
        echo "reset"
        return 0
    fi

    out=$(_pg_exec "CREATE USER \"$username\" WITH PASSWORD '$password'" "$admin_pass" 2>&1) || rc=$?
    if [[ $rc -eq 0 ]]; then
        echo "created"
        return 0
    fi

    # CREATE failed. If the role is there now, another process created it
    # between the check and the create — the race the old guard was written for.
    # Take the same corrective branch rather than assuming the password matches.
    if _pg_user_exists "$username" "$admin_pass"; then
        local alter_out alter_rc=0
        alter_out=$(_pg_exec "ALTER USER \"$username\" WITH PASSWORD '$password'" "$admin_pass" 2>&1) || alter_rc=$?
        if [[ $alter_rc -ne 0 ]]; then
            echo "Role '$username' appeared during creation and its password could not be set (psql exit $alter_rc)" >&2
            [[ -n "$alter_out" ]] && echo "  $alter_out" >&2
            return 1
        fi
        echo "reset"
        return 0
    fi

    echo "Failed to create user '$username' (psql exit $rc)" >&2
    [[ -n "$out" ]] && echo "  $out" >&2
    return 1
}

# Why this app must not take this role or database; prints nothing if it may.
#
# configure sets the password of the role named after the app. Without this,
# '--app postgres' reset the superuser's password, and '--app authentik' the
# password of a platform service.
_pg_refusal() {
    local username="$1" database="$2" admin_pass="$3" rotate="$4"
    local superuser owner others

    if [[ "$username" == "postgres" || "$username" == pg_* ]]; then
        echo "'$username' is a role of PostgreSQL itself. Choose another app name."
        return 0
    fi
    case "$database" in
        postgres|template0|template1)
            echo "'$database' is a database of PostgreSQL itself. Choose another name."
            return 0 ;;
    esac

    # An unanswered question is a refusal: it must not read as "nothing there".
    if ! superuser=$(_pg_exec "SELECT rolsuper FROM pg_roles WHERE rolname = '$username'" "$admin_pass") \
        || ! owner=$(_pg_exec "SELECT pg_get_userbyid(datdba) FROM pg_database WHERE datname = '$database'" "$admin_pass") \
        || ! others=$(_pg_exec "SELECT string_agg(d.datname, ', ') FROM pg_database d JOIN pg_roles r ON r.oid = d.datdba WHERE r.rolname = '$username' AND d.datname <> '$database'" "$admin_pass"); then
        echo "Could not ask PostgreSQL who owns what. Is it running? Check: uis status"
        return 0
    fi

    if [[ "$superuser" == "t" ]]; then
        echo "The role '$username' is a superuser. Choose another app name."
    elif [[ -n "$owner" && "$owner" != "$username" ]]; then
        echo "The database '$database' belongs to '$owner', not to '$username'. Choose another database name, or, if it really is this app's: ALTER DATABASE \"$database\" OWNER TO \"$username\""
    elif [[ -z "$owner" && -n "$others" && "$rotate" != "true" ]]; then
        echo "The role '$username' already owns: $others. Setting up '$database' would change its password. Choose another app name, or add --rotate if you mean it."
    fi
}

# Ensure a Kubernetes namespace exists (idempotent)
_pg_ensure_namespace() {
    local ns="$1"
    local kubeconf="${KUBECONF:-/mnt/urbalurbadisk/.uis.secrets/generated/kubeconfig/kubeconf-all}"
    kubectl create namespace "$ns" \
        --kubeconfig="$kubeconf" \
        --dry-run=client -o yaml 2>/dev/null \
        | kubectl apply --kubeconfig="$kubeconf" -f - >/dev/null 2>&1
}

# Create or update a K8s Secret containing DATABASE_URL (idempotent)
# ─── whether to expose on the host: ONE decision, called from both tails ───
#
# 🔴 THIS FILE HAS TWO PARALLEL TAILS and every fix has had to be applied to
# both. Its own comment below says so about the init file, which "used to be
# applied only on the create path, several hundred lines below a `return 0`
# this branch reaches first". The 1.6.166 expose guard repeated that mistake
# exactly: it landed on the create path, the database-already-exists path kept
# its unguarded call, and **every re-run reopened the port** (imac, #1704).
#
# So this is a function rather than a guard written twice. A bare
# `expose_service` call in this file is now a defect by construction, and the
# test counts call sites instead of checking that a guarded one exists — which
# is why 9/9 green did not catch it.
_pg_maybe_expose() {
    local service_id="$1" namespace="$2"

    # ⚠️ --namespace is the signal that the consumer is IN-CLUSTER: it is the
    # flag that says "write the credential into a Secret here". The host
    # port-forward serves the other case, a devcontainer reaching
    # host.docker.internal. They are alternatives.
    if [[ -n "$namespace" ]]; then
        echo "Not exposing $service_id on the host: --namespace means the consumer" >&2
        echo "  is in-cluster and reaches it at $PG_CLUSTER_HOST:$PG_INTERNAL_PORT." >&2
        echo "  For local development instead: uis expose $service_id" >&2
        return 0
    fi

    # The other way of using configure, which is easy to take by mistake.
    echo "No login was put in the cluster: without --namespace this is for development" >&2
    echo "  on your own machine. For an app in the cluster, run it again with" >&2
    echo "  --namespace <app> --secret-name-prefix <app>." >&2

    type expose_service &>/dev/null || return 0
    _is_exposed "$service_id" 2>/dev/null && return 0

    echo "Auto-exposing $service_id on the host for local development..." >&2
    echo "  It keeps running after this command exits." >&2
    echo "  Stop it with: uis expose $service_id --stop" >&2
    expose_service "$service_id" >&2 || true
}

_pg_create_secret() {
    local ns="$1"
    local secret_name="$2"
    local database_url="$3"
    local kubeconf="${KUBECONF:-/mnt/urbalurbadisk/.uis.secrets/generated/kubeconfig/kubeconf-all}"

    # --env-prefix DB also writes DB_HOST, DB_PORT and so on, the names a NAIS app
    # reads. The prefix is remembered on the Secret, so a later run without the
    # flag does not take the keys away from a running app.
    local prefix="${PG_ENV_PREFIX:-}"
    if [[ -z "$prefix" ]]; then
        prefix=$(kubectl get secret "$secret_name" -n "$ns" --kubeconfig="$kubeconf" \
            -o jsonpath='{.metadata.annotations.urbalurba\.io/env-prefix}' 2>/dev/null || true)
    fi
    [[ "$prefix" =~ ^[A-Z][A-Z0-9_]*$ ]] || prefix=""
    local extra=() annotate=()
    if [[ -n "$prefix" ]]; then
        # postgresql://user:password@host:port/database
        local rest="${database_url#*://}"
        local creds="${rest%%@*}" at="${rest#*@}"
        local hostport="${at%%/*}" database="${at#*/}"
        local host="${hostport%%:*}" port="${hostport##*:}"
        extra=(--from-literal="${prefix}_HOST=$host" --from-literal="${prefix}_PORT=$port"
               --from-literal="${prefix}_DATABASE=$database"
               --from-literal="${prefix}_USERNAME=${creds%%:*}" --from-literal="${prefix}_PASSWORD=${creds#*:}"
               --from-literal="${prefix}_URL=$database_url"
               --from-literal="${prefix}_JDBC_URL=jdbc:postgresql://$hostport/$database?user=${creds%%:*}&password=${creds#*:}")
        annotate=("urbalurba.io/env-prefix=$prefix")
    fi

    # ⚠️ Labelled, so a person or a rebuild can tell this from a hand-made
    # Secret of the same name. Nothing marked it before, which is the same gap
    # the oauth2-proxy objects carry labels to close (urb-agents#1700 item 4).
    kubectl create secret generic "$secret_name" \
        --namespace="$ns" \
        --from-literal=DATABASE_URL="$database_url" \
        "${extra[@]}" \
        --kubeconfig="$kubeconf" \
        --dry-run=client -o yaml 2>/dev/null \
        | kubectl label --local -f - --dry-run=client -o yaml \
            "app.kubernetes.io/managed-by=uis" \
            "urbalurba.io/generated-by=configure-postgresql" 2>/dev/null \
        | if [[ ${#annotate[@]} -gt 0 ]]; then
              kubectl annotate --local -f - --dry-run=client -o yaml "${annotate[@]}" 2>/dev/null
          else cat; fi \
        | kubectl apply --kubeconfig="$kubeconf" -f - >/dev/null 2>&1
}

# Build JSON fragment for namespace/secret fields (empty if not requested)
# Read the password back out of the Secret this installation wrote.
#
# 🔴 UIS "does not store per-app passwords" — but it DOES: it wrote the
# DATABASE_URL into a Kubernetes Secret and that URL carries the password. Not
# reading it back is what forced a rotation on every re-install, and a rotation
# is what broke a running application whose pod had already read the old value
# (imac, urb-agents#492).
#
# Generated passwords are `openssl rand -base64 24 | tr -d '/+=' | head -c 32`,
# so alphanumeric — the URL parse below cannot be confused by a delimiter.
_pg_password_from_secret() {
    local ns="$1" secret_name="$2"
    [[ -n "$ns" && -n "$secret_name" ]] || return 0
    local kubeconf="${KUBECONF:-/mnt/urbalurbadisk/.uis.secrets/generated/kubeconfig/kubeconf-all}"
    local url
    url=$(kubectl get secret "$secret_name" -n "$ns" --kubeconfig="$kubeconf" \
            -o jsonpath='{.data.DATABASE_URL}' 2>/dev/null | base64 -d 2>/dev/null) || return 0
    [[ -n "$url" ]] || return 0
    # postgresql://user:PASSWORD@host:port/db
    local rest="${url#*://}"
    local creds="${rest%%@*}"
    [[ "$creds" == *:* ]] || return 0
    # The Secret can be written by the app's own repository, and the password
    # ends up in SQL run as the superuser: only the form UIS itself makes.
    [[ "${creds#*:}" =~ ^[A-Za-z0-9]{16,64}$ ]] || return 0
    printf '%s' "${creds#*:}"
}

# A stored password counts only if it already works. Otherwise a Secret brought
# by a repository would pass as proof that the database is its own.
_pg_working_password() {
    local ns="$1" secret_name="$2" user="$3" database="$4" stored wrong
    stored=$(_pg_password_from_secret "$ns" "$secret_name")
    [[ -n "$stored" ]] || return 0
    _pg_exec_db "SELECT 1" "$database" "$user" "$stored" >/dev/null 2>&1 || return 0
    # A server that lets a wrong password in proves nothing by letting this in.
    wrong="x$(openssl rand -hex 12)"
    ! _pg_exec_db "SELECT 1" "$database" "$user" "$wrong" >/dev/null 2>&1 || return 0
    printf '%s' "$stored"
}

_pg_secret_json_fragment() {
    local namespace="$1"
    local secret_name="$2"
    if [[ -n "$namespace" && -n "$secret_name" ]]; then
        echo ",\"secret_name\":\"$secret_name\",\"secret_namespace\":\"$namespace\",\"env_var\":\"DATABASE_URL\""
    fi
}

# Main handler — called by configure.sh
configure_service() {
    local service_id="$1"
    local app_name="$2"
    local database_name="$3"
    local init_file="$4"
    local json_output="$5"
    local namespace="${6:-}"
    local secret_name_prefix="${7:-}"
    # 8=schemas 9=url_prefix are postgrest's; 10 is rotate, which configure.sh
    # has always passed and this handler never read — so `--rotate` was a flag
    # a user could set and nothing honoured, while a rotation happened
    # unconditionally instead.
    local rotate="${10:-false}"

    # 🔴 PURGE IS ARGUMENT 11 AND THIS HANDLER NEVER READ IT.
    #
    # Exactly the bug the comment above records for `rotate`, left in place for
    # the flag next to it. `--help` promises "Remove the application's database
    # and role"; what happened instead was an ordinary configure run, so on an
    # existing database `--purge` ROTATED the password and left the database
    # and the role standing. imac ran it on a disposable app and had to drop
    # both by hand (urb-agents#1720).
    #
    # ⚠️ Refused rather than implemented. Writing an untested DROP DATABASE
    # from a machine with no cluster is the one change I should not make on a
    # command whose whole promise is deletion — and a flag that silently does
    # something else is worse than one that says no.
    local purge="${11:-false}"
    if [[ "$purge" == "true" ]]; then
        if [[ "$json_output" == true ]]; then
            _configure_error "usage" "$service_id" "--purge is not implemented for postgresql. It did not remove anything; it rotated the password. Drop the database and role by hand."
            return 1
        fi
        # ⚠️ Derive the REAL names rather than printing placeholders. The first
        # version of this message said `DROP ROLE "<app>_user"`, and there is no
        # `_user` suffix — configure names the role after the app with hyphens
        # turned into underscores, and the database with `_db` appended. So the
        # refusal was honest about refusing and wrong about the remedy, on a
        # command whose whole point is removing things (imac, #1721).
        local _p_db _p_role
        _p_role=$(echo "${app_name}" | tr '-' '_')
        _p_db="${_p_role}_db"
        log_error "--purge is not implemented for postgresql."
        echo "    It was accepted and ignored until 1.6.170, which meant it ROTATED" >&2
        echo "    the password and left the database and role in place." >&2
        echo "" >&2
        echo "    To remove them, connect as the admin role and run:" >&2
        echo "      DROP DATABASE \"${database_name:-$_p_db}\";" >&2
        echo "      DROP ROLE \"$_p_role\";" >&2
        if [[ -n "$namespace" ]]; then
            echo "    then: kubectl delete secret $secret_name -n $namespace" >&2
        fi
        return 1
    fi

    local PG_ENV_PREFIX="${12:-}"
    if [[ -n "$PG_ENV_PREFIX" ]] && { [[ ! "$PG_ENV_PREFIX" =~ ^[A-Z][A-Z0-9_]*$ ]] || [[ -z "$namespace" ]]; }; then
        if [[ "$json_output" == true ]]; then
            _configure_error "usage" "$service_id" "--env-prefix takes capital letters, digits and _, and needs --namespace"
        fi
        log_error "--env-prefix takes capital letters, digits and _, and needs --namespace."
        return 1
    fi

    # Compute secret name once
    local secret_name=""
    if [[ -n "$secret_name_prefix" ]]; then
        secret_name="${secret_name_prefix}-db"
    fi

    # Derive database name if not provided
    if [[ -z "$database_name" ]]; then
        # Convert app-name to app_name_db
        database_name=$(echo "${app_name}" | tr '-' '_')"_db"
    fi

    # Derive username from app name (convert hyphens to underscores)
    local username
    username=$(echo "${app_name}" | tr '-' '_')

    # 🔴 Validate both identifiers BEFORE anything runs as the database admin.
    #
    # These are interpolated into SQL executed as the postgres superuser. The
    # derived defaults are safe by construction, but --database is operator- and
    # template-supplied: `{{ params.app_name }}` reaches here verbatim. A name
    # containing a double quote would break out of the quoting added below, and
    # this is the one command in UIS where that matters most.
    local _ident
    for _ident in "$app_name" "$database_name" "$username"; do
        if [[ ! "$_ident" =~ ^[A-Za-z0-9_-]+$ ]]; then
            if [[ "$json_output" == true ]]; then
                _configure_error "usage" "$service_id" "Invalid identifier '$_ident': letters, digits, underscore and hyphen only"
            fi
            log_error "Invalid identifier '$_ident'."
            echo "  Letters, digits, underscore and hyphen only — these become SQL" >&2
            echo "  identifiers and a Kubernetes Secret name." >&2
            return 1
        fi
    done

    echo "Configuring PostgreSQL for app '$app_name'..." >&2

    # Get admin password
    local admin_pass
    admin_pass=$(_pg_get_admin_password)
    if [[ -z "$admin_pass" ]]; then
        if [[ "$json_output" == true ]]; then
            _configure_error "create_resources" "$service_id" "Could not read PGPASSWORD from urbalurba-secrets. Run: uis secrets apply"
        fi
        log_error "Could not read PGPASSWORD from urbalurba-secrets"
        return 1
    fi

    local refusal
    refusal=$(_pg_refusal "$username" "$database_name" "$admin_pass" "$rotate")
    if [[ -z "$refusal" && -n "${_PG_FOR_REPO:-}" ]]; then
        refusal=$(_pg_repo_refusal "$database_name" "$admin_pass" "$(_pg_working_password "$namespace" "$secret_name" "$username" "$database_name")")
    fi
    if [[ -n "$refusal" ]]; then
        if [[ "$json_output" == true ]]; then
            _configure_error "create_resources" "$service_id" "$(_pg_escape_json "$refusal")"
        fi
        log_error "$refusal"
        return 1
    fi

    # Get the expose port (used in both ok and already_configured responses)
    local expose_port
    expose_port=$(_get_expose_port "$service_id" 2>/dev/null || echo "35432")

    # Check idempotency — if database already exists, reset password and return credentials
    # (DCT needs full connection details on already_configured — see gap from DCT round 1)
    if _pg_database_exists "$database_name" "$admin_pass"; then
        # 🔴 PRESERVE THE CREDENTIAL BY DEFAULT. Rotate only when asked.
        #
        # This path used to mint a new password unconditionally, and a re-install
        # then left a running application holding the old one: the Secret was
        # updated, the consumer's pod was not restarted because nothing about its
        # Deployment changed, and the ETL failed with "password authentication
        # failed" on an install that had just exited 0 (imac, urb-agents#492).
        #
        # The rotation existed because "UIS does not store per-app passwords".
        # It does — in the Secret it wrote. Reading it back removes the reason.
        # Where there is no Secret to read (no --namespace), a new password is
        # the only way to return a usable credential, so it rotates and says so.
        local app_password="" rotated=false
        if [[ "$rotate" != "true" ]]; then
            app_password="$(_pg_working_password "$namespace" "$secret_name" "$username" "$database_name")"
        fi

        if [[ -n "$app_password" ]]; then
            echo "Database '$database_name' already exists — reusing the credential from '$secret_name'." >&2
        else
            if [[ "$rotate" == "true" ]]; then
                echo "Database '$database_name' already exists — rotating the password as requested." >&2
            else
                echo "Database '$database_name' already exists — no stored credential to reuse; minting a new one." >&2
            fi
            app_password=$(openssl rand -base64 24 | tr -d '/+=' | head -c 32)
            app_password=${app_password//h2/hx}   # an app may read 'h2' in a JDBC URL as a database type
            rotated=true
        fi

        local alter_result alter_rc=0
        alter_result=$(_pg_exec "ALTER USER \"$username\" WITH PASSWORD '$app_password'" "$admin_pass" 2>&1) || alter_rc=$?
        if [[ $alter_rc -ne 0 ]]; then
            if [[ "$json_output" == true ]]; then
                _configure_error "create_resources" "$service_id" "Failed to reset password for user '$username': $alter_result"
            fi
            log_error "Failed to reset password for user '$username'"
            return 1
        fi
        _pg_record_repo "$database_name" "$admin_pass"

        _pg_maybe_expose "$service_id" "$namespace"

        # Build cluster URL with the new password
        local cluster_url="postgresql://$username:$app_password@$PG_CLUSTER_HOST:$PG_INTERNAL_PORT/$database_name"

        # If --namespace was passed, ensure namespace exists and update the secret with the new password
        if [[ -n "$namespace" ]]; then
            echo "Ensuring namespace '$namespace' exists..." >&2
            _pg_ensure_namespace "$namespace"
            echo "Updating secret '$secret_name' in namespace '$namespace'..." >&2
            _pg_create_secret "$namespace" "$secret_name" "$cluster_url"
        fi

        # Extensions before the init file, so the init SQL can use the types.
        local re_ext_err
        if ! re_ext_err=$(_pg_ensure_extensions "$database_name" "$admin_pass" 2>&1); then
            if [[ "$json_output" == true ]]; then
                _configure_error "extensions" "$service_id" "Failed to activate extensions in '$database_name': $(_pg_escape_json "$re_ext_err")"
            fi
            log_error "Failed to activate extensions in '$database_name'"
            echo "$re_ext_err" >&2
            return 1
        fi

        # 🔴 Apply the init file HERE TOO. It used to be applied only on the
        # create path, several hundred lines below a `return 0` this branch
        # reaches first — so on an existing database the init SQL was read from
        # stdin and silently discarded.
        #
        # That is the install-time guarantee the whole application-catalogue
        # design rests on: `template install` prints
        #   `configure postgresql ... --init-file -   (stdin: 35 lines)`
        # and then, on any database that already existed, applied none of them
        # and exited 0. The second run of an install does something materially
        # different from the first and reports the same success.
        #
        # ⚠️ Re-applying is safe BY CONTRACT, not by luck: an `init:` must
        # satisfy "the schema after one application equals the schema after
        # two" (atlas, urb-agents#362 — measured, and their migrations did not
        # have that property until they fixed it). That requirement exists
        # precisely so this path can exist.
        local init_applied=false
        if [[ -n "$init_file" ]]; then
            echo "Applying init file from ${init_file/#-/stdin} (database already existed)..." >&2
            local re_init_result re_init_exit
            re_init_result=$(_pg_run_init "$database_name" "$username" "$app_password" "$init_file") && re_init_exit=0 || re_init_exit=$?
            if [[ $re_init_exit -ne 0 ]]; then
                echo "Init file failed:" >&2
                echo "$re_init_result" >&2
                # ⚠️ NO ROLLBACK HERE, deliberately. The create path drops the
                # database it just made; this database predates the command and
                # may hold data nothing can reconstruct. Refuse loudly and do
                # NOT drop it — dropping someone else's data to tidy up a failed
                # re-run is not a trade this command gets to make.
                #
                # 🔴 But "not dropped" is not "untouched", and this comment used
                # to say `leave it alone`. _pg_apply_init_file runs psql with
                # ON_ERROR_STOP and NO --single-transaction, so every statement
                # before the failing one is already COMMITTED: a multi-statement
                # init that fails part-way leaves a schema that is neither the
                # old one nor the new one. `database_preserved: true` below is
                # true about the DATABASE and reads as a claim about the SCHEMA.
                # Whether to add --single-transaction is a real trade (CREATE
                # INDEX CONCURRENTLY and friends cannot run in one) and is
                # PLAN-cli-init-file-partial-apply. Until it is decided, the
                # honest statement is the one in this comment.
                if [[ "$json_output" == true ]]; then
                    local re_escaped
                    re_escaped=$(echo "$re_init_result" | python3 -c 'import sys,json; print(json.dumps(sys.stdin.read().strip())[1:-1])' 2>/dev/null || echo "$re_init_result" | tr '\n' ' ' | sed 's/"/\\"/g; s/\\/\\\\/g')
                    cat <<EOF
{"status":"error","phase":"init_file","service":"postgresql","detail":"$re_escaped","database_preserved":true}
EOF
                    exit 1
                fi
                log_error "Init file failed on an existing database. The database was NOT dropped."
                return 1
            fi
            echo "Init file applied successfully." >&2
            init_applied=true
        fi

        # ⚠️ The password was just rotated and UIS does not store it, so any
        # workload holding the OLD one keeps failing until it re-reads the
        # Secret. Env-var consumers re-read only on pod restart — which is the
        # normal case for a Dagster code location. Say so; a silent credential
        # rotation under a running application is the kind of thing that gets
        # diagnosed as a network fault.
        if [[ "$rotated" == true ]]; then
            log_warn "Password for '$username' was rotated. Workloads holding the old credential"
            echo "         will fail until their pods restart and re-read '$secret_name'." >&2
            echo "         Restart them, or re-run without --rotate once a Secret exists." >&2
        fi

        local secret_fragment
        secret_fragment=$(_pg_secret_json_fragment "$namespace" "$secret_name")

        if [[ "$json_output" == true ]]; then
            cat <<EOF
{"status":"already_configured","service":"postgresql","local":{"host":"host.docker.internal","port":$expose_port,"database_url":"postgresql://$username:$app_password@host.docker.internal:$expose_port/$database_name"},"cluster":{"host":"$PG_CLUSTER_HOST","port":$PG_INTERNAL_PORT,"database_url":"$cluster_url"},"database":"$database_name","username":"$username","password":"$app_password"$secret_fragment,"init_applied":$init_applied,"rotated":$rotated,"message":"Database and user already existed; any init file was re-applied. rotated=true means the previous credential is invalid and consumers must restart."}
EOF
            return 0
        fi
        # 🔴 "password reset" was said even when the password was REUSED. imac
        # compared the Secret's data by hash across a re-run and found it
        # byte-identical, while this line claimed a reset (#1704). The code
        # already knows which happened — $rotated — so it now says so.
        #
        # ⚠️ And the Secret reference was missing here. 1.6.166 added it to the
        # create tail only, so the path that runs on every re-run offered no
        # way to reach the credential it had just confirmed. Same two-tails
        # trap as the expose guard above.
        if [[ "$rotated" == "true" ]]; then
            log_info "Database '$database_name' already existed; password ROTATED for '$username'."
        else
            log_info "Database '$database_name' already existed; existing credential reused for '$username'."
        fi
        if [[ -n "$namespace" ]]; then
            echo "  Secret:  $secret_name (namespace: $namespace, key: DATABASE_URL)" >&2
            echo "  Read it: kubectl get secret $secret_name -n $namespace -o jsonpath='{.data.DATABASE_URL}' | base64 -d" >&2
        fi
        return 0
    fi

    # Generate per-app password (2UIS — UIS does not store this)
    local app_password
    app_password=$(openssl rand -base64 24 | tr -d '/+=' | head -c 32)
    app_password=${app_password//h2/hx}   # an app may read 'h2' in a JDBC URL as a database type

    echo "Ensuring role '$username' exists with the password about to be published..." >&2

    # Track whether WE made it: the rollback below must not drop a role that
    # predates this command.
    local role_err role_outcome role_rc=0
    role_err=$(mktemp)
    role_outcome=$(_pg_ensure_role "$username" "$app_password" "$admin_pass" 2>"$role_err") || role_rc=$?
    if [[ $role_rc -ne 0 ]]; then
        local role_detail
        role_detail=$(tr '\n' ' ' < "$role_err")
        rm -f "$role_err"
        if [[ "$json_output" == true ]]; then
            _configure_error "create_resources" "$service_id" "${role_detail:-Could not ensure role '$username'}"
        fi
        log_error "Could not ensure role '$username' with a usable password."
        [[ -n "$role_detail" ]] && echo "  $role_detail" >&2
        return 1
    fi
    [[ -s "$role_err" ]] && cat "$role_err" >&2
    rm -f "$role_err"

    local user_was_created=false
    if [[ "$role_outcome" == "created" ]]; then
        user_was_created=true
        echo "Created user '$username'." >&2
    else
        # ⚠️ Say it plainly. The role outliving its database is the NORMAL
        # result of removing an application without --purge, so this branch is
        # reached by ordinary use and not only by mishap.
        log_warn "Role '$username' already existed — its password has been RESET to the one this install publishes."
        echo "    Any other consumer of '$username' must restart to pick it up." >&2
    fi

    echo "Creating database '$database_name'..." >&2

    # Create database
    local create_db_result
    # ⚠️ QUOTE the database identifier. A hyphen is legal in a quoted identifier
    # and a syntax error in an unquoted one, and the username is derived with
    # `-` -> `_` while the database name is not — so `--param app_name=atlas-t`
    # produced `CREATE DATABASE atlas-t OWNER atlas_t` and failed at the hyphen,
    # AFTER creating the role, which was then left orphaned (imac,
    # urb-agents#481, following an instruction of mine that named exactly that
    # parameter). All-lowercase unquoted and quoted identifiers are the same
    # object, so nothing existing changes.
    local create_db_rc=0
    create_db_result=$(_pg_exec "CREATE DATABASE \"$database_name\" OWNER \"$username\"" "$admin_pass" 2>&1) || create_db_rc=$?
    if [[ $create_db_rc -ne 0 ]]; then
        # Roll back the role we just created. Leaving it behind made the next
        # attempt a two-step manual cleanup for the tester rather than a re-run.
        if [[ "$user_was_created" == true ]]; then
            echo "Rolling back: dropping user '$username' created moments ago..." >&2
            _pg_exec "DROP USER IF EXISTS \"$username\"" "$admin_pass" >/dev/null 2>&1
        fi
        if [[ "$json_output" == true ]]; then
            _configure_error "create_resources" "$service_id" "Failed to create database '$database_name': $create_db_result"
        fi
        log_error "Failed to create database '$database_name' (psql exit $create_db_rc)"
        # ⚠️ SHOW THE PSQL TEXT. The user's entire diagnostic used to be
        # "Configure produced no output for postgresql (exit code: 2)" — and
        # psql exit 2 is "connection to the server went bad", which is the
        # whole answer and was thrown away (imac, urb-agents#506).
        [[ -n "$create_db_result" ]] && echo "  $create_db_result" >&2
        return 1
    fi
    _pg_record_repo "$database_name" "$admin_pass"

    # Grant privileges
    _pg_exec "GRANT ALL PRIVILEGES ON DATABASE \"$database_name\" TO \"$username\"" "$admin_pass" >/dev/null 2>&1

    echo "Database '$database_name' created with user '$username'." >&2

    # Extensions before the init file, so the init SQL can use the types.
    local ext_err
    if ! ext_err=$(_pg_ensure_extensions "$database_name" "$admin_pass" 2>&1); then
        if [[ "$json_output" == true ]]; then
            _configure_error "extensions" "$service_id" "Failed to activate extensions in '$database_name': $(_pg_escape_json "$ext_err")"
        fi
        log_error "Failed to activate extensions in '$database_name'"
        echo "$ext_err" >&2
        return 1
    fi
    echo "Extensions activated in '$database_name'." >&2

    # Apply init file if provided via stdin
    if [[ -n "$init_file" ]]; then
        echo "Applying init file from ${init_file/#-/stdin}..." >&2
        # Guard against set -e: capture both output and exit code without triggering exit
        local init_result init_exit
        init_result=$(_pg_run_init "$database_name" "$username" "$app_password" "$init_file") && init_exit=0 || init_exit=$?
        if [[ $init_exit -ne 0 ]]; then
            # Show the real psql error on stderr so users can see what went wrong
            echo "Init file failed:" >&2
            echo "$init_result" >&2

            # Roll back: drop the database and user we just created
            echo "Rolling back: dropping database '$database_name' and user '$username'..." >&2
            _pg_exec "DROP DATABASE IF EXISTS \"$database_name\"" "$admin_pass" >/dev/null 2>&1
            _pg_exec "DROP USER IF EXISTS \"$username\"" "$admin_pass" >/dev/null 2>&1

            if [[ "$json_output" == true ]]; then
                # Build JSON detail from the full psql error output
                local escaped_detail
                escaped_detail=$(echo "$init_result" | python3 -c 'import sys,json; print(json.dumps(sys.stdin.read().strip())[1:-1])' 2>/dev/null || echo "$init_result" | tr '\n' ' ' | sed 's/"/\\"/g; s/\\/\\\\/g')
                # Emit JSON error on STDOUT (DCT parses stdout)
                cat <<EOF
{"status":"error","phase":"init_file","service":"postgresql","detail":"$escaped_detail"}
EOF
                exit 1
            fi
            log_error "Init file failed and rollback performed"
            return 1
        fi
        echo "Init file applied successfully." >&2
    fi

    _pg_maybe_expose "$service_id" "$namespace"

    # Build cluster URL (used for both JSON and secret)
    local cluster_url="postgresql://$username:$app_password@$PG_CLUSTER_HOST:$PG_INTERNAL_PORT/$database_name"

    # If --namespace was passed, ensure namespace exists and create the secret
    if [[ -n "$namespace" ]]; then
        echo "Ensuring namespace '$namespace' exists..." >&2
        _pg_ensure_namespace "$namespace"
        echo "Creating secret '$secret_name' in namespace '$namespace'..." >&2
        _pg_create_secret "$namespace" "$secret_name" "$cluster_url"
    fi

    local secret_fragment
    secret_fragment=$(_pg_secret_json_fragment "$namespace" "$secret_name")

    # Return JSON on stdout (Decision #13)
    if [[ "$json_output" == true ]]; then
        cat <<EOF
{"status":"ok","service":"postgresql","local":{"host":"host.docker.internal","port":$expose_port,"database_url":"postgresql://$username:$app_password@host.docker.internal:$expose_port/$database_name"},"cluster":{"host":"$PG_CLUSTER_HOST","port":$PG_INTERNAL_PORT,"database_url":"$cluster_url"},"database":"$database_name","username":"$username","password":"$app_password"$secret_fragment}
EOF
    else
        echo ""
        echo "PostgreSQL configured for '$app_name':"
        echo "  Database: $database_name"
        echo "  Username: $username"
        # 🔴 WITH --namespace THE CREDENTIAL ALREADY HAS A HOME, so stdout does
        # not need a copy. It printed the password and two URLs containing it —
        # four credential lines — and for an agent stdout IS its transcript,
        # which is why #1676 had to be sent with "do not post the output"
        # (imac, urb-agents#1700).
        #
        # ⚠️ Without --namespace there is no Secret, so the password on stdout
        # is the only way to return a usable credential and it still prints.
        # `--json` is unchanged: it is opt-in and machine-read.
        if [[ -n "$namespace" ]]; then
            echo ""
            echo "  Secret:  $secret_name (namespace: $namespace, key: DATABASE_URL)"
            echo "  Read it: kubectl get secret $secret_name -n $namespace -o jsonpath='{.data.DATABASE_URL}' | base64 -d"
        else
            echo "  Password: $app_password"
            echo ""
            echo "  Local:   postgresql://$username:$app_password@host.docker.internal:$expose_port/$database_name"
            echo "  Cluster: $cluster_url"
        fi
    fi
}
