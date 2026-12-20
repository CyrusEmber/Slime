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
| 2026-12-11 | reference_water_matched | 6971abc | translucent entry crown, outer wave with scattered foam, shorter draining exit | At 100 ms crown radius 1.63× vertical and 1.80× oblique with heights of 19.0% and 22.2% of exposed slime. At 400 ms the vertical crest reaches 1.16 m. Five exit drops at 167 ms. See three paired PNGs in `screenshots/islet/reference_water_matched/` and raw exit frames in `screenshots/islet/reference_water_exit_review/`. | pending |
| 2026-12-11 | water_sheet_review | reference_water_matched | moving waterline joins the crown root, with a later outward curl and brighter local lip highlights | At 100 ms crown radius 1.66× vertical and about 1.80× oblique, height 18.7% and 21.7% of exposed slime. At 167 ms exit sheet height is 1.7 cm with five airborne drops. See matched pairs in `screenshots/islet/water_sheet_review/`. | continue (review found that the crown still fell short of the reference) |
| 2026-12-11 | reference_crown_trial | water_sheet_review | later crown with a continuous wall, tall irregular tips and depth-aware refraction | At 167 ms the vertical and oblique crowns reach 1.68× and 1.79× body radii. Continuous wall height is about 22% of exposed height, and the tallest tips reach 26.0 and 29.7 cm. See the three-column reference strip and separate oblique and exit sheets in `screenshots/islet/reference_crown_trial/`. | pending |
| 2026-12-11 | splash_foot_review | reference_crown_trial | rolled foot, lip necks with beads and broken near-body wash | At 167 ms the foot spreads 7.1 cm beyond the middle of the wall, with five attached beads and 12 small drops within 15 cm of the rim. At 267 ms vertical short crests reach 0.50 and 0.69 m inside the 0.97 m outer crest. See the reference, before and after sheets in `screenshots/islet/splash_foot_review/`. | pending |
| 2026-12-11 | splash_layers_trial13 | 6971abc + working tree | longer lip filaments with pooled bead chains, staged pinch and satellite breaks, wider return wash with churn droplets | At 100 ms 11 pooled beads per crown; at 167 ms 6 attached and 6 released strands, 0.19 m filament reach, 36 drops (10 large/26 small), crown wall 21.7% and foot spread 7.1 cm. At 267 ms 22 near-body droplets and wash foam on 31%/33% of sampled angles. See `splash_layers_review` for the three-column sheets and self-review. | pending |
| 2026-12-11 | reference_pass_01–05 | user_splash_update_01 | submerged crown foot, curved folds, bead detachment, broken return foam, faster opening | Pass 5 reaches 1.52× vertical and 1.56× oblique slime radius at 100 ms. At 167 ms the foot extends 11.1 cm past the middle of the wall, and the wall reaches about 22% of exposed body height. At 267 ms both directions show 61 drops, with 15 near the body. See `screenshots/islet/reference_five_review/` for all five rounds. The front crown and outer crest are still less distinct than in the reference. | pending |
| 2026-12-11 | likeness_01–10 | likeness_base (reference pass 5) | fuller front roll, smaller tips between lobes, closer drop clusters and a readable outer wave | At 150 ms the crown reaches 1.71× and 1.77× slime radius with wall height 46% and 40% of exposed height. At 167 ms 24 small drops are within 15 cm of the lip in both views. `screenshots/islet/likeness_review/` has ten comparison pairs, a review of each round and a stage-matched overview. The side sheets and caustics in the reference remain stronger. | pending (round 10) |
| 2026-12-11 | likeness_11c | likeness_10 | tapering sheets, sector-timed bead release and local rim recoil | At 167 ms vertical/oblique peak heights are 0.80/0.90 body radii and both median valleys are 0.07. Six beads remain attached in each view. The oblique reach is 1.92 radii. [Comparisons and replay](../../screenshots/islet/likeness_11c_review/self_review.md). | pending |
| 2026-12-11 | swell14_stills | 6971abc | | beach luma_p50=0.4305 clip_high=0 saturation_mean=0.5305 shadow_hue_deg=139.4 frame_ms=2.816 draw_calls=90 | pending |
| 2026-12-11 | lake16_stills | 6971abc |  | beach luma_p50=0.4296 clip_high=0 saturation_mean=0.5296 shadow_hue_deg=145 frame_ms=3.258 draw_calls=90 | keep |
| 2026-12-11 | crest17_c | swell14_steering | Leading ramp, torn upper sheet and lateral tongue, wake ridges, ambient lake slopes | Push crest 18.8 → 55.8 mm at 0.50 s. [Push still](2026-12-11-crest17_c/forward.png), [stop and turn](2026-12-11-crest17_c/stop_turn.mp4), [entry against likeness_10](2026-12-11-crest17_c/entry/peak.png). | provisionally accepted with an angular sheet edge and smoother wake than the reference |
| 2026-12-12 | water_gel_review | bf8887b | Blender light pattern and wet gel rim | hero luma_p50=0.4751 clip_high=0 saturation_mean=0.5113 shadow_hue_deg=130.1 frame_ms=2.378 draw_calls=74 | accepted 2026-12-15 |
| 2026-12-12 | bow_flow_review | bf8887b | Leading lip travel in 150 ms from −23 to +42 px. [Steering review](../../openspec/changes/archive/2026-12-16-refine-directional-wake/tasks.md) | hero luma_p50=0.4751 clip_high=0 saturation_mean=0.5113 shadow_hue_deg=130.1 frame_ms=1.872 draw_calls=74 | pending |
| 2026-12-12 | west12 | bf8887b | | hero luma_p50=0.4752 clip_high=0 saturation_mean=0.5115 shadow_hue_deg=130 frame_ms=1.494 draw_calls=76 | pending |
| 2026-12-12 | west_terrace12 | bf8887b | | hero luma_p50=0.4752 clip_high=0 saturation_mean=0.5115 shadow_hue_deg=129.6 frame_ms=2.196 draw_calls=76 | pending |
| 2026-12-12 | west_cycle12 | bf8887b | | hero luma_p50=0.4752 clip_high=0 saturation_mean=0.5115 shadow_hue_deg=129.6 frame_ms=1.404 draw_calls=76 | pending |
| 2026-12-12 | hybrid_review | bf8887b | | hero luma_p50=0.4752 clip_high=0 saturation_mean=0.5115 shadow_hue_deg=129.6 frame_ms=1.48 draw_calls=76 | pending |
| 2026-12-12 | hybrid_motion | bf8887b | | hero luma_p50=0.4752 clip_high=0 saturation_mean=0.5115 shadow_hue_deg=129.6 frame_ms=1.462 draw_calls=76 | pending |
| 2026-12-12 | surge_review | bf8887b | | hero luma_p50=0.467 clip_high=0 saturation_mean=0.511 shadow_hue_deg=124.3 frame_ms=2.176 draw_calls=76 | pending |
| 2026-12-12 | film_review | bf8887b | | hero luma_p50=0.467 clip_high=0 saturation_mean=0.511 shadow_hue_deg=124.3 frame_ms=2.173 draw_calls=76 | pending |
| 2026-12-12 | wash_review | bf8887b | | hero luma_p50=0.467 clip_high=0 saturation_mean=0.511 shadow_hue_deg=124.3 frame_ms=1.459 draw_calls=76 | pending |
| 2026-12-12 | tide_review | bf8887b | | hero luma_p50=0.467 clip_high=0 saturation_mean=0.511 shadow_hue_deg=124.3 frame_ms=2.086 draw_calls=76 | pending |
| 2026-12-12 | twist_review | bf8887b | | hero luma_p50=0.467 clip_high=0 saturation_mean=0.511 shadow_hue_deg=124.3 frame_ms=3.304 draw_calls=76 | pending |
| 2026-12-12 | spin_review | bf8887b | | hero luma_p50=0.467 clip_high=0 saturation_mean=0.511 shadow_hue_deg=124.3 frame_ms=1.429 draw_calls=76 | pending |
| 2026-12-12 | beach_parts_01 | bf8887b | | hero luma_p50=0.4635 clip_high=0 saturation_mean=0.5182 shadow_hue_deg=114.9 frame_ms=7.09 draw_calls=74 | pending |
| 2026-12-12 | beach_parts_02 | bf8887b | | hero luma_p50=0.457 clip_high=0 saturation_mean=0.5192 shadow_hue_deg=116.1 frame_ms=1.564 draw_calls=74 | pending |
| 2026-12-12 | roll_base | f6feb4f | | hero luma_p50=0.457 clip_high=0 saturation_mean=0.5192 shadow_hue_deg=116.1 frame_ms=1.512 draw_calls=74 | pending |
| 2026-12-12 | beach_parts_03 | f6feb4f | | hero luma_p50=0.4562 clip_high=0 saturation_mean=0.5192 shadow_hue_deg=114.3 frame_ms=1.519 draw_calls=74 | pending |
| 2026-12-12 | beach_parts_04 | f6feb4f | | hero luma_p50=0.4512 clip_high=0 saturation_mean=0.5194 shadow_hue_deg=104.8 frame_ms=1.546 draw_calls=74 | pending |
| 2026-12-12 | roll_review | f6feb4f | | hero luma_p50=0.4512 clip_high=0 saturation_mean=0.5194 shadow_hue_deg=104.8 frame_ms=1.468 draw_calls=74 | pending |
| 2026-12-12 | rock_core_01 | f6feb4f | | hero luma_p50=0.4505 clip_high=0 saturation_mean=0.5203 shadow_hue_deg=98.01 frame_ms=1.863 draw_calls=74 | pending |
| 2026-12-12 | rock_core_02 | f6feb4f | | hero luma_p50=0.4497 clip_high=0 saturation_mean=0.521 shadow_hue_deg=102.4 frame_ms=1.787 draw_calls=74 | pending |
| 2026-12-12 | rock_core_03 | f6feb4f | | hero luma_p50=0.4512 clip_high=0 saturation_mean=0.5206 shadow_hue_deg=96.77 frame_ms=1.958 draw_calls=74 | pending |
| 2026-12-12 | rock_core_04 | f6feb4f | | hero luma_p50=0.4512 clip_high=0 saturation_mean=0.5207 shadow_hue_deg=96.5 frame_ms=1.485 draw_calls=74 | pending |
| 2026-12-12 | rock_core_05 | f6feb4f | | hero luma_p50=0.4511 clip_high=0 saturation_mean=0.5207 shadow_hue_deg=96.69 frame_ms=1.469 draw_calls=74 | pending |
| 2026-12-12 | coast_form_01 | f6feb4f | | hero luma_p50=0.4502 clip_high=2.17e-06 saturation_mean=0.5203 shadow_hue_deg=92.16 frame_ms=1.458 draw_calls=74 | pending |
| 2026-12-12 | coast_form_02 | f6feb4f | | hero luma_p50=0.4504 clip_high=2.17e-06 saturation_mean=0.5204 shadow_hue_deg=97.68 frame_ms=1.477 draw_calls=74 | pending |
| 2026-12-12 | coast_form_03 | f6feb4f | | hero luma_p50=0.4502 clip_high=2.17e-06 saturation_mean=0.5207 shadow_hue_deg=102 frame_ms=1.77 draw_calls=74 | pending |
| 2026-12-12 | coast_form_04 | f6feb4f | | hero luma_p50=0.4476 clip_high=2.17e-06 saturation_mean=0.5252 shadow_hue_deg=98.31 frame_ms=1.505 draw_calls=74 | pending |
| 2026-12-12 | coast_form_05 | f6feb4f | | hero luma_p50=0.4459 clip_high=2.17e-06 saturation_mean=0.5232 shadow_hue_deg=95.71 frame_ms=1.483 draw_calls=74 | pending |
| 2026-12-12 | coast_form_06 | f6feb4f | | hero luma_p50=0.4476 clip_high=2.17e-06 saturation_mean=0.5241 shadow_hue_deg=96.78 frame_ms=1.5 draw_calls=74 | pending |
| 2026-12-12 | coast_form_07 | f6feb4f | | hero luma_p50=0.4458 clip_high=2.17e-06 saturation_mean=0.524 shadow_hue_deg=95.33 frame_ms=1.476 draw_calls=74 | pending |
| 2026-12-12 | coast_form_08 | f6feb4f | | hero luma_p50=0.4454 clip_high=2.17e-06 saturation_mean=0.524 shadow_hue_deg=94.02 frame_ms=1.477 draw_calls=74 | pending |
| 2026-12-12 | coast_form_09 | f6feb4f | | hero luma_p50=0.4436 clip_high=2.17e-06 saturation_mean=0.5244 shadow_hue_deg=89.47 frame_ms=1.485 draw_calls=74 | pending |
| 2026-12-12 | coast_form_10 | f6feb4f | | hero luma_p50=0.4447 clip_high=4.34e-06 saturation_mean=0.5243 shadow_hue_deg=93.82 frame_ms=1.491 draw_calls=74 | pending |
| 2026-12-12 | coast_form_11 | f6feb4f | | hero luma_p50=0.4447 clip_high=4.34e-06 saturation_mean=0.5244 shadow_hue_deg=93.38 frame_ms=1.496 draw_calls=74 | pending |
| 2026-12-12 | coast_form_12 | f6feb4f | | hero luma_p50=0.4439 clip_high=5.425e-06 saturation_mean=0.5248 shadow_hue_deg=94.4 frame_ms=1.518 draw_calls=74 | pending |
| 2026-12-12 | grain_pass_01 | f6feb4f | | hero luma_p50=0.4439 clip_high=5.425e-06 saturation_mean=0.5247 shadow_hue_deg=93.47 frame_ms=1.52 draw_calls=74 | pending |
| 2026-12-12 | grain_pass_02 | f6feb4f | | hero luma_p50=0.4434 clip_high=0 saturation_mean=0.5251 shadow_hue_deg=87.81 frame_ms=1.598 draw_calls=74 | pending |
| 2026-12-12 | grain_pass_03 | f6feb4f | | hero luma_p50=0.4436 clip_high=0 saturation_mean=0.525 shadow_hue_deg=90.5 frame_ms=1.539 draw_calls=74 | pending |
| 2026-12-12 | grain_pass_04 | f6feb4f | | hero luma_p50=0.4436 clip_high=0 saturation_mean=0.525 shadow_hue_deg=90.35 frame_ms=1.591 draw_calls=74 | pending |
| 2026-12-12 | coast_island_01 | f6feb4f | Fixed mesh reduction withdrawn | hero luma_p50=0.4427 clip_high=3.255e-06 saturation_mean=0.5355 shadow_hue_deg=92.75 frame_ms=1.786 draw_calls=78 | superseded |
| 2026-12-12 | coast_island_full | f6feb4f | Repeated after dependency became available | hero luma_p50=0.4424 clip_high=3.255e-06 saturation_mean=0.5356 shadow_hue_deg=91.05 frame_ms=1.855 draw_calls=78 | superseded |
| 2026-12-12 | coast_island_restored | f6feb4f | Full PCG meshes and [LOD study](../design/iterations/2026-12-12-pcg-lod.md) | hero luma_p50=0.4424 clip_high=3.255e-06 saturation_mean=0.5356 shadow_hue_deg=91.05 frame_ms=4.201 draw_calls=78 | pending |
| 2026-12-13 | prop_lod_regions_01 | f6feb4f | Three mesh levels per region and part | hero luma_p50=0.4427 clip_high=5.425e-06 saturation_mean=0.5356 shadow_hue_deg=90.67 frame_ms=12.1 draw_calls=78 | pending |
| 2026-12-13 | prop_lod_visibility_02 | f6feb4f | Cull placements with shadow and mirror bounds | hero luma_p50=0.4427 clip_high=5.425e-06 saturation_mean=0.5356 shadow_hue_deg=90.67 frame_ms=1.897 draw_calls=64 | pending |
| 2026-12-13 | prop_tight_depth_01 | f6feb4f | Camera depth and compact rock buffers | hero luma_p50=0.4427 clip_high=5.425e-06 saturation_mean=0.5355 shadow_hue_deg=90.71 frame_ms=2.548 draw_calls=64 | pending |
| 2026-12-13 | prop_tight_shelves_02 | f6feb4f | Separate seabed shelves and debris | hero luma_p50=0.4427 clip_high=5.425e-06 saturation_mean=0.5355 shadow_hue_deg=90.71 frame_ms=11.13 draw_calls=68 | pending |
| 2026-12-13 | prop_tight_dry_grass_03 | f6feb4f | Batch dry tufts across meadow and shore | hero luma_p50=0.4427 clip_high=5.425e-06 saturation_mean=0.5355 shadow_hue_deg=90.71 frame_ms=8.302 draw_calls=64 | pending |
| 2026-12-13 | opt1_b | f6feb4f | | hero luma_p50=0.4425 clip_high=5.425e-06 saturation_mean=0.5338 shadow_hue_deg=90.43 frame_ms=1.461 draw_calls=64 | pending |
| 2026-12-13 | opt2_b | f6feb4f | | hero luma_p50=0.4423 clip_high=5.425e-06 saturation_mean=0.5338 shadow_hue_deg=90.43 frame_ms=7.114 draw_calls=64 | pending |
| 2026-12-13 | opt3_d | f6feb4f | | hero luma_p50=0.4422 clip_high=5.425e-06 saturation_mean=0.5338 shadow_hue_deg=90.49 frame_ms=5.054 draw_calls=64 | pending |
| 2026-12-13 | opt4_c | f6feb4f | | hero luma_p50=0.4378 clip_high=5.425e-06 saturation_mean=0.5357 shadow_hue_deg=94.07 frame_ms=5.079 draw_calls=64 | pending |
| 2026-12-13 | opt4_d | f6feb4f | | hero luma_p50=0.4422 clip_high=5.425e-06 saturation_mean=0.5339 shadow_hue_deg=90.64 frame_ms=5.074 draw_calls=64 | pending |
| 2026-12-13 | opt5_e | f6feb4f | | hero luma_p50=0.4415 clip_high=5.425e-06 saturation_mean=0.5345 shadow_hue_deg=99.91 frame_ms=1.539 draw_calls=64 | pending |
| 2026-12-13 | opt6_b | f6feb4f | | hero luma_p50=0.446 clip_high=5.425e-06 saturation_mean=0.5345 shadow_hue_deg=97.51 frame_ms=4.132 draw_calls=64 | pending |
| 2026-12-13 | opt6_c | f6feb4f | | hero luma_p50=0.446 clip_high=5.425e-06 saturation_mean=0.5345 shadow_hue_deg=97.51 frame_ms=4.15 draw_calls=64 | pending |
| 2026-12-13 | opt7_a | f6feb4f | | hero luma_p50=0.3566 clip_high=5.425e-06 saturation_mean=0.3744 shadow_hue_deg=148 frame_ms=3.934 draw_calls=64 | pending |
| 2026-12-13 | opt8_a | f6feb4f | | hero luma_p50=0.446 clip_high=5.425e-06 saturation_mean=0.5345 shadow_hue_deg=97.51 frame_ms=7.875 draw_calls=64 | pending |
| 2026-12-14 | [Parametric water trial](../../openspec/changes/archive/2026-12-15-add-parametric-water/trial.md) | c4a95e5 + working tree | Native FFT, contact, shoreline trial | hero luma_p50=0.4441 draw_calls=64 reef foam_contrast=0.2132 | historical |
| 2026-12-14 | [Native water comparison](../../openspec/changes/archive/2026-12-15-add-parametric-water/trial.md#native-water-comparison) | c4a95e5 + working tree | Matched ocean and swim | hero luma_p50=0.4437 draw_calls=64 reef foam_contrast=0.2132 | historical |
| 2026-12-17 | oilgel_review34 | 45446be | | hero luma_p50=0.5695 clip_high=0 saturation_mean=0.4712 shadow_hue_deg=68.35 frame_ms=5.156 draw_calls=64 | pending |
| 2026-12-19 | grass_1219_2311_patches | 1d84dbd | Narrow land grass blades and cluster shoots in patches | hero luma_p50=0.5681 clip_high=0 saturation_mean=0.4722 shadow_hue_deg=67.73 frame_ms=3.019 draw_calls=63 | pending |
| 2026-12-19 | coast_1219_2332_places | 1d84dbd | Coastal palm groves, rock ledges and shell beds | hero luma_p50=0.5624 clip_high=0 saturation_mean=0.4733 shadow_hue_deg=66.43 frame_ms=2.736 draw_calls=53 | pending |
| 2026-12-20 | inland_1220_0014_groves | 1d84dbd | Lakeside reeds, shrubs, fallen wood and fungi | hero luma_p50=0.5622 clip_high=0 saturation_mean=0.4732 shadow_hue_deg=66.23 frame_ms=3.029 draw_calls=54 | pending |
| 2026-12-20 | weather_sunset_0117 | 1d84dbd | | hero luma_p50=0.5621 clip_high=0 saturation_mean=0.4731 shadow_hue_deg=66.25 frame_ms=3.055 draw_calls=54 | pending |
| 2026-12-20 | weather_wet_0117 | 1d84dbd | | hero luma_p50=0.5121 clip_high=0.000332 saturation_mean=0.4306 shadow_hue_deg=39.48 frame_ms=3.237 draw_calls=54 | pending |
| 2026-12-20 | weather_rain_0117 | 1d84dbd | | hero luma_p50=0.5397 clip_high=0.0002029 saturation_mean=0.2056 shadow_hue_deg=100.2 frame_ms=3.208 draw_calls=56 | pending |
| 2026-12-20 | weather_snow_0117 | 1d84dbd | | hero luma_p50=0.6609 clip_high=0 saturation_mean=0.1284 shadow_hue_deg=40.76 frame_ms=2.997 draw_calls=56 | pending |
| 2026-12-20 | lighting_1220_0329_ground | 5ca9ebe | | hero luma_p50=0.615 clip_high=1.085e-06 saturation_mean=0.4368 shadow_hue_deg=64.06 frame_ms=2.742 draw_calls=54 | pending |
| 2026-12-20 | lighting_1220_0329_contact | 5ca9ebe | | hero luma_p50=0.6146 clip_high=0 saturation_mean=0.4373 shadow_hue_deg=62.59 frame_ms=2.836 draw_calls=54 | pending |
| 2026-12-20 | lighting_1220_0329_grade | 5ca9ebe | | hero luma_p50=0.6179 clip_high=0 saturation_mean=0.4404 shadow_hue_deg=62.66 frame_ms=2.845 draw_calls=54 | pending |
| 2026-12-20 | lighting_1220_0329_fill | 5ca9ebe | | hero luma_p50=0.5971 clip_high=0 saturation_mean=0.3289 shadow_hue_deg=206.2 frame_ms=3.174 draw_calls=54 | pending |
| 2026-12-20 | lighting_1220_0329_shadow | b20eab0 | | hero luma_p50=0.6005 clip_high=0 saturation_mean=0.3292 shadow_hue_deg=205.9 frame_ms=3.175 draw_calls=54 | pending |
| 2026-12-20 | lighting_1220_0329_balance | b20eab0 | | hero luma_p50=0.5886 clip_high=0 saturation_mean=0.3449 shadow_hue_deg=213.2 frame_ms=3.272 draw_calls=54 | pending |
| 2026-12-20 | lighting_1220_0329_final | b20eab0 | | hero luma_p50=0.596 clip_high=0 saturation_mean=0.3448 shadow_hue_deg=210.7 frame_ms=3.143 draw_calls=54 | pending |
| 2026-12-20 | lean_light_1220_0446_sand | a9aa59d | | hero luma_p50=0.5988 clip_high=0 saturation_mean=0.3401 shadow_hue_deg=187.7 frame_ms=7.928 draw_calls=54 | pending |
| 2026-12-20 | lean_light_1220_0446_final | a9aa59d | | hero luma_p50=0.5991 clip_high=0 saturation_mean=0.3395 shadow_hue_deg=204.7 frame_ms=3.257 draw_calls=54 | pending |

## Phase 1 character reviews

| Date | Character | Review |
|---|---|---|
| 2026-12-11 | Pure rock slime | Blender rebuild with 17 verified cut faces. [Reference comparison](2026-12-11-pure-rock-slime/reference_comparison.jpg), [Godot replay](2026-12-11-pure-rock-slime/godot_rolling.gif), [iteration record](../design/iterations/2026-12-11-pure-rock-slime.md). |
