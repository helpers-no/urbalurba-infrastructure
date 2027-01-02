#!/bin/bash
# alert-owners.sh - who is told when an app is in trouble (uis alerts ...)

_alerts_file() { echo "${ALERT_OWNERS_DIR:-/mnt/urbalurbadisk/.uis.extend}/alert-owners.conf"; }

_alerts_k() {
    kubectl --kubeconfig=/mnt/urbalurbadisk/.uis.secrets/generated/kubeconfig/kubeconf-all -n monitoring "$@"
}

# Without Alertmanager and a bot, an owner would be named and never told.
_alerts_ready() {
    if ! _alerts_k get statefulset prometheus-alertmanager >/dev/null 2>&1; then
        log_error "Alertmanager is not installed. Run: ./uis deploy prometheus"; return 1
    fi
    if ! _alerts_k get secret alertmanager-telegram >/dev/null 2>&1; then
        log_error "No Telegram bot is configured. Set ALERTMANAGER_TELEGRAM_BOT_TOKEN and"
        echo "ALERTMANAGER_TELEGRAM_CHAT_ID (./uis secrets edit), then:" >&2
        echo "  ./uis secrets generate && ./uis secrets apply && ./uis deploy prometheus" >&2
        return 1
    fi
}

_alerts_valid_name() {
    [[ "$1" =~ ^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$ ]] || { log_error "Not an app or namespace name: '$1'"; return 1; }
}

# Take a namespace's line out. Also used by 'uis argocd remove'.
alerts_forget() {
    local file; file="$(_alerts_file)"
    [[ -f "$file" ]] && grep -q "^$1 " "$file" || return 1
    grep -v "^$1 " "$file" >"$file.new"; mv "$file.new" "$file"
}

_alerts_apply() {
    echo "Applying (this deploys Prometheus again, a few minutes)..."
    cmd_deploy prometheus
}

# A made-up alert, sent the same way a real one goes.
_alerts_send_test() {
    local ns="$1" out pf port="" i rc=1
    out=$(mktemp)
    _alerts_k port-forward svc/prometheus-alertmanager :9093 >"$out" 2>&1 &
    pf=$!
    for i in $(seq 1 50); do
        port=$(sed -n 's/^Forwarding from 127\.0\.0\.1:\([0-9]*\) .*/\1/p' "$out" | head -1)
        [[ -n "$port" ]] && break
        sleep 0.2
    done
    if [[ -n "$port" ]]; then
        jq -cn --arg id "$(date +%s%N)" --arg ns "$ns" --arg end "$(date -u -d '+5 minutes' +%Y-%m-%dT%H:%M:%SZ)" '[{
            labels: {alertname: "AlertTest", namespace: $ns, severity: "warning", test: "true", testid: $id},
            annotations: {summary: "TEST message, nothing is wrong"}, endsAt: $end}]' \
            | curl -sf -H 'Content-Type: application/json' --data-binary @- \
                "http://127.0.0.1:$port/api/v2/alerts" >/dev/null && rc=0
    fi
    kill "$pf" 2>/dev/null; wait "$pf" 2>/dev/null
    rm -f "$out"
    return $rc
}

_alerts_usage() {
    echo "Usage: uis alerts owner set <app> --telegram <chat id>"
    echo "       uis alerts owner list"
    echo "       uis alerts owner remove <app>"
    echo "       uis alerts test <app>"
}

cmd_alerts() {
    local file ns chat
    file="$(_alerts_file)"
    case "${1:-} ${2:-}" in
        "owner set")
            ns="${3:-}"; chat="${5:-}"
            [[ "${4:-}" == "--telegram" && "$chat" =~ ^-?[1-9][0-9]{0,18}$ ]] || { _alerts_usage >&2; return 1; }
            _alerts_valid_name "$ns" && _alerts_ready || return 1
            mkdir -p "$(dirname "$file")"
            alerts_forget "$ns" || true
            echo "$ns $chat" >>"$file"
            _alerts_apply || return 1
            echo "The owner of '$ns' is told when it keeps failing. Check it arrives: ./uis alerts test $ns"
            ;;
        "owner list")
            if [[ -s "$file" ]]; then awk '{print $1 "  ->  telegram " $2}' "$file"
            else echo "No app has an owner. Trouble is reported to whoever runs the server."; fi
            ;;
        "owner remove")
            ns="${3:-}"; _alerts_valid_name "$ns" || return 1
            alerts_forget "$ns" || { log_error "'$ns' has no owner"; return 1; }
            _alerts_apply
            ;;
        "test "*)
            ns="${2:-}"; _alerts_valid_name "$ns" && _alerts_ready || return 1
            grep -qs "^$ns " "$file" || { log_error "'$ns' has no owner. See: ./uis alerts owner list"; return 1; }
            _alerts_send_test "$ns" || { log_error "Alertmanager did not take the test. Is it running?"; return 1; }
            echo "Sent. It should arrive within two minutes. If not, check the chat id, and that"
            echo "its owner has written to the bot at least once."
            ;;
        *)
            _alerts_usage; return 1
            ;;
    esac
}
