extends RefCounted

## One metre refinement of a square of the mainland. All positions are world XZ.
const HALF := 96
const SIDE := 2 * HALF + 1
const CALDERA := Vector2i(0, 5)
const CRAG := Vector2i(-16, -5)
const ROOF := 3.6

var bounds: Rect2i
var terrain_seed: int
var samples := []
var routes := {"ascent": [], "bypass": [], "chute": []}
var volcanic := {}
var _center: Vector2i
var _sea: float
var _base: float
var _snow: bool
var _heights := PackedFloat32Array()
var _cover := PackedVector2Array()


func build(center: Vector2i, value: int, sea: float, coarse: Callable, rise: float, snow: bool) -> void:
	terrain_seed = value
	_center = center
	_sea = sea
	_snow = snow
	_base = maxf(sea + 4, coarse.call(Vector2(center))) + rise
	bounds = Rect2i(center - Vector2i.ONE * HALF, Vector2i.ONE * (SIDE - 1))
	var rock := FastNoiseLite.new()
	rock.seed = value
	rock.frequency = 0.063
	rock.fractal_octaves = 3
	_heights.resize(SIDE * SIDE)
	_cover.resize(SIDE * SIDE)
	for row in SIDE:
		for col in SIDE:
			var i := row * SIDE + col
			var p := Vector2i(col - HALF, row - HALF)
			var at := Vector2(center + p)
			var original: float = coarse.call(at)
			var radius := p.length()
			if radius >= HALF - 2:
				_heights[i] = original
				continue
			var noise := rock.get_noise_2dv(at)
			var rim := smoothstep(29, 48, radius)
			var distance := radius + rim * noise * 8.0
			var weight := 1.0 - smoothstep(32, HALF - 7, distance)
			var h := _alpine(p, noise, i) if snow else _cone(p, noise, i)
			_heights[i] = lerpf(original, _base + h, weight)
			_cover[i].x = (1.0 if snow else -1.0) * (1.0 - smoothstep(34, 64, distance))
	_approach()
	if snow:
		_snow_survey()
	else:
		_lava_survey()


## Grade the approach from the original north edge, with shoulders blended
## into the slope. Keep both the shared edge and the first terrace fixed.
func _approach() -> void:
	var start := _heights[HALF]
	for z in range(-HALF + 1, -28):
		var t := float(z + HALF) / (HALF - 29)
		for x in range(-10, 11):
			var i := _index(Vector2i(x, z))
			var foot := lerpf(_heights[HALF + x], start, smoothstep(0, 0.15, t))
			var ramp := lerpf(foot, _base, t)
			_heights[i] = lerpf(ramp, _heights[i], smoothstep(3, 11, absi(x)))


func _alpine(p: Vector2i, noise: float, i: int) -> float:
	# Three benches either side of a continuous fall line. The pass widens
	# into two broken ridges, leaving the middle clear for the descent.
	var drift := smoothstep(7, 15, absi(p.x)) * (5.5 * sin(p.x * 0.34 + noise) + 4 * noise)
	var t := clampf(p.y + 20 + drift, 0, 30)
	var steps := floorf(t / 10) * 2.6 + clampf(fmod(t, 10) - 2, 0, 6) * (2.6 / 6)
	var h := lerpf(t * 0.26, steps, smoothstep(2, 6, absi(p.x)))
	var flank := smoothstep(22, 43, absi(p.x) + 7 * noise)
	var ridge := maxf(flank, smoothstep(15, 39, p.y + 6 * noise))
	h += ridge * (13 + 14 * noise + 6 * cos(p.x * 0.17)) + flank * 4 * sin(p.y * 0.21)
	if (ridge > 0.2 and noise < -0.08) or (p.y > 8 and p.x < -11):
		_cover[i].y = -1.0
	elif t > 27 and p.x > 11 and ridge < 0.45:
		_cover[i].y = 1.0
	return h


func _cone(p: Vector2i, noise: float, i: int) -> float:
	var d := p.distance_to(CALDERA) + noise * 1.3
	var h := clampf((p.y + 24) * 0.14, 0, 2.1)
	var crown := smoothstep(-5, 11, p.y) * (1.0 - smoothstep(13, 31, d))
	h += crown * (8 + 6 * noise) + smoothstep(22, 40, d) * (4 + 7 * noise) * smoothstep(4, 16, absi(p.x))
	# The west buttress supports a cantilever above a cool passage.
	var wall := smoothstep(3, 5, CRAG.x - p.x) * (1 - smoothstep(5, 9, CRAG.x - p.x))
	h += wall * (1 - smoothstep(3, 6, absi(p.y - CRAG.y))) * (5.2 + noise)
	if d < 8:
		_cover[i].y = 1.0
		return 1.96
	h = lerpf(2.03, h, smoothstep(8, 10, d))
	# Cooling joints run across the shelf. Steam escapes at their outer tips.
	var joint := absi(p.x) == 10 + roundi(1.7 * sin(p.y * 0.56 + signi(p.x)) + noise) \
			and p.y >= -18 and p.y <= -11
	if joint:
		_cover[i].y = 0.7 if p.y == -18 else -1.0
		h -= 0.055
	return h


