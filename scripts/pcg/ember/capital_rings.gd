extends "res://scripts/pcg/ember/grand_cathedral.gd"

## The survey and mainland share the same full-size geometry.
const Plan = preload("res://scripts/pcg/ember/capital_plan.gd")
const SIDES := 128
const AVENUE := 26.0


class Template:
	var detail: int
	var groups := {}
	var hit := false


## The template stores local geometry and district indices. World transforms,
## materials and physics bodies belong to the receiving scene.
func prepare(detail: int, cache: Template = null) -> bool:
	if cache and cache.detail == detail and not cache.groups.is_empty():
		_groups = cache.groups.duplicate_deep(Resource.DEEP_DUPLICATE_INTERNAL)
		cache.hit = true
		return true
	var plan := Plan.new()
	if not plan.layout(detail):
		return false
	generate(plan, detail)
	if cache:
		var districts := {}
		for group in _groups.values():
			var ids := PackedInt32Array()
			for pose: Transform3D in group.poses:
				var key := Vector3i((pose.origin / 32.0).floor())
				ids.append(districts.get_or_add(key, districts.size()))
			group.districts = ids
			group.hull = _hull(group.mesh)
		cache.hit = false
		cache.detail = detail
		cache.groups = _groups.duplicate_deep(Resource.DEEP_DUPLICATE_INTERNAL)
	return true


func generate(plan: Plan, detail: int) -> void:
	_random.seed = detail
	var disc := CylinderMesh.new()
	disc.radial_segments = SIDES
	disc.rings = 0
	disc.height = 1
	_shapes.terrace = disc
	cathedral(plan.grade)
	frame = Transform3D.IDENTITY
	_deck(Plan.PLAZA, plan.grade, plan.rise, ASH)
	_precinct(plan)
	for ring in plan.rings:
		frame = Transform3D.IDENTITY
		_deck(ring.outer, ring.y - 0.65, plan.rise - 0.65, STONE)
		_deck(ring.outer, ring.y, 0.65, LIME)
		# Leave the outer edge exposed for a continuous promenade.
		_deck(ring.outer - Plan.STREET, ring.y + 0.08, 0.12, MOSS if ring.district in [
				"clergy", "crown", "commoners"] else COBBLE)
		for stair: Transform3D in ring.stairs:
			frame = stair
			_ascent(plan.rise, ring.outer - ring.inner)
		for lot in ring.lots:
			frame = lot.frame
			_random.seed = lot.seed
			_compound(lot.kind, lot.size)
	_curtain_ring(plan)
	frame = Transform3D.IDENTITY


func _deck(radius: float, top: float, depth: float, tint: Color) -> void:
	_put("terrace", Vector3.UP * (top - depth / 2), Vector3(radius * 2, depth, radius * 2), tint)


func _precinct(plan: Plan) -> void:
	# Continue the avenues across the plaza to a processional walk.
	_deck(Plan.PLAZA - 4, plan.grade + 0.06, 0.12, LIME)
	_deck(Plan.PLAZA - 16, plan.grade + 0.1, 0.1, ASH)
	for stair: Transform3D in plan.rings[0].stairs:
		frame = stair.translated_local(Vector3.UP * plan.rise)
		_box(Vector3(0, 0.08, -42), Vector3(AVENUE, 0.12, 84), LIME)
		for side: int in [-1, 1]:
			_box(Vector3(14 * side, 0.08, -42), Vector3(1.4, 0.14, 84), BRONZE)
	for i in plan.avenues:
		var turn := Basis(Vector3.UP, (i + 0.5) * TAU / plan.avenues)
		frame = Transform3D(turn, Vector3.UP * plan.grade)
		var garden := Vector3(0, 0, Plan.PLAZA - 26)
		_box(garden, Vector3(40, 0.5, 16), MOSS)
		_box(garden + Vector3.UP * 0.25, Vector3(31, 0.6, 9), LIME)
		_box(garden + Vector3.UP * 0.55, Vector3(28, 0.25, 7), WATER)
		for side: int in [-1, 1]:
			for j in 4:
				var p := garden + Vector3((j - 1.5) * 11, 0, side * 6)
				_round(p + Vector3.UP * 6, 4.5, 12, PINE, "spire")


