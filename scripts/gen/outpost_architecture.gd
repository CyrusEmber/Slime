@tool
extends RefCounted

## Local metres. Each façade faces +Z. Repeated pieces share an instanced mesh and a weather response.
const Batch = preload("res://scripts/environment/mesh_batch.gd")
const Buildings := preload("res://scripts/pcg/settlement_buildings.gd")
const TIMBER := "outpost_wood"
const MASONRY := "outpost_masonry"
const LAMP := "lamp"
const OAK := Color("674535")
const BEAM := Color("39282a")
const EDGE := Color("86604a")
const IRON := Color("292734")
const SLATE := Color("49485b")
const STONE := Color("80726b")
const ASH := Color("a69987")
const LIME := Color("b39c81")
const BRONZE := Color("b57c42")
const DARK := Color("201a23")
const EMBER := Color("ffb761")
const EAVE := 1.9 / sqrt(2.0)
const GATE_HOUSE_X := 2.45

var frame := Transform3D.IDENTITY
var buildings := Buildings.new()
var weather_cover: Array[AABB] = []
var drip_edges: Array[PackedVector3Array] = []
var curtain: Array[AABB] = []
var _groups := {}
## The cut stone is immutable after upload. PrimitiveMesh lazily creates its
## surface, so builders on different workers retain their own primitives.
const STONE_REVISION := 1
static var _stone_lock := Mutex.new()
static var _stone_ref: WeakRef
static var _stone_revision := -1
var _shapes := {}
var _random := RandomNumberGenerator.new()
var _glow := StandardMaterial3D.new()


func _init() -> void:
	_random.seed = 2167
	_glow.albedo_color = EMBER
	_glow.emission_enabled = true
	_glow.emission = EMBER
	_glow.emission_energy_multiplier = 1.55
	_shapes.box = BoxMesh.new()
	_shapes.block = _stone_module()
	var gable := PrismMesh.new()
	gable.size = Vector3.ONE
	_shapes.gable = gable
	for shape in ["shaft", "spire", "cap", "bell"]:
		var piece := CylinderMesh.new()
		piece.radial_segments = 12 if shape in ["shaft", "bell"] else 8
		piece.rings = 0
		piece.height = 1.0
		piece.bottom_radius = 0.5
		piece.top_radius = {"shaft": 0.5, "spire": 0.012, "cap": 0.31, "bell": 0.22}[shape]
		_shapes[shape] = piece


static func _stone_module(revision := STONE_REVISION) -> ArrayMesh:
	_stone_lock.lock()
	var result: ArrayMesh
	if _stone_ref and revision == _stone_revision:
		result = _stone_ref.get_ref()
	if not result:
		result = _cut_stone()
		_stone_ref = weakref(result)
		_stone_revision = revision
	_stone_lock.unlock()
	return result


## Chamfer the arrises on the masonry module so the grazing light picks out individual stones.
static func _cut_stone() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var axes := [Vector3.RIGHT, Vector3.UP, Vector3.BACK]
	var corners := [Vector2(-1,-1), Vector2(1,-1), Vector2(1,1), Vector2(-1,1)]
	const INSET := 0.456
	for axis in 3:
		var a: Vector3 = axes[axis]
		var b: Vector3 = axes[(axis + 1) % 3]
		var c: Vector3 = axes[(axis + 2) % 3]
		for side: int in [-1, 1]:
			var face := PackedVector3Array()
			for point: Vector2 in corners:
				face.append(a * side * 0.5 + (b * point.x + c * point.y) * INSET)
			_face(surface, face)
			for other: int in [-1, 1]:
				var u := a * side * 0.5 + b * other * INSET
				var v := a * side * INSET + b * other * 0.5
				var rim := c * INSET
				_face(surface, [u + rim, v + rim, v - rim, u - rim])
	for x: int in [-1, 1]:
		for y: int in [-1, 1]:
			for z: int in [-1, 1]:
				var p := Vector3(x, y, z) * INSET
				_face(surface, [p + Vector3.RIGHT * x * (0.5 - INSET),
						p + Vector3.UP * y * (0.5 - INSET), p + Vector3.BACK * z * (0.5 - INSET)])
	surface.index()
	return surface.commit()


