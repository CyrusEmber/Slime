# AI-Collab Playbook

A lightweight structure for solo developer + AI iteration. No reviewers, no frameworks, no overhead beyond what pays for itself.

---

## Core idea

Four document types, nothing else. Every file belongs to exactly one:

| Type | Lives in | Lifespan | Rule |
|---|---|---|---|
| Contract | `AGENTS.md` + `docs/contract.md` | Forever | Only change when the goal changes |
| State | `docs/modules/<mod>.md` | With the code | Must update in the same commit as the owner files |
| Decision | `docs/decisions/` | Append-only | Never delete; write "reopen when" |
| History | `docs/<work>/index.md` | Append-only | Never delete; never edit past lines |

Dead document = dead weight. Any file with a date in the name or a "step N" label is a process document — it expires when the step ends. Move it to `docs/archive/` and add one line to `AGENTS.md`: **do not read `docs/archive/`**.

---

## AGENTS.md — the only file AI reads every turn

Keep it ≤ 80 lines. Six sections, nothing else:

1. **Commands** — every runnable command as a table. No prose.
2. **Document map** — "I want to know X → read Y". Include "do not read Z".
3. **Three lanes** — parameters / mechanisms / settling (see below).
4. **Done definition** — numbered, unambiguous, no adjectives.
5. **Hard rules** — prohibitions that survive any "make it better" request.
6. **Reading contract** — grep before read; read by line range; fix drift first.

---

## Module docs — 60 lines max, six sections, fixed order

```markdown
---
owner_files:
  - path/to/source.gd
  - data/config.json
---

# Module name

## 1. One-line role
## 2. Entry and interface  (file:line references only, no code)
## 3. Invariants           (conditions that must always hold)
## 4. Tunables             (param → range → which metric it moves)
## 5. How to verify        (one command)
## 6. Known traps          (symptom only, not explanation)
```

**Section 3 is the anti-over-engineering check.** If you can't write one invariant, the module is a code pile, not a module. Write the invariant first, then the code.

**Section 4 is the anti-defensive-design check.** Every parameter must move a metric or pass a test. If it moves nothing measurable, delete it.

---

## Three lanes

**Lane 1 — Parameters.** Anything that changes a number in a config file without touching code structure. Run → capture → measure → record one line in the index. No spec change needed.

**Lane 2 — Mechanisms and gameplay.** Anything requiring new code, a new shader, or a new interaction model. Build a probe: a throwaway branch with a 300-line budget and one test scene. Deliver a probe card per variant (see below). Probe code never merges. When you pick a winner, write it clean on main.

**Lane 3 — Settling.** When a parameter cluster converges, write one spec change that locks the values and their acceptance criteria. This is the only time OpenSpec or similar is worth opening.

**Probe card format** (5 lines, delivered per variant, no prose):

```
variant: A
changed: <files and line counts>
evidence: <key=val> | <test> PASS | <screenshot>
cost: <what gets slower or more complex>
reopen: <condition, or —>
```

---

## Tests — how many, what kind, when to stop

### How many

One test per behavioural contract, not per function. Contracts live in module docs section 3 (invariants) and section 4 (tunable ranges). No invariant → no test needed.

A test suite for a game character with 6 invariants has 6 tests. That is enough.

### What kind

Each test is a headless scene script that:
1. Sets up the minimum scene.
2. Runs the scenario (input presses, physics frames, timers).
3. Prints `KEY=val` metric lines.
4. Prints `PASS_<name>=true/false` per check.
5. Exits `quit(1)` on any hard failure, `quit(0)` on pass (or returns `true` from `_physics_process`).

No mocking. No test framework. No fixtures. If a test needs more than one scene file and one script, it is testing too much at once.

### When to stop adding tests

Stop when every invariant has a test. Do not test:
- Internal helper functions
- Things that can only fail if the engine has a bug
- Visual properties (screenshots and metrics do that)
- Edge cases invented in advance ("what if the player teleports 1000 m")

If a bug shows up in production that tests didn't catch, write a test for that exact scenario — not a generalised version of it.

### Runner

One script that loops over `test_*.gd`, runs each headless, checks exit code AND `PASS_x=false` in output, prints `SUMMARY n/N`. Named run for a subset. See `tests/run.py` in this repo for a reference implementation (~80 lines).

---

## Round loop (parameter lane)

```
1. python tests/run.py            all green before touching anything
2. edit data/<config>.json         one parameter group only
3. python tools/round.py <label> <baseline> [shots]
4. read the metric line and one image
5. decide: keep / revert / continue
6. if keep: round.py ... --promote, update index.md verdict
```

One label per round. Never overwrite a baseline. Report format: numbers only, no adjectives.

`tools/round.py` does: capture → compare → measure → write `meta.json` → append one line to index. See this repo for reference.

---

## Drift guard

Module docs declare `owner_files:`. A 30-line script (`tools/doc_drift.py`) diffs working tree against HEAD, reports any source file that changed without its module doc changing. Run at the top of every AI turn. Fix before anything else.

This replaces the reviewer for the most common form of doc rot.

---

## Decision records — 15 lines max

```markdown
# NNNN — Title
> date, status

## Context      (1–2 sentences: what forced a choice)
## Options      (bullet per option with one-line description)
## Decision     (chose X because measurable reason)
## Consequences (what is now true, what is ruled out)
## Reopen when  (concrete condition, not "if needed")
```

Write one when: you reject an approach, you switch a technology, you pick between two designs. Never write one for parameter values — that is what the round index is for.

The "reopen when" field prevents AI from re-proposing a rejected option three rounds later.

---

## OpenSpec — when and only when

Open a spec change when a delta contains a non-empty `ADDED / MODIFIED / REMOVED` requirement. If the delta would be empty, the change belongs in a round, not in a spec.

Batch: 10–20 converged rounds → 1 spec change that locks their outcome. Keep the spec lean (5–8 requirements per lane). The spec records what must be true; the round index records what was tried.

---

## Token budget (per AI turn)

| Source | Approx tokens | When |
|---|---|---|
| `AGENTS.md` | ~1 k | Every turn |
| One module doc | ~0.8 k | When touching that module |
| One probe card × 3 | ~0.6 k | Exploration turns |
| One index line | ~20 | History lookups |
| One decision | ~0.3 k | Architecture turns |
| Full plan doc (old way) | ~20 k | Never again |

Rule: grep before read, read by line range, never read `docs/archive/`.

---

## Adapting to other projects

Swap out the domain-specific parts:

| This repo | Your project |
|---|---|
| `tools/shoot.gd` + `measure_islet.py` | Whatever produces objective metrics for your domain |
| `data/env.json` + `data/render.json` | Your config files for parameter lane |
| `docs/modules/islet-env.md` etc. | One doc per subsystem with ≥1 invariant |
| `tests/test_*.gd` headless | Tests in your stack that exit non-zero on failure |
| `docs/diorama-reviews/` | Your artefact store (images, benchmark output, profiling data) |

The structure (AGENTS.md router, four doc types, three lanes, drift guard) is stack-agnostic.
