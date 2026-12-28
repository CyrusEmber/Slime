extends MultiMeshInstance3D
## One local tangent plane per rain-film cell. Only new rows/columns need rays
## when the camera walks. The GPU animates the approach and three fragments on weather time.
const SIDE := 17
static var _grid: float = ProjectSettings.get_setting("shader_globals/RAIN_GRID").value
const BUDGET := 24
const DROPS := 4
const Field := preload("res://scripts/pcg/valley_field.gd")
const Exposure := preload("res://scripts/environment/weather_exposure.gd")
const EMPTY := Color(0, 0, 0, 0)

var _island: Node3D
var _exposure: RefCounted
var _obstacles := {}
var _air: ShaderMaterial
var _planes := Image.create_empty(SIDE, SIDE, false, Image.FORMAT_RGBAF)
var _texture: ImageTexture
var ray_count := 0

var _eye: Camera3D
var _origin := Vector2i.MAX
var _pending: Array[Vector2i] = []
var _cells := {}
var _ray := PhysicsRayQueryParameters3D.new()


func setup(island: Node3D, camera: Camera3D, air: ShaderMaterial) -> void:
	_island = island
	_air = air
	_eye = camera
	top_level = true
	global_transform = Transform3D.IDENTITY
	_ray.collision_mask = PhysicsLayers.WORLD
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = QuadMesh.new()
	batch.instance_count = SIDE * SIDE * DROPS
	multimesh = batch
	var material := ShaderMaterial.new()
	material.shader = preload("res://assets/shaders/environment/precipitation.gdshader")
	material.set_shader_parameter("rebound", true)
	material.set_shader_parameter("drops_per_cell", DROPS)
	material_override = material
	_planes.fill(EMPTY)
	_texture = ImageTexture.create_from_image(_planes)
	for target: ShaderMaterial in [material, _air]:
		target.set_shader_parameter("contact_planes", _texture)
	set_physics_process(false)
	hide()


func refresh(exposure: RefCounted) -> void:
	_exposure = exposure
	_origin = Vector2i.MAX
	_cells.clear()
	_obstacles.clear()
	# Bridges are not necessarily weather shelters. Use their generated spans.
	for body in get_tree().get_nodes_in_group("grip_ramps"):
		if _island.is_ancestor_of(body):
			for child in body.get_children():
				if child is CollisionShape3D and child.shape is BoxShape3D:
					var size: Vector3 = child.shape.size
					_index(child.global_transform * AABB(-size * 0.5, size))
	var props := _island.get_node_or_null("SurvivalLandscape/PropCollision")
	if props:
		for shape in props.get_children():
			if shape.has_meta(&"rain_bounds"):
				_index(props.global_transform * shape.get_meta(&"rain_bounds"))


func _index(box: AABB) -> void:
	var rect := Rect2(box.position.x, box.position.z, box.size.x, box.size.z)
	for z in range(floori(rect.position.y), floori(rect.end.y) + 1):
		for x in range(floori(rect.position.x), floori(rect.end.x) + 1):
			var key := Vector2i(x, z)
			if not _obstacles.has(key):
				_obstacles[key] = []
			_obstacles[key].append(rect)


func _needs_ray(p: Vector2) -> bool:
	if _exposure.height(Vector3(p.x, 0, p.y)) > Exposure.OPEN:
		return true
	var key := Vector2i(p.floor())
	if _obstacles.has(key):
		for rect: Rect2 in _obstacles[key]:
			if rect.has_point(p):
				return true
	if Field.RECT.has_point(p) and "valley_region" in _island and is_instance_valid(_island.valley_region):
		return _island.valley_region.cover.rock_at(p)
	return false


func _ground(p: Vector2) -> Plane:
	var plane := Plane()
	if Field.RECT.has_point(p) and "valley_region" in _island and is_instance_valid(_island.valley_region):
		plane = _island.valley_region.world.field.ground_plane(p)
	# Only the island footprint can overlap the eastern edge of the valley.
	if _island.has_method("sand_plane") and _island.coast_radius_ratio(p.x, p.y) < 1.5:
		var sand: Plane = _island.sand_plane(p)
		if sand.normal.y > 0.0 and (plane.normal.y == 0.0 or _height(sand, p) > _height(plane, p)):
			plane = sand
	return plane


static func _height(plane: Plane, p: Vector2) -> float:
	var n := plane.normal
	return (plane.d - n.x * p.x - n.z * p.y) / n.y


func enable(active: bool) -> void:
	if visible == active:
		return
	visible = active
	set_physics_process(active)
	if not active:
		_origin = Vector2i.MAX
		_cells.clear()


func _physics_process(_delta: float) -> void:
	var eye := _eye.global_position
	var center := Vector2i(floori(eye.x * _grid), floori(eye.z * _grid))
	# Contacts belong to the landscape. Only culling follows the eye vertically.
	if center != _origin or absf(eye.y - custom_aabb.get_center().y) > 1.0:
		custom_aabb = AABB(eye - Vector3(4, 5, 4), Vector3(8, 10, 8))
	if center != _origin:
		var half_side := Vector2i.ONE * (SIDE / 2)
		var corner := center - half_side
		var overlap := Rect2i()
		if _origin != Vector2i.MAX and _pending.is_empty():
			# A complete previous window only needs its newly exposed strips.
			var extent := Vector2i.ONE * SIDE
			overlap = Rect2i(corner, extent).intersection(Rect2i(_origin - half_side, extent))
		_origin = center
		_pending.clear()
		for target: ShaderMaterial in [material_override, _air]:
			target.set_shader_parameter("contact_origin", corner)
		for z in range(corner.y, corner.y + SIDE):
			if z >= overlap.position.y and z < overlap.end.y:
				_queue_row(z, corner.x, overlap.position.x)
				_queue_row(z, overlap.end.x, corner.x + SIDE)
			else:
				_queue_row(z, corner.x, corner.x + SIDE)
	if _pending.is_empty():
		return
	var space := get_world_3d().direct_space_state
	for i in mini(_pending.size(), BUDGET):
		var key: Vector2i = _pending.pop_back()
		var slot := posmod(key.y, SIDE) * SIDE + posmod(key.x, SIDE)
		_cells[slot] = key
		var p := (Vector2(key) + Vector2.ONE * 0.5) / _grid
		var plane: Plane
		if _needs_ray(p):
			# Rain reaches the highest exposed surface, even if the camera is under a span.
			_ray.from = Vector3(p.x, -Exposure.OPEN, p.y)
			_ray.to = Vector3(p.x, Exposure.OPEN, p.y)
			ray_count += 1
			var hit := space.intersect_ray(_ray)
			if not hit.is_empty():
				plane = Plane(hit.normal, hit.position)
		else:
			plane = _ground(p)
		var n := plane.normal
		if n.y > 0.74:
			_planes.set_pixel(slot % SIDE, slot / SIDE, Color(_height(plane, p), -n.x / n.y, -n.z / n.y, 1))
	_texture.update(_planes)


func _queue_row(z: int, start: int, end: int) -> void:
	for x in range(start, end):
		var key := Vector2i(x, z)
		var slot := posmod(z, SIDE) * SIDE + posmod(x, SIDE)
		if _cells.get(slot) != key:
			_cells.erase(slot)
			_planes.set_pixel(slot % SIDE, slot / SIDE, EMPTY)
			_pending.append(key)
