---
title: A database by itself
---

# A database by itself

An app added with `./uis argocd register` can ask for a PostgreSQL database in its own files. Nobody has to run a command for it.

## Ask for it

Put this beside the app's other files, and list it in `kustomization.yaml` if there is one:

```yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: database
  labels:
    uis.sovereignsky.no/database: postgresql
data:
  envPrefix: DB     # optional; DB is the default
```

Read the database from the secret `<app>-db`:

```yaml
env:
  - name: DATABASE_URL
    valueFrom:
      secretKeyRef:
        name: my-app-db      # the app's name, then -db
        key: DB_URL          # also _HOST _PORT _DATABASE _USERNAME _PASSWORD _JDBC_URL
```

The secret also holds the same address as `DATABASE_URL`.

Or take all of them at once, with their names as they are:

```yaml
envFrom:
  - secretRef:
      name: my-app-db
```

Push. Within a minute or so the database and the secret are there, and the app starts. Until then the pod says `CreateContainerConfigError`, which is expected.

## If it does not appear

ArgoCD shows the app as **Progressing** while it waits and **Degraded** if it was refused, with the reason on the ConfigMap (after `./uis deploy argocd` on 1.6.329 or later). From a terminal:

```bash
kubectl get configmap database -n my-app -o yaml    # uis.sovereignsky.no/database-status
```

| It says | Do |
|---|---|
| only an app added with 'uis argocd register' | Register the app |
| is PostgreSQL deployed? | Whoever runs the platform: `./uis deploy postgresql` |
| there from before and not made for this repository | Whoever runs the platform decides, **only if this is the same app**, since it gets the old data: `./uis configure postgresql --app my-app --namespace my-app --secret-name-prefix my-app --env-prefix DB` |
| a name is reserved or owned by another | Choose another app name |

Nothing written at all: the UIS container is not running, or was started before 1.6.328. Whoever runs the platform: `./uis pull` or `./uis start`.

## What is kept

- One database per app, named from the app.
- A database made this way is tied to the repository. Remove the app and register **the same repository** again, and the data is back, with a new password; the app reads it from the secret, so nothing to change. Another repository under the same name is refused.
- **Removing the file or the app never deletes the database.**
- **Nobody backs it up.** Nothing takes copies for you.
- The PostgreSQL server is shared. One app can fill its disk or use its connections, and its login can connect to other databases on it.
- You cannot look inside it yourself; ask whoever runs the platform.
