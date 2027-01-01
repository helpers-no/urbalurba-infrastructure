---
title: Deploy from a NAIS file
---

# Deploy from a NAIS file

If your app has a `.nais/app.yaml`, UIS can make its own files from it. This is a first version. One PostgreSQL database per app is handled, since 1.6.316.

```bash
python3 provision-host/uis/lib/nais-convert.py \\
  --app-dir path/to/app --image ghcr.io/owner/app:tag --out uis/app
```

It needs Python with PyYAML, and no cluster. Commit the folder it wrote, then register it under the app's own name (`metadata.name`):

```bash
uis argocd register app https://github.com/owner/repo uis/app
```

## What becomes of each field

| In the NAIS file | In UIS |
|---|---|
| name, image, port, env, command, resources, health checks | Made. The service answers on port 80 |
| replicas | One number, or automatic scaling when min and max differ |
| filesFrom with emptyDir, run-as-user and group | Made |
| prometheus | Made when enabled |
| envFrom with a secret | Made. You create the secret |
| accessPolicy | Limits are **not** applied: everything on the server can call the app. Outbound app names work as short names |
| ingresses | Replaced by `http://<name>.<your domain>` |
| observability, Unleash tokens | Left out |
| gcp.sqlInstances | A database in the shared PostgreSQL, with the same variable names. See below |
| anything else | Refused, and named |

An app is always found by its own name: a namespace given in the file is not used. What was left out is listed in `NOTES.md` beside the files. `{{ }}` values come from `.nais/dev.yaml` and `--var name=value`.

## A database

The converted app reads `<PREFIX>_HOST`, `_PORT`, `_DATABASE`, `_USERNAME`, `_PASSWORD`, `_URL` and `_JDBC_URL` from a secret called `<app>-db`. As on NAIS, `_JDBC_URL` carries the user and password. Make the database and the secret once, on the platform (`NOTES.md` gives the exact line):

```bash
uis configure postgresql --app <app> --namespace <app> --secret-name-prefix <app> --env-prefix DB
```

Do it before or after `register`; the app starts when the secret is there. Nobody backs this database up for you.
