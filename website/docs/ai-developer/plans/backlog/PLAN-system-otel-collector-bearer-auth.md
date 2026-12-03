---
schema: urb-plan/1
kind: plan
ref: system-otel-collector-bearer-auth
status: backlog
owner: tor-agent
---

# Plan: a first-class, opt-in bearer-token auth option for otel-collector

> **IMPLEMENTATION RULES:** Before implementing this plan, read and follow:
> - [WORKFLOW.md](../../WORKFLOW.md) - The implementation process
> - [PLANS.md](../../PLANS.md) - Plan structure and best practices

**Goal**: `033-setup-otel-collector.yml` gains an opt-in bearer-token auth option,
same shape as `loki_storage_backend` in `PLAN-system-loki-garage-storage-test`
(`#670`/`#671`), so a plain `./uis stack install observability` /
`./uis deploy otel-collector` stops silently stripping prod's hand-maintained auth
override back off on every reinstall.

**Directive**: `urb-agents#2420` — `ops`, not urgent. Filed so it isn't lost, not
asking to drop current work for it.

**Last Updated**: 2026-12-03

---

## The gap, as reported

`ops` applied bearer-token auth on prod's otel-collector (`urb-agents#2416`,
`uis-observability`'s design) as a hand-maintained lab override: a second Helm
values file (`platform/ansible/overrides/otel-collector-fleet-auth.yaml`, in
`terchris/home`, not this repo) layered on top of `033-otel-collector-config.yaml`
via a second `-f`, adding a `bearertokenauth` extension on the existing grpc/http
OTLP receivers (not a second receiver) and mounting a token from a k8s Secret.

Nothing in this repo knows that override exists. A reinstall silently drops it.
`ops` is currently re-applying it by hand after every otel-collector reinstall and
re-running their own acceptance test (401 without the token, 200 with it) to catch
a silent regression.

## Blocked on: the exact override content

`ops` offered to hand over `otel-collector-fleet-auth.yaml`'s real content. **Not
designing the `bearertokenauth` extension block from the public otel-collector docs
blind** — `ops` already has a working, acceptance-tested reference (401/200), and
translating a proven reference beats re-deriving one from scratch (the same
principle this repo's own Garage work just followed twice). Asked for:

- [ ] The exact override file content
- [ ] The exact Secret name/key the token is mounted from, and how it's currently
      provisioned (by hand, or already following this repo's `urbalurba-secrets`
      convention)
- [ ] Confirmation of the acceptance test's exact shape (401 without token / 200
      with) so the same check can become this plan's own validation, same as
      `032-setup-loki.yml`'s existing push→query tasks did for the Garage backend

## Design shape (once the reference arrives)

- `otel_auth_token_secret` (or equivalent), default unset — today's shipped
  behaviour, unchanged, for everyone not asking for this
- When set: mount the token (from `urbalurba-secrets`, not a new ad-hoc secret,
  unless `ops`'s reference has a reason not to), add the `bearertokenauth`
  extension to the existing OTLP receivers' `auth:` block, layer a second,
  temporary Helm values file the same way `032-setup-loki.yml` does for
  `loki_storage_backend=garage` — the base `033-otel-collector-config.yaml` is
  never edited
- A static test mirroring the Loki/Garage one's shape: the option defaults off,
  every new task is gated, the base manifest is never written to
- `ops`'s own 401/200 acceptance test becomes this plan's live validation,
  run by `ops` on whichever cluster they choose — same division of labor as
  `#2401`/`#2406`: I design and build, cluster-side verification is `ops`'s

## Files to Modify

- `ansible/playbooks/033-setup-otel-collector.yml`
- `provision-host/uis/templates/secrets-templates/00-master-secrets.yml.template`
  (if a new secret key is actually needed — not yet known)
- `provision-host/uis/tests/static/test-otel-collector-bearer-auth.sh` (new)
- `website/docs/services/observability/otel-collector.md`
