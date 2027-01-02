---
title: Access to one app
---

# Access to one app

A developer, or an agent, can be given access to **one app**: its state, its events, its logs and a restart. Nothing else: no other app, no deleting, no shell, no secret values.

It needs ArgoCD and an app added with `./uis argocd register`.

## For whoever runs the platform

```bash
./uis argocd access give my-app            # a token, valid 30 days
./uis argocd access give my-app --days 1   # or shorter
./uis argocd access list my-app            # what has been given, and when it runs out
./uis argocd access take my-app            # every token for this app stops at once
```

The token is printed once. Hand it over privately; do not put it in git or a chat. Removing the app ends the access, also if you register it again: give a new token then. Removing also deletes the app's namespace, so a database made by hand needs its `./uis configure postgresql ...` line run again (the data stays; the app gets a new password). A [declared database](databases.md) comes back by itself.

## For the developer

Install the [ArgoCD CLI](https://argo-cd.readthedocs.io/en/stable/cli_installation/), and ask for a token and ArgoCD's address. On a laptop the address is `argocd.localhost`, which speaks plain HTTP.

```bash
export ARGOCD_SERVER=argocd.localhost
export ARGOCD_AUTH_TOKEN=<the token>

argocd app get my-app --plaintext --grpc-web            # is it running, and which version
argocd app logs my-app --plaintext --grpc-web --follow  # the log
argocd app actions run my-app restart --kind Deployment --plaintext --grpc-web
```

Leave out `--plaintext` on a server that uses https. With more than one Deployment, add `--resource-name <name>` to the restart.

A "permission denied" on another app is the access working.

## Not there yet

Logging in as yourself in the web page, memory and CPU use, and the logs of pods that are gone.
