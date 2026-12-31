extends MeshInstance3D
## GPU boundary attachment from engine/gpu_skin.gd. The player's visual OBJ
## shares the rest surface, so each UV copy has one exact particle support.
const Experiment := preload("res://scripts/slime_forms/chamber_tentacle.gd")
const SKIN := preload("res://assets/models/slime_soft.obj")
const BODY := preload("res://assets/shaders/slime_jelly_body.gdshader")
const REFLECTIVE := preload("res://assets/shaders/slime_jelly_water.gdshader")

# Keep one weak candidate. A live skin owns the immutable mesh and its
# adjacency. A replacement never inherits materials, bounds or positions.
class Binding:
	var mesh: ArrayMesh
	var adjacency: ImageTexture
	var directions := PackedVector3Array()
	var indices: PackedInt32Array

	func invalidate() -> void:
		directions.clear()

	func matches(points: PackedVector3Array, faces: PackedInt32Array) -> bool:
		if points.size() != directions.size() or faces != indices:
			return false
		for i in points.size():
			if directions[i].distance_squared_to(points[i].normalized()) > 1.0e-12:
				return false
		return true


static var _recent: WeakRef
var station_center := Vector3.INF
var chamber: RefCounted:
	set(value):
		if chamber is Experiment or value is Experiment:
			_bind_preview(value)
		chamber = value
		material_override.set_shader_parameter("chamber_view", chamber != null)
var _binding: Binding
var _body: SoftBody3D
var _positions: Image
var _stream: ImageTexture
var _batch_surface := false


func _init() -> void:
	# Coarse occluders can cover open stairs. Keep normal depth testing against the actual geometry.
	ignore_occlusion_culling = true


static func _bound_mesh(visual: Array, support: PackedFloat32Array) -> ArrayMesh:
	visual[Mesh.ARRAY_CUSTOM0] = support
	var bound := ArrayMesh.new()
	bound.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, visual, [], {},
			Mesh.ARRAY_CUSTOM_R_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	return bound


static func warm_surface(material: ShaderMaterial) -> Dictionary:
	# Same imported streams and custom vertex attribute as the live skin.
	# The warmup mesh never enters the tree or samples the simulation.
	var visual := SKIN.surface_get_arrays(0)
	var support := PackedFloat32Array()
	support.resize(visual[Mesh.ARRAY_VERTEX].size())
	var bound := _bound_mesh(visual, support)
	var surface := RenderingServer.mesh_get_surface(bound.get_rid(), 0)
	surface.material = material.get_rid()
	return surface


static func _binding_for(points: PackedVector3Array, faces: PackedInt32Array) -> Binding:
	var previous: Binding = _recent.get_ref() if _recent else null
	if previous and previous.matches(points, faces):
		return previous
	var lookup := {}
	for i in points.size():
		lookup[_direction(points[i])] = i
	var visual := SKIN.surface_get_arrays(0)
	var support := PackedFloat32Array()
	for v: Vector3 in visual[Mesh.ARRAY_VERTEX]:
		var id: int = lookup.get(_direction(v), -1)
		# Compressed OBJ positions occasionally round into an adjacent bucket.
		if id < 0:
			var direction := v.normalized()
			for i in points.size():
				if direction.distance_squared_to(points[i].normalized()) < 1.0e-6:
					id = i
					break
		if id < 0:
			push_error("Unbound player skin vertex %s" % v)
			return null
		support.append(id)
	var result := Binding.new()
	result.mesh = _bound_mesh(visual, support)
	result.adjacency = _adjacency(points.size(), faces)
	result.indices = faces
	for point in points:
		result.directions.append(point.normalized())
	SKIN.changed.connect(result.invalidate)
	_recent = weakref(result)
	return result


func bind(body: SoftBody3D, material: ShaderMaterial, spawn_center: Vector3) -> void:
	var surface: Array = body.initial_surface()
	var points: PackedVector3Array = surface[Mesh.ARRAY_VERTEX]
	var faces: PackedInt32Array = surface[Mesh.ARRAY_INDEX]
	_binding = _binding_for(points, faces)
	if not _binding:
		return
	_body = body
	_batch_surface = body.has_method(&"write_skin_positions") and OS.get_environment("SLIME_POINT_BATCH") != "0"
	top_level = true
	global_transform = Transform3D.IDENTITY
	_positions = Image.create(points.size(), 1, false, Image.FORMAT_RGBF)
	# The first draw can precede both _process and Jolt's first world-space
	# update. The cage mesh already contains the correct volume-scaled rest pose.
	var bounds := AABB(spawn_center + points[0], Vector3.ZERO)
	for i in points.size():
		var p := spawn_center + points[i]
		bounds = bounds.expand(p)
		_positions.set_pixel(i, 0, Color(p.x, p.y, p.z))
	_set_bounds(bounds, material)
	_stream = ImageTexture.create_from_image(_positions)
	material.set_shader_parameter("cage_positions", _stream)
	material.set_shader_parameter("cage_faces", _binding.adjacency)
	material.set_shader_parameter("use_cage_skin", true)
	material_override = material
	mesh = _binding.mesh
	body.visible = false


