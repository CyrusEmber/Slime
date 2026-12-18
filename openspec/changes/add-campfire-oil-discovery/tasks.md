## 1. Survival entry and food

- [x] 1.1 Add the isolated Primitive profile, survival spawn order, Tab selector and Water guidance. Preserve Water learning gates and earlier courses.
- [x] 1.2 Register oil fruit, two collectible yields, renewable individual habitat and visual bindings. Validate IDs, counts and timing combinations.
- [x] 1.3 Implement food choice and a single meal transaction covering rejected resize, full-size acceptance, ordinary berry caps, bag transfer and storage isolation.

## 2. Shared reaction and fire

- [x] 2.1 Implement per-actor digestion and burn clocks covering droplets before film, expiry, pause, resize, split, switching, death and two simultaneous diners.
- [x] 2.2 Generate the den fire site and safe interaction edge. Bind `campfire_toggle` to light, extinguish and relight the site.
- [x] 2.3 Resolve live flame and swept spark contacts after movement. Exclude clean gel, droplets alone, warmth, obstructed sparks and extinguished sources. Prevent stacked burns.
- [x] 2.4 Apply finite burn shrinkage and retain adulthood. Keep scorch until death or reset. Switching away from Primitive ends burning. Submersion leaves oil and burns unchanged. A direct Water whip or marble hit rinses a coated or burning home companion.

## 3. Home companion and visible cues

- [x] 3.1 Extend the companion tree and role guards for ordinary warming, dinner and cooldown. Preserve one action per eligible tick and contested berry behavior.
- [x] 3.2 Claim and return real fruit units, present the meal and leave real leftovers. Handle player-first claims, interruption, absence, blocked return and later pickup.
- [x] 3.3 Flee heat on ignition, reunite after burnout and resume gathering. Allow prevention by toggling the site off before contact. Existing burns continue when the site goes out.
- [x] 3.4 Implement both body readouts, a moving live spark, local flame, spread, shrinkage and persistent scorch. Keep the core, food and face visible.
- [x] 3.5 Update the affected form, inventory and island AI guides and align the initial-form wording in the evolution notes with the implemented entry.

## 4. Verification

- [x] 4.1 Provide focused `oil_digestion` and `campfire_dinner` tests via `./verify.ps1 oil_digestion campfire_dinner` with failures propagated to the command exit status.
- [x] 4.2 `tools/probe_campfire.gd` replayed both routes with ordinary inputs. Both actors escaped heat, burned out and retained scorch. Second harvest and prevention passed. The companion showed film at 105.300 s and ignited at 109.783 s, giving 4.483 s to intervene. The campfire briefly obscured the player's first contact. See `screenshots/islet/oil_motion42family/sequence.jpg`.
- [x] 4.3 Ran the ten targeted regressions. Nine passed. `guard_contact` failed `survives_three_whips`. Thresholds are unchanged.
- [x] 4.4 Compare matched stills of both actors in `screenshots/islet/oilgel_review34/matched.png`. Injected states show player volume 0.85 → 0.77 and home companion volume 0.65 → 0.57 over 4 seconds. Motion acceptance remains pending.
- [x] 4.5 Strict OpenSpec validation passed. `./verify.ps1` passed 62/64. Both `guard_contact` (caster cleared by third whip) and `slime_cargo` (cargo inertia) failed twice on baseline `45446be` and twice on the working tree. Both cargo runs also reported resource loading errors. The underlying physics cause remains unresolved.

## 5. Player acceptance

- [ ] 5.1 Observe a player discovering oil before splitting. Record whether they distinguish carriage from digestion and anticipate danger on the companion without a recipe prompt.
- [ ] 5.2 Observe the family-first route. Record whether the player connects dinner to the sheen and tests or avoids contact on their own body. Count successful prevention as understanding.
- [ ] 5.3 Review first-form controls, timing, full-size food cost, site toggle prevention and burn cues in motion with the player. Record acceptance before archiving.
