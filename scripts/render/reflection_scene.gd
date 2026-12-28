extends RefCounted

const Reflections := preload("res://scripts/render/ray_reflections.gd")

var effect := Reflections.new()
var _camera: Camera3D
var _previous: Compositor
var _compositor := Compositor.new()
var _city: Node3D
var _hero: Node3D
var _animated: Array = []
var _flames: Array[MeshInstance3D] = []


func attach(island: Node, camera: Camera3D) -> bool:
	_camera = camera
	if not island.get("course") or not island.course.colony:
		return false
	_city = island.course.colony.kingdom
	_hero = island.get_node_or_null("WestTerrace/Hero1") if island.pilgrim_armor else null
	if not _city:
		return false
	var dynamic := {}
	for joint in _city._motion.joints:
		for piece in joint.pieces:
			if not dynamic.has(piece.group):
				dynamic[piece.group] = {}
			dynamic[piece.group][piece.index] = [joint, piece.local]
	var fixed := PackedVector3Array()
	var colors := PackedColorArray()
	var moving := []
	var pieces := []
	var moving_colors := PackedColorArray()
	var surface := _city.get_node("Surface")
	for node: MultiMeshInstance3D in island.find_children("*", "MultiMeshInstance3D", true, false):
		if not node.has_meta("surface") or not node.is_visible_in_tree():
			continue
		var mesh := node.multimesh
		var faces := mesh.mesh.get_faces()
		if faces.is_empty():
			continue
		var triangles := faces.size() / 3
		var active: Dictionary = dynamic.get(String(node.name), {}) if node.get_parent() == surface else {}
		if not active.is_empty():
			moving.append(faces)
		var tints := PackedColorArray()
		tints.resize(triangles)
		for i in mesh.instance_count:
			var tint := mesh.get_instance_color(i) if mesh.use_colors else Color.GRAY
			tint.a = 3.0 if node.get_meta("surface") == "lamp" else 0.0
			tints.fill(tint)
			if active.has(i):
				_animated.append(active[i])
				pieces.append(Vector2i(moving.size()-1, moving_colors.size()))
				moving_colors.append_array(tints)
			else:
				fixed.append_array(node.global_transform * mesh.get_instance_transform(i) * faces)
				colors.append_array(tints)
	var kiln := island.get_node_or_null("WestTerrace/Kiln")
	if kiln:
		for node: MeshInstance3D in kiln.find_children("*","MeshInstance3D",true,false):
			if not node.mesh or not node.is_visible_in_tree():
				continue
			var material := node.mesh.surface_get_material(0) as StandardMaterial3D
			if not material:
				continue
			var faces := node.mesh.get_faces()
			var tint := material.albedo_color.srgb_to_linear()
			tint.a = material.emission_energy_multiplier if material.emission_enabled else 0.0
			var tints := PackedColorArray()
			tints.resize(faces.size()/3)
			tints.fill(tint)
			if node in kiln._flames:
				_flames.append(node)
				pieces.append(Vector2i(moving.size(), moving_colors.size()))
				moving.append(faces)
				moving_colors.append_array(tints)
			else:
				fixed.append_array(node.global_transform * faces)
				colors.append_array(tints)
	if fixed.is_empty() or colors.size()*3 != fixed.size():
		return false
	for i in pieces.size():
		pieces[i].y += colors.size()
	colors.append_array(moving_colors)
	print("REFLECTION_SCENE triangles=", colors.size(), " movers=", pieces.size())
	RenderingServer.call_on_render_thread(effect.prepare.bind(fixed, colors, moving, pieces))
	_previous = camera.compositor
	var effects: Array[CompositorEffect] = []
	if _previous:
		effects.assign(_previous.compositor_effects)
	effects.append(effect)
	_compositor.compositor_effects = effects
	camera.compositor = _compositor
	return true


func advance(sun: DirectionalLight3D, env: Environment) -> void:
	var transforms: Array[Transform3D] = []
	for pair in _animated:
		transforms.append(_city.global_transform * pair[0].pose * pair[1])
	for node in _flames:
		transforms.append(node.global_transform)
	var city := _city.global_position
	var knight := _hero.to_global(Vector3.UP*0.76) if _hero else Vector3.ZERO
	var dir := sun.global_basis.z.normalized()
	var key := sun.light_color.srgb_to_linear() * sun.light_energy
	var fill := env.ambient_light_color.srgb_to_linear() * env.ambient_light_energy
	var data := PackedFloat32Array([city.x,city.y,city.z,0, knight.x,knight.y,knight.z,float(_hero != null),
			dir.x,dir.y,dir.z,0, key.r,key.g,key.b,0, fill.r,fill.g,fill.b,0])
	RenderingServer.call_on_render_thread(effect.update_frame.bind(transforms,data.to_byte_array()))


func detach() -> void:
	if is_instance_valid(_camera) and _camera.compositor == _compositor:
		_camera.compositor = _previous
	RenderingServer.call_on_render_thread(effect.release)
