## Decisions

Group small city pieces by their three-dimensional placement cell. Keep large pieces and individual flights separate under the original body so support queries retain their groups. Preserve continuous terrain topology because cutting adjacent triangles can introduce internal edges.

Inspect new collision nodes after setup in debug builds. Measure world-space bounds, test large triangle meshes for empty spans and flag concentrations of overlapping mesh bounds. Report potential issues without mutating physics. Diagnostics are a screening tool. Validate flagged cases against gameplay and timing before changing geometry.
