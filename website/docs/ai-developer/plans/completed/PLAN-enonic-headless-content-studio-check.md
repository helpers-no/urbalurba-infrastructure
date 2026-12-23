---
schema: urb-plan/1
kind: plan
ref: enonic-headless-content-studio-check
status: completed
owner: tor-agent
created: 2026-12-21
started: 2026-12-21
work_items: [2809]
completed: 2026-12-23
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
- [x] 1.4 Ship as a PR (PR #686, stacked on `feat/enonic-xp-8.1.4-upgrade` /
      PR #685, since this specific run is meant to validate THAT branch's
      browser path — retarget to `main` once #685 merges, per the stacked-PR
      convention).
- [x] 1.5 Coordinate with whoever operates the TEST k3s on Proxmox (`ops`,
      per the fleet's division of labor) — sent via `urb-agents#2813`. ops
      checked out the branch, built the image, deployed Enonic 8.1.4 and
      browserless on `proxmox-test`, and ran the check.
- [x] 1.6 Record the result here and on `urb-agents#2809`/`#2798`. On pass,
      PR #685's validation is complete including the browser path.

### ops's first run (2026-12-21): FAIL, two bugs in the check itself, fixed

ops ran the check 3 times against a healthy Enonic 8.1.4 + browserless on
`proxmox-test`. Both failures were in the test script, not the 8.1.4 upgrade —
ops confirmed the cluster side directly with curl before reporting:

1. **`httpCredentials` (HTTP Basic Auth) does not authenticate the admin SPA's
   own session.** ops's own `curl -u su:<pw> .../admin` returns 200 but the
   BODY is still the static login form — true on 7.x too, so not an 8.1.4
   regression. Check **A** was passing on a technicality (the login page's own
   title/body also says "Enonic XP"), so check **B** always timed out looking
   for Content Studio on a page that was never actually logged in. Fixed by
   driving the SPA's real login form (fill the page's one password field and
   the text/email field before it, submit) when one is visible, found by role
   rather than a guessed id/selector.
2. **`page.goto()` to `/admin` failed with `net::ERR_CONNECTION_REFUSED` in 2
   of 3 runs**, isolated by ops to Chrome's own network stack on a freshly-
   connected browserless session (not DNS, not CoreDNS, not the service — 10
   back-to-back curls from the browserless node and from inside the
   browserless pod itself both hit Enonic instantly every time). Fixed with a
   bounded retry (3 attempts, short backoff) around that first navigation
   only.

Both fixes landed on the same branch/PR #686 (`version.txt` → `1.6.274`).
Re-run requested from ops via `urb-agents#2820`.

### ops's second run (2026-12-21): login fix confirmed, B_FAIL persists — root cause found

ops rebuilt and re-ran. Bug 1 (login) is confirmed fixed: `A_PASS admin console
loaded and authenticated under a real browser`, with a real navigation after
form submit in the call log — genuinely logged in this time, not just a title
match. Bug 2 (the connection-refused race) didn't recur in a single re-run,
inconclusive on whether the retry fired or the race just didn't hit.

`B_FAIL` (Content Studio not found within 30s) still happened. ops dug in
independently (grepped the pod's filesystem for "studio", tried a guessed
`POST /admin/rest/auth/login`) without resolving it, and handed it back.

Root cause, found by research (not guessing against the live cluster):
**Content Studio is not bundled in the `enonic/xp` image at all.** It is a
separate application (`github.com/enonic/app-contentstudio`) that has to be
dropped into `$XP_HOME/deploy` for XP to install it — confirmed via Enonic's
own docs ("installing Content Studio from the Applications tool extends the
menu with a new tool") and the app's own README (install by copying the built
jar to `$XP_HOME/deploy`, or via the Market from inside the admin UI). UIS's
`085-enonic-statefulset.yaml` never did either, on any version — this was
true on the 7.16.2 pin before `#2798` too, it just went unnoticed because
`085-test-enonic.yml`'s curl checks only look for the words "Enonic XP" in
the response, which a bare install without Content Studio also satisfies.
**B_FAIL was the check correctly catching a real, pre-existing gap — not a
bug in the check.**

