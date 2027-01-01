#!/bin/bash
# secrets-management.sh - Secrets management for UIS
#
# Provides commands for initializing, generating, and applying secrets.
# Works with the .uis.secrets/ structure.

# Guard against multiple sourcing
[[ -n "${_UIS_SECRETS_MANAGEMENT_LOADED:-}" ]] && return 0
_UIS_SECRETS_MANAGEMENT_LOADED=1

# Determine script directory for sourcing siblings
_SECRETS_SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Source dependencies
source "$_SECRETS_SCRIPT_DIR/logging.sh"
source "$_SECRETS_SCRIPT_DIR/utilities.sh"
source "$_SECRETS_SCRIPT_DIR/paths.sh"
source "$_SECRETS_SCRIPT_DIR/first-run.sh"
source "$_SECRETS_SCRIPT_DIR/cloudflare-envs.sh"

# ============================================================
# Secrets Directory Functions (wrappers for paths.sh)
# ============================================================

# Get the user secrets directory (.uis.secrets/)
# Usage: get_user_secrets_dir
# Output: Path to .uis.secrets/ directory
get_user_secrets_dir() {
    get_secrets_dir
}

# Get the secrets templates directory
# Usage: get_secrets_templates_dir
# Output: Path to templates/uis.secrets/
get_secrets_templates_dir() {
    get_secrets_templates_dir_from_paths
}

# Internal: wrapper to avoid name collision
get_secrets_templates_dir_from_paths() {
    echo "$(get_templates_dir)/uis.secrets"
}

# Check if user has configured secrets
# Usage: has_user_secrets
# Returns: 0 if .uis.secrets/ exists and has config, 1 otherwise
has_user_secrets() {
    local secrets_dir
    secrets_dir=$(get_user_secrets_dir)

    [[ -d "$secrets_dir/secrets-config" && \
       -f "$secrets_dir/secrets-config/00-common-values.env.template" ]]
}

# ============================================================
# Secrets Initialization
# ============================================================

# Initialize secrets directory structure
# Usage: init_secrets
# Creates: .uis.secrets/ with subdirectories and default templates
init_secrets() {
    local secrets_dir
    secrets_dir=$(get_user_secrets_dir)

    if [[ -d "$secrets_dir" ]]; then
        log_warn "Secrets directory already exists: $secrets_dir"
        log_info "To reset, remove it first: rm -rf $secrets_dir"
        return 1
    fi

    log_info "Creating secrets directory structure..."

    # Create directory structure
    mkdir -p "$secrets_dir/secrets-config"
    mkdir -p "$secrets_dir/kubernetes"

    # Copy default template from UIS templates
    local uis_root
    uis_root=$(get_uis_root)
    local template_dir="$uis_root/templates"

    if [[ -f "$template_dir/default-secrets.env" ]]; then
        cp "$template_dir/default-secrets.env" \
           "$secrets_dir/secrets-config/00-common-values.env.template"
        local own_password
        if own_password=$(generate_admin_password); then
            sed -i.bak "s/^DEFAULT_ADMIN_PASSWORD=.*/DEFAULT_ADMIN_PASSWORD=${own_password}/" \
                "$secrets_dir/secrets-config/00-common-values.env.template"
            rm -f "$secrets_dir/secrets-config/00-common-values.env.template.bak"
        else
            log_warn "Could not make an admin password: set DEFAULT_ADMIN_PASSWORD yourself"
        fi
        log_success "Created 00-common-values.env.template with working defaults"
    else
        log_warn "default-secrets.env not found in $template_dir — secrets template not created"
    fi

    # Copy README
    if [[ -f "$uis_root/templates/uis.secrets/README.md" ]]; then
        cp "$uis_root/templates/uis.secrets/README.md" "$secrets_dir/"
    fi

    # Copy .gitignore
    if [[ -f "$uis_root/templates/uis.secrets/.gitignore" ]]; then
        cp "$uis_root/templates/uis.secrets/.gitignore" "$secrets_dir/"
    else
        echo "# Never commit secrets" > "$secrets_dir/.gitignore"
        echo "*" >> "$secrets_dir/.gitignore"
        echo "!.gitignore" >> "$secrets_dir/.gitignore"
        echo "!README.md" >> "$secrets_dir/.gitignore"
    fi

    log_success "Secrets directory initialized: $secrets_dir"
    echo ""
    echo "Next steps:"
    echo "  1. Edit: $secrets_dir/secrets-config/00-common-values.env.template"
    echo "  2. Generate: uis secrets generate"
    echo "  3. Apply: uis secrets apply"

    return 0
}

# ============================================================
# Show a value
# ============================================================