func _index(p: Vector2i) -> int:
	return (p.y + HALF) * SIDE + p.x + HALF


func height(at: Vector2, _radius := 0.0) -> float:
	var local := at - Vector2(bounds.position)
	if local.x < 0 or local.y < 0 or local.x > SIDE - 1 or local.y > SIDE - 1:
		return -INF
	var cell := Vector2i(local).min(Vector2i.ONE * (SIDE - 2))
	var i := cell.y * SIDE + cell.x
	var f := local - Vector2(cell)
	if f.x + f.y <= 1:
		return _heights[i] + f.x * (_heights[i + 1] - _heights[i]) + f.y * (_heights[i + SIDE] - _heights[i])
	var corner := _heights[i + SIDE + 1]
	return corner + (1 - f.x) * (_heights[i + SIDE] - corner) + (1 - f.y) * (_heights[i + 1] - corner)


func _grade(i: int) -> float:
	var grade := 0.0
	for step: int in [-1, 1, -SIDE, SIDE]:
		grade = maxf(grade, absf(_heights[i + step] - _heights[i]))
	return grade


func _surface(i: int) -> String:
	if _snow:
		return "ice" if _cover[i].y > 0 else ("rock" if _cover[i].y < 0 else "snow")
	if _cover[i].y > 0:
		return "lava" if _cover[i].y == 1.0 else "vent"
	return "fissure" if _cover[i].y < 0 else "basalt"


func query(point: Vector3, _actor: Node3D) -> Dictionary:
	var at := Vector2i(roundi(point.x), roundi(point.z))
	if not bounds.has_point(at):
		return {"supported": false}
	var i := _index(at - _center)
	return {"supported": _cover[i].x > 0.5 and _heights[i] > _sea, "surface": _surface(i)}


func _snow_sample(x: int, z: int) -> Dictionary:
	var p := Vector2i(x, z)
	var i := _index(p)
	var at := _center + p
	var grade := _grade(i)
	var y := _heights[i]
	var band := "edge" if y < _base + 1 else ("bench" if y < _base + 4 else "windward")
	return {"at": Vector3(at.x, y, at.y), "profile": "alpine", "owner": "snow", "cold": true,
			"persistent_snow": _cover[i].x > 0.9, "exposed": true, "excluded": false,
			"water": "none" if y > _sea else "sea", "water_level": _sea, "surface": _surface(i),
			"grade": grade, "ledge": grade < 0.13, "runout": z <= -21, "band": band,
			"vegetation": clampf(1 - (y - _base) / 10, 0, 1), "radius": 3.0, "clearance": INF}


func _snow_survey() -> void:
	for x in 7:
		routes.ascent.append(_snow_sample(-x, -25))
		routes.bypass.append(_snow_sample(x, -25))
	for z in range(-24, 14):
		routes.ascent.append(_snow_sample(-6, z))
		routes.bypass.append(_snow_sample(6, z))
	for x in range(5, -1, -1):
		routes.ascent.append(_snow_sample(-x, 13))
		routes.bypass.append(_snow_sample(x, 13))
	for z in range(13, -26, -1):
		routes.chute.append(_snow_sample(0, z))
	var habitats := {"edge": "forest_edge", "bench": "sheltered_bench", "windward": "rock_line"}
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("alpine/stands/%d" % terrain_seed)
	for side: int in [-1, 1]:
		for z: int in [-24, -10, 0]:
			for x in [10, 16, 22]:
				# Follow the actual contour of the bench, including its drift.
				var band := "edge" if z < -15 else ("bench" if z < -5 else "windward")
				for attempt in 32:
					var sample := _snow_sample(side * (x + rng.randi_range(-1, 1)), z + rng.randi_range(-6, 6))
					if sample.grade > 0.13 or sample.band != band or sample.surface != "snow":
						continue
					sample.habitat = habitats[band]
					if x == 10:
						sample.habitat = "ledge" if side < 0 else ("snow_bowl" if z < -15 else "pack_range")
					samples.append(sample)
					break
	var start: Dictionary = routes.chute.front().duplicate()
	start.habitat = "roll_start"
	samples.append(start)


