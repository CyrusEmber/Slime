@tool
extends "res://scripts/gen/outpost_architecture.gd"

## All pieces are expressed in the local frame of the current lot (+Z is the front).
## Share the village's mesh families, lighting, stone cuts and weather shader.
enum Pose { SELL, SHOP, PORTER, SMITH, HERD, DRINK, COURIER, HOUSEHOLDER }

const Motion = preload("res://scripts/gen/kingdom_motion.gd")
const Action = Motion.Action
const RoadCut := preload("res://scripts/gen/road_cut.gd")
const TreeSpacing := preload("res://scripts/pcg/tree_spacing.gd")

const GOLD := Color("d7a04f")
const PARCHMENT := Color("dec499")
const WINE := Color("8c3031")
const LEAD := Color("35384b")
const COOL := Color("515772")
const MOSS := Color("606836")
const PINE := Color("38462e")
const WATER := Color("36716c")
const COBBLE := Color("89796a")
const TRACK_Y := 0.011

var trees: Array[Dictionary] = []
var motion := Motion.new()
var playable := false
var populate_people := false
var _workstations: Array[Vector3] = []
var paving: Array[Transform3D] = []
var _ramp_sites: Array[Grade] = []
var _approach_outline: Array[RoadCut] = []
var _wheel_slots: Array[RoadCut] = []
var _cut_index := 0
var _moving: Motion.Joint
var _occlusion := preload("res://scripts/pcg/world_occlusion.gd").new()
var static_cache: RefCounted


class Grade extends RoadCut:
	var start: Vector3
	var end: Vector3
	var width: float
	var finish: float

	func _init(a: Vector3, b: Vector3, span: float, depth: float) -> void:
		var side := Vector2.RIGHT * span * 0.5
		var top := Vector2(a.x, a.z)
		var bottom := Vector2(b.x, b.z)
		super([top - side, top + side, bottom + side, bottom - side])
		start = a
		end = b
		width = span
		finish = depth


func _init() -> void:
	super()
	var stone := SphereMesh.new()
	stone.radial_segments = 6
	stone.rings = 2
	stone.height = 1
	_shapes.rock = stone
	# Visual-only boxes use a separate key so playable collision can replace
	# stepped flights with a continuous ramp.
	_shapes.step = _shapes.box
	# The probe receiver mask applies to a whole MultiMesh. Keep walls separate.
	_shapes.paving = _shapes.block
	_shapes.earth = stone
	_shapes.rut = _shapes.box


func _put(shape: String, at: Vector3, size: Vector3, color: Color, family := MASONRY,
		rotation := Basis.IDENTITY) -> void:
	super(shape, at, size, color, family, rotation)
	if _moving:
		var key := family + "_" + shape
		_moving.include(key, _groups[key].poses)
		if playable:
			var piece := _moving.pieces.back() as Motion.Piece
			_groups[key].get_or_add("joints", {})[piece.index] = piece
	elif playable and shape == "box" and family == MASONRY and size.length_squared() >= 4.0:
		_occlusion.panel(_groups[family + "_" + shape].poses.back())


## Keep recipe indices and collision geometry unchanged. Only the final render
## batches and the joint slots bound to them use district-local indices.
func _draw_groups() -> Dictionary:
	if not playable:
		return _groups
	if static_cache:
		return static_cache.batches(_groups, _partition)
	return _partition()


func _partition() -> Dictionary:
	const DISTRICT := 24.0
	const MIN_INSTANCES := 320
	var batches := {}
	for key: String in _groups:
		var source: Dictionary = _groups[key]
		var poses: Array[Transform3D] = source.poses
		# Paving owns a separate receiver mask and an externally indexed pose list.
		if poses.size() < MIN_INSTANCES or key.ends_with("_paving") or key.ends_with("_step") \
				or source.family == LAMP:
			batches[key] = source
			continue
		var bounds := AABB(poses[0].origin, Vector3.ZERO)
		for pose in poses:
			bounds = bounds.expand(pose.origin)
		var span := Vector2(bounds.size.x, bounds.size.z)
		if span[span.max_axis_index()] <= DISTRICT:
			batches[key] = source
			continue
		var cells := (span / DISTRICT).ceil().max(Vector2.ONE)
		var step := span.max(Vector2.ONE) / cells
		var start := Vector2(bounds.position.x, bounds.position.z)
		var joints: Dictionary = source.get("joints", {})
		var custom: PackedColorArray = source.get("custom_data", PackedColorArray())
		for i in poses.size():
			var p := poses[i].origin
			var cell := ((Vector2(p.x, p.z) - start) / step).floor().min(cells - Vector2.ONE)
			var id := "%s__%d_%d" % [key, cell.x, cell.y]
			# A single foundation or curtain can span the entire settlement.
			# Do not force its neighbouring details into the same giant bounds.
			var extent: Vector3 = (poses[i] * source.mesh.get_aabb()).size
			if maxf(extent.x, extent.z) > DISTRICT * 0.5:
				id = key + "__span"
			if not batches.has(id):
				batches[id] = {"mesh": source.mesh, "family": source.family,
						"poses": [] as Array[Transform3D], "tints": PackedColorArray(),
						"custom_data": PackedColorArray()}
			var batch: Dictionary = batches[id]
			if joints.has(i):
				var piece: Motion.Piece = joints[i]
				piece.group = id
				piece.index = batch.poses.size()
			batch.poses.append(poses[i])
			batch.tints.append(source.tints[i])
			if not custom.is_empty():
				batch.custom_data.append(custom[i] if i < custom.size() else Color(0, 0, 0, 0))
	return batches


func solid_chunks() -> Array[PackedVector3Array]:
	if static_cache:
		return static_cache.colliders(_groups, _collision_geometry)
	return _collision_geometry()


