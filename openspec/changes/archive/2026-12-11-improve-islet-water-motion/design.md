# Review and implementation approach

## First round: contact and propagation

1. **Drive displacement from immersed contact.** Estimate the position and area of the immersed leading face and its velocity relative to nearby water. During a straight push, concentrate displacement where that face presses into the water. On braking, allow the raised water to leave the bow with its accumulated forward motion. Local water can keep moving past the resting body. Once relative motion settles, the contact stops feeding new crests.
2. **Propagate successive crests in world space.** Build on the [existing wake sampler](../../../../scripts/environment/ripple_wake.gd). Record each disturbance's origin, heading and initial strength at emission. Let a crest and its following trough travel outward and lose amplitude with distance. Successive samples join near the body to form the bow and fan into curved ridges along the shoulders and path. During a turn, the earlier crests continue on their original headings while new crests form and overlap them near the bend.
3. **Drive the visible sheet from the displaced surface.** Place its root on the locally raised leading ridge. Slow pushing produces a low wave. As the forward face piles up and steepens, its upper edge curls out, stretches thin and sheds a bead. Reuse the existing material and droplet system. The two parameter groups for this round are contact forcing and wave propagation.

On a sharp turn, let pressure fall at the former leading patch while the water already raised there keeps its position history and outward momentum. Let its lip lower and spread into the surface. Build pressure at the newly loaded patch from the body's actual motion into the water. This allows the old sheet to drain while the new bow is still forming.

## Separate round: ambient motion

Use the current configuration and advancing phase as the baseline. Adjust the ambient wave components in a dedicated round. Record both the peak-to-trough span and the maximum absolute excursion from the mean water level. The existing 0.06 m bound applies to the latter. Preserve the shallows' attenuation while making the slopes legible from the gameplay camera.

## Evidence

Keep camera, lighting and sampled times matched across each before/after pair. In a straight-push still, compare three regions directly with `ref/directional splash.png`: the right-front sheet rising from the surface to a beaded tip, the near-side ridges flattening toward the left, and the churning patch just vacated by the body. Advance ambient phase identically in motion captures. Judge propagation speed and decay time from fixed-camera stop and turn replays by tracking crest position and amplitude over time.