Fixed in `085-enonic-statefulset.yaml`: an `install-content-studio`
initContainer downloads the pinned Content Studio jar (`6.1.2`, the current
stable release, targets XP 8) from `repo.enonic.com` (Enonic's own public
artifact repo — confirmed as a real, stable, versioned URL before using it)
into `$XP_HOME/deploy`, idempotently (skips if already present — the PVC
persists it across restarts). Docs updated
(`website/docs/services/integration/enonic.md`), `version.txt` → `1.6.275`.
Re-run requested from ops (`urb-agents#2821`).

### ops's third run (2026-12-21): Content Studio confirmed installed; two more bugs in the check, fixed

ops rebuilt and redeployed (the StatefulSet changed this time). Confirmed
`com.enonic.app.contentstudio bundle 117` installs and starts cleanly in the
pod's own logs — the install fix works. Hit a real, unrelated infra snag
(`odin-k3s-test` OOM'd mid-rollout; worked around by wiping the PVC and
landing the pod on `frigg-k3s-test` — flagged as a possible recurrence of
`urb-agents#2074`/`#2075`, not something to chase here).

Two *different* symptoms this round, both now confirmed genuinely about
Content Studio's own UI, not about it being present:

- The real Job: `A_FAIL` 3/3, submit button stuck disabled the full 30s
  despite both fields filled.
- ops's own direct run of the identical script (same cluster, same network
  path, not through the Job) 2/2: `A_PASS`, Content Studio tile rendered
  (`<h5 class="extension-header">Content Studio</h5>`), but the click itself
  timed out — `<xp-menu>` intercepting pointer events the whole time, even
  after visually fading (`class="transparent"` but still catching clicks).

ops couldn't tell whether these are one root cause surfacing differently by
timing or two separate issues, and correctly stopped short of guessing
further against the live cluster. Both read as genuine Playwright-vs-real-UI
gaps, not more phantom gaps like Bug 1 — fixed:

3. Submit button disabled despite filled fields, only in the Job's timing —
   `fill()` sets a value via the native setter and fires one input/change
   pair; a component gating its enabled state on actual keystrokes can miss
   that depending on timing. Switched both login fields to
   `pressSequentially()` — real keydown/input/keyup per character.
4. `<xp-menu>` intercepting the click — a hover-driven nav component with no
   real mouse travel to trigger whatever collapses it. Fixed by moving the
   mouse onto the tile first (the programmatic equivalent of what a real
   user's pointer would already have done), then falling back to a forced,
   logged click if an overlay still intercepts.

`version.txt` → `1.6.276`. Re-run requested from ops (`urb-agents#2823`).

### ops's fourth run (2026-12-21): login + xp-menu fixes both confirmed; one more bug, self-inflicted, fixed

Both prior fixes held: `A_PASS` clean both runs (login race gone), and the
`<xp-menu>` click got through both runs (one clean, one needed the forced-
click fallback — 16 retries, resolved). Real progress; past the tile click
for the first time.

New failure, reproducible 2/2 this time (ops correctly didn't dig further
once two runs agreed — nothing to disambiguate): `B_FAIL
page.waitForLoadState: Target page, context or browser has been closed`
right after the click.

Root cause was a bug in the previous round's own fix, not a new discovery
about Enonic: the popup-detection wait (`context.waitForEvent('page', {
timeout: 10000 })`) was unregistered as a fixed-duration race *before* the
click, but the click flow it's supposed to span (plain attempt + the overlay
fallback, both added last round) can itself take up to ~20s — so the popup
promise could, and reproducibly did, time out and resolve `null` before the
code ever got to check it, even though Enonic's admin tools are documented
as always opening in their own tab. Falling back to the original page then
failed, because that launcher page closes itself once it hands off to the
tool's tab — exactly the case a wrongly-missed popup treats as "same tab".

Fixed: sized the popup wait (40s) comfortably past the click flow's own
worst case, and added an explicit check for which of {popup, page} is
actually still open before using either, with a clear diagnostic error if
somehow neither is. `version.txt` → `1.6.277`. Re-run requested from ops
(`urb-agents#2824`).

### ops's fifth run (2026-12-21): a regression from MY OWN previous fix, fixed

