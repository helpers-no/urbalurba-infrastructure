---
title: Push code with Epinio
---

# Push code with Epinio

Epinio takes a folder of code and gives you a running app with a web address. You write no Kubernetes files and no Dockerfile. It must be installed first (`./uis deploy epinio`, done by whoever runs the platform).

## Epinio or ArgoCD?

| Use | When |
|---|---|
| **Epinio** | trying something out, small tools |
| [**ArgoCD**](./argocd-pipeline.md) | what must stay up, and whose files should be in git |

:::warning A broken build can take the app down
There is no way back: if a new build is broken, the running version can go down with it. This is seen with `epinio push --git`, and a push from a folder is built in the same way. Only a ready-built image (`epinio push --container-image-url`) is safe. Push the earlier version again to recover.
:::

## Get started

1. Install the [Epinio CLI](https://github.com/epinio/epinio/releases).
2. Ask for the password of the user `epinio`. **Do not use `admin`**: that password also opens other services.
3. Log in, and accept the certificate if asked (`--trust-ca` accepts it without asking):

   ```bash
   epinio login -u epinio https://epinio.<your domain>
   epinio target workspace
   ```

4. From your app's folder:

   ```bash
   epinio push --name hello
   ```

The first push takes several minutes (about eight and a half in our test), later ones about one.

**Python needs a `Procfile`** with the start command, for example `web: python app.py`. Without it the build succeeds and the app stops at once, with nothing in the build log saying why.

## Every day

| To | Run |
|---|---|
| see the app | `epinio app show hello` |
| read its logs | `epinio app logs hello` |
| change a setting | `epinio app env set hello KEY value` |
| restart | `epinio app restart hello` |
| remove | `epinio app delete hello` |

## A database

```bash
epinio service create postgresql-dev mydb
epinio service bind mydb hello
epinio service show mydb      # host, port and password
```

Your app gets **only the password**, as a file under `/configurations/`, not a `DATABASE_URL`. The user and database are both `postgres`. This is a small PostgreSQL of the app's own, not the platform's shared one. Do not count on a backup of it. Deleting the app does not delete it: `epinio service delete mydb`.

## What it does not do

- No command for going back to an earlier version.
- Not reachable from outside your local network unless whoever runs the platform adds that.
- Building from source does not work on arm64 machines.
- Everybody using the user `epinio` can change each other's apps.