func _collision_geometry() -> Array[PackedVector3Array]:
	# Use recipe poses directly. A headless MultiMesh has no render-side transforms.
	# Keep each closed piece intact. Large slabs get their own bounds instead
	# of expanding a bin of nearby details across the street or the floor below.
	const CELL := 4.0
	var chunks: Array[PackedVector3Array] = []
	var bins := {}
	for key: String in _groups:
		if not key.ends_with("_box") and not key.ends_with("_shaft"):
			continue
		var group: Dictionary = _groups[key]
		var proxy: PackedVector3Array = group.mesh.get_faces()
		for pose: Transform3D in group.poses:
			var size := pose.basis.get_scale().abs()
			if size.length() >= 1.0 and size[size.min_axis_index()] >= 0.08:
				var part := pose * proxy
				if size.length() > CELL:
					chunks.append(part)
					continue
				var cell := Vector3i((pose.origin / CELL).floor())
				if not bins.has(cell):
					bins[cell] = chunks.size()
					chunks.append(PackedVector3Array())
				chunks[bins[cell]].append_array(part)
	return chunks


func _lot(x: float, z: float, y := 0.0, angle := 0.0) -> void:
	frame = Transform3D(Basis(Vector3.UP, deg_to_rad(angle)), Vector3(x, y, z))


func _box(p: Vector3, size: Vector3, tint: Color, rotation := Basis.IDENTITY) -> void:
	_put("box", p, size, tint, MASONRY, rotation)


func _wood(p: Vector3, size: Vector3, tint := BEAM, rotation := Basis.IDENTITY) -> void:
	_put("box", p, size, tint, TIMBER, rotation)


func _round(p: Vector3, diameter: float, height: float, tint: Color, shape := "shaft") -> void:
	_put(shape, p, Vector3(diameter, height, diameter), tint)


func _rock(p: Vector3, size: Vector3, tint: Color) -> void:
	_put("rock", p, size, _tone(tint), MASONRY, Basis(Vector3.UP, _random.randf_range(0, TAU)))


## Cut floor and paving together so neither can seal the passage.
func _slab(p: Vector3, size: Vector3, tint: Color, opening: Rect2) -> void:
	var footprint := Rect2(Vector2(p.x, p.z) - Vector2(size.x, size.z) * 0.5, Vector2(size.x, size.z))
	var cut := footprint.intersection(opening)
	if not cut.has_area():
		_box(p, size, tint)
		return
	var a := footprint.position
	var b := footprint.end
	for strip: Rect2 in [
			Rect2(a.x, a.y, cut.position.x - a.x, size.z),
			Rect2(cut.end.x, a.y, b.x - cut.end.x, size.z),
			Rect2(cut.position.x, a.y, cut.size.x, cut.position.y - a.y),
			Rect2(cut.position.x, cut.end.y, cut.size.x, b.y - cut.end.y)]:
		if minf(strip.size.x, strip.size.y) > 0.001:
			var c := strip.get_center()
			_box(Vector3(c.x, p.y, c.y), Vector3(strip.size.x, size.y, strip.size.y), tint)


func _path(at: Vector3, width: float, depth: float, tile: float, tint := COBBLE, opening := Rect2()) -> void:
	var rows := ceili(depth / tile)
	var count := ceili(width / (1.65 * tile))
	var dx := width / count
	var dz := depth / rows
	for j in rows:
		var x := -0.5 * width
		for i in count + j % 2:
			var w := dx * 0.5 if j % 2 and i in [0, count] else dx
			var p := at + Vector3(x + w * 0.5, -0.035, (j + 0.5) * dz - 0.5 * depth)
			_slab(p, Vector3(w - 0.023, 0.1, dz - 0.022), _tone(tint), opening)
			x += w


# Bake in ground space, so a bend changes the direction of the bond instead of
# stretching the stones. Bound both handles by the shorter adjacent span.
static func lane(points: Array) -> Curve2D:
	var curve := Curve2D.new()
	curve.bake_interval = 0.12
	for i in points.size():
		var p: Vector2 = points[i]
		var handle := Vector2.ZERO
		if i > 0 and i + 1 < points.size():
			var incoming: Vector2 = p - points[i - 1]
			var outgoing: Vector2 = points[i + 1] - p
			handle = (incoming + outgoing).normalized() * minf(incoming.length(), outgoing.length()) / 3.0
		curve.add_point(p, -handle, handle)
	return curve


func _course(curve: Curve2D, row: int, length: float, y: float) -> void:
	var a := curve.sample_baked(row * length)
	var b := curve.sample_baked((row + 1) * length)
	var center := (a + b) * 0.5
	_lot(center.x, center.y, y, rad_to_deg(atan2(b.x - a.x, b.y - a.y)))


# Intact courses keep the shared mesh. Only boundary pieces need unique geometry.
func _road_piece(shape: String, at: Vector3, size: Vector3, tint: Color, rotation: Basis,
		cuts: Array) -> void:
	var pose := frame * Transform3D(rotation.scaled_local(size), at)
	var original: Mesh = _shapes[shape]
	var mesh := RoadCut.trim(original, pose, cuts)
	if not mesh:
		return
	var key := shape
	if mesh != original:
		key = "%s_cut_%d" % [shape, _cut_index]
		_cut_index += 1
		_shapes[key] = mesh
	_put(key, at, size, tint, MASONRY, rotation)
	if shape == "rut":
		_wheel_slots.append(RoadCut.new(RoadCut.footprint(mesh, pose)))
	if shape == "paving":
		var group: Dictionary = _groups[MASONRY + "_" + key]
		if key == shape:
			paving.append(group.poses.back())
		if not group.has("custom_data"):
			group.custom_data = PackedColorArray()
		group.custom_data.append(Color(1.0, inverse_lerp(-0.036, -0.025, at.y), 0.0, 0.0))


func _verge_rock(at: Vector3, size: Vector3) -> void:
	_road_piece("rock", at, size, _tone(COBBLE), Basis(Vector3.UP, _random.randf_range(0, TAU)), _ramp_sites)


