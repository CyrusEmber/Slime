extends "res://tests/batch_case.gd"

const Rules := preload("res://scripts/gen/poi_regions.gd")
const Surface := preload("res://scripts/gen/kingdom_surface.gd")
const EPS := 0.00001


# Keep the production mesh, pose and random stream. Tag only road courses.
class Gate extends Surface:
	var layers := {"gate": [], "west": [], "dirt": [], "rut": [], "mill": [], "camp": [], "paving": []}
	var role := ""

	var sources := {}
	var kept := {}
	var last_key := ""
	var intact := true

	# Compare against the requested piece before clipping. A fully covered
	# piece may disappear, but every exposed sample must keep its old height.
	func _road_piece(shape: String, at: Vector3, size: Vector3, tint: Color, rotation: Basis,
			cuts: Array) -> void:
		var pose := frame * Transform3D(rotation.scaled_local(size), at)
		var kind := role if shape in ["earth", "block"] else shape
		sources[kind] = sources.get(kind, 0) + 1
		last_key = ""
		super(shape, at, size, tint, rotation, cuts)
		var original: Mesh = _shapes[shape]
		var output: Mesh
		if not last_key.is_empty():
			var group: Dictionary = _groups[last_key]
			output = group.mesh
			kept[kind] = kept.get(kind, 0) + 1
			if group.poses.back() != pose or not group.tints[-1].is_equal_approx(tint.srgb_to_linear()):
				push_error("Changed road pose or tint: " + last_key)
				intact = false
			if shape == "paving" and group.custom_data.size() != group.poses.size():
				push_error("Missing wetness data: " + last_key)
				intact = false
		if output == original:
			return
		var box := pose * original.get_aabb()
		var bounds := Rect2(box.position.x, box.position.z, box.size.x, box.size.z)
		var nearby := cuts.filter(func(c): return c.bounds.intersects(bounds))
		if nearby.is_empty() or not _preserved(original, output, pose, nearby):
			push_error("Lost exposed geometry: %s at %s" % [kind, pose.origin])
			intact = false

	func _preserved(original: Mesh, output: Mesh, pose: Transform3D, cuts: Array) -> bool:
		var faces := original.get_faces()
		var result := output.generate_triangle_mesh() if output else null
		for i in range(0, faces.size(), 3):
			var a := faces[i]
			var b := faces[i + 1]
			var c := faces[i + 2]
			if Plane(a, b, c).normal.y <= 0.0:
				continue
			var center := (a + b + c) / 3.0
			for point: Vector3 in [center, center.lerp(a, 0.9), center.lerp(b, 0.9), center.lerp(c, 0.9)]:
				var p := pose * point
				if _reserved(Vector2(p.x, p.z), cuts):
					continue
				if not result:
					return false
				var hit := result.intersect_segment(point + Vector3.UP, point - Vector3.UP)
				if hit.is_empty() or absf(hit.position.y - point.y) > 0.001:
					return false
		return true

	func _reserved(p: Vector2, cuts: Array) -> bool:
		for cut in cuts:
			if not cut.bounds.grow(0.001).has_point(p):
				continue
			if Geometry2D.is_point_in_polygon(p, cut.polygon):
				return true
			for i in cut.polygon.size():
				var edge := Geometry2D.get_closest_point_to_segment(p, cut.polygon[i - 1], cut.polygon[i])
				if p.distance_to(edge) < 0.001:
					return true
		return false

	func _ramp(a: Vector3, b: Vector3, width: float, finish_depth := 0.0) -> void:
		role = "gate" if absf(a.z - GATE.y) < 1.0 else "west"
		super(a, b, width, finish_depth)
		role = ""

	func _track(curve: Curve2D, width: float, crossings: Array[Curve2D], wheels := false) -> void:
		role = "dirt" if wheels else ("mill" if curve.get_point_position(0) == MILL_PATH[0] else "camp")
		super(curve, width, crossings, wheels)
		role = ""

	func _put(shape: String, at: Vector3, size: Vector3, color: Color, family := MASONRY,
			rotation := Basis.IDENTITY) -> void:
		super(shape, at, size, color, family, rotation)
		last_key = family + "_" + shape
		var kind := role
		var source := shape.get_slice("_cut_", 0)
		if source in ["paving", "rut"]:
			kind = source
		elif role.is_empty() or source not in ["block", "earth"]:
			return
		var group: Dictionary = _groups[family + "_" + shape]
		var pose: Transform3D = group.poses.back()
		var faces: PackedVector3Array = pose * group.mesh.get_faces()
		for i in range(0, faces.size(), 3):
			var tri := faces.slice(i, i + 3)
			if Plane(tri[0], tri[1], tri[2]).normal.y <= 0.5:
				continue
			var flat := PackedVector2Array()
			var bounds := Rect2(Vector2(tri[0].x, tri[0].z), Vector2.ZERO)
			for p in tri:
				flat.append(Vector2(p.x, p.z))
				bounds = bounds.expand(flat[-1])
			layers[kind].append({"face": tri, "flat": flat, "bounds": bounds})


