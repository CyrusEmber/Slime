## 1. Outings
- [x] 1.1 Integrate adult selection and exclusive travel with home behavior.
- [x] 1.2 Implement gathering, cargo handoff and combat for ordinary adults.
- [x] 1.3 Add localized prompts and update active contracts.
- [x] 1.4 Validate specs, regressions and matched captures.
- [ ] 1.5 Observe invitation and carrying choices in playtesting.

## Evidence

The custom comparison `20261224-234300-ordinary-companion` shows the same companion HUD switching from Chinese to English and back at 12 fps. The ordinary adult retains the cargo and invitation controls. The training prompt is gone.

The custom comparison `20261224-231432-companion-outing` records a seeded den departure in the playable entry. Both videos use 96 frames at 24 fps. Identical player positions at frames 0, 24, 48, 72 and 95 isolate the change in companion movement. The HUD is hidden. See `tests/test_companion_outing.gd` for independent input, translation, item ownership, outpost and snapshot checks.
