## 1. Impact sound
- [x] 1.1 Add the spatial mixer and material responses.
- [x] 1.2 Route combat and physical impacts without duplicate body cues.
- [x] 1.3 Verify mix, distance, playback and gameplay regressions.

Passed impact_audio, event_audio, body_audio, hit_feedback, primitive_guard and pounce.
The general audio fixture failed jump_on_release because a buffered jump launched on tick 33. A temporary longer initial fall isolated the release and passed all six forms. The original fixture remains unchanged.

Local audition output/impact-20261224-172952-v2.wav covers gel against four surfaces, strength and range. Awaiting playtest acceptance.