func _pave(points: Array, width: float, main := false) -> void:
	var cuts := _ramp_sites + _approach_outline
	var curve := lane(points)
	var distance := curve.get_baked_length()
	var rows := ceili(distance / (0.43 if main else 0.36))
	var length := distance / rows
	var cols := ceili(width / 0.68)
	for j in rows:
		_course(curve, j, length, 0.097 if main else 0.076)
		var span := width * (1.0 + 0.077 * sin(0.52 * j)) + _random.randf_range(-0.11, 0.11)
		var x := -0.5 * span
		for i in cols + j % 2:
			var edge := i == 0 or i == cols + j % 2 - 1
			var w := span / cols * (0.5 if edge and j % 2 else 1.0)
			var tone := ASH if main else COBBLE.lightened(0.07)
			var at := Vector3(x + w * 0.5, _random.randf_range(-0.036, -0.025), 0)
			if main or not edge or _random.randf() > 0.15:
				_road_piece("paving", at, Vector3(w - 0.018, 0.093, length - 0.01), _tone(tone, 0.14),
						Basis(Vector3.UP, _random.randf_range(-0.06, 0.06)), cuts)
			x += w
		if j % 3 == 0:
			var side := -1 if j % 2 else 1
			_verge_rock(Vector3(side * (0.5 * span + 0.12), -0.02, 0), Vector3(0.31, 0.083, 0.2))
	_lot(0, 0)


func _above_rut(mask: RoadCut, height: float) -> Array[RoadCut]:
	var cuts: Array[RoadCut] = []
	for site in _ramp_sites:
		var level := height - site.finish
		if not site.bounds.intersects(mask.bounds) or level >= site.start.y:
			continue
		if level <= site.end.y:
			cuts.append(site)
			continue
		# Keep the exposed length of each wheel strip up to the grade crossing.
		var rect := site.bounds
		rect.size.y *= inverse_lerp(site.start.y, site.end.y, level)
		cuts.append(RoadCut.new([rect.position, Vector2(rect.end.x, rect.position.y),
				rect.end, Vector2(rect.position.x, rect.end.y)]))
	return cuts


func _track(curve: Curve2D, width: float, crossings: Array[Curve2D], wheels := false) -> void:
	var distance := curve.get_baked_length()
	var rows := ceili(distance / 0.44)
	var length := distance / rows
	# Draw random values in the original order. Defer the earth until both
	# wheel tracks are known, since a mound extends into adjacent rows.
	var courses := []
	var cuts: Array[RoadCut] = []
	cuts.append_array(_ramp_sites)
	if not wheels:
		cuts.append_array(_approach_outline)
	for j in rows:
		_course(curve, j, length, TRACK_Y)
		var span := width * _random.randf_range(0.92, 1.09)
		var size := Vector3(span * 1.26, 0.075, length * 3.8)
		courses.append([frame, size, _tone(Color("aa835f"), 0.055)])
		if wheels:
			var pose := frame.scaled_local(size)
			_approach_outline.append(RoadCut.new(RoadCut.footprint(_shapes.earth, pose)))
		for side: int in [-1, 1]:
			if wheels:
				var rut := Vector3(side * 0.62, 0.032 - 0.006 * cos(j * 1.75 + side), 0)
				var band := Vector3(0.119, 0.018, length * 1.06)
				var placement := frame * Transform3D(Basis.from_scale(band), rut)
				var mask := RoadCut.new(RoadCut.footprint(_shapes.rut, placement))
				cuts.append(mask)
				_approach_outline.append(mask)
				_road_piece("rut", rut, band, _tone(EDGE.lerp(Color("aa835f"), 0.45)),
						Basis.IDENTITY, _above_rut(mask, placement.origin.y + band.y * 0.5))
			var x := side * span * _random.randf_range(0.42, 0.61)
			if _random.randf() < 0.47:
				_verge_rock(Vector3(x, 0.005, 0), Vector3(0.31, 0.13, 0.23))
			elif j % 2:
				# Keep verge grass outside the walking strip, including both mouths of a fork.
				var root := Vector3(side * (span * 0.5 + 0.19), -0.026, 0)
				var pos := frame * root
				var toe := Vector2(pos.x, pos.z)
				var clear := true
				for cross_lane in crossings:
					if cross_lane.get_closest_point(toe).distance_to(toe) < (0.8 if wheels else 1.62):
						clear = false
						break
				if clear:
					_tuft(root)
	for course in courses:
		frame = course[0]
		_road_piece("earth", Vector3.ZERO, course[1], course[2], Basis.IDENTITY, cuts)
	_lot(0, 0)


func _tuft(at: Vector3) -> void:
	for i in 5:
		var tilt := Basis(Vector3.UP, 2.4 * i) * Basis(Vector3.RIGHT, 0.24 + 0.13 * i)
		var h := _random.randf_range(0.18, 0.4)
		_put("gable", at + tilt.y * h * 0.5, Vector3(0.111, h, 0.042), _tone(MOSS), MASONRY, tilt)


func _frontage(width: float, depth: float) -> void:
	# Remnants of the old stone apron, anchored at the threshold.
	var count := ceili(width / 0.69)
	var w := width / count
	for i in count:
		var x := (i - 0.5 * (count - 1)) * w
		var rows := 3 if absf(x) < 0.64 else _random.randi_range(1, 2)
		for j in rows:
			var p := Vector3(x, -0.018, depth * 0.5 + 0.19 + j * 0.4)
			_box(p, Vector3(w - 0.022, 0.045, 0.385), _tone(COBBLE))
		if i in [0, count - 1]:
			_tuft(Vector3(x, -0.015, depth * 0.5 + 0.21))


