---
schema: urb-plan/1
kind: plan
ref: uis-pull-records-an-older-image-than-it-replaced-and-help
status: completed
owner: tor-agent
created: 2027-01-02
work_items: [3131]
started: 2027-01-02
completed: 2027-01-02
---

# uis pull records an older image than it replaced, and --help does not pull

`uis pull` says, with the digest, when the new image is older than the one it replaced, and an unknown argument pulls nothing.

## What is wrong or wanted

`:latest` was once seen to give an older image than the running one, and no digest was left to look at. `uis pull --help` performed a pull.

## Phase 1

- [x] 1.1 Warn and record the digest when the version goes backwards
- [x] 1.2 `uis pull` with an unknown argument shows its usage and changes nothing
- [x] 1.3 The installation page says what to do

## Acceptance Criteria

- [x] Both are held by a test

## How it ended

completed
