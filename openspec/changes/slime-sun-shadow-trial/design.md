## Decisions

Use the pinned 4.7.2 Forward+ sources. Preserve the cascade layout, sun angle, blur, sample count and scene resolution. Test the core HDRP directional PCSS ideas in Godot's reversed depth convention. Preserve original search extent and use a conservative radial bias to avoid thinning contacts. Treat the contact and noise tradeoff as a visual decision.

Render each receiver's sun visibility before material lighting. Reproject its world position to the previous view and reject incompatible depth, orientation and large visibility changes. Maintain two per-viewport buffers. Store only the nearest surface per pixel. This first experiment uses camera reprojection with rejection for moving geometry. It does not track individual soft-body vertices. Measure ghosting risks with a moving camera. Use independent shadow phases without camera jitter.

The build tool owns source overlays, isolated executable and restoration. The capture owns mode selection, fixed viewpoints and evidence. A mode change starts with empty history. No default adoption before review.

## Trial result

Review folder `20261224-013629-sun-trial` contains the matched 17:30 gel,
16:00 and 18:00 bridge shots, a camera orbit and an accelerated solar sweep.
The 128-tap baseline check is an extra diagnostic outside the four timed modes.

| Mode | Gel detail residual | Mean absolute difference from dense reference | Still / orbit GPU medians in ms |
| --- | ---: | ---: | ---: |
| Godot | 6.963 | 5.34 | 11.067 / 11.753 |
| Modified PCSS | 0.946 | 8.93 | 11.093 / 11.050 |
| Shadow history | 1.317 | 0.97 | 12.017 / 12.733 |
| Both | 0.893 | 8.91 | 11.357 / 11.931 |

Prioritize shadow history for further testing. It retained the highlight
and reduced the patterned background. Both modified PCSS variants darkened
the receiver. Amplified solar motion reduced frame-to-frame high-frequency
variation from 2.30 to 0.66 with history. The orbit changed it from 1.82 to
1.39. These video metrics include motion of surface detail. GPU timings
on the RTX 5070 varied between runs. Validate with moving receivers and
on lower-end hardware before adoption.

## World-space radius follow-up

Use the reverse-Z separation times each orthographic split's depth range.
Multiply this distance by the tangent of the solar half-angle, shadow blur
and the split's atlas UV scale. Preserve the engine's blocker search in
all four cases. Compare stock, world-space half-angle, normalized receiver
depth and world-space full-angle. The latter pair tests whether explicit
distance alone changes the normalized result. Keep TAA and history off.
Capture dense versions of both stock and the half-angle variant to check
whether highlights and detail depend on the sampling budget.

Review `20261224-015403-sun-world` reproduced the pattern at 17:12.
The half-angle variant reduced the central detail residual from 9.32 to
0.91, but also reduced mean gel luma from 151.94 to 141.39. Mean luma in
the 12 by 12 highlight window fell from 199.81 to 139.12. At 128 samples
the two algorithms produced 212.24 and 139.12 respectively in this window.
The normalized and full-angle controls matched to four decimal places in
mean absolute luma difference over the gel region. The viewport GPU
medians for stock and half-angle were 2.970 and 2.939 ms when still,
3.216 and 3.071 ms in orbit on an RTX 5070. Retain the trial only.
These observations concern the current look. Dense PCSS cannot establish
the true visibility of the solar disk.

## Ray reference

Use the previous 17:12 view. Reconstruct each gel shading point before
shadow-map bias and trace the solar disk against opaque shadow-casting
architecture BoxMesh instances using their live transforms. Slab tests
are exact for these boxes. Unmodelled geometry can only further decrease
visibility. This gives a conservative upper bound on direct sunlight.
Keep all other shading and the background unchanged. Compare the identical
12 by 12 highlight window and independently check blocker distances on CPU.

Review `20261224-020221-sun-rays` matched the previous PCSS and B gel
regions. The closest solid in the window was an outpost masonry BoxMesh
centered at (-42.361755, 7.330461, -12.865862). All 589824 sampled rays
were blocked. All 144 continuous cones were independently covered by the
same solid even at twice the disk radius. Stock PCSS reported 11.04 percent
mean visibility. B and the reference both reported zero. This confirms a
direct sunlight leak at this highlight only. No production rollout.

## Partial disk trial

Select a real transition on the gel by scanning the afternoon against
shadow-casting mesh triangles. Preserve B's final angular scale and blur.
Compare B, adaptive B, adaptive B with independent sun history, and B with
history. Test search and filtering together as one spatial change. Hold
history off in the first pair and measure it separately in the second.
Validate against rays from actual fragment positions. Revisit the occluded
17:12 glint and capture camera and sun motion separately.

Review `20261224-021037-sun-edges` found 4049 partially visible pixels at
16:33 with 64 rays per receiver. B and adaptive B had partial visibility
mean absolute errors of 0.20966 and 0.17972. Their high-frequency error
standard deviations were 0.06552 and 0.04318. In the vertical part of the
shadow the median 10 to 90 percent transition counts dropped from 26/27
to 12/12 pixels, compared to 6/5 for the solar disk without the artistic
blur multiplier. Both returned 139.118 luma at the old 17:12 glint.

The initial history reduced noise but left a small specular spot behind
the moving shadow. Blending an 8-bit value of 3 toward zero with history
weight 0.86 gives 2.58, which rounds back to 3. Test rejection in unanimous
umbra and round the accumulated value toward the current sample when
storing quantized history. Compare against the old accumulation on the same
adaptive kernel. Retain single-frame B and adaptive B as controls.

Review `20261224-021525-sun-history` showed median peak luma of 143
with the correction and 177 with the old history during frames 21 to 44.
The single-frame adaptive control measured 143. Corrected history reduced
fine error from 0.04318 to 0.03477 with little change in mean absolute error
(0.17972 to 0.18044). Viewport timing varied substantially. Prioritize
adaptive B for the single-frame path and keep the corrected history opt-in
pending tests with actual soft-body deformation and lower-end GPUs.

## Moving receiver verification

Two identical fixed cameras observe one live XPBD world at 16:33 with
TAA off. Use a camera layer bit as a test-only mode tag and a separate
gel layer bit to distinguish skin from background. Read the closest
depth, mask and shadow before and after temporal mixing. Compare the
same physics tick across views. Inspect newly revealed background,
leading and trailing edges, landing, compression and direction changes.
Classify residual history separately from sampling differences between
the two estimators. No production renderer or gameplay changes.

Review `20261224-023058-sun-motion` has 318 matched pairs at 60 Hz.
No gel pixel mask or quantized gel depth mismatches occurred. Charged
height reached 65.6 percent of resting height, the center rose 0.70 m,
and lateral speed reached 2.64 m/s. Of 448913 matched background
exposures, one exceeded five visibility percentage points on the first
frame. None remained above that threshold on both frames. The fixed
camera showed softer shadow boundaries on the airborne receiver without
a sustained trailing silhouette. This does not bound other motions or
viewpoints. The previous invalid empty-view capture was excluded.

## Production choice

Use world-space B across cascades. Match each tier's kernel size and triple comparison coverage only for mixed visibility. Keep local lighting and authored solar settings intact. Use an opt-in per-target pair of packed visibility buffers shared by opaque and transparent shading. Reproject with previous camera matrices and reject incompatible geometry and fully occluded history. No extra motion pass or dependence on viewport TAA. Default off because penumbra noise improves at an additional GPU cost and deformation lacks exact motion vectors.
