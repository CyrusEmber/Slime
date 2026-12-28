# Gel refresh measurements

RTX 5070, Vulkan Forward+, 3840 × 2160, native scale, 4× MSAA, fixed 60 Hz simulation. All figures are GPU milliseconds. Fixed simulation time does not cap GPU timing at 16.67 ms.

## Player viewport before and after

The entry was play_test with weather seed 421 and the gel reflection preference on. The baseline silently switched to the basic material at water contact. Both new variants kept the screen-reading shader in every sample band. Each run included air, waterline, deep, waterline, deep and air. Each 84-frame segment reset the drop every 14 frames to hold depth. The first 24 frames and the first four frames of each drop were excluded. Each cell gives the two segment medians, each based on 44 frames.

| View | Previous | Full | Local |
| --- | --- | --- | --- |
| Air | 10.678 / 11.011 | 10.614 / 10.934 | 11.073 / 11.174 |
| Waterline | 11.413 / 11.786 | 11.375 / 12.029 | 12.110 / 11.939 |
| Deep | 10.593 / 11.433 | 10.989 / 11.583 | 10.740 / 10.943 |
| Mean of six medians | 11.152 | 11.254 | 11.330 |

Other Godot processes were active. Separate runs show substantial variation, particularly in the tail. The local run averaged +0.178 ms over the old fallback. This comparison includes the cost of retaining reflections. The paired measurement below isolates the choice of update strategy.

## Paired update comparison

Run `tools/measure_gel_pass.gd` through the hidden capture runner with `--fixed-fps 60` and `SLIME_GEL_COPY=compare`. Within one process the renderer alternates full, local, local, full. RenderingDevice timestamps group the copy, the entire refresh including MSAA resolve, and the measured viewport by actual mode. The refresh excludes the gel draw itself. Each path contributed 132 frames.

| GPU interval | Full median | Local median | Full p95 | Local p95 |
| --- | ---: | ---: | ---: | ---: |
| Colour, mips and depth copy | 0.235 | 0.026 | 0.242 | 0.029 |
| Resolve and copy | 0.443 | 0.233 | 0.458 | 0.240 |
| Viewport | 11.183 | 10.968 | 24.520 | 21.746 |

A second paired run with another 132 samples per path measured 0.442 versus 0.235 ms for resolve and copy, 0.234 versus 0.026 ms for copy alone, and 11.153 versus 10.857 ms for the viewport. Viewport p95 fell to 12.463 versus 11.671 ms in this repeat, showing why whole-frame tail estimates are sensitive to unrelated load.

Local is the default. Set `SLIME_GEL_COPY=full` for the reference. The paired refresh median decreased by 0.209 ms (47%). Outcomes depend on projected area. Full-screen MSAA resolve remains the largest part of the local refresh.

The temporary board entry **Water · GelSSR** contains matched air, crossing and submerged captures. The clips reset the drop twice to exercise three heights. Both paths passed the depth test with SSR off, on and off-axis, including a negative control that hides the mesh. The existing reflection test measured 5659 changed centre samples and zero outside. The baseline and new runs both reported seven texture RIDs at shutdown.