# Usage: show_secret [KEY]   — without KEY: the admin login
show_secret() {
    local key="${1:-}"
    local config
    config="$(get_user_secrets_dir)/secrets-config/00-common-values.env.template"

    if [[ ! -f "$config" ]]; then
        log_error "No secrets file yet. Run: ./uis start"
        return 1
    fi
    if [[ -n "$key" && ! "$key" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]]; then
        log_error "'$key' is not the name of a value"
        return 1
    fi

    # In a subshell: the file is shell, and refers to its own earlier values.
    (
        set +u
        # shellcheck source=/dev/null
        source "$config" >/dev/null 2>&1
        if [[ -n "$key" ]]; then
            if [[ -z "${!key+set}" ]]; then
                echo "No value named $key in $config" >&2
                exit 1
            fi
            printf '%s\n' "${!key}"
            exit 0
        fi
        echo "Admin login for the services installed by UIS"
        echo
        echo "  Password:  ${DEFAULT_ADMIN_PASSWORD}"
        echo "  User name: admin        (ArgoCD, Grafana, Epinio and most others)"
        echo "             akadmin      (Authentik)"
        echo "             ${DEFAULT_ADMIN_EMAIL}   (where a service asks for an email)"
        echo
        echo "A service takes a changed password when you run:"
        echo "  ./uis secrets generate && ./uis secrets apply && ./uis deploy <service>"
    )
}

# ============================================================
# Secrets Status
# ============================================================

# Show secrets configuration status
# Usage: show_secrets_status
show_secrets_status() {
    local secrets_dir
    secrets_dir=$(get_user_secrets_dir)

    print_section "Secrets Configuration Status"

    if has_user_secrets; then
        echo "Secrets Source: Custom configuration"
        echo "Location: $secrets_dir"
    elif is_using_default_secrets; then
        echo "Secrets Source: Built-in defaults (no .uis.secrets/ found)"
        echo ""
        log_info "Using built-in defaults - suitable for localhost development"
        log_info "Run 'uis secrets init' to customize"
    else
        echo "Secrets Source: Unknown"
    fi

    echo ""

    # Show default values status
    echo "Core Variables (have working defaults):"
    local vars_core="DEFAULT_ADMIN_EMAIL DEFAULT_ADMIN_PASSWORD DEFAULT_DATABASE_PASSWORD DEFAULT_REDIS_PASSWORD DEFAULT_AUTHENTIK_SECRET_KEY DEFAULT_AUTHENTIK_BOOTSTRAP_PASSWORD DEFAULT_OPENWEBUI_SECRET_KEY"
    for var in $vars_core; do
        local value
        value=$(get_default_secret "$var")
        if [[ -n "$value" ]]; then
            # Mask passwords and secret keys
            if [[ "$var" == *PASSWORD* ]] || [[ "$var" == *SECRET* ]]; then
                echo "  ✅ $var: ********"
            else
                echo "  ✅ $var: $value"
            fi
        else
            echo "  ❌ $var: not set"
        fi
    done

    echo ""
    echo "External Services (configure when needed):"
    local vars_external="TAILSCALE_VM_AUTH_KEY CLOUDFLARE_DNS_TOKEN CLOUDFLARE_TUNNEL_TOKEN OPENAI_API_KEY ANTHROPIC_API_KEY GITHUB_ACCESS_TOKEN"
    for var in $vars_external; do
        local value
        value=$(get_default_secret "$var")
        if [[ -n "$value" && "$value" != '""' && "$value" != "''" ]]; then
            echo "  ✅ $var: configured"
        else
            echo "  ⚪ $var: not set"
        fi
    done

    echo ""
    echo "Per-environment Cloudflare tunnels (opt-in; 'uis network init cloudflare --env <name>'):"
    local env base var value
    for env in "${UIS_CLOUDFLARE_ENVS[@]}"; do
        for base in CLOUDFLARE_TUNNEL_TOKEN CLOUDFLARE_DNS_TOKEN BASE_DOMAIN_CLOUDFLARE; do
            var="$(_cf_var_name "$base" "$env")"
            value=$(get_default_secret "$var")
            if [[ -n "$value" && "$value" != '""' && "$value" != "''" ]]; then
                echo "  ✅ $var: configured"
            else
                echo "  ⚪ $var: not set"
            fi
        done
    done
}

# ============================================================
# Secrets Generation
# ============================================================

# Generate Kubernetes secrets from templates
# Usage: generate_secrets
# Reads: .uis.secrets/secrets-config/
# Creates: .uis.secrets/generated/kubernetes/kubernetes-secrets.yml
generate_secrets() {
    # Sync master template from source (picks up new keys from image updates)
    copy_secrets_templates

    # Validate before generating — fail early on bad email or missing variables
    if has_user_secrets && ! validate_secrets; then
        log_error "Fix validation errors before generating secrets"
        return 1
    fi

    # Use the generate function from first-run.sh
    generate_kubernetes_secrets
}

