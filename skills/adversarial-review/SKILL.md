---
name: adversarial-review
description: Run the adversarial review loop on the current branch — open a draft PR, have a reviewer on a different model challenge it through the Cursor CLI, argue back, and mark the PR ready only once both agree.
disable-model-invocation: true
---

You have just implemented something and reviewed it yourself. Self-review is the weak link: the model that rationalised a decision on the way in will rationalise it again on the way out. This skill re-runs the **same `/code-review` rubric** under a **different model** that has never seen your reasoning — same rubric, independent judge — and makes you argue with it in public on the pull request until one of you concedes.

**Draft means the machines are still arguing. Ready means they agreed and it is a human's turn.** The pull request is the gate; nothing else prompts. When the loop finishes it either marks the PR ready or leaves it in draft with an escalation comment, and stops.

Three properties keep this adversarial rather than obedient:

1. **Structural independence.** The reviewer's context holds the diff, the spec, and its brief — never your reasoning. It runs in a separate process, on a separate model, in a **frozen** worktree of its own.
2. **Refutation is first-class.** You may push back, but only with cited counter-evidence, and the reviewer must then concede or produce *new* evidence. A reviewer you obey unconditionally is a slow linter.
3. **Circuit breakers.** A round cap, and a stalemate breaker when a finding is re-raised twice with no new evidence. Both leave the PR in draft and escalate.

The wire contract between the two sides is [VERDICT-FORMAT.md](./VERDICT-FORMAT.md). Read it before step 5 — steps 5–10 all assume it.

Throughout, `$SCRIPT` is `script_path` from the config and `$SKILL_DIR` is `skill_dir`; both are absolute and settled at setup. `$BRANCH` is the current branch.

## 1. Preflight

Fail here, loudly, rather than inside a background round. Check all of these before touching anything:

- **Config.** `docs/agents/adversarial-review.md` exists and its `reviewer_model` is set. If either is missing, stop and tell the user to run `/setup-adversarial-review`.
- **You are in a linked worktree.** `git rev-parse --git-dir` differs from `git rev-parse --git-common-dir`. `/implement` is meant to run in one; if this is the main checkout, stop rather than open a pull request from it.
- **Branch state.** Not the default branch; working tree clean; at least one commit ahead of the merge-base; upstream exists and is pushed (`git status -sb` shows no `ahead`).
- **Tooling.** `cursor-agent status` reports logged in; `gh auth status` reports authed; `docs/agents/issue-tracker.md` exists — the Spec axis needs it to fetch the ticket.
- **No pull request is already ready.** `gh pr view --json number,isDraft`. A PR that is already ready for review is a human's turn in progress, and re-opening the argument underneath a human reading it is rude. Stop, and name the remedy: `gh pr ready --undo`, then re-run. This is a stop, not a question — the loop never prompts.

**Done when** every check above has passed, or the skill has stopped with the specific failure named.

## 2. Pin the base

Resolve the merge-base against the default branch and pin it as a sha — `git merge-base <default-branch> HEAD`. Confirm `git diff <sha>...HEAD` is non-empty; an empty diff stops here.

Get this round's artifact directory: `$SCRIPT rounddir $BRANCH 1`. Call it `$RD`.

Fetch the originating ticket body — the issue referenced in the commits on this branch, via the workflow in `docs/agents/issue-tracker.md` — and write it verbatim to `$RD/spec.md`. If there is genuinely no ticket, write `No spec available for this change.` to that file. Do not leave it missing; the reviewer must never have to go looking.

**Done when** the merge-base sha is pinned, the diff is confirmed non-empty, and `$RD/spec.md` exists with content.

## 3. Draft pull request

Reuse the draft PR preflight already found, or `gh pr create --draft --fill` if there was none.

## 4. Open the reviewer

`$SCRIPT init $BRANCH`. It prints `chat_id`, `worktree`, and `head`. That creates the reviewer's frozen worktree at the PR head and a persistent Cursor chat — persistent because it is what makes round 2 a *confirmation* rather than a fresh review that re-litigates everything.

Set `ROUND=1`.

## 5. Challenge

Assemble the prompt mechanically — never by paraphrasing the brief:

```bash
sed -e "s|{{ROUND}}|$ROUND|g" \
    -e "s|{{BRANCH}}|$BRANCH|g" \
    -e "s|{{FIXED_POINT}}|$MERGE_BASE|g" \
    -e "s|{{BLOCKING_KINDS}}|$BLOCKING_KINDS|g" \
    -e "s|{{CODE_REVIEW_FALLBACK_PATH}}|$FALLBACK|g" \
    "$SKILL_DIR/CHALLENGE-BRIEF.md" > "$RD/prompt.md"
{ printf '\n## Spec\n\n'; cat "$RD/spec.md"
  printf '\n## Wire contract\n\n'; cat "$SKILL_DIR/VERDICT-FORMAT.md"; } >> "$RD/prompt.md"
```

