# Wire contract

Two documents travel between the reviewer and the implementer: a **verdict** (reviewer → implementer) and a **ledger** (implementer → reviewer). Both are posted to the PR for a human to read, and both are parsed mechanically, so both are prose *plus* one fenced `json` block.

This format is an **additive wrapper**, never a replacement. `/code-review` writes its normal `## Standards` / `## Spec` report — that prose is what lands in the PR comment and what a human reads — and the machine block is appended below it, derived from the report above.

The two axes stay separate the whole way through. Collapsing them into one ranked `findings[]` would destroy the exact property `/code-review` exists to preserve: a change can pass Standards and fail Spec, and one axis must never mask the other.

## Verdict

Exactly one fenced `json` block, appended as the last thing in the report:

````
```json
{
  "verdict": "BLOCK",
  "round": 1,
  "standards": [
    {
      "id": "S1",
      "kind": "violation",
      "source": "CONTRIBUTING.md §3  |  smell:Feature Envy",
      "location": "src/auth/session.ts:120-134",
      "claim": "one sentence",
      "evidence": "the cited rule, or the quoted hunk",
      "status": "open"
    }
  ],
  "spec": [
    {
      "id": "P1",
      "kind": "missing",
      "spec_line": "verbatim line from the ticket",
      "location": "src/auth/session.ts:88",
      "claim": "one sentence",
      "evidence": "why",
      "status": "open"
    }
  ]
}
```
````

- `verdict` — `APPROVE` or `BLOCK`. Nothing else parses.
- `round` — the round number given in the brief.
- `standards[]` / `spec[]` — one entry per finding on that axis. Empty arrays are valid and expected on an approve.
- `id` — axis-prefixed and stable for the life of the PR: `S1`, `S2`… on Standards, `P1`, `P2`… on Spec. The prefix is what stops a ledger entry conflating axes. A finding keeps its id when it is re-raised in a later round; a genuinely new finding takes the next unused number on its axis.
- `kind` — `/code-review`'s own vocabulary, unchanged:
  - Standards: `violation` (a documented repo standard is breached) or `judgement` (a baseline smell, always a judgement call).
  - Spec: `missing`, `partial`, `wrong`, or `scope-creep`.
- `location` — `path:line` or `path:start-end`. A finding without one is speculation.
- `evidence` — the cited rule or the quoted hunk. What makes the finding checkable by someone who was not there.
- `status` — `open` on first raise; `conceded` or `re-raised` in confirm rounds.

### Which findings block

Blocking kinds are configured in `docs/agents/adversarial-review.md` (`blocking_kinds`, default `violation, missing, partial, wrong`).

`verdict` is `BLOCK` when **either** axis holds an open finding of a blocking kind, and `APPROVE` otherwise. `judgement` and `scope-creep` are reported and must still be dispositioned, but do not by themselves hold the PR in draft.

## Ledger

The implementer's answer, posted to the PR and fed verbatim into the confirm prompt:

````
```json
{
  "round": 1,
  "responses": [
    { "id": "S1", "disposition": "FIXED",    "commit": "<sha>" },
    { "id": "P1", "disposition": "REFUTED",  "rebuttal": "<cited counter-evidence>" },
    { "id": "S2", "disposition": "DEFERRED", "ticket": "<ref>" }
  ]
}
```
````

- `FIXED` carries the `commit` sha that fixed it.
- `REFUTED` carries a `rebuttal` citing counter-evidence — a file:line, a test, a rule. An assertion that the reviewer is wrong is not a rebuttal.
- `DEFERRED` carries a `ticket` reference. Deferring without one is not a disposition.

**Every finding across both axes gets exactly one response.** `responses[]` and the union of `standards[] + spec[]` must have the same set of ids. That is the adjudication step's completion criterion — exhaustive and checkable, so the loop cannot quietly skip an inconvenient finding.

## Confirm rounds

In a confirm round the reviewer adjudicates each ledger entry and re-emits the **full** verdict block, carrying every prior finding forward with an updated `status`:

- `conceded` — the rebuttal holds, or the fix lands, or the deferral is reasonable. A conceded finding never blocks again.
- `re-raised` — the response does not hold. A re-raise must carry **new** evidence in `evidence`; repeating the original claim is a concession dressed up as a re-raise.
- `open` — newly found this round, including regressions introduced by the fixes.

A finding re-raised twice with no new evidence is a **stalemate** and trips the circuit breaker.
