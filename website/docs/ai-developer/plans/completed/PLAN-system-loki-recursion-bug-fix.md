---
schema: urb-plan/1
kind: plan
ref: system-loki-recursion-bug-fix
status: completed
owner: tor-agent
created: 2026-12-04
started: 2026-12-04
work_items: [2539]
completed: 2026-12-05
---

# system-loki-recursion-bug-fix

One line: `032-setup-loki.yml`'s `loki_storage_backend` self-referencing `vars:` entry
recurses on this image's own actual ansible-core version on the documented
default/filesystem path — same bug class as `urb-agents#2420`, found by `tor-agent`
while fixing that one, filed as its own task on `urb-agents#2539`.

## What is wrong or wanted

`loki_storage_backend: "{{ loki_storage_backend | default('filesystem') }}"` reads
its own name inside its own default. That self-reference shape recurses
("Recursive loop detected in template string: maximum recursion depth exceeded")
on ansible-core versions that exhibit this behaviour, whenever the var is NOT also
passed via `-e` — i.e. on the documented default-usage path, not just the opt-in
Garage path.

**Confirmed live, not just theoretical**: this image's own `provision-host-02-kubetools.sh`
installs `ansible-core` from PyPI unpinned (`sudo pip3 install --quiet ansible-core`)
on Ubuntu 22.04 (Python 3.10). Checked against PyPI's own `requires_python`
metadata: ansible-core 2.18+ requires Python >=3.11, 2.21+ requires >=3.12 — so an
unpinned install on Python 3.10 resolves to the last 2.17.x release. The build log
for the image that just shipped (PR #677, commit `b4c430a0`) confirms this
directly: `Ansible: Installed (2.17.14)`. Reproduced the recursion locally on that
exact version with the real `loki_storage_backend` line, no `-e` — it recurses.
So yes: a plain `./uis deploy loki` (no `-e loki_storage_backend=...`) hits this
today, on the image this repo actually ships.

## Phase 1

- [x] 1.1 `ansible/playbooks/032-setup-loki.yml` — renamed the internal var to
      `_loki_storage_backend`, same shape as this file's own pre-existing
      `_target` (which reads `target_host`, a different name, so it never
      recursed). The `vars:` entry's right-hand side still reads the public
      extra-var `loki_storage_backend` — only the left-hand name changed, so
      `-e loki_storage_backend=garage` is unaffected. Every other reference in
      the file (11 `when:` gates, the conditional Helm `-f`) now reads
      `_loki_storage_backend`.
- [x] 1.2 `provision-host/uis/tests/static/test-loki-garage-s3-backend.sh` —
      updated 4 assertions for the new fact name, added 1 new regression guard
      (no self-referencing `vars:` entry for `loki_storage_backend`).
      Mutation-tested against the real file.
- [x] 1.3 Verified on the real pinned version: standalone `ansible-playbook` runs
      against an isolated venv with `ansible-core==2.17.14` (matching the real
      image's build log exactly), for both the no-`-e` default path and
      `-e loki_storage_backend=garage`, using the real `vars:` block verbatim —
      both resolve correctly, neither recurses.
- [x] 1.4 `ansible-playbook --syntax-check` passes (only the pre-existing
      unrelated `namespace` reserved-name warning).

## Acceptance Criteria

- [x] `loki_storage_backend` unset (the documented default path) no longer
      recurses on ansible-core 2.17.14 — confirmed against the version this
      image's own build actually installs, not an assumed or arbitrary one
- [x] `-e loki_storage_backend=garage` still resolves correctly — opt-in path
      unaffected
- [x] Static test passes and is mutation-tested
- [x] No behaviour change for any deployment beyond fixing the crash itself —
      same default (`filesystem`), same opt-in gate, same Helm overlay shape

## How it ended

fixed, shipped, merged — PR #678, image 1.6.271, digest-verified; ops confirmed on urb-agents#2539