static func _face(surface: SurfaceTool, points: PackedVector3Array) -> void:
	var n := (points[1] - points[0]).cross(points[2] - points[0]).normalized()
	if n.dot(points[0]) < 0:
		points.reverse()
		n = -n
	for i in range(1, points.size() - 1):
		for j in [0, i + 1, i]:
			surface.set_normal(n)
			surface.add_vertex(points[j])


func _put(shape: String, at: Vector3, size: Vector3, color: Color, family := MASONRY,
		rotation := Basis.IDENTITY) -> void:
	var key := family + "_" + shape
	if not _groups.has(key):
		_groups[key] = {"family": family, "mesh": _shapes[shape],
				"poses": [] as Array[Transform3D], "tints": PackedColorArray()}
	var group: Dictionary = _groups[key]
	group.poses.append(frame * Transform3D(rotation.scaled_local(size), at))
	group.tints.append(color.srgb_to_linear())


func _beam(a: Vector3, b: Vector3, width: float, depth: float, color := BEAM, family := TIMBER) -> void:
	var delta := b - a
	var turn := Basis(Vector3.BACK, atan2(delta.y, delta.x))
	_put("box", (a + b) * 0.5, Vector3(delta.length() + 0.008, width, depth), color, family, turn)


func _tone(color: Color, variation := 0.12) -> Color:
	var v := _random.randf_range(1.0 - variation, 1.0 + variation)
	return Color(color.r * v, color.g * v, color.b * v)


func _draw_groups() -> Dictionary:
	return _groups


func attach(host: Node3D) -> void:
	_attach_buildings(host)
	attach_batches(host, _draw_groups(), _glow)


func _attach_buildings(host: Node3D) -> void:
	buildings.attach(host)


static func attach_batches(host: Node3D, batches: Dictionary, glow: Material) -> void:
	var activity := preload("res://scripts/activity/runtime.gd").find(host)
	for key: String in batches:
		var group: Dictionary = batches[key]
		var material := glow if group.family == LAMP else null
		var custom: PackedColorArray = group.get("custom_data", PackedColorArray())
		if not custom.is_empty():
			custom.resize(group.poses.size())
		var batch := Batch.build(group.mesh, material, group.poses, group.tints, custom)
		if activity:
			activity.residency.batch(batch.multimesh)
		batch.name = key
		batch.set_meta("surface", group.family)
		if group.family == LAMP:
			batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		host.add_child(batch)


static func bind(host: Node3D, library: RefCounted, finish_prefix := "", extra_layers := 0) -> void:
	for batch in host.get_children():
		if not batch.has_meta("surface"):
			continue
		var family: String = batch.get_meta("surface")
		if family != LAMP:
			var material: ShaderMaterial = library.get_material(finish_prefix + family)
			material.set_shader_parameter("use_vertex_tint", true)
			material.set_shader_parameter("joinery", 1.0 if family == TIMBER else 2.0)
			batch.material_override = material
			if extra_layers:
				batch.layers |= extra_layers


func _wall(at: Vector3, width: float, height: float, thickness: float, rows: int,
		stone := STONE, facing := "block", opening := Rect2()) -> void:
	var dy := height / rows
	var count := maxi(1, roundi(width / (dy * 1.83)))
	var dx := width / count
	_wall_piece("box", at, Vector3(width - 0.026, height - 0.018, thickness * 0.88), DARK, opening)
	for row in rows:
		var x := -width * 0.5
		for col in count + row % 2:
			var w := dx * 0.5 if row % 2 and col in [0, count] else dx
			var pos := at + Vector3(x + w * 0.5, (row + 0.5) * dy - height * 0.5, 0)
			var depth := thickness * _random.randf_range(0.97, 1.04)
			_wall_piece(facing, pos, Vector3(w - 0.009, dy - 0.009, depth), _tone(stone), opening)
			x += w