static func _direction(p: Vector3) -> Vector3i:
	return Vector3i((p.normalized() * 1000.0).round())


static func _adjacency(count: int, indices: PackedInt32Array) -> ImageTexture:
	var ring := []
	for i in count:
		ring.append([])
	for f in range(0, indices.size(), 3):
		for j in 3:
			ring[indices[f + j]].append(Vector2i(indices[f + (j + 1) % 3], indices[f + (j + 2) % 3]))
	var image := Image.create(count, 1 + ceili(float(indices.size()) / count), false, Image.FORMAT_RGF)
	var cursor := 0
	for i in count:
		image.set_pixel(i, 0, Color(cursor, cursor + ring[i].size(), 0))
		for pair: Vector2i in ring[i]:
			image.set_pixel(cursor % count, 1 + cursor / count, Color(pair.x, pair.y, 0))
			cursor += 1
	return ImageTexture.create_from_image(image)


func rest_surface() -> Array:
	# The live mesh may already contain world positions by the time the station opens.
	var surface := []
	surface.resize(Mesh.ARRAY_MAX)
	surface[Mesh.ARRAY_VERTEX] = _binding.directions
	surface[Mesh.ARRAY_INDEX] = _binding.indices
	return surface


func _bind_preview(value: RefCounted) -> void:
	var count := _binding.directions.size()
	var faces := _binding.adjacency
	mesh = _binding.mesh
	if value is Experiment:
		var visual := []
		visual.resize(Mesh.ARRAY_MAX)
		visual[Mesh.ARRAY_VERTEX] = value._rest
		visual[Mesh.ARRAY_INDEX] = value._triangles
		count = value.points.size()
		faces = _adjacency(count, value._triangles)
		var colors := PackedColorArray()
		for p: Vector3 in value._rest:
			var tissue: bool = p.y > 1 and p.x * value.side >= value.cut and value.dna.fraction > 0
			colors.append(Color(1 if tissue else 0, 0, 0))
		visual[Mesh.ARRAY_COLOR] = colors
		mesh = _bound_mesh(visual, PackedFloat32Array(range(count)))
	_positions = Image.create(count, 1, false, Image.FORMAT_RGBF)
	if value:
		value.write_positions(_positions)
	else:
		_body.write_skin_positions(_positions)
	_stream = ImageTexture.create_from_image(_positions)
	material_override.set_shader_parameter("cage_positions", _stream)
	material_override.set_shader_parameter("cage_faces", faces)


func _process(_delta: float) -> void:
	if not _body or not _body._initialized:
		return
	# Read the completed Jolt step, after physics_frame and before drawing.
	var bounds: AABB
	if chamber:
		bounds = chamber.write_positions(_positions)
	elif _batch_surface:
		bounds = _body.write_skin_positions(_positions)
	else:
		bounds = AABB(_body.get_point_transform(0), Vector3.ZERO)
		for i in _positions.get_width():
			var p := _body.get_point_transform(i)
			bounds = bounds.expand(p)
			_positions.set_pixel(i, 0, Color(p.x, p.y, p.z))
	# Only the streamed copy moves into the station. Keep the Jolt points in world space.
	if station_center.is_finite() and not chamber:
		var offset := station_center - bounds.get_center()
		bounds.position += offset
		for i in _positions.get_width():
			var pixel := _positions.get_pixel(i, 0)
			_positions.set_pixel(i, 0, Color(pixel.r + offset.x, pixel.g + offset.y, pixel.b + offset.z))
	_set_bounds(bounds, material_override as ShaderMaterial)
	if chamber is Experiment:
		material_override.set_shader_parameter("face_center", chamber.origin + chamber.offset * chamber.radius)
		material_override.set_shader_parameter("face_extent", Vector3.ONE * chamber.radius)
	_stream.update(_positions)


func _set_bounds(bounds: AABB, material: ShaderMaterial) -> void:
	custom_aabb = bounds.grow(0.02)
	material.set_shader_parameter("face_center", bounds.get_center())
	material.set_shader_parameter("face_extent", bounds.size * 0.5)
	var yaw: float = 0.0 if station_center.is_finite() else _body.face_yaw
	material.set_shader_parameter("face_forward", Vector2(sin(yaw), cos(yaw)))