# A strict crossing excludes flat overlays and shared borders.
func _pierce(a: PackedVector3Array, b: PackedVector3Array) -> Variant:
	var plane := Plane(b[0], b[1], b[2])
	for i in 3:
		var p := a[i]
		var q := a[(i + 1) % 3]
		var d := plane.distance_to(p)
		var e := plane.distance_to(q)
		if minf(d, e) >= -EPS or maxf(d, e) <= EPS:
			continue
		var hit := p.lerp(q, d / (d - e))
		if Geometry2D.point_is_inside_triangle(Vector2(hit.x, hit.z), Vector2(b[0].x, b[0].z),
				Vector2(b[1].x, b[1].z), Vector2(b[2].x, b[2].z)):
			return hit
	return null


# Index every cell touched by the expanded bounds, including both ends.
# The exact overlap and point tests below still use the original triangles.
func _cells(bounds: Rect2) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for x in range(floori(bounds.position.x), floori(bounds.end.x) + 1):
		for y in range(floori(bounds.position.y), floori(bounds.end.y) + 1):
			cells.append(Vector2i(x, y))
	return cells


func _index(layers: Dictionary) -> Dictionary:
	var grids := {}
	for kind in layers:
		var grid := {}
		for tri in layers[kind]:
			for cell in _cells(tri.bounds.grow(EPS)):
				if not grid.has(cell):
					grid[cell] = []
				grid[cell].append(tri)
		grids[kind] = grid
	return grids


func _intersection(first: Array, second: Dictionary) -> Variant:
	for a in first:
		for cell in _cells(a.bounds):
			var collision = _crossing(a, second.get(cell, []))
			if collision != null:
				return collision
	return null


func _crossing(a: Dictionary, nearby: Array) -> Variant:
	for b in nearby:
		if not a.bounds.intersects(b.bounds):
			continue
		var hit = _pierce(a.face, b.face)
		if hit == null:
			hit = _pierce(b.face, a.face)
		if hit != null:
			return hit
		# Raising one lane above another would hide the crossing but
		# still leave both surfaces occupying the same footprint.
		for overlap in Geometry2D.intersect_polygons(a.flat, b.flat):
			for i in range(2, overlap.size()):
				if absf((overlap[i - 1] - overlap[0]).cross(overlap[i] - overlap[0])) > EPS:
					return overlap[0]
	return null


func _covered(grids: Dictionary, point: Vector2) -> bool:
	for kind in ["gate", "dirt", "mill", "camp", "rut"]:
		for tri in grids[kind].get(Vector2i(point.floor()), []):
			if tri.bounds.grow(EPS).has_point(point) and Geometry2D.is_point_in_polygon(point, tri.flat):
				return true
	return false