## Cut the backing, each stone and the solid wall on the same plane.
## Draw depth and tint once per original stone so the gate keeps its seed.
func _wall_piece(shape: String, at: Vector3, size: Vector3, color: Color, opening: Rect2) -> void:
	if not opening.has_area():
		_put(shape, at, size, color)
		return
	for part in _cut_wall(at, size, opening):
		_put(shape, part.get_center(), part.size, color)


func _cut_wall(at: Vector3, size: Vector3, opening: Rect2) -> Array[AABB]:
	var bounds := AABB(at - size/2, size)
	var area := Rect2(bounds.position.x, bounds.position.y, size.x, size.y)
	var cut := area.intersection(opening)
	if not cut.has_area():
		return [bounds]
	var parts: Array[AABB] = []
	var strips := [
		Rect2(area.position.x, area.position.y, size.x, cut.position.y - area.position.y),
		Rect2(area.position.x, cut.end.y, size.x, area.end.y - cut.end.y),
		Rect2(area.position.x, cut.position.y, cut.position.x - area.position.x, cut.size.y),
		Rect2(cut.end.x, cut.position.y, area.end.x - cut.end.x, cut.size.y),
	]
	for strip: Rect2 in strips:
		if strip.size.x > 0.001 and strip.size.y > 0.001:
			parts.append(AABB(Vector3(strip.position.x, strip.position.y, bounds.position.z),
					Vector3(strip.size.x, strip.size.y, size.z)))
	return parts


func _deck_wall(at: Vector3, size: Vector3, courses: int, opening := Rect2()) -> void:
	_wall(at, size.x, size.y, size.z, courses, STONE, "block", opening)
	for part in _cut_wall(at, size, opening):
		curtain.append(frame * part)


func _round_window(at: Vector3, radius: float, lit: bool) -> void:
	var axis := Basis(Vector3.RIGHT, PI * 0.5)
	# Seat the reveal into the blockwork, including the slightly recessed mortar.
	_put("shaft", at - Vector3.BACK * 0.075, Vector3(2.26 * radius, 0.165, 2.26 * radius), IRON, MASONRY, axis)
	_put("shaft", at, Vector3(2, 0.16, 2) * radius, EMBER if lit else DARK, LAMP if lit else MASONRY, axis)
	for i in 16:
		var a := i * TAU / 16.0
		var v := Vector3(cos(a), sin(a), 0)
		var next := Vector3(cos(a + TAU / 16), sin(a + TAU / 16), 0)
		var p := at + Vector3.BACK * 0.035
		_beam(p + v * radius, p + next * radius, radius * 0.18, 0.09, ASH, MASONRY)
		if i % 2 == 0:
			_beam(p, p + v * radius, 0.027, 0.042, IRON, MASONRY)
		_beam(p + v * radius * 0.58, p + next * radius * 0.58, 0.025, 0.04, BRONZE, MASONRY)


