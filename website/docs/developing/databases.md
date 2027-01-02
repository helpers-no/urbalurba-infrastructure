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

Push. Within a minute or so the database and the secret are there, and the app starts. Until then the pod says `CreateContainerConfigError`, which is expected.

## If it does not appear

The reason is written on the ConfigMap. Open it in ArgoCD, or:

```bash
kubectl get configmap database -n my-app -o yaml    # uis.sovereignsky.no/database-status
```

| It says | Do |
|---|---|
| only an app added with 'uis argocd register' | Register the app |
| is PostgreSQL deployed? | Whoever runs the platform: `./uis deploy postgresql` |
| a name is reserved or owned by another | Choose another app name |

Nothing written at all: the UIS container is not running, or was started before 1.6.328. Whoever runs the platform: `./uis pull` or `./uis start`.

## What is kept

- One database per app, named from the app.
- If it already exists it is used, with its data.
- **Removing the file or the app never deletes the database.**
- Nobody backs it up for you.
