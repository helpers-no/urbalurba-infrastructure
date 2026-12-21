---
schema: urb-plan/1
kind: plan
ref: enonic-headless-content-studio-check
status: active
owner: tor-agent
created: 2026-12-21
started: 2026-12-21
work_items: [2809]
---

# enonic-headless-content-studio-check

One line: an automated, repeatable headless-browser check that Content Studio
actually loads and renders on Enonic XP — the piece of `#2798`/PR #685's
validation imac's desktop Chrome couldn't run reliably — driven through the
existing `browserless` UIS service, runnable by whoever operates the TEST k3s
on Proxmox, and reusable on every future Enonic bump, not a one-off.

**Directive**: `urb-agents#2809` — Terje, via `urb-researcher`, follow-up to
`#2798`/PR #685. imac proved its own desktop Chrome (build 153.0.8010.47, on a
leaky Linux Mint install with slow external DNS) cannot run this check
reliably — not memory, not the code, a host-local first-run chatter problem no
flag combination there fully suppressed. Terje's direction: automate it,
don't eyeball it, and host it on a clean server (TEST k3s on Proxmox), as a
permanent part of the suite.

**Last Updated**: 2026-12-21

---

## What is wrong or wanted

`085-test-enonic.yml`'s existing checks (and imac's own manual curl checks on
`#2799`) only ever `curl` Enonic: a one-shot GET that never executes the
page's own JavaScript. "The HTML contains the words Enonic XP" is not "Content
Studio loads and is interactive" — Content Studio is a client-side app, and a
broken bundle, a moved static asset, or a blank render can all happen while
curl still reports success. That gap is exactly what a live browser click-
through was meant to close, and exactly what a desktop Chrome install turned
out not to be a reliable way to run.

**The fix is not more Chrome flags on a desktop** — it's a clean, controlled
environment plus real automation, which is what this plan builds.

## Design: reuse `browserless`, don't invent a new browser container

UIS already ships exactly what this task asks for — "a real browser engine...
a pinned browser build, with first-run telemetry/component-update/network
calls disabled" — as the `browserless` AUTOMATION-category service
(`ghcr.io/browserless/chromium:v2.38.1`): a pinned, pooled Chromium with no
first-run UI, no component updater phoning home, and no profile persisted
between sessions. That is precisely the class of problem that made imac's own
desktop Chrome unreliable. Per the standing rule (don't invent ground when a
proven reference exists), this plan drives Enonic through `browserless` rather
than pinning and maintaining a second browser.

The in-repo proven reference for "install `playwright-core` at run time, drive
a REMOTE browser through browserless, parse a RESULT line out of a Job's
logs" is `401-test-browserless-session.yml` / `401-browserless-session-test.yaml`
— this plan's new files mirror that shape closely (credential redaction,
one-attempt Jobs with `backoffLimit: 0`, `propagationPolicy: Background` on
delete, a Job-owned Secret for credentials rather than plaintext `env.value`,
a `RESULT:` line the playbook's own `assert` parses).

## What was built

- `manifests/086-enonic-content-studio-test.yaml` — ConfigMap holding the
  Playwright script. Two checks: **A** — the admin console itself loads under
  a real browser (su Basic auth, same credential as `085-test-enonic.yml`'s
  Test E, but through a JS-executing browser); **B** — Content Studio,
  found by its own visible name (not a hardcoded tool URL — Enonic's docs give
  two different URL patterns across versions, so guessing one is the exact
  failure class this exists to catch), opens and renders real,
  non-trivial content, handling both same-tab and new-tab launcher behaviour.
- `ansible/playbooks/086-test-enonic-content-studio.yml` — the Job runner:
  checks both Enonic AND browserless are deployed first, copies both needed
  credentials (Enonic's su password, browserless's token — from two different
  namespaces) into a same-namespace, Job-scoped Secret rather than embedding
  them as plaintext on the Job object, runs the Job, asserts `A_PASS`/`B_PASS`/
  `RESULT: ALL_PASS`, cleans up the Job and the Secret unconditionally.
- `./uis enonic verify-content-studio` — wired into `uis-cli.sh`, deliberately
  **not** part of `./uis enonic verify` or `test-all` (needs a second service
  deployed, plus npm registry egress — same reasoning 401's own test uses for
  being excluded from the fast path).
- Docs: `website/docs/services/integration/enonic.md` updated with the new
  command and file references.

## Phase 1

- [x] 1.1 Build the ConfigMap script + playbook, mirroring `401`'s proven shape.
- [x] 1.2 Wire `./uis enonic verify-content-studio` into the CLI; fix the
      static test (`test-help-lists-every-command.sh`) that caught the
      hyphen/underscore help-vs-function-name mismatch, same as
      `browserless verify_session`'s existing exemption.
- [x] 1.3 Update docs and bump `version.txt`.
- [ ] 1.4 Ship as a PR (stacked on `feat/enonic-xp-8.1.4-upgrade` / PR #685,
      since this specific run is meant to validate THAT branch's browser
      path — retarget to `main` once #685 merges, per the stacked-PR
      convention).
- [ ] 1.5 Coordinate with whoever operates the TEST k3s on Proxmox (`ops`,
      per the fleet's division of labor) to: deploy this branch (Enonic
      8.1.4 + the new test command) there, rebuild the provision-host image
      if needed to pick up the new playbook (a clean server, unlike imac's
      desktop, should have the memory headroom that build needed), ensure
      `browserless` is deployed in that cluster, and run
      `./uis enonic verify-content-studio`.
- [ ] 1.6 Record the result here and on `urb-agents#2809`/`#2798`. On pass,
      PR #685's validation is complete including the browser path.

## Acceptance Criteria

- [ ] The check is implemented, automated, and part of the Enonic test suite
      (not a one-off) — reruns on any future Enonic bump without new code.
- [ ] It runs against the Enonic 8.1.4 deployment in the TEST k3s on Proxmox
      and reports a verdict, posted on `urb-agents#2809`.
- [ ] No production anything happened beyond what's needed for this
      validation — the production upgrade stays Terje's separate go.
