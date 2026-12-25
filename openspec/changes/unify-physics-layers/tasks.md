## 1. Implementation

- [x] 1.1 Register the existing six bits and migrate gameplay and diagnostic callers.
- [x] 1.2 Document the assignments, query combinations and state changes.

## 2. Verification

- [x] 2.1 Verify project labels, serialized inputs and real query filtering.
- [x] 2.2 Run camera, cargo, AI and combat regressions and strict OpenSpec validation.

## 3. Explicit membership

- [x] 3.1 Replace the autoload and per-file imports with a constant-only global class.
- [x] 3.2 Assign world layers at creation and remove the mutable bridge filter.
- [x] 3.3 Check class discovery, reparenting, doors, generated obstacles and camera motion.

## Verification notes

A fresh headless import of a minimal project discovered PhysicsLayers. The generated play entry had World-only bodies on the causeway and transparent tunnel roof. The bridge regression checks other World bodies for camera membership without fixing their count. All 120 camera samples matched the baseline at the recorded precision.

The layer contract, camera, bridge, cargo, resources, pounce and outpost checks passed. The water combat fixture failed `rescue_water_marble` and `rinse_before_ignition`. At launch both the legacy mask and the named union missed the rinse area. The ray passed 0.31 m above its centre with a 0.21 m radius. Projectile geometry and assertion thresholds remain unchanged.
