# Confirm brief — round {{ROUND}}

Same chat, same role: you are still the **reviewer**, and the findings below are yours. The implementer has answered every one of them and pushed the result. Your workspace has been moved forward to the new head of `{{BRANCH}}`; the same read-only rule holds, and a dirty workspace fails the round.

Two jobs, in order.

## 1. Adjudicate the ledger

The implementer's ledger is below. Take each response **on its merits**, one at a time:

- **FIXED** — read the cited commit and confirm the fix actually addresses the finding. A commit that touches the file without resolving the claim is not a fix.
- **REFUTED** — weigh the cited counter-evidence. **If the rebuttal holds, concede.** Conceding is the correct outcome of a good rebuttal, not a loss; you are here to be right, not to win. If it does not hold, you may re-raise — but only with **new** evidence. Restating your original claim more firmly is a concession dressed as a re-raise, and the loop treats it as a stalemate.
- **DEFERRED** — accept a deferral that carries a real ticket reference and is genuinely out of scope for this change. Re-raise one that is neither.

Every ledger entry gets adjudicated. Set each finding's `status` to `conceded` or `re-raised` in the block you emit. A conceded finding never blocks again — carry it forward as `conceded`, do not drop it.

## 2. Scan for regressions

Then run the **`/code-review` skill** against the previous round's head:

```
/code-review {{PREVIOUS_HEAD}}
```

That is a moving fixed point, so this scan covers only the commits the fixes introduced — not the whole original diff, which you have already reviewed. New problems the fixes created are `open` findings with fresh ids on their axis.

The spec is supplied below under **Spec**, unchanged. Do not go looking for another one, and do not ask where it is. Nobody is at the other end of this prompt; where you would ask a question, take the reading the brief supplies and proceed.

**If `/code-review` is not available to you as a skill**, read and follow `{{CODE_REVIEW_FALLBACK_PATH}}` directly instead.

## Output

Write the normal two-axis report, plus a short adjudication section saying what you conceded and what you re-raised and why.

Then append **one** fenced `json` block as the very last thing in your reply, following the wire contract at the end of this prompt. Set `"round": {{ROUND}}`.

The block is the **full** picture, not a delta: carry forward every finding from every prior round with its updated `status`, plus anything new this round. Blocking kinds are `{{BLOCKING_KINDS}}`. Set `"verdict"` to `BLOCK` if either axis holds an `open` or `re-raised` finding of a blocking kind, and `APPROVE` otherwise — including when every finding ended up `conceded`.