# ============================================================
# Secrets Application
# ============================================================

# Apply generated secrets to Kubernetes
# Usage: apply_secrets
# Checks multiple locations for secrets file:
# 1. .uis.secrets/generated/kubernetes/kubernetes-secrets.yml (new location)
# 2. .uis.secrets/kubernetes/kubernetes-secrets.yml (legacy location)
apply_secrets() {
    local secrets_dir
    secrets_dir=$(get_user_secrets_dir)

    # Every bare `kubectl` call below previously relied on kubectl's own default
    # resolution ($KUBECONFIG, then $HOME/.kube/config) rather than pointing at
    # UIS's own generated kubeconfig — unlike every ansible playbook in this repo,
    # which always passes kubeconfig explicitly. That default silently works only
    # as long as nothing else occupies $HOME/.kube/config; found failing for real
    # when a host-level bind mount put an unrelated, unreadable-to-ansible
    # directory there, and "uis secrets apply" errored on a permissions problem
    # that had nothing to do with secrets. Same path every other kubeconf-all
    # consumer in this codebase already uses (see configure-postgresql.sh,
    # configure-postgrest.sh, connect.sh).
    local kubeconf="${KUBECONF:-/mnt/urbalurbadisk/.uis.secrets/generated/kubeconfig/kubeconf-all}"

    # Check for secrets file in order of preference
    local secrets_file=""
    local file_locations=(
        "$secrets_dir/generated/kubernetes/kubernetes-secrets.yml"
        "$secrets_dir/kubernetes/kubernetes-secrets.yml"
    )

    for location in "${file_locations[@]}"; do
        if [[ -f "$location" ]]; then
            secrets_file="$location"
            break
        fi
    done

    if [[ -z "$secrets_file" ]]; then
        log_error "No secrets file found"
        log_info "Expected at: ${file_locations[0]}"
        log_info ""
        log_info "Run 'uis list' to trigger initialization (creates default secrets)"
        log_info "Or run 'uis secrets generate' for custom secrets"
        return 1
    fi

    log_info "Applying secrets from: $secrets_file"

    # Wait out any namespace still Terminating before applying.
    #
    # WHY: this file carries a Namespace and a urbalurba-secrets Secret for EVERY
    # service. Kubernetes refuses new content in a namespace that is being
    # deleted ("unable to create new content in namespace X because it is being
    # terminated"), and one such rejection makes the whole `kubectl apply`
    # non-zero — aborting the deploy even though every other namespace applied
    # fine.
    #
    # This bites whenever a deploy follows an undeploy closely, which `test-all`
    # does by design. Observed 2026-08-21: `undeploy backstage` returned in 9s,
    # the backstage namespace was still Terminating, and the NEXT service
    # (enonic) failed 4s in having done nothing. enonic was fine — it deployed
    # and passed 6/6 verify tests once nothing was terminating. The failure
    # names the wrong service, and which one depends on timing.
    local waited=0
    local terminating
    while [[ $waited -lt 60 ]]; do
        terminating=$(kubectl --kubeconfig "$kubeconf" get namespaces --no-headers 2>/dev/null \
            | awk '$2 == "Terminating" { print $1 }' | tr '\n' ' ')
        [[ -z "${terminating// /}" ]] && break
        [[ $waited -eq 0 ]] && log_info "Waiting for namespace(s) to finish terminating: ${terminating}"
        sleep 3
        waited=$((waited + 3))
    done
    if [[ -n "${terminating// /}" ]]; then
        # Do not fail here: a namespace stuck Terminating for 60s is a separate
        # problem, and the apply below may still succeed for every other one.
        log_warn "Namespace(s) still terminating after ${waited}s: ${terminating}"
    fi

    if ! kubectl --kubeconfig "$kubeconf" apply -f "$secrets_file"; then
        log_error "Failed to apply secrets"
        return 1
    fi

    log_success "Secrets applied successfully"
    return 0
}

# ============================================================
# Secrets Validation
# ============================================================

