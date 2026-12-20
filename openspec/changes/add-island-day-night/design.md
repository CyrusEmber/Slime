## Context

IslandWeather can hold or replay weather while play continues. Its elapsed time cannot represent the live hour. The existing sunset rig and Crest share a directional key.

## Decisions

- Derive the live hour from unpaused simulation steps modulo one day. Sample the recorded starting hour plus replay steps during a take. Keep the live clock running underneath. A fixed review hour overrides only the presentation sample.
- In `islet_sunset.gd`, evaluate a cyclic clear-sky profile anchored to the current 18:00 rig, then apply weather attenuation and the existing flash response. Keep the `sunset` preset as the clear weather selector. Preserve character fill masks and the water key.
- Fade directional energy to zero before redirecting the key at twilight. Maintain ambient light through the handoff. Check low-angle shadow stability and the midnight curve seam in motion.

## Risks

Warm grading can erase moonlight and strong fill can flatten the night. Compare unlit banks and firelit ground separately. Keep existing calibrated sunset thresholds and evaluate night readability in play.
