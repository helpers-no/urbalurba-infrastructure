---
schema: urb-plan/1
kind: plan
ref: github-runner-stale-image-default-target-host-doesn-t-select
status: completed
owner: tor-agent
created: 2026-12-27
work_items: [2928]
started: 2026-12-27
completed: 2026-12-27
---

# github-runner: stale image default + target_host doesn't select the cluster

Bump the pinned `github_runner_image` default to current, and make `target_host` actually
select the cluster on every k8s/helm task in both the setup and remove playbooks.

## What is wrong or wanted

Two things ops found independently while building urb-agents#2927 (an alert for the ARC
scale set), both in `645-setup-github-runner.yml`:

1. `github_runner_image: "...actions-runner:2.337.0"` is already stale (urb-agents#2924
   bit prod; the same bug independently bit `bifrost` too, stuck `Outdated` since
   2026-12-26, no alert — ARC 0.15.x swallows the deprecation rejection silently, upstream
   `actions-runner-controller#4739`). Bump the default to current
   (`gh api repos/actions/runner/releases/latest` → `2.339.1`, confirmed to exist on
   ghcr.io before landing).
2. `target_host` is read only for display text and naming
   (`github_runner_name`/`github_runner_resource_name`) — every actual k8s/helm task
   relies on the merged kubeconfig's ambient current-context instead. ops hit this live:
   `-e target_host=proxmox-test` with the ambient context still on `proxmox` silently
   created a second Helm release on the **production** cluster, registered against the
   wrong repo, in the same namespace as the real instance.

## Phase 1

- [x] 1.1 Bump `github_runner_image` to `2.339.1` in `645-setup-github-runner.yml`,
      confirmed current via the GitHub API and confirmed the tag exists on ghcr.io.
- [x] 1.2 `645-setup-github-runner.yml`: every k8s (`context:`) and helm
      (`--kube-context`/`--context`) task now reads `target_host` explicitly — namespace
      create, ARC controller install, collision check, legacy-Deployment check, PAT
      Secret, scale-set install, listener wait — plus the operator-facing Troubleshooting
      command text in the final debug block.
- [x] 1.3 `645-remove-github-runner.yml`: same fix, same reason — this one is destructive
      (deletes a Secret, potentially the whole namespace), so getting the wrong cluster
      here is worse, not better.
- [x] 1.4 Document both fixes on `github-runner.md` Troubleshooting.
- [x] 1.5 Bump `version.txt` (PATCH) in the same PR.

## Acceptance Criteria

- [x] `ansible-playbook --syntax-check` passes on both edited playbooks.
- [x] `test-github-runner-multi-instance.sh` and `test-github-runner-cli-commands.sh`
      both still pass (11/11 each) — no regression in the collision/removal guarantees
      they assert.
- [x] `test-no-internal-detail-in-product.sh` passes (7/7).
- [x] `website/` builds clean with the new docs section.

## How it ended

Shipped as PR #700, merged. version.txt → 1.6.302 carries this plan's closure.
