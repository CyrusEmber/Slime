The valley owns visual grass detail and distance culling. Hero1 owns chain sleep and wake. Workers retain their own motion and clocks. Daily life schedules routine decisions and rig updates while threats and player interactions take priority. Resources indexes pickup positions locally and resolves eligibility against the live loose list. The colony keeps survival, hunger, fruit and growth updates independent of view refresh.

Use the same 1080p causeway camera and approach before and after. Compare warm real-time samples, script and GPU costs. Check movement of indexed items, ties, near and distant states, contact continuity, inventory and scheduled behavior. Player review remains separate.

## Runtime choices

- Preserve full near vegetation. Two native index buffers thin whole plants. Gameplay culling allows 56 m plus half the batch diagonal and a 5 m margin.
- Beyond 20 m or behind the camera outside 2 m, Hero1 keeps the flame clock but skips chain integration. Return within 16 m in front to reset the chain. Sword swings and heat take priority.
- Beyond 24 and 64 m, stagger routine decisions every four and twelve physics ticks. Workers still walk at the normal tick rate. Target animation intervals are 1/30 s and 0.1 s. Guards, urgent reactions and changing activities retain full-rate decisions.
- A 4 m local grid tracks pickup motion. The live loose list resolves ownership and equal-distance ties. Frozen sockets skip buoyancy until released. Home controls query sites on input, stored contents refresh on state changes, and distant off-camera animals keep their behavior and movement without updating foot poses.

## Causeway measurements

RTX 3060 Ti, 1920 × 1080, 4× MSAA, seed 2485, 20:00, fixed camera at (-45.52315, 3.425413, 7.473869). Use real time with one four-second warmup and three four-second samples per version. Both versions include forest HLOD. Markers bracket physics callbacks. P95 is per sample.

| Metric | Before | After |
| --- | --- | --- |
| Mean frame ms | 22.63 / 22.23 / 22.15 | 16.44 / 20.55 / 16.64 |
| P95 ms | 34.61 / 31.83 / 33.45 | 22.20 / 31.66 / 21.87 |
| GPU ms | 15.49 / 15.33 / 15.40 | 12.41 / 12.38 / 12.44 |
| Physics callback ms per tick | 6.71 / 6.72 / 6.51 | 4.58 / 5.75 / 4.64 |
| Primitives (millions) | 14.60–14.63 | 12.92–12.93 |

The separate fixed-step approach captures are for visual review. These short measurements do not establish sustained 60 FPS.

The settlement, phase one resources, survival transactions, foraging, meadow animals, Hero1 sunset, valley play and survival journal scenarios passed. The homestead sequence first fails at PASS_mixed_substrate in both the pre-change resource overlay and the new build, followed by bed construction and dependent checks. The original recipe and check thresholds remain unchanged.