func _door(canopy: bool) -> void:
	_put("box", Vector3(0, 0.671, 0.015), Vector3(0.83, 1.36, 0.11), DARK)
	for i in 6:
		_put("box", Vector3((i - 2.5) * 0.11, 0.63, 0.08), Vector3(0.104, 1.25, 0.05), _tone(OAK), TIMBER)
	for side: int in [-1, 1]:
		_put("box", Vector3(0.392 * side, 0.68, 0.11), Vector3(0.112, 1.36, 0.14), BEAM, TIMBER)
		_put("box", Vector3(-0.05, 0.66 + side * 0.36, 0.12), Vector3(0.58, 0.063, 0.035), IRON)
		for x in [-0.277, -0.087, 0.143]:
			_put("block", Vector3(x, 0.66 + side * 0.36, 0.146), Vector3.ONE * 0.028, BRONZE)
	_put("block", Vector3(0, 0.044, 0.135), Vector3(0.97, 0.09, 0.31), STONE)
	_put("box", Vector3(0.214, 0.65, 0.147), Vector3(0.085, 0.135, 0.06), BRONZE)
	_put("box", Vector3(0, 1.38, 0.11), Vector3(1.04, 0.13, 0.23), OAK, TIMBER)
	if canopy:
		# Project the overhang at the low edge of the seven sloped boards.
		weather_cover.append(frame * AABB(Vector3(-0.653, 1.45, 0), Vector3(1.306, 0, 0.60)))
		for i in 7:
			_put("box", Vector3((i - 3) * 0.187, 1.568, 0.275), Vector3(0.183, 0.077, 0.66),
					_tone(SLATE), MASONRY, Basis(Vector3.RIGHT, 0.343))
		for side: int in [-1, 1]:
			_put("box", Vector3(0.466 * side, 1.304, 0.264), Vector3(0.082, 0.082, 0.488),
					BEAM, TIMBER, Basis(Vector3.RIGHT, -0.492))
		_put("box", Vector3(0, 1.409, 0.559), Vector3(1.371, 0.1, 0.104), BEAM, TIMBER)
		for side: int in [-1, 1]:
			_put("box", Vector3(side * 0.517, 1.409, 0.565), Vector3(0.078, 0.111, 0.107), IRON)


func _building(role: String, w: float, d: float, h: float, tint: Color, party := -1) -> Buildings.House:
	return buildings.build(frame, role, _random.seed, Vector3(w, h, d), tint, party)


func _pitch(model: Buildings.House, rise: float, wall: Color, cover: Color, crosswise := false) -> void:
	var w := model.room.depth if crosswise else model.room.width
	var d := model.room.width if crosswise else model.room.depth
	var h := model.room.height
	var turn := Basis(Vector3.UP, PI/2) if crosswise else Basis.IDENTITY
	model.pitched(w, d, h, rise, wall, cover, turn)
	var span := Vector3(w + 0.58, 0, d + 0.64)
	weather_cover.append(frame * Transform3D(turn, Vector3.UP * (h + 0.11)) * AABB(-span/2, span))


func house(at: Vector3, height: float, variant: int, tower := false) -> void:
	# Doors on the outer rows face the street. The gate pair must turn away
	# from the palisade. Keep the original footprint and north-south ridge.
	var across := absf(at.x) > 5
	var yaw := -signf(at.x) * PI/2 if across else (PI if at.z > -2 and at.x else 0.0)
	frame = Transform3D(Basis(Vector3.UP, yaw), at)
	var size := Vector3(2.3, height, 1.92) if across else Vector3(1.92, height, 2.3)
	var model := buildings.build(frame, "bell" if tower else "deck",
			hash([_random.seed, variant]), size, _tone(LIME, 0.1))
	if tower:
		_belfry(height)
	else:
		var rise := 1.77 + 0.235 * (variant % 4)
		model.pitched(1.92, 2.3, height, rise, LIME, SLATE, frame.basis.inverse())
		if variant % 3 != 1:
			var stack := Vector3(-0.57 if variant % 2 else 0.57, height + rise - 0.52, -0.52)
			model.add("chimney", frame.basis.inverse() * stack, Vector3(0.72, 1, 0.72))
		weather_cover.append(frame * model.porch_cover)
		var porch := model.porch_cover
		var lip := Vector3(porch.position.x, porch.position.y, porch.end.z)
		drip_edges.append(PackedVector3Array([frame * lip, frame * porch.end]))
		var span := Vector3(2.5, 0.0, 2.94)
		weather_cover.append(AABB(at + Vector3.UP * height - span/2, span))
		for side in [-1, 1]:
			var edge := at + Vector3(side * span.x * 0.5, height, 0)
			var run := Vector3.BACK * span.z * 0.5
			# The hood intercepts runoff above side-facing doors.
			if across and side == -signf(at.x):
				var gap := Vector3.BACK * porch.size.x * 0.5
				drip_edges.append(PackedVector3Array([edge - run, edge - gap]))
				drip_edges.append(PackedVector3Array([edge + gap, edge + run]))
			else:
				drip_edges.append(PackedVector3Array([edge - run, edge + run]))
	frame = Transform3D.IDENTITY


