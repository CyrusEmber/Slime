Forward+ draws additive solar materials after sky, before the existing MSAA resolve. The orb and metal frame already supply depth. The early draw uses the original additive blend with no exposure adjustment. The game reserves the first two alpha priorities for sunlight and gel. Skip consumed instances in later draws. No extra viewport, scene copy or resolution change.

## Verification

The Water · SunView comparison uses the same fixed 60 Hz crossing with weather seed 421. Frame 09 retained mean display luminance 0.789 in the solar annulus. In submerged frame 13 the share of annulus samples above luminance 0.7 fell from 34.72% to 0.07%. In the upper third of the same frame, 0.10% of samples had all display channels above 0.9, down from 12.51% in the separate air capture experiment. These image measurements sample every third pixel. The GPU regression samples every fourth pixel and checks air, crossing and depth.