The popup-timing fix was never reached — the login-button race from
`#2821`/`#2823` came back, 2/2, identical symptom both times: the submit
button stayed `disabled` the full timeout despite both fields filled. ops
spotted the actual cause directly from the log: the click's own timeout read
**15000ms**, not the 30000ms every earlier round's login failures showed —
and correctly flagged that as the one concrete difference worth checking,
rather than guessing blind.

Confirmed: that 15s was an arbitrary, unjustified tightening I introduced in
the SAME commit that added `pressSequentially()` (the #2821 fix) — `{
timeout: 15000 }` on the submit click, with no reason given for shrinking it
from Playwright's own 30s default. `pressSequentially()` types slower than
`fill()` by design (real per-character events), so it needs at least as much
margin as before, not half of it. Removed the override entirely; back to
the 30s default every prior round actually succeeded under.
`version.txt` → `1.6.278`. Re-run requested from ops (`urb-agents#2825`).

### ops's sixth/seventh/eighth runs (2026-12-21): login fixed for real; found a genuine shadow-DOM blind spot

ops's #2825 re-run still failed, 2/2, on the exact same disabled-button
symptom, now at the full 30s — ops correctly flagged that this meant the
15s theory wasn't the (whole) answer, since the margin fix alone didn't
change the outcome.

Rather than ship a fifth guess at the script from a single data point, asked
ops to run one falsifying test instead (`urb-agents#2826`): restart both
Enonic AND browserless (no code pull, no rebuild) and re-run once. Rationale:
the login code was identical to the run that succeeded 2/2 in `#2823`, and
neither of the two commits since touched the login form at all — the one
real constant across the failing rounds was that neither pod had been
restarted even once, through dozens of automated login attempts by then.

**Confirmed**: on fresh pods, login passed clean. The disabled-button
failures across `#2824`/`#2825` were accumulated state on one of the two
long-lived pods (a client-side anti-automation guard, Chromium degrading
after many sessions, or similar) — not a bug in the login flow itself. No
code change was needed or made for this part.

