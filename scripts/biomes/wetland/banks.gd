extends RefCounted

## Read-only adapter until the shared survey supplies channel provenance.
const Field := preload("res://scripts/pcg/valley_field.gd")
const STEP := 0.5
const TIDE_Z := 310.0

var _plan: RefCounted
var _field: Field
var _excluded: Callable


func collect(plan: RefCounted, excluded := Callable()) -> Array:
	_plan = plan
	_field = plan.valley.field
	_excluded = excluded
	var samples := []
	for z in range(int(Field.SOURCE_Z), int(TIDE_Z), 3):
		var center := Vector2(_field.channel_x(z), z)
		var tangent := Vector2(_field.channel_x(z + 1) - _field.channel_x(z - 1), 2)
		var bend := absf(_field.channel_x(z + 4) + _field.channel_x(z - 4) - center.x * 2.0)
		_banks(samples, center, tangent.normalized(), "main", bend / 8.0)
	for x in range(int(Field.WEST_HEAD), int(Field.EAST_HEAD), 3):
		var i := roundi((x - Field.ORIGIN.x) / Field.PITCH)
		for west in [true, false]:
			var creek := _field.west if west else _field.east
			if (x > _field.channel_x(creek[i])) == west:
				continue
			var tangent := Vector2(1, creek[i + 1] - creek[i - 1]).normalized()
			var bend := absf(creek[i + 8] + creek[i - 8] - creek[i] * 2.0)
			_banks(samples, Vector2(x, creek[i]), tangent if west else -tangent, "tributary", bend / 8.0)
	return samples


func _blocked(p: Vector2) -> String:
	if p.y >= TIDE_Z or _field.ocean_margin(p) < 9.0:
		return "tidal"
	var wave := _field._coast_uplift.get_noise_2d(p.x, p.y)
	var grain := _field._coast_detail.get_noise_2d(p.x, p.y)
	if _field._lake_banks(p, wave, grain) <= 0.0:
		return "lake"
	if _plan.masked(p) or (_excluded.is_valid() and _excluded.call(p)):
		return "reserved"
	return ""


func _banks(samples: Array, center: Vector2, flow: Vector2, source: String, bend: float) -> void:
	for sign_x: int in [-1, 1]:
		var outwards := flow.orthogonal() * sign_x
		var land := center
		for step in 20:
			if _field.height(land) > _field.water_level:
				break
			land += outwards * STEP
		var bank := land + outwards * 0.5
		var swim := land - outwards * 1.5
		var tree := land + outwards * 3.5
		var lane := swim + flow * 2.0
		var route := PackedVector2Array([bank, land, swim, lane])
		var reason := _route_reason(route)
		var height := _field.height(bank) - _field.water_level
		var clearance := _blocked(tree)
		if not reason.is_empty() and reason in ["lake", "tidal", "no_exit"]:
			clearance = reason
		for i in 8:
			if not clearance.is_empty():
				break
			clearance = _blocked(tree + Vector2.from_angle(i * TAU / 8) * 1.25)
		if clearance.is_empty() and (_field.grade(tree) > 0.21 or _field.height(tree) <= _field.water_level):
			clearance = "slope"
		var patch := land - outwards * 0.5 - flow * 1.5
		samples.append({
			"source": source, "bank": bank, "tree": tree, "route": route,
			"ground": _field.height(bank), "tree_y": _field.height(tree),
			"water": _field.water_level, "bend": bend, "mud": height,
			"firm": _field.height(tree) - _field.water_level,
			"depth": _field.water_level - _field.height(swim),
			"home_reason": reason, "tree_reason": clearance,
			"patch": patch, "patch_y": _field.height(patch), "patch_reason": _patch_reason(patch),
			"pile_reason": _route_reason(PackedVector2Array([bank, land, land - outwards, swim])),
			"headroom": INF, "bough_reason": _branch_reason(tree, outwards),
		})


func _branch_reason(tree: Vector2, outward: Vector2) -> String:
	for i in range(1, 10):
		var p := tree - outward * i * STEP
		for shift in [-1, 0, 1]:
			var reason := _blocked(p + outward.orthogonal() * shift)
			if reason:
				return reason
	return ""


func _patch_reason(p: Vector2) -> String:
	for i in 8:
		var reason := _blocked(p + Vector2.from_angle(i * TAU / 8) * 0.48)
		if reason:
			return reason
	return _blocked(p)


func _route_reason(route: PackedVector2Array) -> String:
	var previous := _field.height(route[0])
	if previous <= _field.water_level:
		return "no_exit"
	for i in range(1, route.size()):
		var a := route[i - 1]
		var b := route[i]
		var steps := ceili(a.distance_to(b) / STEP)
		for j in range(steps + 1):
			var p := a.lerp(b, float(j) / steps)
			for offset in [Vector2.ZERO, Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
				var reason := _blocked(p + offset * 0.55)
				if not reason.is_empty():
					return reason
			var y := _field.height(p)
			if i == 3 and y > _field.water_level - 0.28:
				return "lane"
			if previous > _field.water_level - 0.2 and absf(y - previous) > 0.32:
				return "steep_lip"
			previous = y
	return ""
