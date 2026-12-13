---
owner_files:
  - scripts/ai/island_brain.gd
  - scripts/ai/companion.tres
  - scripts/ai/companion_action.gd
  - scripts/ai/companion_condition.gd
  - scripts/ai/resident.tres
  - scripts/ai/resident_action.gd
  - scripts/ai/resident_condition.gd
---

# Island behavior trees

Open [companion.tres](../../scripts/ai/companion.tres) or [resident.tres](../../scripts/ai/resident.tres) in LimboAI to edit priorities. Each sequence pairs a condition with a one-step action. A wait or blocked move completes the step. Keep the fallback last. See the [decision tables and play checks](../design/phase4/behavior-trees.md).

The actor is the BTPlayer agent. Its private blackboard binds `system` to Colony or IslandOutpost and `person` to the resident record when applicable. Only those systems call update. Preserve the ordering of pickup, home, rabbit and follower decisions and resolve the single shared warning after all residents have run.

The project includes the Windows and Linux x86-64 editor and release libraries, icons and licenses from [LimboAI v1.8.1](https://github.com/limbonaut/limboai/releases/tag/v1.8.1). The official GDExtension 4.6 archive has SHA-256 `0910411f8dbc0da8920f6c8bbbb6397c347cd9f2f193942468a702dfb11d5f0e`. Other targets need their matching libraries. Do not import demo scenes.

The launch and verification scripts run Godot import if the extension is unregistered. For direct CLI runs on a new checkout, run the console executable with `--headless --path . --import` first. Verify with `./verify.ps1 phase_three foraging outpost phase_three_loop`.