Then run it **in the background** — `$SCRIPT challenge $BRANCH "$RD/prompt.md" "$RD/report.md"` — which is what makes several implement sessions viable at once.

Read the exit code, not the report, to decide what happens next:

| Exit | Meaning |
| :-- | :-- |
| `0` | APPROVE → step 11 |
| `10` | BLOCK → continue |
| `20` | malformed verdict → retry this round **once**; on a second `20`, escalate (step 10) |
| `30` | reviewer wrote to its worktree → escalate immediately; isolation is the premise, so a violation ends the run |
| `1` | CLI, auth, or config failure → stop and report it; not an escalation, just broken |

The parsed verdict is at `$RD/report.md.verdict.json`.

## 6. Publish the challenge

`gh pr comment` with the report from `$RD/report.md`, headed by the reviewer model and round number:

```markdown
## 🔍 Adversarial review — round N · reviewer: <model>
```

The full report goes in the comment, machine block and all. The comment trail is the audit trail.

## 7. Adjudicate

Take **every** finding in `$RD/report.md.verdict.json` — both axes, every kind, including `judgement` and `scope-creep` — and give each exactly one disposition:

- **FIX** — make the change. Where the finding is behavioural, add a test that fails without the fix.
- **REFUTE** — only with cited counter-evidence: a file:line, a test, a documented rule. "I disagree" is not a rebuttal, and the reviewer will say so.
- **DEFER** — only with a real ticket reference, filed via `docs/agents/issue-tracker.md`.

Judge each finding on its merits. The reviewer has no special authority — it has not seen your reasoning, which is exactly why it catches real things *and* why it will sometimes be confidently wrong. **Refuting a wrong finding is as correct an outcome as fixing a right one.**

Commit per finding, referencing its id in the message (`S1: extract session lookup`). Then push.

**Done when** every id from `standards[]` and `spec[]` appears exactly once in your ledger's `responses[]`, and the branch is pushed. A finding without a disposition is not skipped — it is unfinished work.

## 8. Publish the ledger

Write the ledger JSON to `$RD/ledger.json` in the shape [VERDICT-FORMAT.md](./VERDICT-FORMAT.md) specifies, and `gh pr comment` it with a short prose summary above it:

```markdown
## 🛠 Implementer response — round N
```

## 9. Confirm

`$SCRIPT sync $BRANCH` moves the reviewer's frozen copy to the new head and prints `previous_head` — the moving fixed point for the regression scan.

`ROUND=$((ROUND + 1))`, get the new `$RD` from `$SCRIPT rounddir $BRANCH $ROUND`, and copy `spec.md` forward into it unchanged.

Assemble the confirm prompt the same mechanical way, from `CONFIRM-BRIEF.md`, substituting `{{PREVIOUS_HEAD}}` as well, and appending in order: the previous round's `ledger.json` under a `## Ledger` heading, then the spec, then the wire contract. Run `$SCRIPT confirm $BRANCH "$RD/prompt.md" "$RD/report.md"` in the background, on the same resumed chat.

Publish the result as a PR comment exactly as in step 6.

**Done when** the new `$RD` holds `spec.md`, `prompt.md`, and `report.md`, the prompt carries the ledger and a `{{PREVIOUS_HEAD}}` substituted with the sha `sync` printed, and the report is on the PR. A confirm round assembled without the ledger is a fresh review wearing a confirmation's heading.

## 10. Converge

Read the exit code:

- **`0` (APPROVE)** → step 11.
- **`10` (BLOCK)** → check the breakers below. If neither has tripped, go back to step 7 with the new report and keep the round number.

**Breakers**, either of which ends the run:

- **Cap.** `ROUND` has reached `max_rounds` from the config.
- **Stalemate.** A finding id has been `re-raised` in two consecutive confirm rounds with no new evidence — compare the `evidence` field across rounds; unchanged evidence is the tell.

On a breaker, or on the escalation exits from step 5: post an escalation comment naming precisely what is unresolved and why the loop stopped, **leave the PR in draft**, run `$SCRIPT cleanup $BRANCH`, and stop. Do not mark a PR ready that the reviewer did not approve.

```markdown
## ⚠️ Adversarial review escalated — <cap reached | stalemate on S1 | isolation violated>
```

## 11. Ready

The machines agree, so it becomes a human's turn:

1. `gh pr ready`
2. Post the final summary comment — rounds run, findings per axis broken down by disposition, and **every refutation kept in full**, because a refutation is the one thing a human reviewer most needs to check.
3. `$SCRIPT cleanup $BRANCH`
4. Tell the user in the terminal: the PR is ready, how many rounds it took, and what was refuted.

Mark it ready **without asking**. The pull request is the gate; a confirmation prompt here would put a second gate in front of the one that already exists.
