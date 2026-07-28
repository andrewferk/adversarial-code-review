---
name: setup-adversarial-review
description: Configure this repo for /adversarial-review — pick the reviewer model, resolve paths, and check that Cursor can actually see the /code-review skill. Run once per repo.
disable-model-invocation: true
---

Write the per-repo configuration `/adversarial-review` reads, and — the part most likely to be quietly broken — **prove the reviewer can reach `/code-review`** before the first real round depends on it.

This is prompt-driven, not a script. Explore, probe, confirm with the user, then write.

## 1. Explore

Read the current state; assume nothing:

- `docs/agents/issue-tracker.md` — `/adversarial-review` requires it, because the Spec axis needs a way to fetch the ticket. If it is missing, tell the user to run `/setup-matt-pocock-skills` first and stop.
- `docs/agents/adversarial-review.md` — has this skill run here before? Re-running is a re-configure, not a fresh start; carry existing values forward as the defaults you offer.
- `CLAUDE.md` / `AGENTS.md` — which exists, and does either have an `## Agent skills` section?
- `cursor-agent status` and `gh auth status` — both must be authed. Say plainly which one is not, rather than writing a config that cannot run.

## 2. Resolve the paths

Three absolute paths, settled here so no round has to resolve them:

- **`script_path`** — `cursor-review.sh` in this plugin. Resolve it from `${CLAUDE_PLUGIN_ROOT}/scripts/cursor-review.sh` and confirm the file exists and is executable.
- **`skill_dir`** — `${CLAUDE_PLUGIN_ROOT}/skills/adversarial-review`. Confirm `CHALLENGE-BRIEF.md`, `CONFIRM-BRIEF.md`, and `VERDICT-FORMAT.md` are all in it.
- **`code_review_fallback_path`** — `/code-review`'s `SKILL.md`. Find it under `~/.claude/plugins/marketplaces/*/skills/*/code-review/SKILL.md`. **Prefer the marketplace checkout over `~/.claude/plugins/cache/`**: the marketplace path is a git checkout that `git pull`s in place, while the cache path carries a version number and moves on every plugin update, so a config pinned to it goes stale silently.

**Done when** all three paths exist on disk. A path that does not resolve is a setup failure, not a value to write and hope for.

## 3. Ask for the reviewer model

Ask before probing: the probe runs **as the reviewer model**, so this answer is an input to step 4, not a later detail.

One question, and it has **no default** — the loop is worthless if the reviewer shares a training distribution with the implementer, and only the user knows what they implement with.

Run `cursor-agent models` and present the options grouped by family, saying plainly: *pick a family different from the model that writes the code here.* If the user implements with Claude, that means a GPT, Gemini, Grok, or Composer model, and vice versa.

Then two questions you should lead with the recommended answer, so they can be accepted in a word:

- **Max rounds** — recommended `3`.
- **Blocking kinds** — recommended `violation, missing, partial, wrong` (everything except `judgement` and `scope-creep`).

**Done when** `$MODEL` holds a model the user picked from the `cursor-agent models` list.

## 4. Probe the Cursor bridge

Cursor's headless skill discovery has a history of breaking, and everything downstream assumes it works. So do not reason about it — ask it, as the model that will actually be doing the reviewing:

```bash
cursor-agent -p --force --output-format json --model "$MODEL" \
  "Is a skill named 'code-review' available to you? If yes, state its two review axes. Under 40 words."
```

Run it from a scratch directory, not this repo, so nothing is written here. Read `.result`.

- It names **Standards and Spec** → discovery works. Set `code_review_discovery: skill`.
- It cannot see the skill, or sees a *different* `code-review` → bridge it: symlink `~/.agents/skills/code-review` to the marketplace checkout resolved in step 2, then **re-run the probe**. If it now works, set `skill`; if it still does not, set `fallback` and tell the user plainly that the reviewer will be reading the SKILL.md by path — which works, but is worth knowing.

Running the probe under `$MODEL` earns a second check for free: a model name the account cannot reach fails here, at setup, rather than in round 1 of a real review. Treat that failure as a bad answer to step 3 and ask again.

Do not create the symlink when the probe already passes. Cursor discovers plugin skills on its own, and a redundant symlink shows the skill up twice in the reviewer's list.

**Done when** `code_review_discovery` is set from an actual probe result, never from an assumption.

## 5. Confirm and write

Show the user the filled-in config and let them edit before anything lands. Then:

1. Write `docs/agents/adversarial-review.md` from [config-template.md](./config-template.md), substituting every `{{...}}` placeholder. Leave the prose intact — it is what makes the file editable by hand later.
2. Add a sub-block to the `## Agent skills` section of whichever of `CLAUDE.md` / `AGENTS.md` already exists — updating it in place if it is already there, and never creating one file when the other exists:

```markdown
### Adversarial review

Reviewer model `<model>`, max `<n>` rounds. See `docs/agents/adversarial-review.md`.
```

If neither file exists, ask which to create rather than picking.

## 6. Done

Tell the user setup is complete, name the reviewer model, and say whether the probe found `/code-review` as a skill or fell back to the path. Then: run `/adversarial-review` from the worktree where `/implement` finished, once the branch is pushed.