## Two circular arcs meet at the crown. Each voussoir follows its own tangent.
func _arch(center: Vector3, radius: float, thickness: float, depth: float, color: Color, cuts := 9) -> void:
	for sign_x: int in [-1, 1]:
		var last := center + Vector3.RIGHT * sign_x * radius
		for i in range(1, cuts + 1):
			var angle := i * PI / (3.0 * cuts)
			var next := center + Vector3(sign_x * (2.0 * cos(angle) - 1.0), 2.0 * sin(angle), 0) * radius
			var offset := next - last
			_put("block", (last + next) * 0.5, Vector3(offset.length() + 0.006, thickness, depth),
					_tone(color, 0.065), MASONRY, Basis(Vector3.BACK, atan2(offset.y, offset.x)))
			last = next


func _pinnacle(at: Vector3, height: float) -> void:
	_put("block", at, Vector3(0.24, 0.24, 0.24), ASH)
	_put("spire", at + Vector3.UP * height * 0.52, Vector3(0.34, height, 0.34), SLATE)
	_put("shaft", at + Vector3.UP * height, Vector3(0.043, 0.34, 0.043), BRONZE)
	_put("cap", at + Vector3.UP * (height + 0.14), Vector3(0.094, 0.096, 0.094), BRONZE)


func _belfry(h: float, back_against_gable := false) -> void:
	var base := frame
	var drum := buildings.shell(base, "belfry")
	drum.render = STONE
	drum.light = "rose_light"
	var slab := Vector3(2.31, 0.19, 2.53)
	for y in [h, h + 1.51, h + 3.86]:
		_put("block", Vector3.UP * y, slab, ASH)
		_put("block", Vector3.UP * (y - 0.155), Vector3(2.13, 0.16, 2.39), STONE)
	for i in 4:
		var rot := Basis(Vector3.UP, i * PI * 0.5)
		frame = base * Transform3D(rot, rot.z * 1.065)
		var wall_face := 2.27 / 2.0 if i % 2 == 0 else 1.98 / 2.0
		var half := 0.99 if i % 2 == 0 else 1.135
		drum.frame = Transform3D(rot, rot.z * wall_face)
		var lights := [] if back_against_gable and i == 2 else [0.0]
		drum._strip(-half, half, h, h + 1.51, lights, h + 0.72, Vector2.ONE * 1.03)
		_arch(Vector3(0, h + 2.4, 0), 0.767, 0.19, 0.2, ASH)
		_put("block", Vector3(0.92, h + 2.68, 0.065), Vector3(0.36, 2.48, 0.36), STONE)
		for side: int in [-1, 1]:
			_put("shaft", Vector3(side * 0.75, h + 2.0, 0.083), Vector3(0.154, 0.86, 0.154), ASH)
			_put("cap", Vector3(side * 0.75, h + 2.4, 0.083), Vector3(0.244, 0.15, 0.244), STONE)
		_pinnacle(Vector3(0.92, h + 4.0, 0.03), 1.45)
	frame = base
	_put("shaft", Vector3.UP * (h + 3.18), Vector3(0.077, 1.1, 0.077), IRON)
	_put("bell", Vector3.UP * (h + 2.53), Vector3(0.81, 0.69, 0.81), BRONZE)
	_put("shaft", Vector3.UP * (h + 2.19), Vector3(0.89, 0.09, 0.89), BRONZE)
	_put("cap", Vector3.UP * (h + 2.09), Vector3(0.16, 0.23, 0.16), IRON)
	var cap := Vector3.UP * (h + 3.95)
	# The stone slab above the open bell chamber shelters the bell.
	weather_cover.append(frame * AABB(Vector3.UP * (h + 3.86) - slab * 0.5, slab))
	_put("cap", cap + Vector3.UP * 0.29, Vector3(3.08, 0.61, 3.08), IRON)
	_put("spire", cap + Vector3.UP * 2.15, Vector3(1.94, 3.24, 1.94), SLATE)
	for i in 8:
		var turn := Basis(Vector3.UP, i * PI / 4)
		var brace := Basis(Vector3.RIGHT, -atan2(0.94, 3.24))
		_put("box", cap + turn * Vector3(0, 2.15, 0.486), Vector3(0.044, 3.4, 0.044), EDGE, MASONRY, turn * brace)
	_pinnacle(cap + Vector3.UP * 3.74, 0.49)


