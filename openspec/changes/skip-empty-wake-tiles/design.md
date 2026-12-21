## Decision

Use the existing cascade spacing as the distance scale. Keep the same resolution, clock, mesh, spectrum, foam and shading. An amplitude cutoff could erase a small ripple that later moves into view.

The simulation host reserves a GPU activity map per cascade and selects the full calculation when the layout is unsupported. The field shader publishes activity with each history update, including catch-up substeps. It tests the source grid after camera reprojection and flow advection. The coverage includes the neighbour stencil and bilinear taps. Current impulses and area inputs still execute on empty history. The composition pass always carries the next coarser wake forward. There is no per-frame CPU readback for scheduling.

## Validation

Compare with dense replay after an impulse, drift, zoom, return and a new impact. Review matched 60 Hz sweeps at the same resolution, light and seed. On each 960 × 540 capture measure the central water region excluding HUD, with mean absolute RGB error at most 1/255 and at most 1% of pixels changing by more than 4/255 in any channel. Check motion for seams. Profile sparse and dense workloads before retaining the optimization.

## Measurements

The paired sunset sweep in `screenshots/review/20261221-174615-water-wake-lod` uses seed 2485 and 42° FOV. All ten crops (x 180–789, y 162–479) measured zero mean RGB error at capture precision. The camera moves from 2.5 m horizontal distance out past 90 m and returns. The historical two-impact check still reports the same peak and footprint differences at unequal camera distances.

On an RTX 3060 Ti with Vulkan, alternating 1,000 local steps per path with one moving sphere and three queries gave 2.079 ms dense and 1.675 ms tiled median including readback. Activity costs 324 KiB. An 8192 m area input made tile checks more expensive, so sources spanning the outer cascade along both axes now use the dense path. Its median was 2.289 ms versus 2.307 ms for the dense reference. The 95th percentiles were 5.532 and 5.490 ms. Many smaller overlapping sources may still saturate the grid.
