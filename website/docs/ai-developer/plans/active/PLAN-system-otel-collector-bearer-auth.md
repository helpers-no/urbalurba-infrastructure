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

**Last Updated**: 2026-12-05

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

## Bugs found live by `ops` (2026-12-05), fixed

`ops` live-tested the first shipped version on real prod and found two real bugs —
the underlying Helm-level design (above) was confirmed correct and already working;
both bugs were in this playbook's own Ansible/Jinja plumbing around it:

1. **Recursive loop on template**: `otel_auth_token_secret`/`_key` were declared in
   `vars:` as self-referencing templates (`"{{ otel_auth_token_secret |
   default(...) }}"` — the same shape `loki_storage_backend` already uses). On the
   ansible-core version running on `ops`'s host, that shape recurses
   ("Recursive loop detected in template string") whenever the var is **not** also
   passed via `-e` — i.e. on the documented default-usage invocation. `ops`'s
   workaround was to pass `-e otel_auth_token_secret_key=token` explicitly every
   time. Reproduced locally (ansible-core 2.21.4) with and without `-e`. **Fix**:
   removed both `vars:` entries; a new first task (4a) resolves them once, via
   `set_fact`, straight from the bare (possibly-undefined) extra-var into facts
   (`_otel_auth_secret_name`/`_otel_auth_secret_key`) that shadow nothing — every
   other reference in the file now uses those facts. (Note: `loki_storage_backend`
   in `032-setup-loki.yml` uses the identical self-referencing shape and may be
   exposed to the same recursion on this ansible-core version — out of scope for
   this PR since it's a pre-existing file I haven't touched here; flagged to `ops`
   on `#2420` rather than fixed silently.)
2. **telemetrygen rejected `--otlp-header` outright**: `otel_auth_gen_header` was
   built as a double-quoted outer Jinja literal. `ansible.builtin.command`'s own
   `shlex`-based argument splitting strips that quote pair before exec — correct
   for curl's `-H` (which wants the bare header text) but wrong for telemetrygen's
   own `--otlp-header` parser, which requires the literal `key="value"` quote
   characters to survive into argv. Stripping them made telemetrygen reject the
   flag, failing task 10's ingestion test (and the cascading tasks 16/19/22),
   which cascaded into task 25's final pipeline-validation failure — a
   self-inflicted regression in this playbook's own E2E checks, not in the real
   Helm-level auth. **Fix**: rebuilt `otel_auth_gen_header` with the quoting
   inverted — a single-quoted outer word (so `shlex` strips only that pair)
   wrapping a literal, un-escaped `"value"` pair, so the literal double quotes
   survive into telemetrygen's own argv. `otel_auth_curl_header` is unchanged
   (its double-quoted/quote-stripping shape was already correct for curl).

Both fixes verified via standalone `ansible-playbook` runs against the real
`vars:`/tasks content (no live cluster needed for the fix itself — the one
`kubernetes.core.k8s_info` task was mocked), for both the no-`-e` default path and
`ops`'s exact `-e otel_auth_token_secret=otel-fleet-token` call. Static test
extended from 14 to 17 assertions: 2 new (no self-referencing `vars:` entry; the
quote-preserving shape for `otel_auth_gen_header`, with a control for
`otel_auth_curl_header`'s opposite shape) plus 5 existing ones updated for the
new fact names/task numbers — all mutation-tested against the real file.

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