func _lantern(at: Vector3) -> void:
	_put("box", at + Vector3(0, 0.27, -0.15), Vector3(0.065, 0.07, 0.39), IRON)
	_put("shaft", at + Vector3.UP * 0.195, Vector3(0.03, 0.14, 0.03), BRONZE)
	_put("shaft", at, Vector3(0.162, 0.246, 0.162), EMBER, LAMP)
	for side: int in [-1, 1]:
		_put("cap", at + Vector3.UP * side * 0.14, Vector3(0.245, 0.087, 0.245), IRON)
		for z: int in [-1, 1]:
			_put("box", at + Vector3(0.063 * side, 0, 0.063 * z), Vector3(0.024, 0.257, 0.024), BRONZE)


func gate() -> void:
	# The open passage keeps the original 1.68 m clear width below the spring line.
	for side: int in [-1, 1]:
		var x: float = side * 1.43
		_wall(Vector3(x, 1.66, 0), 1.15, 3.32, 0.75, 13)
		_wall(Vector3(x, 3.53, 0), 0.83, 0.45, 0.62, 2)
		for y in [0.23, 2.27, 3.30]:
			_put("block", Vector3(x, y, 0), Vector3(1.17, 0.175, 0.88), ASH)
		for offset in [0.925, 1.132, 1.847]:
			var column := Vector3(side * offset, 1.24, 0.44)
			_put("shaft", column, Vector3(0.157, 2.07, 0.157), STONE)
			for y in [0.33, 2.16]:
				_put("cap", Vector3(column.x, y, 0.44), Vector3(0.224, 0.154, 0.224), ASH)
		_pinnacle(Vector3(side * 1.77, 3.66, 0.25), 1.13)
		_lantern(Vector3(side * 1.467, 1.745, 0.671))
		# Upright door leaves sit behind the jamb. Their iron straps face the passage.
		for j in 5:
			_put("box", Vector3(side * 0.912, 1.08, -0.12 - j * 0.148), Vector3(0.123, 2.16, 0.142), _tone(OAK), TIMBER)
		for y in [0.24, 1.10, 1.93]:
			_put("box", Vector3(side * 0.846, y, -0.405), Vector3(0.022, 0.087, 0.71), IRON)
		# Twin faded pennants and the villagers' split sun emblem.
		var flag := Vector3(side * 2.20, 2.47, 0.347)
		_put("box", flag + Vector3.UP * 0.68, Vector3(0.81, 0.054, 0.066), IRON)
		for i in 24:
			var length := 1.12 + 0.025 * absf(i - 11.5)
			var fabric := Color("743637").darkened(0.1 + 0.095 * sin(i * 0.53))
			_put("box", flag + Vector3((i-11.5) * 0.022, 0.675-length*0.5, 0.018*cos(i*0.53)),
					Vector3(0.0225, length, 0.044), fabric, TIMBER)
		for edge: int in [-1, 1]:
			_put("box", flag + Vector3(edge * 0.244, -0.017, 0.045), Vector3(0.012, 1.32, 0.012), BRONZE)
			_put("cap", flag + Vector3(edge * 0.384, 0.68, 0), Vector3(0.107, 0.106, 0.107), BRONZE)
		for i in range(1, 12):
			var turn := Basis(Vector3.BACK, i * TAU / 12)
			_put("box", flag + turn * Vector3(0, -0.158, 0.061), Vector3(0.048, 0.083, 0.036), BRONZE, MASONRY, turn)
		_put("spire", flag + Vector3.BACK * 0.074, Vector3(0.144, 0.209, 0.06), EMBER)
	# Fill the spandrels above the curved opening without crossing the interior of the arch.
	for row in 7:
		var y := 2.30 + row * 0.205
		var start := sqrt(maxf(0, 1.80 * 1.80 - (y - 2.30) ** 2)) - 0.9
		for side: int in [-1, 1]:
			var width := 1.16 - start
			_put("block", Vector3(side * (start + width / 2), y + 0.107, 0),
					Vector3(width, 0.214, 0.694), _tone(STONE))
	_put("block", Vector3(0, 3.87, 0), Vector3(2.90, 0.29, 0.65), STONE)
	var crest := buildings.shell(frame.translated_local(Vector3.BACK * 0.325), "gate_rose")
	crest.add("panel", Vector3(0, 4.063, -0.325), Vector3(0.66, 0.302, 0.65), STONE)
	crest.rose_head(1.43, 3.912, 1.43, 4.544, 0.66, STONE, 0.65)
	var eave := Vector3(1.59, 3.84, 0.555)
	weather_cover.append(frame * AABB(Vector3(-eave.x, eave.y, -eave.z), Vector3(2.0 * eave.x, 0, 2.0 * eave.z)))
	for side: int in [-1, 1]:
		_beam(Vector3(eave.x * side, eave.y, 0), Vector3(0, 5.41, 0), 0.18, 2.0 * eave.z, SLATE, MASONRY)
		_beam(Vector3(1.53 * side, 3.77, 0.477), Vector3(0, 5.29, 0.477), 0.075, 0.09, ASH, MASONRY)
	_pinnacle(Vector3(0, 5.435, 0), 0.55)
	_arch(Vector3(0, 2.30, 0), 0.937, 0.189, 0.97, STONE, 12)
	_arch(Vector3(0, 2.30, 0.46), 1.081, 0.128, 0.19, IRON, 12)
	_arch(Vector3(0, 2.30, 0.48), 1.201, 0.166, 0.21, ASH, 12)
	_put("block", Vector3(0, 4.25, 0.535), Vector3(0.161, 0.311, 0.145), ASH)
	_put("shaft", Vector3(0, 3.54, -0.025), Vector3(0.029, 0.48, 0.029), IRON)
	_lantern(Vector3(0, 3.097, -0.025))