# Validate secrets configuration
# Usage: validate_secrets
# Returns: 0 if valid, 1 if issues found
validate_secrets() {
    local secrets_dir
    secrets_dir=$(get_user_secrets_dir)

    if ! has_user_secrets; then
        log_warn "No custom secrets configured"
        log_info "Using built-in defaults for localhost development"
        return 0
    fi

    local config_file="$secrets_dir/secrets-config/00-common-values.env.template"
    local has_issues=false

    log_info "Validating secrets configuration..."

    # Source config
    set -a
    # shellcheck source=/dev/null
    source "$config_file"
    set +a

    # Check required variables
    local required_vars="DEFAULT_ADMIN_EMAIL DEFAULT_ADMIN_PASSWORD DEFAULT_DATABASE_PASSWORD DEFAULT_REDIS_PASSWORD DEFAULT_AUTHENTIK_SECRET_KEY DEFAULT_AUTHENTIK_BOOTSTRAP_PASSWORD DEFAULT_OPENWEBUI_SECRET_KEY"
    for var in $required_vars; do
        local value
        eval "value=\${$var:-}"
        if [[ -z "$value" ]]; then
            log_error "Required variable not set: $var"
            has_issues=true
        fi
    done

    # Validate email format — pgAdmin crashes if email lacks a proper domain
    local admin_email="${DEFAULT_ADMIN_EMAIL:-}"
    if [[ -n "$admin_email" ]]; then
        local email_user="${admin_email%%@*}"
        local email_domain="${admin_email##*@}"
        if [[ "$admin_email" != *"@"* ]] || [[ -z "$email_user" ]] || [[ -z "$email_domain" ]] || [[ "$email_domain" != *.* ]]; then
            log_error "Invalid DEFAULT_ADMIN_EMAIL: '$admin_email'"
            log_error "Must be a valid email with a real domain (e.g. admin@example.com)"
            log_error "Emails like admin@localhost will cause pgAdmin to crash on startup"
            has_issues=true
        fi
    fi

    # Check for weak default passwords if using custom config
    # Every password written in this repository, not only the LocalDev ones.
    local weak_pattern="^LocalDev|^TestPassword@123$|^SecretPassword1$"
    for var in DEFAULT_ADMIN_PASSWORD DEFAULT_DATABASE_PASSWORD DEFAULT_REDIS_PASSWORD DEFAULT_AUTHENTIK_SECRET_KEY DEFAULT_AUTHENTIK_BOOTSTRAP_PASSWORD DEFAULT_OPENWEBUI_SECRET_KEY; do
        local value
        eval "value=\${$var:-}"
        if [[ "$value" =~ $weak_pattern ]]; then
            log_warn "$var is using a development default - change for production"
        fi
    done

    # Tailscale OWNER_ID derivation guards (soft-warn, matching the
    # weak-password pattern above). Hard-fail in the deploy path is
    # deferred. See PLAN-network-tailscale-owner-id-default.md.
    if [[ "${GITHUB_USERNAME:-}" == "your-github-username" ]]; then
        log_warn "GITHUB_USERNAME is still the template placeholder"
        log_warn "  TAILSCALE_OWNER_ID derives from this — set it in 00-common-values.env.template"
    fi

    local _gh_lc
    _gh_lc="$(printf '%s' "${GITHUB_USERNAME:-}" | tr '[:upper:]' '[:lower:]')"
    local _resolved_owner_id="${TAILSCALE_OWNER_ID:-k8s-${_gh_lc}}"
    if [[ ! "$_resolved_owner_id" =~ ^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$ ]]; then
        log_warn "TAILSCALE_OWNER_ID resolves to '$_resolved_owner_id'"
        log_warn "  Not a legal Tailscale device-name segment (1-63 chars of [a-z0-9-],"
        log_warn "  no leading/trailing hyphen). Tailscale will auto-suffix on collision."
    fi

    if [[ "${TAILSCALE_OWNER_ID:-}" == "k8s" ]]; then
        log_warn "TAILSCALE_OWNER_ID is still the legacy default 'k8s'"
        log_warn "  Two clusters with this default collide on the same tailnet."
        log_warn "  Recommended: leave it blank to auto-derive from GITHUB_USERNAME,"
        log_warn "  or set it explicitly (e.g. k8s-terje-mbp)."
    fi

    if [[ "$has_issues" == "true" ]]; then
        return 1
    fi

    log_success "Secrets configuration is valid"
    return 0
}

# ============================================================
# Secrets Edit
# ============================================================

# Open secrets config in editor
# Usage: edit_secrets
edit_secrets() {
    local secrets_dir
    secrets_dir=$(get_user_secrets_dir)
    local config_file="$secrets_dir/secrets-config/00-common-values.env.template"

    if [[ ! -f "$config_file" ]]; then
        log_error "Secrets config not found: $config_file"
        log_info "Run 'uis secrets init' first"
        return 1
    fi

    local editor="${EDITOR:-${VISUAL:-vi}}"

    log_info "Opening secrets config in $editor..."
    "$editor" "$config_file"

    return $?
}
