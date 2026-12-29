> **最新设计方向（2026-12-29）** 见[从一根小触手到一个族群](../../../docs/design/slime/life-design.md)。下文保留早期觅食对照试验，供验证蓝图修改与自主行为时参考。

## The first experiment

At the den, ask the player to build a slime that can feed itself through three berry regrowth cycles. Give them a viable body and editable instincts immediately. Let them take a practice trip, then release a fresh copy and watch it from slime height.

Imagine a slime that rests until its reserve falls below 20. Its first berry is close. By the next meal the nearest ripe bush is across the clearing. It spots the berry and dies on the way. The last decision shows 19 energy left and the trip costs 22 before contact. The player could leave earlier, grow a cheaper foot or stay near the first bush until it fruits again. Each remedy sacrifices something. The numbers illustrate a possible run.

The first success answers “Can it live?” Leave the blueprint and results available. Watch whether the player tries to spend less on travel, waste less food or make the same body work in a different clearing without a new quest.

## Design choices for the prototype

These are trial defaults for review. Existing survival tuning stays intact.

### Body

The base body senses nearby ripe berries, crawls, eats on contact and rests. Fit up to two distinct specializations. Show the resulting values before launch. Each organ takes one slot and adds upkeep even at rest.

| Organ | Benefit | When it can hurt |
| --- | --- | --- |
| Scent fan | Detect ripe berries farther away | A nearby bush may ripen during a long chase |
| Elastic foot | Spend less energy per metre | A stationary feeder still pays upkeep |
| Storage sac | Raise capacity without increasing starting energy | Short meals may never fill it |

Use a shared capacity budget first. Spatial organ routing would add a second puzzle before we know whether fitting a body changes how players write instincts.

### Instincts

Use a short ordered list of editable condition/action pairs. A player can combine a reserve threshold in energy units with the presence or absence of a sensed ripe berry. Available actions are approach and eat, explore, and rest. The player chooses the unconditional fallback. A list makes conflicting priorities visible and keeps the current decision easy to trace. A graph editor can wait until players need branching or memory.

Example starting policy, evaluated from the top at each decision tick:

1. Below 40 with food in reach of the senses, approach the nearest sensed ripe berry and eat on contact.
2. Below 40, explore.
3. Otherwise, rest.

Explore follows a repeatable search pattern independent of unseen berries. Rest stops travel, keeps sensing and pays upkeep. Losing a target triggers reevaluation. Use stable target identifiers to break equal-distance ties. Valid but wasteful designs can run.

### Experiment and accounting

Use two generated trial presets. A compact patch rewards waiting for regrowth. A scattered patch rewards finding the next meal before energy runs out. Use the same berry yield and renewal rules in both. Keep renewal delays long enough for the decision to matter. No hand-placed food or hidden efficiency bonus.

Each run starts with the same positive reserve, below base capacity. Use a fixed horizon of three renewal periods. Starting energy alone must run out before the horizon even at minimum upkeep. Each tick charges upkeep and distance travelled before crediting meals. Zero ends the run immediately. A consumed berry starts its own renewal timer. Excess energy is lost.

    final reserve = initial reserve + gross food energy
                    - overflow - upkeep - movement

Cap the last debit at available energy. Report actual costs. Show survival time and meals alongside the account so an early death cannot masquerade as a cheap success. Compare surviving designs by the quantities the player cares about. Avoid a single score.

### Ownership and boundaries

| Owner | Produces | Consumed by |
| --- | --- | --- |
| Blueprint editor | Named immutable revision with organ IDs, ordered rules and fallback | Trial runner and revision picker |
| Trial runner | Fresh trial state from revision, mode, preset, seed and rules version | Body controller and observation view |
| Body controller | Shared sensing, movement, contact and energy events for manual and autonomous control | Trial runner and report |
| Report | Decision trace, termination reason and energy totals keyed by run | Comparison view and replay setup |

Use the existing play entry with isolated trial state. Keep revisions and reports for the current session across visits. No survival save migration. Live Chinese/English switching uses stable identifiers throughout.

## From one body to an ecosystem

Keep these as follow-up experiments, each contingent on playtest feedback.

| Scale | What the player designs | Question to test |
| --- | --- | --- |
| Reusable behavior | Save a feeding routine and fit it to a second body | Can the player predict when a familiar routine will fail? |
| Colony | Combine saved scout and carrier designs through a food signal | Can two specialists outperform two generalists after travel and signalling costs? |
| Ecology | Set harvest reserves and return nutrients to depleted patches | Can the colony endure a lean season without exhausting its food source? |

An eventual field deployment would need a separate decision about companion capabilities, costs, persistence and player control. The first trial cannot change those contracts.

## Playtest decision

Offer the survival goal without a solution. Record the first failure the player can explain, their predicted fix and what they change. After success, offer no upgrade prompt or reward. Observe whether they initiate another experiment and why. Then offer the second habitat and ask for a prediction before launch.

If players can reproduce a preset but cannot explain their revisions, improve feedback first. If one policy dominates both patches, revisit the tradeoff. If players understand the choices but stop at first success, reconsider the optimization goal before adding colony scale. Technical checks and player acceptance are separate.