func _palisade(width: float, height: float, front: bool) -> void:
	var count := roundi(width / 0.225)
	for i in count:
		var x := (i + 0.5) * width / count - width * 0.5
		var h := height + _random.randf_range(-0.038, 0.034)
		_put("box", Vector3(x, h * 0.5, 0), Vector3(width / count - 0.009, h, 0.16), _tone(OAK, 0.21), TIMBER)
	for y in [0.42, height - 0.12]:
		_put("box", Vector3(0, y, 0), Vector3(width, 0.146, 0.239), BEAM, TIMBER)
	var bays := roundi(width / 1.8)
	for i in bays + 1:
		var x := width * (float(i) / bays - 0.5)
		_put("block", Vector3(x, height / 2, 0), Vector3(0.212, height + 0.14, 0.305), BEAM, TIMBER)
		_put("cap", Vector3(x, height + 0.128, 0), Vector3(0.38, 0.134, 0.38), IRON)
		if front and i < bays:
			var opposite := x + width / bays
			var reverse := i % 2 == 1
			_beam(Vector3(opposite if reverse else x, 0.39, 0.082),
					Vector3(x if reverse else opposite, height - 0.13, 0.082), 0.118, 0.103, EDGE)
		if front:
			for y in [0.55, height - 0.12]:
				_put("block", Vector3(x, y, 0.15), Vector3(0.25, 0.141, 0.069), IRON)
				_put("block", Vector3(x, y, 0.18), Vector3.ONE * 0.072, BRONZE)
	if front:
		_wall(Vector3(0, 0.254, 0.014), width, 0.51, 0.349, 2)