func _cypress(x: float, z: float, h: float) -> void:
	var pose := frame * Transform3D(Basis.from_scale(Vector3.ONE * (h / 4.5)), Vector3(x, 0, z))
	trees.append({"asset": "cypress", "seed": hash(pose.origin), "transform": pose})
	# Preserve the lot stream after the three old crown tints and rotations.
	for i in 9:
		_random.randf()


func _crate(at: Vector3, w := 0.87) -> void:
	_wood(at + Vector3.UP * w * 0.5, Vector3.ONE * w, _tone(EDGE))
	for side: int in [-1, 1]:
		_wood(at + Vector3(w * side * 0.4, w * 0.5, 0), Vector3(0.09, w + 0.06, w + 0.06), OAK)
		_wood(at + Vector3(0, w * (0.5 + side * 0.42), 0), Vector3(w + 0.08, 0.09, w + 0.08), OAK)
	_beam(at + Vector3(-0.41, 0.08, 0.54) * w, at + Vector3(0.41, 0.92, 0.54) * w, 0.105, 0.075, OAK)


func _barrel(at: Vector3, d := 0.71) -> Vector3:
	_round(at + Vector3.UP * d * 0.61, d, d * 1.22, _tone(EDGE))
	for i in [0.13, 0.61, 1.09]:
		_round(at + Vector3.UP * d * i, d * 1.06, d * 0.09, IRON)
	var lid := at + Vector3.UP * d * 1.22
	_round(lid, d * 0.82, d * 0.025, OAK)
	return lid + Vector3.UP * d * 0.0125


func _tabby(at: Vector3) -> void:
	var base := frame
	frame *= Transform3D(Basis(Vector3.UP, 0.64), at)
	var coat := GOLD.lerp(BRONZE, 0.28)
	var white := PARCHMENT.lightened(0.55)
	_put("cap", Vector3(0, 0.165, -0.015), Vector3(0.258, 0.261, 0.29), coat)
	_put("rock", Vector3(0, 0.223, 0.078), Vector3(0.154, 0.197, 0.114), white)
	var tail := [Vector3(-0.072, 0.083, -0.08), Vector3(-0.215, 0.067, -0.015),
			Vector3(-0.318, 0.016, 0.026), Vector3(-0.343, -0.143, 0.064),
			Vector3(-0.399, -0.191, 0.087), Vector3(-0.447, -0.165, 0.111)]
	for i in tail.size() - 1:
		if i == 2:
			_moving = motion.pivot(Action.TAIL, frame, tail[i])
		var tint := white if i == tail.size() - 2 else (coat if i % 2 == 0 else BRONZE)
		var span: Vector3 = tail[i + 1] - tail[i]
		var turn := Basis(Quaternion(Vector3.UP, span.normalized()))
		_put("shaft", tail[i] + span * 0.5, Vector3(0.057, span.length() + 0.02, 0.057), tint, MASONRY, turn)
	_moving = null
	for side: int in [-1, 1]:
		_put("rock", Vector3(side * 0.103, 0.102, -0.039), Vector3(0.14, 0.196, 0.23), coat)
		_round(Vector3(side * 0.052, 0.109, 0.092), 0.071, 0.166, coat)
		_put("rock", Vector3(side * 0.052, 0.031, 0.112), Vector3(0.087, 0.071, 0.107), white)
	# Keep paws and haunches on the cask as the head follows the laundry.
	_moving = motion.pivot(Action.CAT, frame, Vector3(0, 0.28, 0.055))
	frame *= Transform3D(Basis(Vector3.RIGHT, -0.156) * Basis(Vector3.BACK, 0.095), Vector3(0, 0.35, 0.055))
	_put("rock", Vector3.ZERO, Vector3(0.318, 0.24, 0.248), coat)
	for side: int in [-1, 1]:
		var turn := Basis(Vector3.BACK, -side * 0.29)
		_put("gable", Vector3(side * 0.088, 0.105, -0.006), Vector3(0.111, 0.138, 0.086), coat, MASONRY, turn)
		_put("gable", Vector3(side * 0.09, 0.109, 0.039), Vector3(0.067, 0.083, 0.01), EDGE, MASONRY, turn)
		_put("rock", Vector3(side * 0.032, -0.039, 0.099), Vector3(0.097, 0.093, 0.071), white)
		_box(Vector3(side * 0.063, 0.011, 0.092), Vector3(0.031, 0.044, 0.022), DARK)
		_box(Vector3(side * 0.063 + 0.006, 0.022, 0.104), Vector3.ONE * 0.01, white)
		for line in [-1, 1]:
			_rod(Vector3(side * 0.059, -0.041, 0.119), Vector3(side * 0.201, -0.044 + line * 0.028, 0.104),
					0.007, PARCHMENT)
	var tip_down := Basis(Vector3.BACK, PI)
	_put("gable", Vector3(0, -0.027, 0.136), Vector3(0.037, 0.027, 0.015), BEAM, MASONRY, tip_down)
	for i in [-1, 0, 1]:
		var stripe := Vector3(i * 0.033, 0.046 + 0.008 * absi(i), 0.105 - 0.018 * absi(i))
		_put("gable", stripe, Vector3(0.022, 0.043, 0.014), OAK, MASONRY, tip_down)
	_moving = null
	frame = base


func _shade_tree(x: float, z: float, size: float, ground: float) -> void:
	_lot(x, z, ground, _random.randf_range(-28, 28))
	frame.basis = frame.basis.scaled_local(Vector3.ONE * size)
	_round(Vector3.UP * 0.121, 1.32, 0.242, COBBLE)
	_round(Vector3.UP * 0.247, 1.17, 0.043, PINE)
	var pose := frame.scaled_local(Vector3.ONE * 0.84)
	var shaft_end: int = _groups[MASONRY + "_shaft"].poses.size()
	var grass_start: int = _groups.get(MASONRY + "_gable", {}).get("poses", []).size()
	for i in 7:
		# Keep the planter tufts and subsequent lot details on their original stream.
		for j in 14:
			_random.randf()
		_tuft(Basis(Vector3.UP, i * 2.4).z * 0.49 + Vector3.UP * 0.25)
	trees.append({"asset": "oak", "seed": hash(pose.origin), "transform": pose, "planter": {
			MASONRY + "_shaft": Vector2i(shaft_end - 2, shaft_end),
			MASONRY + "_gable": Vector2i(grass_start, _groups[MASONRY + "_gable"].poses.size())}})


