extends "res://scripts/gen/kingdom_surface.gd"

## The city and its hinterland use the same masonry, timber, weather response
## and mechanical joints. Collision stays in small, independent spatial bins.
const Forest := preload("res://scripts/pcg/forest_hlod.gd")
const Field := preload("res://scripts/pcg/valley_field.gd")
const CELL := 3.5
const PLANK := 0.18

var pickups: Array[Dictionary] = []
var water_piles := PackedVector2Array()
var work_frame := Transform3D.IDENTITY
var _fixed := {}
var _camera_pass := {}
var _walkways: Array[Dictionary] = []
var defer_static := false
var actor_scheduler: Node
var resident_pad := Rect2()
var resident_base := 0.0
var _later := {}
var _home_bounds := AABB()
var _bounds_ready := false


func _attach_buildings(host: Node3D) -> void:
	# Keep contacts, work anchors and weather cover. Defer creating each
	# ArrayMesh, furniture MultiMesh and material binding until visible.
	if not defer_static:
		super(host)


func _draw_groups() -> Dictionary:
	var groups := super._draw_groups()
	if not defer_static:
		return groups
	# Animated slots share their district batches. Bind them on publication.
	motion.awaiting_batches = true
	var immediate := {}
	for key: String in groups:
		if groups[key].family == LAMP:
			immediate[key] = groups[key]
		else:
			_later[key] = groups[key]
	return immediate


func prepare_bounds() -> void:
	for home in buildings.models:
		for batch in home.groups.values():
			for vertex: Vector3 in batch.vertices:
				_home_bounds = _home_bounds.expand(home.pose * vertex)
	for item in buildings.samples:
		_home_bounds = _home_bounds.merge(item.box)
	_bounds_ready = true


func schedule_static(host: Node3D, library: RefCounted, scheduler: Node) -> void:
	if _later.is_empty() and buildings.models.is_empty():
		return
	if not _bounds_ready:
		prepare_bounds()
	var bounds := _home_bounds
	for group in _later.values():
		var shape: AABB = group.mesh.get_aabb()
		for pose: Transform3D in group.poses:
			bounds = bounds.merge(pose * shape)
	scheduler.queue_landmark(host, host.global_transform * bounds, _publish.bind(host, library, _later, buildings, motion))
	_later = {}


static func _publish(host: Node3D, library: RefCounted, batches: Dictionary, homes: Buildings, rig: Motion) -> void:
	homes.attach(host)
	attach_batches(host, batches, null)
	rig.bind(host)
	if library.has_material("valley_" + TIMBER):
		var mask := preload("res://scripts/environment/island_props.gd").SHORE_MASK
		bind(host, library, "valley_", mask)
		_bind_buildings(host, library, mask, homes)
	else:
		bind(host, library)


func _put(shape: String, at: Vector3, size: Vector3, color: Color, family := MASONRY,
		rotation := Basis.IDENTITY) -> void:
	super(shape, at, size, color, family, rotation)
	_collect_solid(shape, family, PhysicsLayers.SOLID_WORLD)


func _bridge_beam(at: Vector3, size: Vector3, tint: Color, layer: int) -> void:
	super._put("box", at, size, tint, TIMBER)
	_collect_solid("box", TIMBER, layer)


func _collect_solid(shape: String, family: String, layer: int, index := -1) -> void:
	if not playable or _moving or shape in ["step", "ironwork"] or family == LAMP:
		return
	# Keep full shape faces for structural pieces, including the conical
	# roofs and rocks. Small decorative joinery follows the city convention.
	var pose: Transform3D = _groups[family + "_" + shape].poses[index]
	var extent := pose.basis.get_scale().abs()
	if extent.length() < 1.0 or extent[extent.min_axis_index()] < 0.08:
		return
	var cell := Vector3i((pose.origin / CELL).floor())
	# Layers belong to whole physics bodies. Never share a compound
	# between a rail and structural faces in the same spatial cell.
	var bins := _camera_pass if layer == PhysicsLayers.WORLD else _fixed
	var key: Variant = cell if extent.length() <= CELL else bins.size()
	if not bins.has(key):
		bins[key] = PackedVector3Array()
	var mesh: Mesh = _shapes[shape]
	bins[key].append_array(pose * mesh.get_faces())


