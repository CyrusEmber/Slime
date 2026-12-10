# AI-Collab Playbook

A lightweight structure for solo developer + AI iteration. No reviewers, no frameworks, no overhead beyond what pays for itself.

---

## Core idea

Keep project rules, observable requirements, current implementation details, and past evidence in their respective records.

| Type | Lives in | Lifespan | Rule |
|---|---|---|---|
| Contract | `AGENTS.md` + `docs/contract.md` | With the project | Keep operating rules and style targets current |
| Requirements | `openspec/` | Draft until accepted, then adopted | Record observable behaviour and acceptance scenarios |
| State | `docs/modules/<mod>.md` | With the code | Explain implementation, link to specs and config keys, and update with the owner files |
| Decision | `docs/decisions/` | Append-only | Never delete; write "reopen when" |
| History | `docs/<work>/index.md` | With the evidence | Finalize pending entries and preserve settled evidence |

Dead document = dead weight. Any file with a date in the name or a "step N" label is a process document — it expires when the step ends. Move it to `docs/archive/` and add one line to `AGENTS.md`: **do not read `docs/archive/`**.

---

## AGENTS.md — entry point

Keep it ≤ 80 lines. Six sections, nothing else:

1. **Commands** — command table and environment setup.
2. **Document map** — links to documents by topic.
3. **[Choosing an approach](../AGENTS.md#choosing-an-approach)** — link to the workflow spec.
4. **Done definition** — project verification requirements.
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
## 3. Invariants           (implementation constraints and links to adopted specs)
## 4. Tunables             (configuration key, units, and affected metric)
## 5. How to verify        (one command)
## 6. Known traps          (symptom only, not explanation)
```

**Section 3 is the anti-over-engineering check.** If you can't write one invariant, the module is a code pile, not a module. Write the invariant first, then the code.

**Section 4 is the anti-defensive-design check.** Every parameter must move a metric or pass a test. If it moves nothing measurable, delete it.

---

## Tests — how many, what kind, when to stop

### How many

Write one test per observable contract. Use the adopted behaviour spec for required outcomes and the module guide for implementation constraints.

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

## Development loop

1. State **one small goal** (one sentence, verifiable).
2. Implement the **minimum feature**.
3. Run the check that would catch the regression.
4. Inspect the physical result (keep a screenshot or recording).
5. `git commit` (one goal, one commit). Start the next goal.

---

## Visual rounds

1. Capture the baseline before editing at the intended comparison revision. For example, run `godot --path . --script res://tools/shoot.gd -- base_9e0c97c hero reef` with the actual short commit in the label. Capture all presets if later rounds may need other views.
2. Make the change within the [round limits](../AGENTS.md#hard-rules) and run `python tools/round.py candidate_01 base_9e0c97c hero reef` with a fresh candidate label. A successful capture adds one pending entry to the [round index](diorama-reviews/index.md).
3. Inspect the before and after images and metrics. Follow the [Done definition](../AGENTS.md#done-definition) for verification and review.
4. Run `python tools/round.py candidate_01 --promote` to publish the accepted evidence. The tool marks the existing entry as `keep`.

The legacy meadow pipeline uses `tests/check_metrics.py`, `tests/shoot_scene.gd`, and `data/scene_gen.json`.

---

## Drift guard

`python tools/doc_drift.py` checks module guides for missing `owner_files` paths and missing inline JSON configuration keys. Follow the [reading contract](../AGENTS.md#reading-contract) when starting work.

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

## Token budget (per AI turn)

| Source | Approx tokens | When |
|---|---|---|
| `AGENTS.md` | ~1 k | Every turn |
| One module doc | ~0.8 k | When touching that module |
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
| `data/environment.json` + `data/render.json` | Your config files for parameter lane |
| `docs/modules/islet-environment.md` etc. | One doc per subsystem with ≥1 invariant |
| `tests/test_*.gd` headless | Tests in your stack that exit non-zero on failure |
| `docs/diorama-reviews/` | Your artefact store (images, benchmark output, profiling data) |

The structure (AGENTS.md router, four doc types, drift guard) is stack-agnostic.