func _blooms(at: Vector3, width: float, tint: Color) -> void:
	var n := ceili(width / 0.19)
	for i in n:
		var peak := _random.randf_range(0.091, 0.22)
		var p := at + Vector3(width * ((i + 0.5) / n - 0.5), peak * 0.53, 0)
		_rock(p, Vector3(0.311, peak * 2.3, 0.383), MOSS if i % 2 else PINE)
		_rock(p + Vector3(0, peak * 0.93, 0.09), Vector3(0.143, 0.13, 0.126), tint)
		if i % 3 == 1:
			_rock(p + Vector3(0.044, -0.104, 0.15), Vector3(0.186, 0.28, 0.189), PINE)


func _planter(at: Vector3, w: float, flowers := GOLD) -> void:
	_wood(at, Vector3(w, 0.271, 0.36), EDGE)
	_wood(at + Vector3.UP * 0.109, Vector3(w + 0.05, 0.077, 0.407), OAK)
	_blooms(at + Vector3.UP * 0.15, w, flowers)


func _basin(at: Vector3, d: float, contents: Color) -> Vector3:
	_put("cap", at + Vector3.UP * 0.36 * d, Vector3(1, 0.75, 1) * d, EDGE,
			MASONRY, Basis(Vector3.BACK, PI))
	for i in 2:
		_round(at + Vector3.UP * (0.122 + i * 0.509) * d, (0.731 + i * 0.27) * d, 0.078 * d, IRON)
	var rim := at + Vector3.UP * d * 0.734
	_round(rim, d * 0.875, 0.025, contents)
	return rim


func _wash_tub(at: Vector3) -> void:
	var rim := _basin(at, 0.61, WATER)
	var tilt := Basis(Vector3.RIGHT, -0.36)
	var plank := rim + Vector3(0, 0.089, -0.132)
	_wood(plank, Vector3(0.309, 0.583, 0.056), EDGE, tilt)
	for i in 7:
		_wood(plank + tilt * Vector3(0, i * 0.041 - 0.051, 0.034), Vector3(0.257, 0.022, 0.026), LIME, tilt)
	_wood(plank + tilt.y * 0.234, Vector3(0.355, 0.053, 0.075), OAK, tilt)
	var towel := _tone(COOL.lightened(0.19))
	_box(rim + Vector3(0, 0.037, 0.223), Vector3(0.244, 0.044, 0.21), towel)
	_box(rim + Vector3(0, -0.083, 0.314), Vector3(0.244, 0.241, 0.041), towel)
	for i in 2:
		_box(rim + Vector3(0, -0.121 - i * 0.04, 0.335), Vector3(0.242, 0.017, 0.008), PARCHMENT)
	for i in 7:
		var p := rim + Vector3(0.163 * cos(2.4 * i), 0.015, 0.077 + 0.085 * sin(2.4 * i))
		_put("rock", p, Vector3(0.119, 0.081, 0.105), PARCHMENT.lightened(0.75))


func _tub(at: Vector3, d: float, flowers := false) -> void:
	_basin(at, d, BEAM if flowers else WATER)
	if flowers:
		_blooms(at + Vector3.UP * d * 0.76, d, WINE.lightened(0.11))
	else:
		var grip := at + Vector3.UP * (d * 1.14)
		for side: int in [-1, 1]:
			_rod(grip + Vector3.RIGHT * 0.14 * side, at + Vector3(0.486 * side, 0.64, 0) * d, 0.034, IRON)
		_wood(grip, Vector3(0.31, 0.073, 0.057), OAK)


func _stack(at: Vector3) -> void:
	for i in 9:
		var row := 0 if i < 4 else (1 if i < 7 else 2)
		var x: float = i - [1.5, 5, 7.5][row]
		var p := at + Vector3(x * 0.233, 0.119 + row * 0.21, _random.randf_range(-0.075, 0.055))
		var turn := Basis(Vector3.RIGHT, PI / 2)
		_put("shaft", p, Vector3(0.24, 0.75, 0.24), _tone(OAK), TIMBER, turn)
		_put("shaft", p + Vector3.BACK * 0.378, Vector3(0.195, 0.017, 0.195), _tone(LIME), TIMBER, turn)


func _bale(at: Vector3) -> void:
	_box(at + Vector3.UP * 0.33, Vector3(0.95, 0.65, 0.71), _tone(GOLD))
	for side: int in [-1, 1]:
		_wood(at + Vector3(0.27 * side, 0.33, 0), Vector3(0.055, 0.692, 0.728), OAK)


func _rod(a: Vector3, b: Vector3, width: float, tint := OAK) -> void:
	var delta := b - a
	var turn := Basis(Quaternion(Vector3.UP, delta.normalized()))
	_wood((a + b) * 0.5, Vector3(width, delta.length(), width), tint, turn)