func _ascent(rise: float, width: float) -> void:
	var run := (Plan.RUN - 6) / 2
	var steps := ceili(rise / 0.5)
	var half := rise / 2
	_box(Vector3(0, half / 2, run / 2 - 0.4), Vector3(AVENUE, half, run), STONE)
	_stairs(Vector3(0, half, -0.4), AVENUE, half, steps, run / steps)
	_box(Vector3(0, half / 2, run + 2.6), Vector3(AVENUE, half, 6), ASH)
	_stairs(Vector3(0, 0, run + 5.6), AVENUE, half, steps, run / steps)
	var road := width - Plan.RUN - Plan.STREET + 0.4
	_box(Vector3(0, 0.04, Plan.RUN - 0.4 + road / 2), Vector3(AVENUE, 0.16, road), LIME)
	for side: int in [-1, 1]:
		for i in 3:
			var p := Vector3(side * 15, 0, i * (run + 2.5) + 2)
			var h := rise - i * half + 5
			_round(p + Vector3.UP * h / 2, 5, h, LIME)
			_needle(p + Vector3.UP * h, 6, 10)


func _curtain_ring(plan: Plan) -> void:
	var radius := plan.radius - 3.0
	var angle := TAU / SIDES
	var length := 2 * radius * tan(angle / 2)
	for i in SIDES:
		var turn := Basis(Vector3.UP, angle * i)
		frame = Transform3D(turn, turn.z * radius)
		if i % (SIDES / plan.avenues) == 0:
			var pier := AVENUE / 2 + 5.5
			_box(Vector3(0, -1.9, 17), Vector3(AVENUE, 4, 42), ASH)
			for side: int in [-1, 1]:
				_steeple(Vector3(side * pier, 0, 0), 10, 23, 41)
				_box(Vector3(side * 12.6, 0.8, 19), Vector3(0.8, 2, 38), STONE)
				_box(Vector3(side * pier, 12, 5), Vector3(4, 14, 0.4), WINE)
			_box(Vector3(0, 17, 0), Vector3(pier * 2, 6, 8), LIME)
			_put("gable", Vector3(0, 23, 0), Vector3(9, 6, pier * 2), LEAD, MASONRY,
					Basis(Vector3.UP, PI / 2))
		else:
			_box(Vector3(0, 6, 0), Vector3(length + 0.14, 12, 5), STONE)
			_box(Vector3(0, 12, 0), Vector3(length + 0.16, 1, 5.5), ASH)
			if i % 4 == 0:
				_steeple(Vector3.ZERO, 9, 18, 29)
			else:
				for j in 5:
					_box(Vector3((j - 2) * length / 5, 13, 1.6), Vector3(3, 2, 1.5), LIME)


