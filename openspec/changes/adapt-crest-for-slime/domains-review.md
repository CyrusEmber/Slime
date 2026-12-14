# Domain review

Use a 64 × 64 controlled bed at the same 0.125 m pitch as the 512 × 512 island bed, with a one-cell dry ridge, an enclosed lake and a one-cell gate. Seed changes are represented by regenerated bed heights. Close, open and reclose the gate. Require exact owner and sign agreement at cell centres. Check a prescribed outgoing current and rest offset at a weighted join in both registration orders, within 0.001 m and 0.001 m/s. Reject overlapping unit weights and identify both names. Use stock wave resolution and 60 Hz on D3D12. A sea impulse must produce a measurable sea response, with lake residual below 0.001 m and zero ridge support. Repeat across two cascade scales. No simulated stream discharge or forced run-up is claimed.

The 64 m island remains unmodified. Check the default camera and corresponding gameplay sample resolution with the stage 1 harness. Record performance separately when GPU contention changes.

## Measurements

The default seed produced one ocean and zero enclosed basins. Only the in-memory fixture edits the bed. The 64² test changed the generated outer bed using seeds 2485 and 2486. At scale 4 and 8 the closed lake measured 0 m while the sea reached 0.0452 and 0.0590 m. On the first run the coarse grid attenuated the one-cell current and level. Sampling prescribed inputs at terrain resolution restored −1 m/s X and +0.1 m offset at both scales. Shore signs and overlap checks passed.

A separate 512² live play_test fixture raised a one-cell barrier around a 31 × 31 cell basin. It preserves authored geometry and changes only water input, so it cannot validate player collisions. For each phase the test queried 14 frames, receiving 12 current-revision samples. The camera looked at the basin from heights of 5 and 16 m.

| Camera Y | Closed lake peak | Open peak | Reclosed peak |
|---|---:|---:|---:|
| 5 m | 0 m | 0.0717 m | 0 m |
| 16 m | 0 m | 0.0360 m | 0 m |

Matched views showed the dry strip and calm inside surface, followed by a visible channel opening and ambient waves. Opening the gate changes the connected forcing immediately. This does not model wave travel through an outlet. Camera runs occurred at different phases. They establish membership and isolation only.

The 4K viewport p95 reached 79.35 ms during a development run with the single-ocean path. The device continued to report 99% utilization outside the capture. Performance comparison needs an uncontended rerun. The earlier calm-entry replay also remains open. A 0.75 m drop with ambient waves disabled reached 0.497 m local displacement and 0.478 m in seconds 4–6 before domain work. Keep player acceptance pending.
