# `/setup-adversarial-review`

Configure a repo for [`/adversarial-review`](./adversarial-review.md). Run once per repo.

```
/setup-adversarial-review
```

It explores the repo, asks you three questions, probes whether Cursor can actually see `/code-review`, and writes `docs/agents/adversarial-review.md`. The questions come before the probe because the probe runs *as the reviewer model* you pick.

## Prerequisite

`docs/agents/issue-tracker.md` must already exist — run `/setup-matt-pocock-skills` first if it does not. The Spec axis of the review needs a way to fetch the originating ticket.

## The questions

**Reviewer model** — required, and deliberately has no default. The loop's entire value comes from the reviewer being a *different training distribution* from the model that wrote the code; a reviewer from the same family agrees with the same rationalisations. If you implement with Claude, pick a GPT, Gemini, Grok, or Composer model, and vice versa. `cursor-agent models` lists what your account can reach.

**Max rounds** — recommended `3`.

**Blocking kinds** — recommended `violation, missing, partial, wrong`, i.e. everything except `judgement` and `scope-creep`. Those two are still reported and still have to be dispositioned; they just do not hold the PR in draft on their own.

## The Cursor bridge

`/code-review` ships as a Claude Code plugin, and Cursor has to be able to find it. Recent `cursor-agent` versions discover Claude Code plugin skills on their own, but headless skill discovery has a history of breaking, so setup **probes it** rather than assuming: a throwaway `cursor-agent -p` in a scratch directory that reports whether the skill is visible and names its two axes.

- Probe passes → nothing to do.
- Probe fails → setup symlinks `~/.agents/skills/code-review` to the marketplace checkout and probes again.
- Still failing → the reviewer's brief falls back to "read and follow this SKILL.md at this path", which works. Setup records which of the two is in play as `code_review_discovery`, so you know rather than guessing.

Setup will not create the symlink when the probe already passes — a redundant symlink makes the skill show up twice in the reviewer's list.

Because the probe runs under the reviewer model you chose, it doubles as a reachability check on that model: a name your account cannot reach fails at setup rather than in round 1 of a real review.

## The config file

`docs/agents/adversarial-review.md` holds a fenced `yaml` block the script parses, wrapped in prose explaining each key. Edit it by hand freely; re-run this skill only to change the reviewer model or re-check the bridge.

| Key | Meaning |
| :-- | :-- |
| `reviewer_model` | Cursor model that reviews this repo. Required. |
| `max_rounds` | Rounds before the loop escalates. Default `3`. |
| `blocking_kinds` | Finding kinds that hold the PR in draft. |
| `script_path` | Absolute path to `cursor-review.sh`. |
| `skill_dir` | Absolute path to the `adversarial-review` skill folder. |
| `code_review_fallback_path` | Absolute path to `/code-review`'s `SKILL.md`. |
| `code_review_discovery` | `skill` or `fallback`, set by the probe. |

Paths are resolved once, here, so no round has to go looking. `code_review_fallback_path` points at the **marketplace checkout** rather than `~/.claude/plugins/cache/`, because the cache path carries a version number and moves on every plugin update.

Setup also adds a three-line `### Adversarial review` sub-block to the `## Agent skills` section of whichever of `CLAUDE.md` / `AGENTS.md` your repo already has.