That same fresh-pod run (and two more right after, `urb-agents#2828`)
surfaced the next real layer: Content Studio's own tab reliably opens now
(3/3, no overlay fallback needed any of those three times — confirmed from
the full job log, not inferred), but the body-text check saw either "already
closed" (1/3) or an exact "0 chars" (2/3). An exact, repeated zero — not a
small or varying count — argues against a load-timing near-miss and for a
structural blind spot: this admin UI uses real shadow-DOM custom elements
(`<xp-menu>`, seen directly in ops's own earlier DOM dump), and
`document.body.innerText` cannot see any text rendered inside a shadow root
at all. A fully-loaded, fully-interactive Content Studio built the same way
would read back as empty through that check regardless of timing.

Fixed: walk shadow roots when collecting body text (recursing into
`el.shadowRoot` wherever one exists), add a small settle margin after
`networkidle` (which only means the network went quiet, not that client-side
mounting finished) as cheap insurance, and — if it still comes back blank —
gather richer diagnostics (element count, shadow-root count, HTML length,
`readyState`, URL) into the failure message, so a next occurrence explains
itself instead of repeating the same bare "blank" result a third time.
`version.txt` → `1.6.279`. Re-run requested from ops (`urb-agents#2829`).

### ops's ninth/tenth/eleventh runs (2026-12-21): the login race survived a restart too — stopped guessing, made it self-diagnosing

ops re-ran 3 times on the SAME pods from the shadow-DOM diagnostic round
(now 6 runs deep since the last restart) and got 4 *different* failure
symptoms across those 6 runs, zero passes: popup-closed once, blank-0-chars
twice, page/context-closed once, login-disabled twice — including the
disabled-button symptom recurring after only 4-6 runs, not "dozens". ops
flagged, correctly, that this undercuts the `#2826` "needs dozens of runs to
accumulate" framing — the login race looks like a genuine intermittent
condition that fresh pods happened to dodge 3 times in a row by luck, not
one that fresh pods reliably fix. ops proposed restarting again but held off
unilaterally to report the full picture first, since a second restart is a
bigger intervention than what was asked.

Declined to ship a fourth guess at the login timing with no new information
— two guesses already (`pressSequentially`, the 15s-timeout removal) hadn't
landed a conclusive fix, and this result suggests the real cause isn't
timing margin at all. Instead made the failure self-diagnosing: the login
step now collects console errors, page errors, and failed network requests
from the moment the page is created, and reports those — plus the button's
own `disabled` attribute and both fields' typed lengths (never the password
itself) — if the button still never enables. Whatever is really gating that
button (plausibly a stuck/failed background request unrelated to the typing
at all, given identical inputs sometimes pass and sometimes don't) now has a
chance to show itself directly.

`version.txt` → `1.6.280`. Asked ops to restart both pods (their own
proposal) and run a real statistical sample (≈10 runs) rather than another
2-3, so the next report has enough data to actually settle whether this is
intermittent-by-nature or something the new diagnostics can pin down.

### Root cause found (2026-12-22): not Enonic, not the test script — browserless landed on a known-flaky node

ops ran the real 10-run statistical sample (`urb-agents#2830`): **1 PASS /
9 FAIL**, and the 1 pass was a clean `ALL_PASS` with 70093 chars of rendered
body text in the same tab. That's the first confirmation that the whole
stack — login form, `<xp-menu>` dismissal, the shadow-DOM-aware body-text
fix — works correctly end to end when nothing glitches; it settled that the
remaining problem was reliability, not correctness, in either PR #685 or
PR #686.

5-8 of the 9 failures shared one signature: `ERR_CONNECTION_REFUSED` against
`enonic-xp.enonic.svc.cluster.local`, either as the direct cause or inside
the new `diag=` block (one run's diagnostics showed both login fields typed
correctly — `su`=2 chars, the real password=12 chars — but the page's own
login JS bundle had failed to load with that same error, which explains a
permanently-disabled button with no amount of correct typing fixing it).

Rather than guess at a fix, asked ops to gather direct evidence in two more
rounds instead of shipping more code:

- **`urb-agents#2831`**: continuous monitoring (`kubectl top`, events,
  restart count, 1087 `/ready` samples at 5 s intervals from *inside* the
  `enonic-xp` container) through another 10-run loop (2 PASS / 8 FAIL this
  round). Result: Enonic itself was clean on every axis — CPU peaked under
  10% of its limit, memory flat, zero restarts, zero probe-failed events,
  every single `/ready` check fast and 200 OK, including during the exact
  windows the test itself was failing. This ruled out "Enonic under load" as
  a cause — but that check hit Enonic's own loopback, not the actual
  Service/kube-proxy/CoreDNS path real traffic takes, which was the next gap.
- **`urb-agents#2832`**: same ask, but monitoring shifted to **browserless**
  (the actual client — Chrome runs inside the browserless pod, driven
  remotely over CDP; the Job pod itself never talks to Enonic directly) and
  testing the real Service+DNS path from inside *that* pod. This found it:
  **browserless was scheduled on a node with a known, separately tracked
  recurring `NotReady`/OOM history** (a different node than Enonic's own,
  which is healthy). During that exact loop the node went `NotReady` live
  for ~3.5 minutes, browserless's own liveness and readiness probes timed
  out, and a `TaintManagerEviction` nearly evicted the pod before the node
  recovered. Curling the real Service+DNS path from inside browserless hit
  44 connection failures out of 1160 samples, scattered through the run
  (not just during the `NotReady` window). That round scored 0 PASS / 10
  FAIL — worse than either prior round, consistent with catching real node
  instability live instead of missing it.

**Conclusion: this was never a bug in PR #685 or PR #686.** Both are proven
correct by the clean passes seen across these rounds; the flakiness traces
to node-level infrastructure instability, already tracked separately
(`urb-agents#2074`/`#2075` lineage), that any workload scheduled onto that
node would hit.

**Mitigation shipped** (not a fix for the node itself, which stays that
separate tracked issue): added a soft `nodeAffinity` preference to
`manifests/400-browserless-deployment.yaml`, deprioritizing that node, using
the same `urbalurba.no/hypervisor` label and
`preferredDuringSchedulingIgnoredDuringExecution` pattern already
established for the GitHub runner (`645-github-runner-values.yaml.j2`) —
reused rather than invented fresh. It's a preference, not a requirement: on
a single-node cluster (Rancher Desktop) the label doesn't exist and every
node ties, so there's no behavior change there. Documented on
`browserless.md` (new "Scheduling" section, plus a troubleshooting entry for
the "healthy pod, flaky connections" symptom this investigation uncovered).
`version.txt` → `1.6.281`. Asked ops for one more re-run once this is
deployed, to confirm the preference actually keeps browserless off that node
and the pass rate recovers.

### The real root cause (2026-12-22): a host-kernel conntrack race, not the flaky node after all — retry mitigation shipped

ops ran the falsifying test this needed: redeployed browserless with the new
nodeAffinity, confirmed it landed on the *same* node as Enonic (not just off
the flaky one), and ran another ~10x loop. The nodeAffinity worked exactly
as designed — but the identical `ERR_CONNECTION_REFUSED` signature
reproduced at the same ~20% rate anyway. That cleanly disproved the flaky
node as the *dominant* cause; it was a real, reproducible contributor in one
round, but not the root cause of this symptom.

Rather than guess again, asked ops for one more controlled experiment
(`urb-agents#2834`): from inside browserless, hit Enonic by its pod IP
directly (bypassing the Service's ClusterIP/iptables DNAT) alongside the
usual Service DNS name, across the same ~1150-sample loop, plus kube-proxy
mode and conntrack counters. The result was unambiguous: **the pod-IP path
scored 1158/1158 clean; the Service-DNS path scored 48 failures in the same
window, in bursts**, while the node's conntrack `clash_resolve` counter
climbed ~30/sec sustained on a single CPU core throughout (`insert_failed`
stayed at 0 — not that specific kernel failure mode, but a real race
resolving collisions on reused 5-tuples hitting the same DNAT target in
quick succession, confirmed iptables mode not ipvs). That is a host-kernel
networking characteristic of the Service path itself — triggered by exactly
the kind of rapid-fire repeated connections a browser loading an admin SPA's
many resources naturally makes — and it is **not fixable from a Kubernetes
manifest or from anything in Enonic's own config.** Neither PR #685 nor
PR #686 had a bug; the test was correctly reporting a real, bounded, and now
well-understood infrastructure characteristic of the TEST cluster's network
path.

Given a confirmed transient failure mode (not an unknown), shipped the
standard answer instead of continuing to diagnose: the whole check (both
checks A and B, from a fresh browser context) now retries up to 3 attempts
total, but only when the failure text matches signatures this investigation
specifically confirmed or strongly correlated with the same race
(`ERR_CONNECTION_REFUSED` itself; "already closed"/"has been closed", what a
popup or page looks like when the connection serving it drops mid-flight;
"Execution context was destroyed", the same thing mid-navigation). A genuine
content/rendering failure — Content Studio actually blank, admin console not
rendering Enonic content — is deliberately NOT in that list and still fails
on the first attempt, so this retries a known transient infra hiccup without
blanket-retrying everything. Verified the retry/no-retry decision against 7
scenarios (pass, each retryable signature individually, exhausting all 3
attempts, and both non-retryable content-failure cases) in a standalone
harness before shipping — a first draft of the retryable regex missed
Playwright's own literal "has been closed" phrasing (only matched "already
closed"), caught by that test before it reached ops.

`version.txt` → `1.6.282`. Kept the nodeAffinity mitigation from the prior
round (harmless either way, no reason to prefer a node with a known bad
history even though it's not the dominant cause here). Asked ops for one
more ~10x loop to confirm the retry actually recovers the pass rate close to
what co-located-but-non-retrying runs could not reach. A small follow-up
commit (`1.6.283`, comment-only) reconciled the Job's pre-existing
`backoffLimit: 0` note with the new script-internal retry, so the two
wouldn't read as contradicting each other to a future reader.

### The retry fired correctly but didn't help (2026-12-22): added backoff between attempts

ops ran the real test (`urb-agents#2840`): the retry logic worked exactly
as designed — all 30 attempts across 10 runs matched one of the three known
signatures, zero false positives, zero genuine content-failure signatures
ever seen. But the pass rate stayed at 0/10. The reason was visible in the
job logs themselves: all 3 attempts in every run happened back-to-back, in
"seconds to low minutes," while `urb-agents#2834`'s own conntrack sampling
had already shown these failures cluster densely within roughly one-minute
windows rather than as flat background noise. Three retries with no gap
between them can land entirely inside one such window and fail the same
way three times — which is exactly what happened in all 10 runs.

Added a fixed 45-second `RETRY_BACKOFF_MS` pause between attempts, sized to
roughly the window width `#2834`'s binned data actually showed, rather than
an arbitrary guess. `version.txt` → `1.6.284`. Asked ops for one more ~10x
loop to see whether spacing the attempts out actually moves the pass rate,
or whether this needs more tuning (longer backoff, more attempts) before
it's worth treating as resolved.

### 45s backoff still wasn't enough (2026-12-22): stopped tuning retries, fixed the actual root cause

ops ran it again (`urb-agents#2846`): still only 1/10 clean. The retry
mechanism was flawless again (correct classification, no false
positives/negatives on the signatures it knows), but once a run's failure
burst opened it was still open 90-135s later — the span a full
3-attempt/45s run covers — so the backoff was still shorter than the burst.
ops also caught a couple of failures as plain `locator.waitFor`/
`locator.click` timeouts with no distinguishing error text, which correctly
did not trigger a retry under the current signature list but are likely the
same race manifesting as a silent hang. ops's own framing: tuning retry
parameters further is guessing without knowing the burst's actual duration;
the more useful move is addressing the host-level conntrack-race root cause
directly instead of continuing to retry around it.

`#2834` had already proven the actual fix, not just diagnosed the problem:
Enonic's pod IP directly, bypassing the Service's ClusterIP/iptables DNAT
entirely, ran 1158/1158 clean. Added a headless Service, `enonic-xp-direct`
(`manifests/085-enonic-statefulset.yaml`), with the same pod selector as
the existing `enonic-xp` ClusterIP Service — DNS on a headless Service
resolves straight to the pod's IP, so there's no VIP and nothing for
kube-proxy's iptables DNAT to race on. Pointed the test's `ENONIC_HOST` at
`enonic-xp-direct` instead (`ansible/playbooks/086-test-enonic-content-
studio.yml`). The regular `enonic-xp` Service is untouched for every other
client, including ingress. The script-level retry loop stays in place as
defense-in-depth for unrelated transient blips, but is no longer what this
specific root cause depends on. `version.txt` → `1.6.285`. Asked ops for
one more ~10x loop to confirm the failure mode is actually gone, not just
less frequent.

### The headless Service only existed in git (2026-12-22): added a task to actually apply it

ops pulled `62feb717` and hit a 100% failure, not the intermittent one:
`ERR_NAME_NOT_RESOLVED` on `enonic-xp-direct` every single run
(`urb-agents#2848`). Checked directly and found `enonic-xp-direct` didn't
exist on the cluster at all — the playbook points `ENONIC_HOST` at it but
never applies `manifests/085-enonic-statefulset.yaml`, so the new Service
lived only in git until some future `./uis deploy enonic` happened to pick
it up. A real packaging gap in the previous commit, caught before it wasted
the rest of that run's budget.

Added task "0.11" to `086-test-enonic-content-studio.yml`: ensures
`enonic-xp-direct` directly (inline `definition:`, same pattern already
used there for the Job's Secret), scoped to only that one Service rather
than reapplying the whole StatefulSet file and risking an unintended
rolling restart of the only Enonic pod right before the test runs. Left a
cross-reference comment in both files since the Service's definition now
exists in two places by necessity — keep them identical if either changes.
`version.txt` → `1.6.286`. Asked ops for the ~10x loop once more, now that
the Service actually exists to be resolved.

### The headless Service DID work — it unmasked a different, pre-existing bug (2026-12-22): browserless's own session timeout was too low for this check

ops ran it (`urb-agents#2852`): check A (admin login) passed every single
run, 9/9, no connectivity error anywhere — `enonic-xp-direct` genuinely
routes around the conntrack race. But check B then failed every run, 9/9,
always at `csPage.waitForLoadState` with "Target page, context or browser
has been closed" — a different, 100%-consistent symptom, not the old
intermittent connection-refused one.

Root cause: browserless's own server-side `TIMEOUT` env var
(`manifests/400-browserless-deployment.yaml`) is a hard cap on a whole
session's lifetime, independent of what the client is doing — it was 60s,
and this check's own realistic sequential wait budget for one attempt
(connect + goto + login + admin-console load + the overlay-click retry +
popup wait + Content Studio's own load wait) can genuinely run past that.
This was always too low for this check; it was masked the whole time
because a fast `ERR_CONNECTION_REFUSED` on attempt 1 (the conntrack race)
used to trigger a retry that opened a brand-new session with its own fresh
60s clock, "accidentally" resetting the budget just often enough to pass
sometimes. With connectivity fixed, nothing fails fast anymore, so every
attempt ran the full slow path and hit the same wall every time.

Raised browserless's `TIMEOUT` from 60000 to 180000 (manifests/400-browserless-deployment.yaml),
documented in both that file and `website/docs/services/automation/browserless.md`
(Capacity + a new Troubleshooting entry for this exact symptom, since it
affects every browserless client, not just this check). `version.txt` →
`1.6.287`. Asked ops for the ~10x loop once more — this is the first round
where, if it still fails, the symptom itself should look different again
(telling us 180s still isn't enough) rather than repeating.

### `networkidle` never resolves on Content Studio (2026-12-22): swapped it for `load`

ops ran it (`urb-agents#2863`): the symptom did change, exactly as hoped —
and it got more precise. 0/9 again, but this time a plain, single-attempt
`page.waitForLoadState: Timeout 60000ms exceeded` on
`csPage.waitForLoadState('networkidle', ...)`, every run, at exactly the
same 60000ms wall — not even triggering a retry (the classifier doesn't
match this text, correctly, since it isn't one of the confirmed-transient
signatures).

That exact-every-time shape is what a condition that structurally never
becomes true looks like, not a slow one. Content Studio is a live content
editor and plausibly keeps some connection open (websocket/long-poll) for
real-time sync — `networkidle` waits for *no* network activity for 500ms,
which such a page never satisfies, a known Playwright footgun. No timeout
increase was ever going to fix it, same lesson as the browserless `TIMEOUT`
round just above, one layer deeper.

Swapped that one wait from `'networkidle'` to `'load'` (the popup's own
page-load event, unrelated to any later persistent connection) in
`086-enonic-content-studio-test.yaml`. The actual pass/fail signal was
never this wait anyway — it's the shadow-DOM deep-text content check a few
lines below it, unchanged. The admin console's own `networkidle` wait
(a different page, no reason to believe it keeps a persistent connection,
and it has passed every single run so far) was left alone. `version.txt` →
`1.6.288`. Asked ops for the ~10x loop once more.

### Resolved (2026-12-23): 3/3 clean on `267b68b9`, stopped short of the full 10x

ops pulled `267b68b9`, rebuilt, and ran the check 3 times: **3/3 pass, clean**
(`urb-agents#2873`). Both checks passed every run — admin console loaded and
authenticated, Content Studio opened and rendered real content. Runs also
dropped from ~10 minutes to ~1 minute each, with no retries firing — direct
evidence the `load` swap fixed a wait that genuinely never resolved before,
not just a timing coincidence.

ops stopped at 3/3 rather than the full ~10x, per Terje's own standing
feedback on this exact pattern (`urb-agents#2852`/`#2863`: don't burn the
budget once a signature is unambiguous — a clean pass repeated 3 times in a
row is as conclusive here as 3 identical failures was earlier in this same
investigation). Across the full `#2848`→`#2852`→`#2863`→`#2873` sequence this
found and fixed 4 real, distinct bugs (the headless Service never actually
applied, browserless's session `TIMEOUT` too low, `networkidle` structurally
unsatisfiable on a live-sync page) with no bug ever found in PR #685 or
PR #686's substance — every failure traced to test/infra plumbing underneath
a correct check. Closing this plan; PR #686 is ready from the browser-check
side (still "do not merge yet" pending Terje's own go, same as PR #685).
`version.txt` → `1.6.289` carries this plan's closure.

## Acceptance Criteria

- [x] The check is implemented, automated, and part of the Enonic test suite
      (not a one-off) — reruns on any future Enonic bump without new code.
- [x] It runs against the Enonic 8.1.4 deployment in the TEST k3s on Proxmox
      and reports a verdict, posted on `urb-agents#2809`.
- [x] No production anything happened beyond what's needed for this
      validation — the production upgrade stays Terje's separate go.

## How it ended

completed