func finish(host: Node3D, library: RefCounted) -> void:
	var valley: bool = library.has_material("valley_" + TIMBER)
	attach_streamed(host, library, actor_scheduler, "valley_" if valley else "",
			preload("res://scripts/environment/island_props.gd").SHORE_MASK if valley else 0)
	Forest.attach_town(host, trees, library, playable, preload("res://scripts/environment/island_props.gd").SHORE_MASK)
	# Crest's second view sees the same animated batches, clipped to the
	# viewer's side of the water. Leave the island's own materials alone.
	if library.has_material("valley_" + TIMBER):
		var mask := preload("res://scripts/environment/island_props.gd").SHORE_MASK
		bind(host, library, "valley_", mask)
		if not defer_static:
			_bind_buildings(host, library, mask, buildings)
	else:
		bind(host, library)
	if motion.joints and not defer_static:
		motion.bind(host)
	var chunks := _fixed.values()
	if playable:
		chunks.append_array(buildings.solid_chunks())
		if not samples.is_empty():
			chunks.append_array(pool.contacts(samples))
	if playable and (not motion.workers.is_empty() or resident_pad.has_area()):
		host.set_meta(&"resident_floor", preload("res://scripts/pcg/resident_navigation.gd").ground(
				chunks + _camera_pass.values(), resident_pad, resident_base, _walkways))
	var mount: Callable = library.get_meta(&"city_contacts", Callable())
	_attach_chunks(host, chunks, PhysicsLayers.SOLID_WORLD, mount)
	_attach_chunks(host, _camera_pass.values(), PhysicsLayers.WORLD, mount)
	for span in _walkways:
		var solid := BoxShape3D.new()
		solid.size = span.size
		solid.margin = 0.0
		var deck := CollisionShape3D.new()
		deck.shape = solid
		deck.transform = span.pose
		_solid(host, deck, PhysicsLayers.SOLID_WORLD, true)


func _attach_chunks(host: Node3D, chunks: Array, layer: int, mount := Callable()) -> void:
	for faces: PackedVector3Array in chunks:
		if mount.is_valid():
			var body := StaticBody3D.new()
			body.collision_layer = layer
			var part: Array[PackedVector3Array] = [faces]
			mount.call(body, Transform3D.IDENTITY, part)
			host.add_child(body)
			continue
		var shape := ConcavePolygonShape3D.new()
		shape.backface_collision = true
		shape.set_faces(faces)
		var collider := CollisionShape3D.new()
		collider.shape = shape
		_solid(host, collider, layer)


static func _bind_buildings(host: Node3D, library: RefCounted, mask: int, homes: Buildings) -> void:
	if homes.models.is_empty() or not library.has_material("valley_kit_" + TIMBER):
		return
	var finishes := {}
	for family in [TIMBER, MASONRY]:
		finishes[homes.pool.materials.get_material(family)] = library.get_material("valley_kit_" + family)
	for mesh in host.get_node("Buildings").get_children():
		mesh.layers |= mask
		if mesh is MultiMeshInstance3D:
			mesh.material_override = finishes[mesh.material_override]
		elif mesh is MeshInstance3D:
			for i in mesh.mesh.get_surface_count():
				var mat: Material = mesh.mesh.surface_get_material(i)
				if finishes.has(mat):
					mesh.set_surface_override_material(i, finishes[mat])


static func _solid(host: Node3D, collider: CollisionShape3D, layer: int, deck := false) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	if deck:
		body.add_to_group("grip_ramps")
		body.set_meta(&"surface_material", &"wood")
	body.add_child(collider)
	host.add_child(body)


## A clear walking surface continuous across individual plank courses.
## Each end matches the neighbouring section at exactly the same vertices.
func _deck(a: Vector3, b: Vector3, width: float, rails: bool, rail_layer := PhysicsLayers.SOLID_WORLD) -> void:
	var forward := a.direction_to(b)
	var axis := Basis.looking_at(forward, Vector3.UP, true)
	var run := a.distance_to(b)
	var base := frame
	frame *= Transform3D(axis, a.lerp(b, 0.5))
	if playable:
		# One oriented solid is the exact union of the flush planks on this
		# pitch. It has no internal seams or diagonal through the walking face.
		_walkways.append({"size": Vector3(width, PLANK, run),
				"pose": frame.translated_local(Vector3.DOWN * PLANK * 0.5)})
	var count := ceili(run / 0.29)
	for i in count:
		var z := run * ((i + 0.5) / count - 0.5)
		_put("step", Vector3(0, -PLANK * 0.5, z), Vector3(width, PLANK, run / count), _tone(EDGE), TIMBER)
		for sign_x in [-1, 1]:
			_put("shaft", Vector3(sign_x * (width * 0.5 - 0.25), 0.004, z), Vector3(0.047, 0.012, 0.047), IRON)
	for sign_x in [-1, 1]:
		var x: float = sign_x * (width * 0.5 - 0.12)
		_wood(Vector3(x, -0.3, 0), Vector3(0.22, 0.29, run + 0.02))
		if rails:
			_bridge_beam(Vector3(x, 0.88, 0), Vector3(0.13, 0.13, run + 0.02), EDGE, rail_layer)
			_bridge_beam(Vector3(x, 0.43, 0), Vector3(0.10, 0.096, run + 0.02), OAK, rail_layer)
	frame = base


