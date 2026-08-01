# adversarial-code-review

A single-plugin Claude Code marketplace, laid out to mirror [mattpocock/skills](https://github.com/mattpocock/skills) — `/adversarial-review` is meant to read as the next link in that repo's `/wayfinder → /to-spec → /to-tickets → /implement` chain, so it follows the same conventions.

## Layout

- `skills/<skill-name>/SKILL.md` — one folder per skill, components at the plugin root, never inside `.claude-plugin/`.
- `skills/<skill-name>/agents/openai.yaml` — Codex UI metadata beside every `SKILL.md`.
- `scripts/cursor-review.sh` — the deterministic Cursor interaction. No model in its loop.
- `docs/<skill-name>.md` — a human-facing page per skill.

## Rules

Every skill must have an entry in `.claude-plugin/plugin.json`'s `skills` array, a reference in the top-level `README.md` linking its name to its `SKILL.md`, and a docs page at `docs/<skill-name>.md`. Run `claude plugin validate . --strict` after touching either manifest.

Validating the plugin manifest *directly* (`claude plugin validate ./.claude-plugin/plugin.json --strict`) warns that this `CLAUDE.md` "is not loaded as project context". That is expected and not worth chasing: this file is contributor documentation for working *in* this repo, not context shipped to plugin consumers. `mattpocock/skills` carries the identical warning for the identical reason. The marketplace-level `claude plugin validate . --strict` is the one that must stay green.

Both skills are **user-invoked** — `disable-model-invocation: true` in the frontmatter plus `policy.allow_implicit_invocation: false` in `agents/openai.yaml`, kept in sync. Nothing here should fire a PR-mutating loop autonomously.

Skills are written to [`writing-great-skills`](https://github.com/mattpocock/skills/blob/main/skills/productivity/writing-great-skills/SKILL.md): checkable completion criteria, progressive disclosure behind context pointers, leading words over restatement, no-ops pruned.

## The split between the skill and the script

`scripts/cursor-review.sh` owns everything mechanical about talking to Cursor — worktree lifecycle, chat lifecycle, prompt delivery, verdict extraction, exit codes. `SKILL.md` owns everything that needs judgement — adjudicating findings, deciding when to refute, spotting a stalemate.

**Keep the script's CLI free of skill-specific assumptions.** A later `review-daemon` should be able to drive the identical CLI over `gh pr list` without the driver skill in the loop; every knob the skill needs belongs in `docs/agents/adversarial-review.md`, not in an argument only the skill knows how to pass.

Exit codes are the control signal — `0` APPROVE, `10` BLOCK, `20` malformed verdict, `30` reviewer worktree dirty, `1` failure — so a caller branches without parsing a long report. Adding a new outcome means a new code, not an in-band marker in the report text.

## Runtime state

Nothing the loop produces is written into the repo under review. Reviewer worktrees, chat state, and round artifacts all live under `~/.adversarial-review/` (override with `ADVERSARIAL_REVIEW_HOME`), because anything written inside the reviewer's worktree registers as an isolation violation and fails the round.