func _check_map(seed_value: int) -> bool:
	var kit := Gate.new()
	kit.playable = true
	kit.courtyard_enabled = true
	kit._random.seed = seed_value
	kit._land()
	print("COURSES ", kit.sources, " kept=", kit.kept, " cuts=", kit._cut_index)
	var valid := kit.intact
	# Original course counts from the production layout. Even a skipped
	# generator call (before the clipping audit) must fail this check.
	var expected := {"dirt": 24, "mill": 33, "camp": 12, "gate": 6, "west": 17, "rut": 48}
	if seed_value == 3346989536:
		expected.paving = 433
		expected.rock = 100
	for kind in expected:
		if kit.sources.get(kind, 0) != expected[kind]:
			push_error("Missing source courses: " + kind)
			valid = false
	# Only the two segments hidden under the high end of the gate disappear.
	var retained := {"gate": 6, "west": 17, "rut": 46, "dirt": 24}
	if seed_value == 3346989536:
		retained.merge({"mill": 31, "camp": 10, "paving": 427, "rock": 97})
	for kind in retained:
		if kit.kept.get(kind, 0) < retained[kind]:
			push_error("Missing exposed courses: " + kind)
			valid = false
	if kit._shapes.earth != kit._shapes.rock or kit._shapes.rut != kit._shapes.box:
		push_error("Missing faceted earth or wheel strip profile")
		valid = false
	var stones: Dictionary = kit._groups.get(kit.MASONRY + "_paving", {})
	if stones.is_empty() or stones.poses != kit.paving or stones.custom_data.size() != kit.paving.size():
		push_error("Clipped paving lost its receiver or wetness data")
		valid = false
	# Sample the last walking face just inside its bevel, above the turf.
	var toe := Vector2(0, Surface.MILL_PATH[0].y - 0.03)
	var joined := false
	for tri in kit.layers.gate:
		if Geometry2D.is_point_in_polygon(toe, tri.flat):
			var plane := Plane(tri.face[0], tri.face[1], tri.face[2])
			var hit = plane.intersects_ray(Vector3(toe.x, 1, toe.y), Vector3.DOWN)
			joined = hit != null and hit.y >= Surface.TRACK_Y - EPS
			break
	if not joined:
		push_error("Gate stone missing or below dirt finish at %s" % toe)
		valid = false
	for kind in kit.layers:
		if kit.layers[kind].is_empty():
			push_error("Missing road geometry: " + kind)
			valid = false
	var grids := _index(kit.layers)
	for owner in ["gate", "west", "dirt", "rut"]:
		for other in ["dirt", "rut", "mill", "camp", "paving"]:
			if owner == other or (owner == "rut" and other == "dirt"):
				continue
			var hit = _intersection(kit.layers[owner], grids[other])
			if hit != null:
				push_error("%s crosses %s at %s" % [owner, other, hit])
				valid = false
	for points in [Surface.APPROACH, Surface.MILL_PATH, Surface.CAMP_PATH]:
		var path := Surface.lane(points)
		var gap := 0
		for i in floori(path.get_baked_length() / 0.025):
			var p := path.sample_baked(i * 0.025)
			gap = 0 if _covered(grids, p) else gap + 1
			# Allow stone bevels and joints, but no missing road course.
			if gap >= 4:
				push_error("Road gap near %s" % p)
				valid = false
				break
	return valid


func _initialize() -> void:
	var plan := Rules.new()
	if not plan.read_file(Rules.WORLD):
		_case_done(1)
		return
	var city := plan.regions.filter(func(zone): return zone.get("full_size", false))
	if city.size() != 1:
		_case_done(1)
		return
	var failed := false
	for world in [plan.world_seed, 76, 2026]:
		plan.world_seed = world
		var detail := plan._roll(city[0])
		print("GATE world=", world, " region=", city[0].id, " seed=", detail.seed)
		if not _check_map(detail.seed):
			failed = true
	print("PASS_PCG_GATE_SURFACE=", not failed)
	_case_done(1 if failed else 0)
