# Chapel trial

The mainland planner owns siting and road grading. The chapel recipe owns an 8 × 12 m single nave, its enlarged lot, roof and shelter, four benches, altar, offering position, pierced side wall and the shallow gutter leading to the front. Keep local +Z facing the road. Register one mill amber pickup on the paten during play. It has the existing Treasure category and material tag. The plate and cloth remain after collection. Keep the exterior cathedral and kingdom unchanged.

Start a disposable region trial through F3. Check the mainland draft before the scene change. Keep the previous plan and trial region for the return trip, route the switch through the normal journal safeguards and never attach the journal to the chapel trial. Only the trial enables the existing switch_form action to swap Primitive and learned Water. Use normal fit checks, control, carrying, camera and collision. Keep the ordinary door usable in both directions. The gutter marks the route visually and does not change water simulation.

## Material and geometry

Blender Cycles bakes two frequencies of periodic 4D noise as pigment and roughness. Run Blender in background factory mode with `--python-exit-code 1 -P tools/bake_chapel_stone.py -- <scratch>/stone.png`, then Godot headless with `--script res://tools/pack_chapel_stone.gd -- <scratch>/stone.png` inside the same with-temp block. Use the compressed RG8 texture on the chapel facing batch only. The shader retains the existing world weather response and per-stone color variation.

The site seed selects eave height, roof rise, bay spacing and lancet width before drawing block variation. Align the timber frame with the bays. Keep the doorway, reservation and crawl path fixed. The altar top is 0.85 m above the building base with the paten near its front edge so the normal reach and line-of-sight checks work from the aisle.

## Controller evidence

At seed 2485 the planner kept the same chapel centre and yaw. The road access moved from local Z 9 to 11 m. The original building stopped Primitive at Z −1.46 on the way to the proposed grain. The first 0.48 m deep jamb stopped both forms. Water lost the side clearance signal between the forward and centre probes. The final 1.4 m passage matches the existing cave, without changing the 0.4 m gap, cargo or controller.

The 60 Hz replay in `tests/test_chapel.gd` starts in the generated play scene, opens F3 and presses the GM button. Primitive entered, returned through the public door and collected amber on the next visit. It stopped at local X 3.12. Water then crossed the wall, turned along the outside path and returned to the entrance with the original pickup. The test checks object identity and exits through F3 to check the previous world, empty trial inventory and Water state.

Use `./verify.ps1 chapel kingdom_ember mainland mainland_play -Spec play-ember-chapel`. For the hidden GPU inspection use `tools/capture.py` with `--fixed-fps 60 --script res://tests/test_chapel.gd -- --follow <output>`. For matched fixed cameras use `--fixed-fps 24 --script res://tests/test_chapel.gd -- <version> <scratch> <output>`. The latter uses a camera moving from the forecourt down the aisle, independently of the controller.

## Visual checks

The board entries under 自定义对比 are `20261225-005000-ember-chapel` for the old footprint and first nave, then `20261225-010100-chapel-drain` for the deeper drain and rose tracery. The latter reuses the first result as its baseline. Each pair has matching front, aisle, altar and drain cameras and 3840 × 2160 clips at 24 fps with 72 frames. Decoded frames 0, 35 and 71. The old altar camera was close to the shorter rear wall. Background foliage and the player starting position can vary with the reservation.

The grain prototype's Forward+ replay in `follow/` passed the loaded route. The subsequent `20261225-012230-chapel-offering` pair compares this prototype with the seeded architecture and altar offering. The GM capture uses the ordinary world. The four chapel cameras and the 72 frame sweep use the mainland trial. No manual playtest acceptance or frame-time measurement yet.
