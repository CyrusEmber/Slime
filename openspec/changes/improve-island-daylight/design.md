## Decisions

IslandWeather owns time, replay and drift. WeatherRig owns the lighting sample and exposes a linear diffuse estimate on its Sky resource to Crest. This removes the need for a stable frame or a GPU download on the island. Generic skies retain their projection path.

Separate sun and moon arcs meet at zero energy. Exposure follows a bounded function of the recorded hour. Camera-dependent adaptation would introduce a history dependency when seeking. Use a shared optical depth approximation for the sky and sun and a short-range atmospheric pass for the island. Keep the grading palette and avoid a solar disc.

Clouds and their projection share world coordinates, drift and a density field. Restrict costly scattering to a low resolution sky pass. Evaluate local indirect lighting against the existing shadow and water tests before enabling it. Keep the shadow quality controls independent.

## Verification

Use seed 421, 1280×720 and 4× MSAA. Compare the same preset shots at 06, 12, 18, 20 and 00 and a continuous time sweep. Check quick seeks, rain, weather hold, replay, midnight, contact shadows and underwater light. Preserve existing thresholds and report budget misses.

## Candidate evidence

The board entry `20261221-184400-island-daylight` pairs 18 stills and two 240-frame H.264 sweeps, with identical steering on both sides. Each video samples 04:00 onward at 12 island minutes per frame for the beach, then repeats the day for the sky. Both tracks decode at 30 fps and random seeks agree with sequential decoding at frames 45, 135 and 195. The noon beach median falls from 0.720 to 0.584. At 18:00 it changes from 0.425 to 0.428.

On the RTX 3060 Ti using Forward+, incremental sky and Balanced shadows, a 180-frame 240× sweep from 18:00 at fixed 60 Hz simulation reduced the maximum pending probe streak from 70 frames to zero. P95 frame time was 13.40 ms before and 7.74 ms after. These are short PCG shoreline measurements. The shared workspace also received unrelated edits during review.

The standard sunset round `daylight_sky_1840` meets frame, luma, shadow hue where measurable, saturation and clipping limits. Edge density and coverage targets still miss on the selected views, and the beach has 3083 quantized colours against a limit of 3000. Keep review pending.

The sky uses single scattering and a half-resolution slab with projected edge detail. The projected shadow attenuates beach material colour and water scattering. It does not cover every material or reproduce the volume integral. SSIL is limited to visible geometry. No camera-history exposure, multi-scattering LUT or temporal cloud history is required for a deterministic seek.
