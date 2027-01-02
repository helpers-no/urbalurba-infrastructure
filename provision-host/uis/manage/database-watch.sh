#!/bin/bash
# The UIS container's main process: make declared databases, until stopped.
source "$(dirname "${BASH_SOURCE[0]}")/../lib/database-declarations.sh"
trap 'exit 0' TERM INT
while true; do
    if [[ -f /mnt/urbalurbadisk/.uis.secrets/generated/kubeconfig/kubeconf-all ]]; then
        database_watch_once
    fi
    sleep 30 &
    wait $!
done