func _swag(a: Vector3, b: Vector3, laundry := false) -> void:
	# Hang everything from the same sagging rope, including the clothes pegs.
	var base := frame
	var span := b - a
	var width := Vector2(span.x, span.z).length()
	frame *= Transform3D(Basis(Vector3.UP, -atan2(span.z, span.x)), a)
	var count := maxi(2, roundi(width / (0.71 if laundry else 0.59)))
	var start := Vector3.ZERO
	for i in count:
		var t := (i + 1.0) / count
		var end := Vector3(width * t, span.y * t - 0.32 * width * t * (1.0 - t), 0)
		_beam(start, end, 0.033, 0.036, OAK)
		var tie := (start + end) * 0.5
		var color: Color = [PARCHMENT, WINE, COOL, GOLD, PINE][i % 5]
		if laundry:
			_garment(tie, i, color, atan2(end.y - start.y, end.x - start.x))
		elif i % 4 == 1:
			_rod(tie, tie + Vector3.DOWN * 0.19, 0.033, IRON)
			var lamp := tie + Vector3.DOWN * 0.33
			_put("shaft", lamp, Vector3(0.203, 0.28, 0.203), EMBER, LAMP)
			for h in [-0.16, 0.16]:
				_round(lamp + Vector3.UP * h, 0.289, 0.1, IRON, "cap")
		else:
			var tilt := Basis(Vector3.BACK, PI + atan2(end.y - start.y, end.x - start.x))
			_put("gable", tie + tilt.y * 0.215, Vector3(0.411, 0.46, 0.035), color, MASONRY, tilt)
		start = end
	frame = base


func _garment(tie: Vector3, i: int, color: Color, slope: float) -> void:
	var turn := Basis(Vector3.BACK, slope * 0.78) * Basis(Vector3.RIGHT, 0.21 * sin(i + 0.5))
	var shirt := i % 3 == 0
	var width := 0.38 if shirt else 0.49
	var h := _random.randf_range(0.52, 0.81)
	if i % 3 == 2:
		_box(tie - turn.y * 0.12, Vector3(0.47, 0.25, 0.061), color, turn)
		for side: int in [-1, 1]:
			var leg := turn * Basis(Vector3.BACK, 0.071 * side)
			_box(tie + turn * Vector3(side * 0.1, -0.18, 0) - leg.y * 0.283,
					Vector3(0.2, 0.58, 0.054), color, leg)
	else:
		for j in 4:
			var p := tie + turn * Vector3((j - 1.5) * width / 4, -0.5 * h, (j % 2) * 0.038)
			_box(p, Vector3(width / 4 + 0.018, h, 0.06), _tone(color, 0.04), turn)
	for side: int in [-1, 1]:
		if shirt:
			_box(tie + turn * Vector3(side * 0.235, -0.152, 0), Vector3(0.157, 0.28, 0.059),
					color, turn * Basis(Vector3.BACK, side * 0.43))
		_wood(tie + Vector3(side * 0.143, 0.009, 0.029), Vector3(0.04, 0.14, 0.071), EDGE)


func _wheel(p: Vector3, r: float) -> void:
	_put("shaft", p, Vector3(0.22, 0.33, 0.22), OAK, TIMBER, Basis(Vector3.BACK, PI / 2))
	for i in 12:
		var turn := Basis(Vector3.RIGHT, TAU * i / 12)
		_wood(p + turn.y * (r - 0.05), Vector3(0.121, 0.119, r * 0.5), EDGE, turn)
		_box(p + turn.y * r, Vector3(0.128, 0.034, r * 0.54), IRON, turn)
		if i % 2 == 0:
			_wood(p + turn.y * r * 0.5, Vector3(0.061, r, 0.073), OAK, turn)


func _cart(hay := false) -> void:
	_wood(Vector3(0, 0.58, 0), Vector3(1.76, 0.147, 0.13))
	_wood(Vector3(0, 0.69, 0), Vector3(1.3, 0.15, 1.69), EDGE)
	for side: int in [-1, 1]:
		_wheel(Vector3(side * 0.805, 0.58, 0), 0.56)
		_rod(Vector3(0.5 * side, 0.646, 0), Vector3(0.41 * side, 0.22, 2.08), 0.112)
		_wood(Vector3(0.43 * side, 0.189, 1.58), Vector3(0.104, 0.37, 0.098), BEAM)
		for end: int in [-1, 1]:
			_wood(Vector3(0.641 * side, 0.935, 0.74 * end), Vector3(0.072, 0.63, 0.094))
		for j in 2:
			_wood(Vector3(0.605 * side, 0.857 + j * 0.19, 0), Vector3(0.064, 0.145, 1.62), _tone(EDGE))
			_wood(Vector3(0, 0.857 + j * 0.19, 0.8 * side), Vector3(1.18, 0.146, 0.071), _tone(EDGE))
	if hay:
		_bale(Vector3(0, 0.757, -0.35))
		_bale(Vector3(0, 0.757, 0.37))
	else:
		_crate(Vector3(-0.14, 0.756, -0.33), 0.79)
		for side: int in [-1, 1]:
			var p := Vector3(0.267 * side, 1.041, 0.407)
			_rock(p, Vector3(0.538, 0.723, 0.577), PARCHMENT)
			_round(p + Vector3.UP * 0.357, 0.199, 0.136, OAK, "cap")
			_round(p + Vector3.UP * 0.423, 0.246, 0.113, PARCHMENT, "bell")


