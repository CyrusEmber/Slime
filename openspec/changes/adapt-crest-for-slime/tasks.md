# Review one capability at a time

Follow the [scope](proposal.md) and [matched-view workflow](../../../docs/playbook.md#visual-rounds). The current configuration uses Crest 5.10 defaults plus Shallow Water 1.4.7 Beach. Earlier runtime, domain, surface and shallow reviews record prior experiments.

## 1. Runtime and queries

- [x] 1.1 Use Crest defaults for the spectrum, material and three base layers. Compare the resolved profile with the imported package.
- [x] 1.2 Use consecutive displacement results and the source registration and readback limits.
- [ ] 1.3 Review floating and diving with the player.

## 2. Water domains

- [x] 2.1 Remove island-specific basin detection, ownership maps, weighted overlaps and cross-domain rejection.

- [x] 2.2 Keep the island and imported geometry in one world. Separate GM travel, helm control and water selection.
- [ ] 2.3 Review destination placement and boat handling with the player.

## 3. Surface and cascades

- [x] 3.1 Share one camera cascade set. Remove body viewpoints, extra wind smoothing, weather caustic attenuation and highlight variance.
- [x] 3.2 Check the original Wakes damping and camera threshold, run the existing near/far replay and record the mismatch.
- [ ] 3.3 Review the surface and gel with the player.

## 4. Shallows and wet ground

- [x] 4.1 Run the 1.4.7 Beach solver on island depth and flow layers. Exercise River on a separate generated reach. Keep the two solvers independent and leave wet-ground history disabled.

## 5. Immersion

- [x] 5.1 Use default FloatingObject lift and drag on the island player with a separate support query.
- [x] 5.2 Check the imported settings, depth, cap and velocity filter. See the [contact review](contact-review.md#island-results).
- [ ] 5.3 Review swimming and recovery with the player.

## 6. Ripples

- [x] 6.1 Use one default interaction sphere. Remove separate contact effects and custom input weighting.
- [ ] 6.2 Verify steering, wave propagation and entry limits. Record outstanding failures in the [contact review](contact-review.md#island-results).
- [ ] 6.3 Review visible contact with the player.

## 7. Integrated acceptance

- [ ] 7.1 Review [recorded differences](contact-review.md#island-results) and get player acceptance before archiving.
