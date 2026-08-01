# `/adversarial-review`

Run the review loop on the current branch: open a draft PR, have a reviewer on a different model challenge it, argue back, and mark the PR ready only once both sides agree.

Run it from the worktree where `/implement` finished, with the branch pushed:

```
/adversarial-review
```

It runs to completion on its own. You do not babysit it.

## What it does

**Preflight.** Everything that can fail is checked up front, because a failure inside a background round is a failure you find out about ten minutes late: config present with a reviewer model, you are in a linked worktree rather than the main checkout, branch is clean and pushed and ahead of the merge-base, `cursor-agent` and `gh` are authed, `docs/agents/issue-tracker.md` exists, and no pull request for this branch is already marked ready.

That last one stops the run rather than asking: a ready PR means a human's turn is already underway, and the loop has exactly one gate. `gh pr ready --undo` and re-run if you meant to keep arguing.

**Draft PR.** Reused if one already exists, created with `gh pr create --draft --fill` otherwise.

**The reviewer.** A detached worktree at the PR head under `~/.adversarial-review/worktrees/`, plus a Cursor chat that persists across every round of this PR. The persistence is what makes round 2 a *confirmation* rather than a fresh review that re-litigates everything.

**Challenge.** The reviewer runs `/code-review <merge-base>` — the same skill `/implement` already runs on itself, under a different model with no access to the implementing session's reasoning. It writes its normal two-axis report and appends a machine-readable verdict. The report is posted to the PR in full.

**Adjudicate.** Every finding on both axes gets exactly one disposition — **FIX** (with a test, where behavioural), **REFUTE** (with cited counter-evidence), or **DEFER** (with a real ticket). One commit per finding, referencing its id. Then the ledger is posted to the PR.

**Confirm.** The reviewer's worktree moves to the new head and the same chat adjudicates the ledger — conceding where a rebuttal holds, re-raising only with *new* evidence — then runs `/code-review <previous-round-head>` to catch regressions the fixes introduced. A moving fixed point, so it scans only what changed.

**Converge.** APPROVE marks the PR ready and posts a summary. BLOCK starts another round.

## When it stops without approving

Two circuit breakers, both of which leave the PR in **draft** with an escalation comment naming exactly what is unresolved:

- **Cap** — `max_rounds` reached (default 3). Past three rounds the two sides are usually arguing about taste, which is your call, not theirs.
- **Stalemate** — a finding re-raised twice with no new evidence.

Two more conditions end the run early: a malformed verdict twice in a row, and an **isolation violation** — the reviewer wrote to its own worktree. Isolation is the premise the whole loop rests on, so a violation ends the run rather than being retried.

## Reading the result

The PR comment trail is the audit trail: every challenge, every ledger, every confirmation, in order. When the PR goes ready, the final summary carries the counts per axis per disposition and **every refutation in full** — a refutation is the place where the two models disagreed and one of them won an argument, which is exactly what a human reviewer should look at first.

## Running several at once

Each run is keyed by repo and branch: its own reviewer worktree, its own chat, its own state and round artifacts under `~/.adversarial-review/`. Rounds run in the background. Two `/implement` sessions in two worktrees can both be in the loop at the same time without interleaving.

## Configuration

`docs/agents/adversarial-review.md` in the repo under review, written by [`/setup-adversarial-review`](./setup-adversarial-review.md).
