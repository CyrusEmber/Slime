# Implementation tasks

## 1. Baselines

- [x] Record an animated rain-free open-water and beach view with a fixed shoreline landmark, and matched forward-push, abrupt-stop and 90-degree-turn clips. Record camera, ambient phases and trajectories. Verify the baseline round with `python tools/round.py <label> <baseline> beach reef`.

## 2. First round: directional push and propagation

- [x] Estimate leading-side displacement from the actual immersed position, contact area and relative velocity. Check gentle advance, sustained push and release of the accumulated bow during braking. Verify with `python tests/run.py splash ripples`.
- [x] Extend world-space wake sampling so each disturbance retains its emission origin, direction and strength. Review the successive crests and troughs joining near the body, spreading from the shoulders and weakening with distance. Verify with `python tests/run.py ripples`.
- [x] Root the existing sheet on the raised front slope and drive curling, thinning and bead release from its steepening. Keep tuning within the contact and propagation groups and reuse the existing material and droplets. Compare the beaded forward sheet, flattening near-side ridges and churn in the vacated path with `ref/directional splash.png` at gameplay scale. Verify with `python tests/run.py splash ripples`.
- [x] Follow one crest past the stopping point and through a 90-degree turn in real-time clips and marked slow replays. Record its world position and amplitude relative to the body. Mark a fixed patch on the path before contact, just after passage and as it settles. Verify with `python tests/run.py splash ripples`.
- [x] Start the sharp turn with a visible attached sheet. Mark its lip in the frame before steering, follow it as it falls and spreads, and mark the separate bulge where the new bow begins. Check both motions together at normal speed and in slow replay. Verify with `python tests/run.py splash ripples`.
- [ ] Contrast a smooth arc with reverse input during a coast. In the reversal clip mark the input change, actual displacement at the immersed contact and first rise on the new side. Include a brief countersteer with little displacement. Watch the vacated path until the ambient swell is visible again. Verify with `python tests/run.py splash ripples`.
- [x] Review oblique entry and sideways exit, and compare vertical entry with `ref/water splash.png`. Record the visual verdict and run `python tests/run.py` and `openspec validate improve-islet-water-motion --strict`.

## 3. Separate round: calm-water swell

- [x] Increase and review calm-water motion in a separate visual round. Measure peak-to-trough height at the same open-water point through the same phases, inspect the waterline on a stationary rock and check shoreline damping against the existing 0.06 m still-water displacement bound. Verify with `python tools/round.py <label> <baseline> beach reef` and `python tests/run.py water_waves`.

## Provisionally accepted on 2026-12-11

- [Reference and matched forward push](../../../../docs/diorama-reviews/2026-12-11-crest17_c/forward.png). The gameplay baseline is `swell14_steering`. The candidate is `crest17_c`. The upper membrane has openings and a near-side tongue, but its edge still looks angular. The vacated patch has less broken white water than the reference.
- [Stop and turn](../../../../docs/diorama-reviews/2026-12-11-crest17_c/stop_turn.mp4), [tracked slow replay](../../../../docs/diorama-reviews/2026-12-11-crest17_c/stop_turn_slow.mp4) and [world-space readings](../../../../docs/diorama-reviews/2026-12-11-crest17_c/measurements.json). The body trajectories match in all five actions. The highlighted forward ridge at the end of the push measures 55.8 mm in the candidate and 18.8 mm in the baseline. During braking the body settles near x = 3.994 m while the crest passes x = 5.20 m and later x = 6.02 m.
- [Rock and beach replay](../../../../docs/diorama-reviews/2026-12-11-crest17_c/lake.mp4). At the fixed open-water sample the four-second height span is 104.4 mm, compared with 107.7 mm in the previous ambient round and 78.3 mm before either ambient change. The sampled maximum excursion is 60.0 mm rounded. The main improvement over the previous round is the visible change in slope and reflection.
- [Matched vertical and oblique entry](../../../../docs/diorama-reviews/2026-12-11-crest17_c/entry/review.json) uses `likeness_10` as the impact baseline. The user accepted this checkpoint provisionally. The angular sheet edge, smooth wake and regular ambient spacing remain visible differences.
- [The path before contact, after passage and as it settles](../../../../docs/diorama-reviews/2026-12-11-crest17_c/passed_water.png) marks the same world position in the sharp turn at 0.05, 0.80 and 2.00 seconds.

The arc, reversal and countersteer samples are preserved in [the gameplay trace](../../../../docs/diorama-reviews/2026-12-11-crest17_c/steering_samples.json). The separate annotated reversal clip remains deferred. The beach and reef style metrics remain outside several scene-wide targets.