func _lava_survey() -> void:
	var cells := {}
	var view := Vector2i.ZERO
	for z in range(-26, 17):
		for x in range(-22, 23):
			var p := Vector2i(x, z)
			var i := _index(p)
			var at := _center + p
			var y := _heights[i]
			var surface := _surface(i)
			var heat := surface in ["lava", "vent"]
			var sheltered := absi(x - CRAG.x) <= 3 and absi(z - CRAG.y) <= 3
			var zone := "shelf"
			if surface == "lava":
				zone = "crater"
				if x == 0 and view == Vector2i.ZERO:
					view = at + Vector2i.UP * 3
			elif sheltered:
				zone = "cave"
			elif z <= -20:
				zone = "rim"
			elif p.distance_to(CALDERA) < 10:
				zone = "thermal"
			elif x >= 11:
				zone = "burn"
				if surface == "basalt":
					surface = "crust"
			var roof := _base + 2.1 + ROOF if sheltered else INF
			cells[at] = {"owner": "volcano", "zone": zone, "position": Vector3(at.x, y, at.y),
					"surface": surface, "water_level": _sea, "water": "none" if y > _sea else "sea",
					"heat": heat, "jet": surface == "vent", "protected": false, "slope": _grade(i),
					"free_radius": 3.0, "clearance": roof - y, "sheltered": sheltered,
					"ceiling": roof, "passage": sheltered}
	volcanic = {"terrain_seed": terrain_seed, "profile": "volcano", "cells": cells,
			"entry": _center + Vector2i(0, -24), "view": view}


func attach(land: MeshInstance3D, playable: bool) -> void:
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	mesh.set_color(Color(0, 0, 0, 0))
	for row in SIDE:
		for col in SIDE:
			var i := row * SIDE + col
			mesh.set_uv2(_cover[i])
			mesh.add_vertex(Vector3(bounds.position.x + col, _heights[i], bounds.position.y + row))
			if row < SIDE - 1 and col < SIDE - 1:
				for index: int in [i, i + 1, i + SIDE, i + 1, i + SIDE + 1, i + SIDE]:
					mesh.add_index(index)
	mesh.generate_normals()
	var surface := MeshInstance3D.new()
	surface.name = "SnowRange" if _snow else "Caldera"
	surface.mesh = mesh.commit()
	surface.material_override = land.material_override
	surface.layers = land.layers
	land.add_child(surface)
	if playable:
		var shape := HeightMapShape3D.new()
		shape.map_width = SIDE
		shape.map_depth = SIDE
		shape.map_data = _heights
		_collide(surface, shape, Vector3(_center.x, 0, _center.y))
	if not _snow:
		_overhang(surface, playable)


func _overhang(surface: MeshInstance3D, playable: bool) -> void:
	# The lower face reaches into the buttress. Its underside is the bat anchor.
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	mesh.set_color(Color(0, 0, 0, 0))
	mesh.set_uv2(Vector2(-1, 0))
	mesh.set_smooth_group(-1)
	var at := _center + CRAG
	var lip := [Vector3(-6, 0, -4), Vector3(2, 0, -4), Vector3(4, 0, -2),
			Vector3(4, 0, 3), Vector3(1, 0, 4), Vector3(-6, 0, 4)]
	for i in lip.size():
		var a: Vector3 = lip[i]
		var b: Vector3 = lip[(i + 1) % lip.size()]
		var c := a * 0.88 + Vector3.UP * (1.6 - a.x * 0.17)
		var d := b * 0.88 + Vector3.UP * (1.6 - b.x * 0.17)
		var top := Vector3(-3, 3.6, 0)
		for v: Vector3 in [Vector3.ZERO, b, a, a, b, c, b, d, c, top, c, d]:
			mesh.add_vertex(v)
	mesh.generate_normals()
	var roof := MeshInstance3D.new()
	roof.name = "BasaltLedge"
	roof.position = Vector3(at.x, _base + 2.1 + ROOF, at.y)
	roof.mesh = mesh.commit()
	roof.material_override = surface.material_override
	roof.layers = surface.layers
	surface.add_child(roof)
	if playable:
		_collide(roof, roof.mesh.create_trimesh_shape(), Vector3.ZERO)


static func _collide(host: Node3D, shape: Shape3D, at: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = PhysicsLayers.SOLID_WORLD
	body.position = at
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	host.add_child(body)
