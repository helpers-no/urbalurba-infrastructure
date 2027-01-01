---
schema: urb-plan/1
kind: plan
ref: grafana-seems-to-be-installed-with-a-fixed-admin-password
status: active
owner: tor-agent
created: 2027-01-01
work_items: [3077]
started: 2027-01-01
---

# Grafana seems to be installed with a fixed admin password from the public repository, whatever the operator has chosen

One line: what this plan delivers.

## What is wrong or wanted

Grafana was installed with a fixed admin password written in this public repository, whatever the operator had set (urb-agents#3077).

## Phase 1

- [x] 1.1 The login comes from `urbalurba-secrets`; a changed secret restarts Grafana.
- [x] 1.2 The stored password is reset on existing installs, on stdin.
- [x] 1.3 The playbook's probes run in the Grafana pod and put no password on a command line.
- [x] 1.4 Docs, a static test checked against the old code, `version.txt`.

## Acceptance Criteria

- [x] Static tests, syntax check and website build pass.
- [ ] On a cluster: an existing install takes the new password and refuses the old one.
- [ ] On a cluster: a fresh install deploys and its probes pass.
