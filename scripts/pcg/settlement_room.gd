extends "res://scripts/pcg/ember/commoners_plan.gd"

## Front at +Z. The village, work buildings and palace use the same support,
## overlap and accessory rules as the capital, with different reserved routes.
const PANTRY_GAP := Vector2(2.24, 0.62)
const CONTENTS := {
	"lodge": ["bed", "bench", "chest"],
	"longhouse": ["table", "bed", "bench", "chest"],
	"pottery": ["bench", "bed", "table"],
	"wharf": ["counter", "chest", "bench", "chest"],
	"winder": ["bench", "chest", "counter"],
	"tavern": ["counter", "table", "table", "chest"],
	"warehouse": ["chest", "bench", "chest", "counter"],
	"armoury": ["bench", "chest", "chest"],
	"manor": ["bed", "table", "counter", "chest"],
	"wing": ["table", "bed", "chest"],
}

var level := FLOOR
var _pool: Furniture
var _seed: int


func furnish(library: Furniture, seed_value: int, kind: String, size: Vector3) -> bool:
	_pool = library
	_seed = seed_value
	role = kind
	width = size.x
	height = size.y
	depth = size.z
	var half := width / 2 - 0.2
	var rear := -depth / 2 + 0.2
	var side := 1 if _seed % 2 else -1
	match role:
		"croft":
			_aisle(rear)
			# Two rows of beds flanking the aisle. The rear pair also
			# support the staggered watch's upper bunks.
			for row in 3:
				level = FLOOR + (1.18 if row == 2 else 0.0)
				for wall in [-1, 1]:
					var z := 0.93 if row == 1 else -0.93
					if not _place("bed", wall * (half - 0.56), z, PI if wall < 0 else 0.0):
						return false
			level = FLOOR
		"kitchen":
			# Supplies are frozen at 0.79 m. The resident stands at the front
			# of the worktop. Keep the whole lateral Water opening clear.
			level = 0.015
			_aisle(-0.71)
			reserved.append(AABB(Vector3(1.43, 0, -PANTRY_GAP.x / 2), Vector3(1.2, 1.9, PANTRY_GAP.x)))
			return _place("pantry_table", 0.625, -1.328, PI/2) and _place("bed", -1.73, -0.68, PI)
		"deck", "bell", "studio":
			# The two-metre deck houses have no side aisle. Turn the furniture
			# across the back and keep the centre clear up to its leading edge.
			var asset := "deck_chest"
			if role == "deck":
				# Across the street-facing rooms the rear wall fits a full bed.
				asset = "bed" if width > depth else ["chair", "deck_chest", "deck_desk"][_seed % 3]
			var width_scale := 0.58 if asset == "bed" else 1.0
			var thickness := _pool.mesh(asset, _choice(asset)).get_aabb().size.x * width_scale
			_aisle(rear + thickness + 0.08)
			if not _place(asset, 0, rear + thickness / 2 + 0.046, PI / 2, width_scale):
				return false
		"smithy", "saw_hall", "forge", "sail_loft", "drying_house":
			level = 0.0
			var asset := "counter" if role == "sail_loft" else "bench"
			_aisle(rear)
			var x := half - 0.54
			var z := 0.54 if role == "drying_house" else -0.43
			if role == "smithy":
				if not _place(asset, -1.47, -0.785, PI/2):
					return false
			elif not _place(asset, x, z, 0.0):
				return false
		"hall":
			# A cross aisle connects both wings on the same floor.
			_aisle(-1.25)
			reserved.append(AABB(Vector3(-width/2, 0, -1.25), Vector3(width, 1.8, 1.54)))
			if not _place("counter", 0, -1.687, PI/2):
				return false
			for end: int in [-1, 1]:
				_place("chair", 1.48*end, -1.714, PI/2)
		"granary", "mill", "beacon":
			_aisle(-0.54)
			var asset := "chest" if role == "granary" else "bench"
			var z := -minf(1.12, depth / 2 - 0.8)
			if not _place(asset, 0, z, PI / 2):
				return false
		_:
			_aisle(rear)
			if role == "wing":
				reserved.append(AABB(Vector3(-half, 0, -0.24), Vector3(2*half, 1.8, 1.54)))
			var list: Array = CONTENTS[role]
			for i in list.size():
				var asset: String = list[i]
				var bounds := library.mesh(asset, _choice(asset)).get_aabb().size
				var placed := false
				for trial in 4:
					var wall := side * (-1 if (i + trial / 2) % 2 else 1)
					var at_back := (i / 2 + trial) % 2 == 0
					var x := wall * (half - bounds.x / 2 - 0.084)
					var z := (rear + bounds.z / 2 + 0.11) * (1 if at_back else -1)
					if _place(asset, x, z, PI if wall < 0 else 0.0):
						placed = true
						break
					retries += 1
				if not placed and i == 0:
					return false
	if role in ["warehouse", "longhouse"]:
		# The long rear wall has three windows. Use its two piers for dry
		# storage, leaving the middle light and the full cross aisle open.
		for edge: int in [-1, 1]:
			var asset := "cupboard" if edge == side else "chest"
			var size_hint := _pool.mesh(asset, _choice(asset)).get_aabb().size
			var x := maxf(0.75 + size_hint.z / 2, width / 6)
			if x + size_hint.z / 2 < width / 3 - 0.40:
				_place(asset, edge * x, rear + size_hint.x / 2 + 0.072, PI/2)
	for parent in furniture.duplicate():
		if TOPS.has(parent.asset):
			_accessories(_pool, parent, half)
	return true


func _aisle(start: float) -> void:
	reserved.append(AABB(Vector3(-0.69, 0, start), Vector3(1.38, 1.6, depth / 2 - start + 0.9)))


func _choice(asset: String) -> int:
	return hash([_seed, asset, furniture.size()])


func _place(asset: String, x: float, z: float, yaw: float, width_scale := 1.0) -> bool:
	var choice := _choice(asset)
	var bounds := _pool.mesh(asset, choice).get_aabb()
	var center := Vector3(x, level + bounds.size.y / 2, z)
	var basis := Basis(Vector3.UP, yaw).scaled_local(Vector3(width_scale, 1, 1))
	var item := _pool.place(asset, choice, center, basis)
	item.side = 1 if x >= 0 else -1
	if not _fits(item.box, width / 2 - 0.2, item.side):
		return false
	furniture.append(item)
	return true
