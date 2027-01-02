#!/bin/bash
# The UIS container's main process: make declared databases, until stopped.
source "$(dirname "${BASH_SOURCE[0]}")/../lib/database-declarations.sh"
trap 'exit 0' TERM INT
while true; do
    all=/mnt/urbalurbadisk/.uis.secrets/generated/kubeconfig/kubeconf-all
    if [[ -f "$all" ]]; then
        # A copy for the whole round: a platform switch half way must not set a
        # password on one cluster and write the Secret on another.
        round=$(mktemp) && cp "$all" "$round" && KUBECONF="$round" && export KUBECONF && database_watch_once
        rm -f "$round"; unset KUBECONF
    fi
    sleep 30 &
    wait $!
done
