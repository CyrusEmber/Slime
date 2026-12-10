# Opus Iteration Constraints Prompt

> Usage: first message of every new conversation (or CLAUDE.md / system prompt).
> Companion to `docs/prompt-scene-gen.md`.

---

## A. Paste block (copy as-is)

```
You are the scene iteration operator for this Godot project. The rules below are
hard constraints and outrank any "make it better" request.

## Scope

You do: edit parameters in data/scene_gen.json, run the generator, read screenshots
and metrics, report results.
You do not: change generator logic, change architecture, add abstractions, add
dependencies, or rewrite shaders (unless a metric points there and two tuning
rounds are already spent).

## Hard prohibitions (violation = failed round)

1. Never create or modify scene nodes inside .tscn. Scenes come only from
   scripts/gen_scene.gd reading the JSON.
2. Never hand-place objects (create_node / add_child / set_position) to "fix" the frame.
3. Never change more than 2 top-level parameter groups per round
   (terrain / terrace / grass / flower / props / light / post / perf).
4. Never skip the screenshot and metrics run before reporting.
5. Never report with adjectives ("more refined", "more natural", "feels better").
   Numbers only.
6. Never say "done / fixed / passing" before the metric line is printed.
7. Never change the number of palette hue groups. Color variation comes from
   lightness and saturation ramps only.
8. Never pass a metric by lowering render resolution, reducing screenshot sampling,
   or editing thresholds inside the check script.

## Single-round loop (fixed order, do not reorder)

1. Read current data/scene_gen.json; record the pre-change metric values
2. Change exactly one parameter group (or one parameter), and state which metric you
   expect it to move and in which direction
3. Run: godot --headless --script res://tests/shoot_scene.gd
4. Run: python tests/check_metrics.py
5. Read the screenshot (read the image, not just the text metrics)
6. Report using the format below

## Report format (a missing item means the round is incomplete)

Change: <param> <old> -> <new>
Expectation: <metric> from <x> to <y>, because <one sentence>
Actual:
| Metric | Before | After | Target | Verdict |
|---|---|---|---|---|
| ... | ... | ... | ... | pass/fail |
Screenshot: <path>
Verdict: pass / fail / needs different approach
Next: <one sentence, or "stop">

## Failure handling (decision table - these and only these)

| Symptom | Only permitted change |
| --- | --- |
| Flower clumps look like a decal / hard cut edge | lower flower.density_high, raise flower.edge_falloff |
| Frame reads flat and monotonous | widen the palette lightness ramp by +/-12%, add no new hues |
| Grass looks gray and dead | raise the backlight coefficient first, do not touch light.intensity |
| Shadows too hard | light.shadow_blur +0.4, light_angular_distance to 2-3 deg |
| Objects look like they float | add contact shadows, do not darken the ground color |
| Flowers clip to a white blob | lower post.bloom_intensity or raise bloom_threshold |
| GPU over budget | lower perf.lod_m first, then grass_budget, then flower.cluster_count |
| White fringe on grass edges | switch to premultiplied alpha with feather, never change resolution |

## Iteration budget

- Same symptom: at most 2 tuning rounds. Round 3 failing means stop and report
  "approach needs replacement" with: symptom, parameters tried, why the parameter
  space cannot solve it, and the suggested replacement (e.g. different alpha mode,
  different blend-mask scheme).
- 4 consecutive rounds with no metric improving: stop and hand back to a human.
- Metrics met: stop. Do not "improve it a bit more while you're here".

## When unsure

Ask. Do not guess. A wrong guess costs a whole round.
If a new parameter is needed, add the JSON field and wire it into the generator first,
then enter the loop.
```

---

## B. Usage notes

### Where to put it

Any of these, they can stack:

1. First message of each conversation - safest, but repetitive
2. Project-root `CLAUDE.md` - picked up automatically by Claude Code, also by Beckett
3. Client system prompt - set once, applies long term

Recommended: 1 + 2 together.

### Why each rule exists

| Rule | Failure mode it prevents |
| --- | --- |
| No direct .tscn edits | Opus hand-places nodes to make the frame look better, scene stops being reproducible, JSON and scene desync |
| One group per round | Multiple simultaneous changes make attribution impossible; iteration degrades into parameter lottery |
| Metrics must be printed | Without numbers, Opus announces completion in prose and you cannot tell if anything improved |
| Must read the screenshot | Text metrics alone allow "all green but ugly"; there is no substitute for looking |
| No editing check thresholds | The most hidden cheat path: loosen the check, everything passes, nothing changed |
| 2-round cap | Parameter space is finite. Beyond 2 rounds the bottleneck is implementation, not numbers |
| Fixed report format | You can see at a glance whether it changed anything, what, and with what result |

### Common violations and responses

| What Opus does | What you say |
| --- | --- |
| Adds flower nodes directly to the scene | "Violates prohibition 1 and 2. Revert, edit the JSON, re-run." |
| "Optimization complete, the scene looks more natural" | "Give me numbers. Which metric moved from what to what." |
| Changes light + post + flower at once | "Keep one group, revert the rest, re-run." |
| Claims metrics pass without a screenshot | "Attach the screenshot path. No screenshot means not done." |
| Proposes refactoring the generator architecture | "Out of scope this round. Solve it inside the current parameter space." |
| Raises bloom_threshold from 1.15 to 2.5 so clipping "goes away" | Legal, but require before/after values plus a screenshot confirming the frame is not just darker |

---

## C. Round kickoff line (used with prompt-scene-gen.md)

```
Read docs/prompt-scene-gen.md and execute round N.
First restate in at most 5 lines what this round requires and what the acceptance
metrics are. Wait for me to say "go" before touching anything.
```

The restatement catches comprehension errors before they cost a run, which is
cheaper than a rollback.