# Arm pivots carry the hand, sleeve and prop together. The walker also has
# separate boots and shins so the load can rise while a foot stays planted.
func _figure(at: Vector3, angle: float, cloth: Color, pose: Pose, size := 1.0, walking := false) -> void:
	var base := frame
	frame *= Transform3D(Basis(Vector3.UP, deg_to_rad(angle)).scaled_local(Vector3.ONE * size), at)
	var apron := pose in [Pose.SELL, Pose.SMITH]
	var straw := pose in [Pose.HERD, Pose.PORTER, Pose.COURIER]
	var scarf := OAK if apron else cloth.darkened(0.23)
	var skin := Color("c79567")
	var phase := fposmod(frame.origin.x * 1.51 + frame.origin.z * 0.17, 5.38)
	var body: Motion.Joint
	var live := (playable or populate_people) and not walking and pose != Pose.HOUSEHOLDER
	# The inspection entry needs the same housing demand without running AI.
	if not walking and pose != Pose.HOUSEHOLDER:
		_workstations.append(frame.origin)
	if live:
		motion.begin_worker(frame, Pose.keys()[pose])
	if live or walking or pose in [Pose.COURIER, Pose.HOUSEHOLDER]:
		body = motion.pivot(Action.WALK, frame, Vector3.ZERO)
	for side: int in [-1, 1]:
		var foot := Vector3(side * Motion.STANCE, 0.084, 0.0 if body else side * 0.073)
		if body:
			_moving = motion.pivot(Action.BOOT, frame, foot, side, body)
		_put("block", foot + Vector3.BACK * 0.055, Vector3(0.155, 0.153, 0.28), BEAM)
		if body:
			_moving = motion.pivot(Action.LEG, frame, foot, side, _moving)
		_round(foot + Vector3.UP * 0.21, 0.164, 0.42, OAK, "cap")
		_round(foot + Vector3.UP * 0.307, 0.183, 0.093, BEAM)
	if pose == Pose.PORTER:
		body = motion.pivot(Action.LOAD, frame, Vector3.UP * 0.54, phase, body)
	_moving = body
	_put("cap", Vector3(0, 0.543, 0), Vector3(0.58, 0.58, 0.481), cloth)
	_put("cap", Vector3(0, 0.969, 0), Vector3(0.5, 0.445, 0.376), cloth, MASONRY, Basis(Vector3.BACK, PI))
	if apron:
		_box(Vector3(0, 0.732, 0.198), Vector3(0.331, 0.62, 0.043), OAK, Basis(Vector3.RIGHT, -0.116))
	_put("shaft", Vector3(0, 0.811, 0), Vector3(0.459, 0.093, 0.405), BEAM)
	_box(Vector3(0, 0.808, 0.218), Vector3(0.121, 0.084, 0.036), BRONZE)
	_rock(Vector3(-0.205, 0.715, 0.125), Vector3(0.18, 0.222, 0.129), EDGE)
	_put("cap", Vector3(0, 1.164, 0), Vector3(0.65, 0.192, 0.482), scarf)
	_round(Vector3.UP * 1.269, 0.349, 0.109, scarf)
	# The brim and hood put the eye line in shade at street height.
	_moving = motion.pivot(Action.LOOK, frame, Vector3.UP * 1.26, phase, body)
	_put("rock", Vector3(0, 1.42, -0.024), Vector3(0.405, 0.457, 0.417), BEAM if straw else cloth)
	_put("rock", Vector3(0, 1.411, 0.117), Vector3(0.274, 0.314, 0.252), skin)
	_put("rock", Vector3(0, 1.511, 0.103), Vector3(0.325, 0.113, 0.246), BEAM)
	for side: int in [-1, 1]:
		_box(Vector3(side * 0.052, 1.428, 0.226), Vector3(0.029, 0.034, 0.017), DARK)
	_box(Vector3(0, 1.406, 0.233), Vector3(0.059, 0.078, 0.056), skin)
	if straw:
		_round(Vector3.UP * 1.55, 0.721, 0.071, GOLD)
		_round(Vector3.UP * 1.647, 0.402, 0.183, GOLD, "cap")
		_round(Vector3.UP * 1.584, 0.403, 0.063, EDGE)
	else:
		_put("cap", Vector3(0, 1.539, -0.007), Vector3(0.441, 0.192, 0.504), cloth)
		_put("spire", Vector3(0, 1.522, -0.208), Vector3(0.311, 0.409, 0.348), cloth,
				MASONRY, Basis(Vector3.RIGHT, -2.1))
	_moving = body
	var left := Vector3(0.276, 0.819, 0.22)
	var right := Vector3(-0.295, 0.907, 0.39)
	var left_shoulder := Vector3(0.221, 1.141, 0)
	var right_shoulder := Vector3(-0.221, 1.141, 0)
	var left_arm := body
	var right_arm := body
	match pose:
		Pose.SELL:
			left_arm = motion.pivot(Action.OFFER, frame, left_shoulder, phase, body)
			_moving = left_arm
			left = Vector3(0.237, 1.023, 0.412)
			_round(left + Vector3.UP * 0.064, 0.141, 0.056, GOLD)
		Pose.PORTER, Pose.COURIER:
			left = Vector3(0.251, 0.913, 0.348)
			right = left * Vector3(-1, 1, 1)
			_crate(Vector3(0, 0.694, 0.419), 0.468)
		Pose.SMITH:
			left = Vector3(0.19, 1.117, 0.399)
			_rod(left, Vector3(-0.221, 1.163, 0.517), 0.051, IRON)
			right_arm = motion.pivot(Action.STRIKE, frame, right_shoulder, 0.0, body)
			_moving = right_arm
			var hammer_height := 0.34
			right = Vector3(-0.221, 1.2805 / size + hammer_height * 0.5, 0.368)
			_rod(right - Vector3.BACK * 0.132, right + Vector3.BACK * 0.45, 0.069)
			_put("block", right + Vector3.BACK * 0.403, Vector3(0.166, hammer_height, 0.188), IRON)
		Pose.DRINK:
			right_arm = motion.pivot(Action.SIP, frame, right_shoulder, phase, body)
			_moving = right_arm
			right = Vector3(-0.17, 1.187, 0.308)
			_mug(right, 0.75)
		Pose.HERD, Pose.HOUSEHOLDER:
			_rod(right * Vector3(1, 0, 1), right + Vector3.UP * 0.818, 0.061)
			if pose == Pose.HOUSEHOLDER:
				left_arm = motion.pivot(Action.OFFER, frame, left_shoulder, phase, body)
				_rod(right, right - Vector3.UP * 0.64, 0.061)
				_round(right - Vector3.UP * 0.74, 0.23, 0.28, GOLD, "cap")
		Pose.SHOP:
			right_arm = motion.pivot(Action.OFFER, frame, right_shoulder, phase, body)
			left = Vector3(0.39, 0.656, 0.078)
			_round(left + Vector3.DOWN * 0.239, 0.393, 0.236, EDGE)
			_round(left + Vector3.DOWN * 0.134, 0.424, 0.059, OAK)
			for side: int in [-1, 1]:
				_rod(left, left + Vector3(0, -0.133, side * 0.16), 0.03)
				_rock(left + Vector3(side * 0.075, -0.092, 0), Vector3(0.17, 0.158, 0.191), GOLD)
	for hand: Vector3 in [left, right]:
		var side := signf(hand.x)
		var shoulder := left_shoulder if side > 0 else right_shoulder
		_moving = left_arm if side > 0 else right_arm
		var elbow := shoulder.lerp(hand, 0.52) + Vector3(side * 0.093, -0.122, -0.043)
		_taper(shoulder, elbow, 0.194, cloth)
		_taper(elbow, hand, 0.145, PARCHMENT if apron else scarf)
		_rock(hand, Vector3(0.13, 0.15, 0.134), skin)
	motion.worker = null
	_moving = null
	frame = base


