---
schema: urb-plan/1
kind: plan
ref: system-otel-collector-bearer-auth
status: active
owner: tor-agent
started: 2026-12-04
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

**Last Updated**: 2026-12-04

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

## The reference, from `ops` on `#2420` (2026-12-04)

Live on prod since 2026-12-03, and exercised end-to-end by the fleet-wide OTLP
rollout (`#2479`) on ops/tor-agent/assist/imac with no issue — a proven, tested
config, not public docs translated blind. Verbatim shape:

- **Overlay**: `extraVolumes`/`extraVolumeMounts` mount a Secret as a file;
  `config.extensions.bearertokenauth/fleet.filename` points at it;
  `receivers.otlp.protocols.{grpc,http}.auth.authenticator` both reference it;
  `service.extensions` repeats **both** `health_check` and the new extension —
  Helm merges that list by replacement, not append, so omitting `health_check`
  silently drops the `:13133` health endpoint (found live by `ops`).
- **Secret**: name/key are the operator's choice, not fixed by this repo — `ops`'s
  own prod Secret (`otel-fleet-token`, key `token`) is populated by an
  `ExternalSecret` from OpenBao, never created by this playbook.
- **Acceptance test**: no `Authorization` header → `401` on `:4318`/`:4317`;
  `Authorization: Bearer <token>` → `200`; `:13133` stays unauthenticated either
  way (separate extension, untouched).

## What I built

`otel_auth_token_secret` (default unset — today's shipped behaviour unchanged for
everyone not asking for this), same opt-in-overlay shape as `loki_storage_backend`
(`032-setup-loki.yml`, `#670`/`#671`): a second, temporary Helm values file layered
on top of `033-otel-collector-config.yaml` via a conditional second `-f`; the base
manifest is never edited.

**One thing this does differently from the Loki/Garage case, deliberately**: the
real token's *value* never goes in the overlay — Helm only needs the Secret's
*name* to mount it as a volume, so the overlay this playbook writes carries no
secret at all. The playbook pre-flight-checks the named Secret exists (fails
clearly, pointing at how `ops` provisions it, if not) and reads the token's value
only for its **own** end-to-end checks (tasks 7/10/16/19/22, the ones that actually
talk to the OTLP receivers) — without that, turning auth on would make this
playbook's own existing E2E validation 401 and fail the deployment at its own
step 25, a self-inflicted regression for anyone who opts in. Those five tasks and
the two token-reading facts carry `no_log` so the real token never lands in
Ansible's own run output.

A static test (`test-otel-collector-bearer-auth.sh`, 14 assertions) mirrors
`test-loki-garage-s3-backend.sh`'s shape: opt-in default, every new task gated,
the base manifest untouched, the token never embedded in the overlay, both OTLP
protocols covered, `health_check` preserved, and the five internal E2E tasks
still carrying the auth args and `no_log`. Mutation-tested: each of the five
🔴-marked assertions was individually broken (wrong default, token embedded in the
overlay, `health_check` dropped, an auth-arg splice removed, a `no_log` removed),
confirmed to fail with the right message, then restored and confirmed
byte-identical against a backup before moving on.

### Tasks

- [x] 1.1 `ansible/playbooks/033-setup-otel-collector.yml` — `otel_auth_token_secret`
      (+ `otel_auth_token_secret_key`, default `token`), pre-flight Secret check,
      the overlay (name-only, no secret value), the conditional Helm `-f`, and the
      auth args/`no_log` spliced into the five OTLP-touching E2E tasks
- [x] 1.2 `provision-host/uis/tests/static/test-otel-collector-bearer-auth.sh` (new),
      mutation-tested
- [x] 1.3 `website/docs/services/observability/otel-collector.md` — new
      "Optional: bearer-token auth on the OTLP receivers" section
- [x] 1.4 No new secret key needed in `00-master-secrets.yml.template`: the Secret
      is provisioned by the operator, however fits their cluster (an
      `ExternalSecret`, or by hand) — this playbook only ever reads its name

## What's not mine to build

- **Turning it on, on the real prod cluster** — `ops` already has it live via
  their own hand-applied override; switching to this first-class option (and
  confirming the 401/200 acceptance test still passes through it) is `ops`'s
  call, on their own timeline, same division of labor as `#2401`/`#2406`: I
  design and build, cluster-side verification is `ops`'s.

## Acceptance Criteria

- [x] `otel_auth_token_secret` unset is provably unchanged behaviour — no existing
      task was edited to gate on anything but this one new var
- [x] New static test passes and is mutation-tested
- [x] `ansible-playbook --syntax-check` passes on the changed playbook
- [x] The real token value never appears in the Helm overlay this playbook writes
- [ ] `ops` confirms their own 401/200 acceptance test still passes when prod
      switches from the hand-applied override to this first-class option
      (reported back on `#2420`)

## Files to Modify

- `ansible/playbooks/033-setup-otel-collector.yml`
- `provision-host/uis/tests/static/test-otel-collector-bearer-auth.sh` (new)
- `website/docs/services/observability/otel-collector.md`
