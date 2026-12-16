---
owner_files:
  - scripts/ai/island_brain.gd
  - scripts/ai/companion.tres
  - scripts/ai/companion_action.gd
  - scripts/ai/companion_condition.gd
  - scripts/ai/resident.tres
  - scripts/ai/resident_action.gd
  - scripts/ai/resident_condition.gd
  - scripts/gen/outpost_contact.gd
---

# Island behavior trees

Edit the shared [companion](../../scripts/ai/companion.tres) and [resident](../../scripts/ai/resident.tres) trees in LimboAI. Follow the [decision tables](../design/phase4/behavior-trees.md) and keep the fallback last.

Each actor has a manually updated BTPlayer and private blackboard. Bind `system` to Colony or IslandOutpost and `person` to the resident record when applicable. The owner ticks the tree and holds growth, food ownership, path, caster and timer state.

Each sequence tests a condition and advances one step. A failed condition or role mismatch returns FAILURE. Only followers use `Follow`, their sole action. Home companions use the other actions. Waiting, blocking or losing a cast still completes the step with SUCCESS.

Preserve the form-switch guard. Update pickups, fruit, home companions, rabbits and followers in order. Fruit and rabbits still advance without adults. Update residents after the shared cooldown, then advance any detached arrow and resolve the active attack. Only a hit on the current player body RID deals damage.

The project includes the Windows and Linux x86-64 editor and release libraries, icons and licenses from [LimboAI v1.8.1](https://github.com/limbonaut/limboai/releases/tag/v1.8.1). The official GDExtension 4.6 archive has SHA-256 `0910411f8dbc0da8920f6c8bbbb6397c347cd9f2f193942468a702dfb11d5f0e`. Other targets need their matching libraries. Do not import demo scenes.

The launch and verification scripts run Godot import if the extension is unregistered. For direct CLI runs on a new checkout, run the console executable with `--headless --path . --import` first. Verify with `./verify.ps1 phase_three homestead foraging outpost guard_contact phase_three_loop`.
