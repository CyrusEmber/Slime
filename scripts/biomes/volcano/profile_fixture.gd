extends RefCounted

## One-metre survey lattice. Only tests and the draft viewer build this profile.
## The shared planner must supply the same clearances before enabling distribution.
static func generate(terrain_seed: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = ("volcano/profile/%d" % terrain_seed).hash()
	var offset := Vector2i(rng.randi_range(-250, -100), rng.randi_range(60, 300))
	var side := -1 if rng.randf() < 0.5 else 1
	var crater := Vector2i(side, -11)
	var cave := Vector2i(-side * 6, 3)
	var crack := Vector2i(side * 3, 3)
	var vents := [Vector2i(side, 5), Vector2i(-side, -1)]
	var cells := {}
	for z in range(-18, 17):
		for x in range(-14, 15):
			var key := Vector2i(x, z)
			var r := key.distance_to(crater)
			var zone := "rim" if r > 17.0 else "shelf" if r > 11.0 else "burn"
			var surface := "basalt" if r > 8.5 else "crust"
			var y := 3.0 + floorf((24.0 - r) / 1.8) * 0.16
			if r < 4.8:
				surface = "lava"
				zone = "crater"
				y = 3.35
			elif r < 6.0:
				zone = "thermal"
			elif key in vents:
				surface = "vent"
			elif key == crack:
				surface = "fissure"
			elif key.distance_to(cave) <= 2.6:
				zone = "cave"
			var roof := zone == "cave"
			var p := key + offset
			cells[p] = {
				"owner": "volcano", "zone": zone, "surface": surface,
				"position": Vector3(p.x, y, p.y), "slope": 0.16,
				"water": "none", "water_level": 0.0, "protected": false,
				"ceiling": y + 3.1 if roof else INF, "sheltered": roof,
				"clearance": 3.1 if roof else 9.0, "free_radius": 3.0,
				"passage": roof and key == cave, "heat": surface in ["vent", "lava"],
				"jet": vents.any(func(v): return key.distance_to(v) <= 1.1),
			}
	return {"profile": "volcano", "terrain_seed": terrain_seed, "cells": cells,
		"entry": offset + Vector2i(0, 12), "view": offset + Vector2i(0, -4)}
