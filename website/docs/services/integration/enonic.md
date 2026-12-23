---
title: Enonic XP
sidebar_label: Enonic XP
---

# Enonic XP

Headless CMS platform for content management and delivery, used by Norwegian organizations (NAV, Gjensidige, Helsedirektoratet).

| | |
|---|---|
| **Category** | Integration |
| **Deploy** | `./uis deploy enonic` |
| **Undeploy** | `./uis undeploy enonic` |
| **Verify** | `./uis verify enonic` |
| **Depends on** | Nothing (embedded storage) |
| **Image** | `enonic/xp:8.1.4-ubuntu` (pinned) |
| **Default namespace** | `enonic` |

## What It Does

Enonic XP provides a complete CMS platform with:
- **Content Studio** — editorial UI for content management
- **Headless APIs** — GraphQL and REST content delivery
- **Embedded storage** — built-in Elasticsearch and NoSQL (no external database needed)
- **App ecosystem** — composable architecture with installable apps
- **Management API** — port 4848 for admin operations and CI/CD integration

## Deploy

```bash
# Deploy Enonic XP (no dependencies needed)
./uis deploy enonic
```

Access at `http://enonic.localhost`. On first visit, Enonic shows a welcome page — click **"Log in as Guest"** to access the admin console as Super User (the label is misleading — it grants full admin access, not guest access). Do not click "create an Admin User" unless you want to create an additional admin account.

Password for API/CLI access: `./uis secrets show DEFAULT_ADMIN_PASSWORD` (user: `su`).

## Verify

```bash
# Run all 6 E2E tests
./uis verify enonic

# Manual checks
kubectl get pods -n enonic
curl http://enonic.localhost
```

### Deep check: Content Studio under a real browser

`./uis verify enonic` only ever curls Enonic — it never runs the admin UI's own
JavaScript, so a client-side break (a static asset that moved, a broken bundle)
can pass it while Content Studio itself is unusable. For that:

```bash
./uis enonic verify-content-studio
```

Drives a real, pinned Chromium (the [browserless](../automation/browserless.md)
service) through Enonic's own admin login form (HTTP Basic Auth alone does not
authenticate the admin app's own session — it only gets a request past Enonic's
HTTP-layer gate), then finds and opens Content Studio by its visible name and
asserts it renders real content — not just that curl sees the words "Enonic XP"
in the HTML. Needs `browserless` deployed too (`./uis deploy browserless`) and
npm registry egress, which is why it's a separate, explicit command rather than
part of `verify` or `test-all`.

This check is also what caught that Content Studio was never actually installed
(see "Content Studio is a separate app" below) — a gap the curl-only `verify`
check structurally could not see, on any version.

## Configuration

Enonic XP configuration is in `manifests/085-enonic-config.yaml`. Key settings:

| Setting | Value | Notes |
|---------|-------|-------|
| Image | `enonic/xp:8.1.4-ubuntu` | Pinned version |
| Storage | Embedded | No external database needed |
| JVM heap | 512m–1g | ~30% of container memory limit |
| CPU request | 500m | Dev-appropriate |
| Memory request | 1Gi | Dev-appropriate |
| Web port | 8080 | Content Studio, admin, APIs |
| Management port | 4848 | Admin operations (internal only) |
| Stats port | 2609 | Health checks, metrics (internal only) |

### Admin Credentials

Enonic XP uses `su` as the superuser account. The password is set via `xp.suPassword` in `$XP_HOME/config/system.properties` (Enonic does not support environment variables for the su password). The StatefulSet entrypoint injects the password from the `ENONIC_ADMIN_PASSWORD` secret into `system.properties` before XP starts.

Since XP 8, `xp.suPassword` only accepts a `{sha512}`/`{sha256}` hash — plaintext (and the old `md5`/`sha1` hash options) are rejected. The entrypoint hashes `ENONIC_ADMIN_PASSWORD` itself before writing it, so the secret still holds the plain password everywhere else (the test playbook's `curl -u su:<password>` checks, manual troubleshooting below).

### Content Studio is a separate app, not bundled in the image

The `enonic/xp` image ships only the core admin tools (Dashboard, Applications,
Users) — Content Studio (github.com/enonic/app-contentstudio) is a separate
application that has to be installed for the editorial UI to exist at all. UIS
never did this, on any version, until `urb-agents#2809` — the gap went
unnoticed because `085-test-enonic.yml`'s curl-only check only ever looks for
the words "Enonic XP" in the response, which a bare install without Content
Studio also satisfies.

An `install-content-studio` initContainer in `085-enonic-statefulset.yaml`
downloads the pinned Content Studio jar from `repo.enonic.com` (Enonic's own
public artifact repo) into `$XP_HOME/deploy` — the same PVC-backed directory
as the rest of `$XP_HOME`, so this only runs once; a pod restart finds the jar
already there and skips the download. Bump `CONTENT_STUDIO_VERSION` in that
initContainer's `env:` to upgrade it; it tracks XP major versions independently
(Content Studio 6.x targets XP 8).

### Secrets

| Variable | Source | Purpose |
|----------|--------|---------|
| `ENONIC_ADMIN_PASSWORD` | `DEFAULT_ADMIN_PASSWORD` | Superuser password (user: `su`) |

### Key Files

| File | Purpose |
|------|---------|
| `manifests/085-enonic-config.yaml` | ConfigMap (JVM settings) |
| `manifests/085-enonic-statefulset.yaml` | StatefulSet + Service + PVC + ServiceAccount |
| `manifests/085-enonic-ingressroute.yaml` | Traefik IngressRoute |
| `ansible/playbooks/085-setup-enonic.yml` | Deployment playbook |
| `ansible/playbooks/085-remove-enonic.yml` | Removal playbook |
| `ansible/playbooks/085-test-enonic.yml` | E2E verification (6 tests) |
| `manifests/086-enonic-content-studio-test.yaml` | ConfigMap: the Content Studio browser-check script |
| `ansible/playbooks/086-test-enonic-content-studio.yml` | Deep verification: Content Studio under a real browser |

## Undeploy

```bash
./uis undeploy enonic
```

Note: All PVC data (content, indexes, blobstore) is deleted on undeploy.

## Troubleshooting

**Pod won't start (OOM or Java errors):**
```bash
kubectl describe pod -n enonic -l app=enonic-xp
kubectl logs -n enonic -l app=enonic-xp --tail=50
```

**Health check failing:**
```bash
# Check statistics endpoint (no auth needed)
kubectl exec -n enonic enonic-xp-0 -- curl -s http://localhost:2609/health
kubectl exec -n enonic enonic-xp-0 -- curl -s http://localhost:2609/ready
```

**Authentication failed:**
```bash
# Check credentials in secrets
kubectl get secret urbalurba-secrets -n enonic -o jsonpath='{.data.ENONIC_ADMIN_PASSWORD}' | base64 -d
# Test management API
kubectl exec -n enonic enonic-xp-0 -- curl -s -u su:<password> http://localhost:4848/repo/list
```

## Learn More

- [Enonic XP documentation](https://developer.enonic.com/docs/xp/stable)
- [Enonic on GitHub](https://github.com/enonic/xp)
