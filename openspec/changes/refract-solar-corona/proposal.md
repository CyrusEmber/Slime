## Why
The corona stays on the direct viewing ray while the water refracts the sun mesh. A separate air capture also clips bright filaments.
## What Changes
- Composite the celestial glow and strands once into the scene HDR buffer before the water copy.
- Preserve occlusion and the reflective gel pass.
## Impact
Custom Forward+, celestial materials, water and lighting regressions.