func _compound(kind: String, size: Vector2) -> void:
	var w := size.x
	var d := size.y
	var h := _random.randf_range(0.84, 1.15)
	var roof := _tone([LEAD, COOL, WINE, EDGE][_random.randi_range(0, 3)])
	match kind:
		"clergy", "crown", "palace":
			var palace := kind == "palace"
			var sacred := kind == "clergy"
			var tint := PARCHMENT if palace else LIME
			var slate := WINE if palace else LEAD
			var eaves := 35.0 if palace else (18.0 if sacred else 13.0) * h
			var base := frame
			frame = base.rotated_local(Vector3.UP, PI / 2)
			_hall(Vector3(d * 0.27, 0, 0), Vector2(d * 0.29, w * 0.91), eaves, 10, tint, slate)
			frame = base
			for side: int in [-1, 1]:
				var x := side * w * 0.34
				_hall(Vector3(x, 0, d * 0.1), Vector2(w * 0.22, d * 0.64), eaves * 0.65, 7, ASH, slate)
				if sacred or palace or side == 1:
					_steeple(Vector3(x, 0, d * 0.34), minf(11, w * 0.27), eaves + 6, eaves + 23)
			if palace:
				_steeple(Vector3(0, 0, -d * 0.27), 20, 51, 84)
			elif sacred:
				_box(Vector3(0, 3, d * 0.36), Vector3(w * 0.7, 6, 4), LIME)
				_round(Vector3(0, 1, d * 0.06), 9, 2, WATER)
		"commerce":
			_hall(Vector3(-w * 0.19, 0, 0), Vector2(w * 0.49, d * 0.87), h * 14, 8, LIME, roof)
			if _random.randf() < 0.22:
				_steeple(Vector3(-w * 0.19, 0, d * 0.24), 8, 25, 39)
			for j in 3:
				var p := Vector3(w * 0.28, 0, (j - 1) * d * 0.3)
				_hall(p, Vector2(w * 0.26, d * 0.25), 4, 3, OAK, WINE if j % 2 else PARCHMENT)
		"commoners":
			# Reserve the cross and court of the commoners' parcel between the rows.
			_box(Vector3.ZERO, Vector3(w, 0.3, 3), ASH)
			_box(Vector3(0, 0.01, 0), Vector3(3, 0.3, d), ASH)
			_box(Vector3(0, 0.02, 0), Vector3(10, 0.3, 8), LIME)
			for row: int in [-1, 1]:
				_box(Vector3(0, 0, row * d * 0.225), Vector3(w, 0.28, 2.6), COBBLE)
			for side: int in [-1, 1]:
				for row: int in [-1, 1]:
					for col in 2:
						var p := Vector3(side * w * (0.15 + col * 0.19), 0, row * d * 0.37)
						var house := Vector2(w * 0.15, d * 0.165)
						_hall(p, house, _random.randf_range(4, 7), 3, _tone(LIME), _tone(roof))
		"industry":
			for side: int in [-1, 1]:
				_hall(Vector3(side * w * 0.215, 0, 0), Vector2(w * 0.39, d * 0.84),
						8 * h, 5, ASH, roof)
			if _random.randf() < 0.45:
				var stack := Vector3(w * 0.31, 0, -d * 0.27)
				_round(stack + Vector3.UP * 12 * h, 4, 24 * h, STONE, "cap")
				_round(stack + Vector3.UP * 24 * h, 3.5, 1.4, IRON)


static func _hull(mesh: Mesh) -> ConvexPolygonShape3D:
	var hull := mesh.create_convex_shape(true, false)
	hull.margin = 0
	return hull


## All ring primitives are convex. Share the unit hull and apply the
## recipe pose, preserving the 128-sided terraces and the gate openings.
func attach_city_contacts(host: Node3D, compact := false) -> void:
	var districts := {}
	var bodies: Array[StaticBody3D] = []
	for group in _groups.values():
		var hull: ConvexPolygonShape3D = group.hull if group.has("hull") else _hull(group.mesh)
		var ids: PackedInt32Array = group.get("districts", PackedInt32Array())
		var poses: Array = group.poses
		for i in poses.size():
			var pose: Transform3D = poses[i]
			var id: int
			if ids.is_empty():
				var key := Vector3i((pose.origin / 32.0).floor())
				id = districts.get_or_add(key, districts.size())
			else:
				id = ids[i]
			if id == bodies.size():
				var body := StaticBody3D.new()
				body.collision_layer = PhysicsLayers.SOLID_WORLD
				bodies.append(body)
			var district := bodies[id]
			if compact:
				var owner_id := district.create_shape_owner(district)
				district.shape_owner_set_transform(owner_id, pose)
				district.shape_owner_add_shape(owner_id, hull)
			else:
				var collider := CollisionShape3D.new()
				collider.shape = hull
				collider.transform = pose
				district.add_child(collider)
	for body in bodies:
		host.add_child(body)
