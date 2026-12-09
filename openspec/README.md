# openspec/

Spec-driven layer for mechanism and gameplay changes. Parameters (tuning rounds) do **not** open changes — they go through `tools/round.ps1` and `docs/diorama-reviews/index.md`.

Layout:

```
specs/          live specs = current state (synced with code)
changes/        proposals + deltas; archived after apply
changes/archive/ retired process docs — do not read
```

Rule for opening a change: the delta must contain a non-empty `ADDED / MODIFIED / REMOVED` requirement. Empty delta means the change belongs in a round, not here.

Bulk-settle: when a parameter cluster converges, write one change that locks the values and their acceptance metrics into the spec.

Live specs:

- `specs/islet-visual.md` — the five style rules (source: `docs/contract.md`)
