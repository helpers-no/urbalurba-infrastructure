#!/usr/bin/env python3
"""Route an app's own trouble to its owner.

alert-owners.py <values.yaml> <owners.conf>  prints a Helm values overlay.
owners.conf: one 'namespace telegram-chat-id' per line.
The overlay holds the WHOLE route and receiver lists: Helm replaces lists.
"""
import re
import sys

import yaml

# Only what says the app itself is in trouble. A full disk stays with the operator.
APP_ALERTS = "PodCrashLooping|PodOOMKilled|PodForceStopped|PodNotReady|DeploymentReplicasUnavailable|KubeJobFailed"

MESSAGE = (
    '{{ if eq .Status "firing" }}🔴{{ else }}🟢 Recovered:{{ end }} <b>{{ .GroupLabels.namespace }}</b>\n'
    '{{ range .Alerts }}{{ .Annotations.summary }}\n'
    'since {{ .StartsAt.Format "2006-01-02 15:04 MST" }}\n'
    '{{ end }}'
    'See more: argocd app get {{ .GroupLabels.namespace }}, or ask for '
    'kubectl get pods -n {{ .GroupLabels.namespace }}'
)


def owners(path):
    found = {}
    try:
        lines = open(path).read().splitlines()
    except FileNotFoundError:
        return found
    for line in lines:
        parts = line.split("#")[0].split()
        if not parts:
            continue
        # A wrong line must not take Alertmanager down for everybody.
        if (len(parts) != 2
                or not re.fullmatch(r"[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?", parts[0])
                or not re.fullmatch(r"-?[1-9][0-9]{0,18}", parts[1])):
            print(f"alert-owners: ignored line: {line}", file=sys.stderr)
            continue
        found[parts[0]] = int(parts[1])
    return found


def overlay(values, who):
    config = values["alertmanager"]["config"]
    platform = next(r for r in config["receivers"] if r["name"] == "telegram")
    # No bot configured: nothing can be sent to anybody.
    if not who or "telegram_configs" not in platform:
        return {}
    token_file = platform["telegram_configs"][0]["bot_token_file"]
    routes, receivers = [], []
    for namespace, chat in sorted(who.items()):
        name = f"owner-{namespace}"
        # A test is its own group each time, so a second one is not held back.
        routes.append({
            "receiver": name,
            "matchers": [f'namespace = "{namespace}"', 'test = "true"'],
            # namespace too: the message takes the app's name from the group.
            "group_by": ["namespace", "testid"],
            "group_wait": "5s",
        })
        routes.append({
            "receiver": name,
            "matchers": [f'namespace = "{namespace}"', f'alertname =~ "{APP_ALERTS}"'],
            "group_by": ["namespace"],
            "group_wait": "1m",
            "group_interval": "30m",
            "repeat_interval": "24h",
        })
        receivers.append({"name": name, "telegram_configs": [{
            "bot_token_file": token_file, "chat_id": chat, "parse_mode": "HTML",
            "send_resolved": True, "message": MESSAGE}]})
    # First match wins, so owners come before the operator's routes.
    return {"alertmanager": {"config": {
        "route": {"routes": routes + config["route"].get("routes", [])},
        "receivers": config["receivers"] + receivers,
        # Only where an owner is told. "Unavailable" comes minutes after a crash
        # and would be a second message; and only here is a memory stop one
        # that makes "not ready" superfluous.
        "inhibit_rules": config.get("inhibit_rules", []) + [rule for namespace in sorted(who) for rule in ({
            "source_matchers": ['alertname =~ "PodOOMKilled|PodForceStopped"', f'namespace = "{namespace}"'],
            "target_matchers": ['alertname = "PodNotReady"'],
            "equal": ["namespace", "pod"],
        }, {
            "source_matchers": ['alertname =~ "PodCrashLooping|PodOOMKilled|PodForceStopped"', f'namespace = "{namespace}"'],
            "target_matchers": ['alertname = "DeploymentReplicasUnavailable"'],
            "equal": ["namespace"],
        })],
    }}}


if __name__ == "__main__":
    with open(sys.argv[1]) as handle:
        print(yaml.safe_dump(overlay(yaml.safe_load(handle), owners(sys.argv[2])),
                             sort_keys=False, allow_unicode=True))
