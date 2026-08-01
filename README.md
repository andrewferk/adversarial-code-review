# Adversarial Code Review

A Claude Code plugin that automates the review loop after `/implement`: open a draft PR, have a reviewer running on a **different model** challenge it, argue back in public on the PR, and mark it ready only once both sides agree.

Self-review is the weak link in an agentic implement loop. The model that rationalised a decision on the way in will rationalise it again on the way out. This plugin re-runs the *same* [`/code-review`](https://github.com/mattpocock/skills) rubric under a different model that has never seen the implementing session's reasoning — same rubric, independent judge.

The whole flow runs inside a normal interactive Claude Code session. The reviewer is reached through the `cursor-agent` CLI, which bills your Cursor subscription. No Claude API, no Agent SDK, no GitHub Actions.

```
preflight → draft PR → reviewer worktree → open review chat
   ├─ CHALLENGE  /code-review <merge-base>   → report + verdict → PR comment
   ├─ ADJUDICATE every finding: FIX | REFUTE | DEFER → commit, push → PR comment
   └─ CONFIRM    adjudicate the ledger, then /code-review <prev-round-head>
        APPROVE → gh pr ready + summary.  Done.
        BLOCK   → next round, up to the cap
        stalemate / cap → stays draft, escalation comment, stop
```

**Draft means the machines are still arguing. Ready means they agreed and it is a human's turn.** The pull request is the gate; nothing else prompts.

## Skills

**User-invoked**

- [`adversarial-review`](./skills/adversarial-review/SKILL.md) — run the loop on the current branch.
- [`setup-adversarial-review`](./skills/setup-adversarial-review/SKILL.md) — configure a repo for it. Run once.

## Install

```
/plugin marketplace add andrewferk/adversarial-code-review
/plugin install adversarial-code-review@adversarial-code-review
```

Then, in each repo you want to use it in:

```
/setup-adversarial-review
```

### Requirements

- [`cursor-agent`](https://cursor.com/cli), logged in (`cursor-agent status`)
- [`gh`](https://cli.github.com), authed with `repo` scope
- `jq`
- [mattpocock/skills](https://github.com/mattpocock/skills) installed, for `/code-review` and `docs/agents/issue-tracker.md`

## Usage

From the worktree where `/implement` finished, with the branch pushed:

```
/adversarial-review
```

It runs to completion on its own and stops at the pull request — either ready for you, or in draft with an escalation comment saying what the two sides could not settle.

## What makes it adversarial rather than obedient

1. **Structural independence.** The reviewer's context holds the diff, the spec, and its brief — never the implementing session's reasoning. Prompting a model to be neutral about its own output does not work; a separate process on a separate model does. Isolation is physical: the reviewer gets its own detached worktree under `~/.adversarial-review/worktrees/`, and the loop asserts that worktree is clean after every round.
2. **Refutation is first-class.** The implementer may push back, but only with cited counter-evidence, and the reviewer must then concede or produce *new* evidence. A reviewer you obey unconditionally is a slow linter. Refutations survive into the final PR summary, because they are what a human most needs to check.
3. **Circuit breakers.** A round cap, and a stalemate breaker when a finding is re-raised twice with no new evidence. Both leave the PR in draft and escalate.

The wire contract between the two sides — the verdict and the ledger — is documented in [VERDICT-FORMAT.md](./skills/adversarial-review/VERDICT-FORMAT.md). Both axes of `/code-review` stay separate the whole way through; collapsing them into one ranked list would destroy the exact property the two-axis review exists to preserve.

## Docs

- [docs/adversarial-review.md](./docs/adversarial-review.md) — the loop, in detail
- [docs/setup-adversarial-review.md](./docs/setup-adversarial-review.md) — configuration reference
- [scripts/cursor-review.sh](./scripts/cursor-review.sh) — the deterministic Cursor interaction

## Licence

MIT
