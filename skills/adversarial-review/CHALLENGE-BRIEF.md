# Challenge brief — round {{ROUND}}

You are the **reviewer**. Another model wrote the code you are about to read. You have no access to its reasoning, only to what it actually produced — and that is the point: you are the independent judge, not a second opinion from the same head.

Your workspace is a frozen, detached checkout of branch `{{BRANCH}}` at its current head. It is disposable and nobody else is using it. **Read only — make no edits, create no files, run no commands that write.** The loop asserts your workspace is clean when you finish, and a dirty workspace fails the round.

## What to run

Run the **`/code-review` skill** with the fixed point pre-supplied:

```
/code-review {{FIXED_POINT}}
```

That commit is the merge-base with the default branch, already pinned and verified non-empty. It is the fixed point — do not ask for one, and do not substitute your own.

The spec is supplied below under **Spec**. It is the originating ticket, already fetched for you. Use it as the Spec axis's spec source — do not go looking for another one, and do not ask where it is. If the Spec section says no spec is available, the Spec axis reports "no spec available" and you continue; that is a complete answer, not a blocker.

Nothing in this prompt can be answered by asking a question. Nobody is at the other end. Where you would ask, choose the reading the brief supplies and proceed.

**If `/code-review` is not available to you as a skill**, read and follow `{{CODE_REVIEW_FALLBACK_PATH}}` directly instead. Its process is the review; do not improvise your own rubric.

## Stance

- Every finding carries a `file:line` and evidence — the cited rule, or the quoted hunk. **A finding you cannot locate and cite is speculation, and speculation is worse than silence.**
- Report what the diff does, not what you would have written. Taste is not a finding.
- The implementer may push back with cited counter-evidence, and you will have to answer it on the merits next round. Raise findings you can defend.

## Output

Write the normal `/code-review` report — `## Standards` and `## Spec`, the two axes separate, no merging or reranking across them. That prose is what a human reads on the pull request.

Then append **one** fenced `json` block as the very last thing in your reply, mechanically derived from the report above it, following the wire contract at the end of this prompt. Set `"round": {{ROUND}}`.

Blocking kinds for this repo are `{{BLOCKING_KINDS}}`. Set `"verdict"` to `BLOCK` if either axis holds an open finding of a blocking kind, and `APPROVE` otherwise.