func _signal(at: Vector3, color: Color, layer := PhysicsLayers.SOLID_WORLD) -> void:
	_bridge_beam(at + Vector3.UP * 1.55, Vector3(0.17, 3.15, 0.17), OAK, layer)
	_bridge_beam(at + Vector3(0.11, 2.69, 0), Vector3(1.46, 0.12, 0.14), EDGE, layer)
	_rod(at + Vector3.UP * 2.12, at + Vector3(0.54, 2.64, 0), 0.108)
	_lantern(at + Vector3(-0.45, 2.24, 0))
	_standard(at + Vector3(0.49, 2.54, 0), 0.54, color)
	_round(at + Vector3.UP * 0.21, 0.38, 0.5, STONE)


func _store(kind: String, at: Vector3) -> void:
	pickups.append({"kind": kind, "at": frame * at})


## Open workshops use the same roof footprint for rain and shelter.
func _cover(w: float, d: float, y: float) -> void:
	weather_cover.append(frame * AABB(Vector3(-w * 0.5, y, -d * 0.5), Vector3(w, 0, d)))


func _vent(at: Vector3, w: float, d: float, h: float, tint: Color) -> void:
	_box(at, Vector3(w, h, d), DARK)
	for i in 4:
		_wood(at + Vector3.UP * h * ((i - 1.5) / 4), Vector3(w + 0.11, 0.12, d + 0.12), tint)


## Single room with a clear left-hand doorway. The right wall takes one bed.
## A pier already provides the floor and weather cover.
func sleeping_room(under_roof: bool) -> Transform3D:
	var height := 2.4 if under_roof else 2.55
	if not under_roof:
		_box(Vector3(0, -0.11, 0), Vector3(2.46, 0.22, 2.25), STONE)
		_gable(2.42, 2.18, height, 1.04, COOL, PARCHMENT)
		_lantern(Vector3(0.26, 1.95, 1.23))
	for side: int in [-1, 1]:
		var x := side * 1.12
		for end: int in [-1, 1]:
			_wood(Vector3(x, height / 2, end * 1.01), Vector3(0.14, height, 0.14))
		_wood(Vector3(x, height - 0.08, 0), Vector3(0.16, 0.16, 2.1))
		# A high window on each side keeps the mattress sheltered.
		_box(Vector3(x, 0.61, 0), Vector3(0.1, 1.22, 1.9), PARCHMENT)
		_wood(Vector3(x, 1.22, 0), Vector3(0.17, 0.1, 1.94), OAK)
		for end: int in [-1, 1]:
			_box(Vector3(x, 1.56, end * 0.69), Vector3(0.1, 0.68, 0.52), PARCHMENT)
		_box(Vector3(x, (height + 1.9) / 2, 0), Vector3(0.1, height - 1.9, 1.9), PARCHMENT)
		_wood(Vector3(x, 1.56, 0), Vector3(0.12, 0.68, 0.06))
		_wood(Vector3(0, height - 0.1, side * 1.01), Vector3(2.32, 0.2, 0.15))
	_box(Vector3(0, height / 2, -1.01), Vector3(2.14, height, 0.1), PARCHMENT)
	_box(Vector3(0.59, height / 2, 1.01), Vector3(0.96, height, 0.1), PARCHMENT)
	_wood(Vector3(0.09, height / 2, 1.01), Vector3(0.12, height, 0.14))
	_box(Vector3(-0.51, (height + 2.04) / 2, 1.01), Vector3(1.1, height - 2.04, 0.1), PARCHMENT)
	return frame.translated_local(Vector3(0.53, 0.235, 0))


func _shed(w: float, d: float, h: float, roof: Color) -> void:
	for side: int in [-1, 1]:
		for end: int in [-1, 1]:
			var foot := Vector3(side * w * 0.47, 0, end * d * 0.47)
			_wood(foot + Vector3.UP * h * 0.5, Vector3(0.22, h, 0.22))
			_round(foot + Vector3.UP * 0.18, 0.42, 0.39, STONE)
			_rod(foot + Vector3.UP * (h - 0.86), foot + Vector3(-side * 0.72, h, 0), 0.14)
		_wood(Vector3(side * w * 0.47, h - 0.12, 0), Vector3(0.21, 0.25, d + 0.22), OAK)
	_wood(Vector3(0, h - 0.12, d * 0.47), Vector3(w, 0.25, 0.22), OAK)
	_gable(w, d, h, w * 0.34, roof, EDGE)
	_lantern(Vector3(0, h - 0.5, d * 0.47))
