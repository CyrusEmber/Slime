# Islet round index

One line per round, newest last. Fields: date | label | commit | change | metrics | verdict.

| Date | Label | Commit | Change | Metrics (hero or reef) | Verdict |
|---|---|---|---|---|---|
| 2026-12-09 | islet-graybox | — | initial composition | — | superseded |
| 2026-12-09 | islet-assets | — | asset batch | — | superseded |
| 2026-12-09 | section-4 | — | grade pass | — | superseded |
| 2026-12-09 | shore-stones | — | stone model + water check | — | superseded |
| 2026-12-09 | islet-sunset | — | sunset rig | hero luma_p50 0.541, reef foam 0.112 | superseded |
| 2026-12-09 | seabed | — | seabed detail | hero luma_p50 0.527, reef foam 0.113 | superseded |
| 2026-12-09 | clouds-and-grade | — | clouds + coast | hero luma_p50 0.511, reef foam 0.129 | superseded |
| 2026-12-09 | final-islet | — | full pass, gameplay | hero luma_p50 0.511, reef foam 0.129, draw_calls 72 | keep |
| 2026-12-09 | infra_check | 68d28d5 | | hero luma_p50=0.4629 clip_high=0 saturation_mean=0.4707 shadow_hue_deg=138.1 frame_ms=2.183 draw_calls=73 | pending |
| 2026-12-09 | water_base | 9e0c97c | | hero luma_p50=0.4629 clip_high=0 saturation_mean=0.4707 shadow_hue_deg=138.1 frame_ms=2.396 draw_calls=73 | pending |
| 2026-12-09 | water_l | 9e0c97c | | beach luma_p50=0.5855 clip_high=0 saturation_mean=0.3701 shadow_hue_deg=64.49 frame_ms=2.257 draw_calls=89 | pending |
| 2026-12-09 | water_l2 | 9e0c97c | | beach luma_p50=0.5855 clip_high=0 saturation_mean=0.3701 shadow_hue_deg=64.49 frame_ms=2.194 draw_calls=89 | pending |
| 2026-12-09 | water_l3 | 9e0c97c | | beach luma_p50=0.5925 clip_high=0 saturation_mean=0.3539 shadow_hue_deg=64.49 frame_ms=2.724 draw_calls=89 | pending |
| 2026-12-09 | water_l4 | 9e0c97c | | beach luma_p50=0.4411 clip_high=0 saturation_mean=0.4038 shadow_hue_deg=72.06 frame_ms=2.717 draw_calls=89 | pending |
| 2026-12-09 | water_l5 | 9e0c97c | | beach luma_p50=0.4934 clip_high=0 saturation_mean=0.3901 shadow_hue_deg=64.58 frame_ms=2.714 draw_calls=89 | pending |
| 2026-12-09 | water_l6 | 9e0c97c | | beach luma_p50=0.4352 clip_high=0 saturation_mean=0.4189 shadow_hue_deg=124.7 frame_ms=2.759 draw_calls=89 | pending |
| 2026-12-09 | water_l7 | 9e0c97c | | beach luma_p50=0.4402 clip_high=0 saturation_mean=0.5291 shadow_hue_deg=135.7 frame_ms=2.46 draw_calls=89 | pending |
| 2026-12-09 | water_l8 | 9e0c97c | | reef luma_p50=0.4905 clip_high=0 saturation_mean=0.4581 shadow_hue_deg=186.5 water_depth_span=0.2624 foam_contrast=0.2202 frame_ms=2.021 draw_calls=42 | pending |
| 2026-12-10 | water_l9 | 9e0c97c | | hero luma_p50=0.4874 clip_high=0 saturation_mean=0.5115 shadow_hue_deg=121.1 frame_ms=2.279 draw_calls=74 | pending |
| 2026-12-10 | water_l10 | 9e0c97c | | reef luma_p50=0.4905 clip_high=0 saturation_mean=0.4581 shadow_hue_deg=186.5 water_depth_span=0.2624 foam_contrast=0.2202 frame_ms=2.076 draw_calls=43 | pending |
| 2026-12-10 | water_planar_01 | 9e0c97c | planar camera with replacement reef material | beach luma_p50=0.4399 clip_high=0 saturation_mean=0.529 shadow_hue_deg=135.8 frame_ms=2.774 draw_calls=90 | revert (off-view rock pixels changed) |
| 2026-12-10 | water_planar_02 | 9e0c97c | retain original reef material in main view | beach luma_p50=0.4402 clip_high=0 saturation_mean=0.5291 shadow_hue_deg=135.7 frame_ms=2.777 draw_calls=90 | superseded by water_planar_03 |
| 2026-12-10 | water_planar_03 | 9e0c97c | clip shore stones in mirror only | beach luma_p50=0.4402 clip_high=0 saturation_mean=0.5291 shadow_hue_deg=135.7 frame_ms=2.535 draw_calls=90 reef depth_span=0.2624 foam_contrast=0.2202, 35° off/auto=1.958/4.756 ms | continue (whole-frame targets fail) |
| 2026-12-10 | ripple_completion_01 | dd26cbb | world-space ripple sources | hero luma_p50=0.4874 clip_high=0 saturation_mean=0.5115 shadow_hue_deg=121.1 frame_ms=2.872 draw_calls=74 | superseded by ripple_completion_02 |
| 2026-12-10 | ripple_completion_02 | dd26cbb | world-space impact rings, wake and rain | hero luma_p50=0.4874 clip_high=0 saturation_mean=0.5115 shadow_hue_deg=121.1 frame_ms=2.336 draw_calls=74 reef depth_span=0.2624 foam_contrast=0.2202, wake view control/active=2.397/2.634 ms | continue (baseline style targets still fail) |
| 2026-12-10 | water_entry_orientation_01 | dd26cbb | rigid orientation and density | beach luma_p50=0.4402 clip_high=0 saturation_mean=0.5291 shadow_hue_deg=135.7 frame_ms=2.662 draw_calls=90 reef depth_span=0.2624 foam_contrast=0.2202, matched 0.55 m drops reach 0.460/0.129 m | continue (baseline style targets still fail) |
| 2026-12-10 | weather_rain_round | dd26cbb | selectable rainy lighting, mist, streaks and surface rings | hero luma_p50=0.4784 clip_high=0 saturation_mean=0.4078 shadow_hue_deg=168 frame_ms=2.672 draw_calls=74 reef depth_span=0.2394 foam_contrast=0.1986, max_frame_ms=5.637 | continue (whole-frame targets fail) |
| 2026-12-10 | island_playground_review | dd26cbb | keep the playground overlay out of beach and reef review views | beach luma_p50=0.4402 clip_high=0 saturation_mean=0.5291 shadow_hue_deg=135.7 frame_ms=2.607 draw_calls=90 reef depth_span=0.2624 foam_contrast=0.2202 | continue (baseline whole-frame targets fail) |
| 2026-12-10 | islet_wet_dry_01 | dd26cbb | | beach luma_p50=0.4402 clip_high=0 saturation_mean=0.5291 shadow_hue_deg=135.7 frame_ms=2.875 draw_calls=90 | pending |
| 2026-12-10 | islet_grass_batch | dd26cbb | | hero luma_p50=0.4874 clip_high=0 saturation_mean=0.5115 shadow_hue_deg=121.1 frame_ms=2.408 draw_calls=74 | pending |
| 2026-12-10 | islet_wet_01 | dd26cbb | | beach luma_p50=0.4195 clip_high=0 saturation_mean=0.4966 shadow_hue_deg=130.7 frame_ms=2.602 draw_calls=90 | pending |
| 2026-12-10 | islet_wet_02 | dd26cbb | | beach luma_p50=0.4261 clip_high=0 saturation_mean=0.4972 shadow_hue_deg=133.3 frame_ms=2.818 draw_calls=90 | pending |
| 2026-12-10 | slime_readability_review | dd26cbb | keep slime readable through water and scale its splash | beach luma_p50=0.4402 clip_high=0 saturation_mean=0.5291 shadow_hue_deg=135.7 frame_ms=2.638 draw_calls=90 reef depth_span=0.2624 foam_contrast=0.2202, slime ring=4.23 to 8.46 mm | continue (baseline whole-frame targets fail) |
| 2026-12-10 | slime_splash_review | dd26cbb | short entry foam and spray | beach luma_p50=0.4402 clip_high=0 saturation_mean=0.5291 shadow_hue_deg=135.7 frame_ms=2.88 draw_calls=90 reef depth_span=0.2624 foam_contrast=0.2202, visible impact drops 17 at 100 ms and 0 at 600 ms | continue (baseline whole-frame targets fail) |
| 2026-12-10 | seabed_caustics_review | cd6530a | moving light on submerged sand and rock | beach luma_p50=0.4312 clip_high=0 saturation_mean=0.5304 shadow_hue_deg=139.1 frame_ms=2.774 draw_calls=90, reef depth_span=0.2487 foam_contrast=0.2202 | continue (baseline whole-frame targets fail) |
| 2026-12-10 | seabed_caustics_rain_review | cd6530a | dimmer caustic bands with softer edges in rain | reef luma_p50=0.4465 clip_high=0 saturation_mean=0.3778 shadow_hue_deg=189.8 water_depth_span=0.2254 foam_contrast=0.1986 frame_ms=2.356 draw_calls=43, caustic luma gain p99=0.0115 vs 0.0454 in sunset | continue (baseline whole-frame targets fail) |
| 2026-12-10 | caustic_flow_review | cd6530a | soft light pools and broken submerged caustic detail | reef depth_span=0.2621 foam_contrast=0.2202 frame_ms=1.957, dry sand mean absolute luma delta=0 | continue (baseline whole-frame targets fail) |
| 2026-12-10 | caustic_flow_rain_review | cd6530a | softened pools and fainter caustic detail in rain | reef depth_span=0.2250 foam_contrast=0.1986 frame_ms=2.366, seabed caustic luma gain p99=0.0078 vs 0.0370 in sunset | continue (baseline whole-frame targets fail) |
| 2026-12-10 | directional_impact_final | cd6530a + working tree | slime entry, paired vertical and oblique drops | 50 ms depression 10.7 mm, 100 ms oblique crown 18.6/5.7 cm front/rear, 167 ms 5 large + 18 small drops, 550 ms crests 6.0/3.6 mm | continue (visual review rejected the wave appearance) |
| 2026-12-10 | entry_mesh_wave_trial | fd90369 | one directional wave displaces the water mesh | at 50 ms depression 32.4 mm, at 267 ms oblique crest front/rear reach 1.00/0.69 m and height 48.2/22.4 mm before depth damping | continue (visual review rejected the single crest) |
| 2026-12-10 | caustic_light_review | cd6530a | slightly brighter shallow pools and local network | reef depth_span=0.2688 foam_contrast=0.2202, sampled sand and rock luma gain p99=0.0118 and 0.0112, dry sand mean absolute luma delta=0 | continue (baseline whole-frame targets fail) |
| 2026-12-10 | slime_waterline_review | 659ef09 + working tree | visible water response at lower-skin entry and exit | at 50 ms entry dip 27.1 mm and exit lift 28.6 mm before depth damping, crown heights 20.8 / 18.1 cm at 100 ms, 22 / 19 droplets at 167 ms, 0 / 0 at 600 ms | pending |
| 2026-12-10 | slime_blue_check | 659ef09 + working tree | blue protagonist in the playable island and water probe | blue body and face readable at the waterline, 50 ms entry dip 27.1 mm and exit lift 28.6 mm, 22 / 19 droplets at 167 ms | pending |