func deck(center: Vector3, size: Vector3, city: bool) -> void:
	var back := center.z - size.z / 2.0
	var half := size.x * 0.5
	_put("box", center - Vector3.UP * 0.033, size, BEAM, TIMBER)
	# The terrace meets the deck at y = 0. A thin finish keeps both materials from
	# competing for the same depth at the gate. Physics still uses the original deck.
	var plank_depth := 0.062
	var plank_center := 0.004 - plank_depth * 0.5
	var planks := roundi(size.z / 0.245)
	for i in planks:
		var z := back + size.z * (i + 0.5) / planks
		var x := -half
		while x < half - 0.001:
			var w := minf(half - x, _random.randf_range(2.02, 3.69))
			_put("box", Vector3(x + w * 0.5, plank_center, z), Vector3(w - 0.007, plank_depth, size.z / planks - 0.009),
					_tone(OAK, 0.15), TIMBER)
			x += w
	for i in 7:
		_put("box", Vector3(0, -0.12, 0.465 + i * 0.19), Vector3(2.3, 0.216, 0.183), _tone(EDGE), TIMBER)
	for side: int in [-1, 1]:
		for z in range(-13, 1, 2):
			for x in [3.7, half - 0.3]:
				_put("box", Vector3(side * x, -1.15, z), Vector3(0.28, 2.2, 0.28), BEAM, TIMBER)
		frame.origin = Vector3(side * (half + 1.87) * 0.5, 0, 0)
		_palisade(half - 1.87, 1.61, true)
		if city:
			var opening := Buildings.House.GATE_LIGHT.grow(Buildings.House.GATE_TRIM)
			opening.position.x += side * GATE_HOUSE_X - frame.origin.x
			_deck_wall(Vector3(0, 1.29, -0.155), Vector3(half - 1.87, 2.58, 0.318), 10, opening)
		frame = Transform3D(Basis(Vector3.UP, side * PI / 2), Vector3(side * (half - 0.094), 0, back / 2))
		_palisade(-back, 1.16, false)
		if city:
			_deck_wall(Vector3(0, 1.4, 0), Vector3(-back, 2.8, 0.33), 11)
		frame = Transform3D.IDENTITY
	frame.origin.z = back + 0.1
	_palisade(size.x, 1.16, false)
	if city:
		_deck_wall(Vector3(0, 1.4, 0), Vector3(size.x, 2.8, 0.33), 11)
	frame = Transform3D.IDENTITY


func hearth(host: Node3D, at: Vector3) -> Node3D:
	for i in 12:
		var rot := Basis(Vector3.UP, i * TAU / 12)
		_put("block", at + rot * Vector3(0.315, 0.103, 0), Vector3(0.127, 0.205, 0.164), _tone(STONE), MASONRY, rot)
	for i in 5:
		_put("box", at + Vector3.UP * (0.12 + i * 0.036), Vector3(0.47, 0.077, 0.11), BEAM, TIMBER, Basis(Vector3.UP, i * 2.45))
	var flame := Node3D.new()
	host.add_child(flame)
	flame.position = at + Vector3.UP * 0.23
	for i in 5:
		var tongue := MeshInstance3D.new()
		tongue.mesh = _shapes.spire
		tongue.material_override = _glow
		tongue.scale = Vector3(0.177, 0.31 + 0.187 * (i % 3), 0.182)
		tongue.position = Vector3((i - 2) * 0.073, tongue.scale.y * 0.445, sin(i * 4.0) * 0.079)
		tongue.rotation.z = (i - 2) * -0.146
		tongue.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flame.add_child(tongue)
	for origin in [at + Vector3.UP * 0.75, Vector3(-1.46, 1.72, 0.95), Vector3(1.46, 1.72, 0.95)]:
		var glow := OmniLight3D.new()
		glow.light_color = EMBER
		glow.light_energy = 1.0 if origin.z < 0 else 0.58
		glow.omni_range = 3.8 if origin.z < 0 else 1.78
		glow.position = origin
		host.add_child(glow)
	return flame