func _taper(a: Vector3, b: Vector3, d: float, tint: Color) -> void:
	var axis := b - a
	_put("cap", (a + b) * 0.5, Vector3(d, axis.length() + 0.077, d), tint,
			MASONRY, Basis(Quaternion(Vector3.UP, axis.normalized())))


func _mug(p: Vector3, s := 1.0) -> void:
	_round(p, 0.189 * s, 0.244 * s, EDGE)
	_round(p + Vector3.UP * 0.118 * s, 0.199 * s, 0.055 * s, PARCHMENT)
	_round(p + Vector3.DOWN * 0.085 * s, 0.205 * s, 0.033 * s, BRONZE)
	_box(p + Vector3.RIGHT * 0.114 * s, Vector3(0.076, 0.132, 0.045) * s, BRONZE)


func _fire(at: Vector3, d: float) -> void:
	_round(at + Vector3.UP * d * 0.27, d, d * 0.53, IRON, "cap")
	for i in 5:
		_put("spire", at + Vector3((i - 2) * 0.135, 0.68, sin(i * 3.1) * 0.15) * d,
				Vector3(0.29, 0.65 + (i % 3) * 0.20, 0.43) * d, EMBER, LAMP,
				Basis(Vector3.BACK, (2 - i) * 0.21))


func _pennant(at: Vector3, w: float) -> void:
	_round(at + Vector3.UP * w * 0.56, 0.052 * w, w * 1.32, BRONZE)
	_round(at + Vector3.UP * w * 1.27, w * 0.113, w * 0.14, GOLD, "cap")
	for i in 8:
		var t := (i + 0.5) / 8
		var p := at + Vector3(t, 0.92 + 0.04 * cos(t * TAU), sin(t * TAU) * 0.09) * w
		_box(p, Vector3(0.126, 0.49 - 0.38 * t, 0.056) * w, GOLD if i == 1 else _tone(WINE))


func _standard(at: Vector3, w: float, color := WINE) -> void:
	_wood(at + Vector3.UP * w, Vector3(1.28, 0.088, 0.11) * w)
	for i in 7:
		var x := (i - 3) / 7.0
		_box(at + Vector3(x, absf(x) * 0.46, 0) * w,
				Vector3(0.145, 2.0 - absf(x) * 0.92, 0.068) * w, GOLD if i in [0, 6] else _tone(color))
	_box(at + Vector3(0, 0.24, 0.05) * w, Vector3(0.36, 0.36, 0.04) * w, GOLD, Basis(Vector3.BACK, PI / 4))
	_box(at + Vector3(0, 0.24, 0.075) * w, Vector3(0.16, 0.16, 0.04) * w, color, Basis(Vector3.BACK, PI / 4))


func _lancet(p: Vector3, width: float, h: float, lit: bool) -> void:
	_box(p, Vector3(width + 0.16, h + 0.15, 0.136), DARK)
	var family := LAMP if lit else MASONRY
	_put("box", p + Vector3.BACK * 0.075, Vector3(width, h, 0.044), EMBER if lit else LEAD, family)
	_put("gable", p + Vector3(0, h * 0.5 + width * 0.32, 0.07), Vector3(width, width * 0.69, 0.065),
			EMBER if lit else LEAD, family)
	_box(p + Vector3(0, -h * 0.5, 0.1), Vector3(width + 0.33, 0.12, 0.31), ASH)
	_box(p + Vector3(0, 0.12, 0.12), Vector3(0.06, h + 0.3, 0.065), IRON)
	_box(p + Vector3(0, 0.22 * h, 0.12), Vector3(width, 0.07, 0.06), IRON)


func _colonnade(length: float, bays: int, height: float, tint: Color) -> void:
	var dx := length / bays
	for i in bays + 1:
		var x := -0.5 * length + i * dx
		_round(Vector3(x, height * 0.5, 0), 0.4, height, tint)
		for y in [0.18, height - 0.18]:
			_put("block", Vector3(x, y, 0), Vector3(0.65, 0.38, 0.65), ASH)
		if i < bays:
			_arch(Vector3(x + dx * 0.5, height - 0.08, 0), dx * 0.5, 0.24, 0.48, tint, 5)


func _fence(a: Vector2, b: Vector2, h := 1.05) -> void:
	var base := frame
	var delta := b - a
	var turn := Basis(Vector3.UP, -delta.angle())
	frame *= Transform3D(turn, Vector3(a.x, 0, a.y))
	var length := delta.length()
	var n := ceili(length / 1.68)
	for i in n + 1:
		_wood(Vector3(length * i / n, h * 0.51, 0), Vector3(0.147, h * 1.08, 0.144), OAK)
	for y in [0.34, 0.81]:
		_wood(Vector3(length * 0.5, y * h, 0), Vector3(length, 0.133, 0.123), EDGE)
	frame = base
