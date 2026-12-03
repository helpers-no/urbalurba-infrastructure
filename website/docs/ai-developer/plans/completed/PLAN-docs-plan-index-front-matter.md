# Fix: the plan-index generator depends on a plan file's first line

> **IMPLEMENTATION RULES:** Before implementing this plan, read and follow:
> - [WORKFLOW.md](../../WORKFLOW.md) - The implementation process
> - [PLANS.md](../../PLANS.md) - Plan structure and best practices

## Status: Completed — merged `helpers-no/urbalurba-infrastructure#667`, 2026-12-03.
Confirmed on `main` after `generate-uis-docs.yml` regenerated the index pages: zero
`[---]` rows remain anywhere (`git show origin/main:.../backlog/index.md` etc.), and
`PLAN-api-docs-link-header.md`'s previously-empty Goal column is populated too.

**Goal**: Make `uis-docs-plan-indexes.sh`'s title and field extraction independent of
whether a plan file has a YAML front-matter block, so this repository's plan index
generator survives `urb plan adopt` without needing a second round of changes.

**Found by**: tor-agent, during a dry run of `urb plan adopt` (`urb-agents#2350`) — the
dry run doesn't rewrite any file, but it would have, and this script would have broken
silently: no error, just `---` as the title of most generated index rows.

**Last Updated**: 2026-12-03

---

## Problem

`_extract_title()` reads line 1 of a plan file verbatim and strips a leading `# `.
`_extract_field()` reads `**Field**:` lines from the file's first 15 lines. Both assume
there is nothing before the `# Title` heading.

`urb plan adopt --yes` (not run against this repository — this plan exists so that it
safely can be, later, when Terje and I choose to) prepends a YAML front-matter block
(`---` ... `---`) to a plan file. After that, line 1 is `---`, not the title, and the
`**Field**:` lines shift down by roughly the length of the front-matter block — past
line 15 for most files. Neither function has an error path for this; both would just
return the wrong thing, silently, which is how `urb-agents#2350` found it in the first
place (`urb plan adopt`'s dry run, not a test).

**Correction, found while fixing this**: the premise above — "no file here has front
matter yet" — was wrong. Several plan files already carry a hand-written front-matter
block (`PLAN-api-docs-link-header.md`, `INVESTIGATE-system-service-category-taxonomy.md`,
and 30 others). This bug is not a future risk from `urb plan adopt`; it is already live.
`git show HEAD:website/docs/ai-developer/plans/backlog/index.md` has 25 rows reading
`[---]` right now, 1 in `active/index.md`, 6 in `completed/index.md` — 32 total,
including my own `PLAN-service-github-runner-arc-migration.md`. Fixing this
script fixes those 32 rows as a direct side effect, not just a hypothetical.

## Solution

Skip a leading front-matter block, if present, before reading: if line 1 is `---`, real
content starts after the next `---`. Change title extraction from "line 1" to "the
first line starting with `# `" (searched from content start, not file start). Change
field extraction's 15-line window to start from content start too, rather than from
line 1.

---

## Phase 1: Fix

### Tasks

- [x] 1.1 Add a `_content_start_line()` helper: returns 1 if the file has no front
      matter, else the line number right after the closing `---`
- [x] 1.2 Change `_extract_title()` to skip to content start, then take the first line
      matching `^# `, not just line 1 — with a fallback to the old "first content
      line, as-is" behaviour when no `# ` heading exists at all (found on the first
      run: `INVESTIGATE-service-espocrm.md` has no heading; the stricter match would
      have blanked a title that was never a real heading rather than preserving it)
- [x] 1.3 Change `_extract_field()`'s window to 15 lines from content start, not from
      line 1

### Validation

`bash uis-docs-plan-indexes.sh` run before and after the change, on this repository as
it stands today. **Not byte-identical, correctly** — the premise that no file here has
front matter yet was wrong (see the correction above). 32 rows across the three
`index.md` files change, every one from `[---](...)` to the file's real title (one of
them, `PLAN-api-docs-link-header.md`, also recovers a Goal column that was silently
empty before, for the same reason). No other row, in any of the three files, changed —
confirmed with a full `diff -r` of a before/after run, not a read-through.

---

## Phase 2: Prove it survives front matter

### Tasks

- [x] 2.1 Copy one plan file to a scratch location outside the repository, hand-write a
      front-matter block above its existing title, and run the changed
      `_extract_title`/`_extract_field` against the copy
- [x] 2.2 Confirm the title and fields extracted from the copy match what they were
      before the front matter was added. Nothing from the scratch copy is committed.

### Validation

Used `backlog/PLAN-cli-verify-registration-fix.md` (no front matter, `# ` heading on
line 1, `**Goal**:` on line 9). Copied it outside the repository, prepended a 12-line
synthetic front-matter block, and called `_extract_title` and `_extract_field ... Goal`
against both the plain copy and the front-mattered copy directly (sourced the script's
functions, didn't shell out to the whole generator). Both returned the same title
("Plan: Registering a verify command is a three-place change") and the same Goal text
for both copies. Nothing from the scratch directory was added to git.

---

## Acceptance Criteria

- [x] `generate-uis-docs.yml`'s output changes **only** where a file already has
      front matter — 32 rows across `active/`, `backlog/`, `completed/`, every one a
      `[---]` title becoming the real one (plus one recovered Goal column). No other
      row in any of the three generated files changed.
- [x] `_extract_title` and `_extract_field` correctly skip a front-matter block when one
      is present, verified on a scratch copy, not committed
- [x] No other place in `uis-docs-plan-indexes.sh` depends on a file's absolute early
      lines in a way front matter would disturb — checked by reading the whole script,
      not just the two functions named above (`_extract_goal`'s Problem Statement
      fallback scans the whole file with `awk`, unbounded; `_file_date` reads git log,
      not file content; nothing else reads a plan file at all)
- [x] This plan does **not** run `urb plan init` or `urb plan adopt --yes` — that is a
      separate decision, asked for separately, after this merges

## Files to Modify

- `provision-host/uis/manage/uis-docs-plan-indexes.sh`
