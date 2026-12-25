extends "res://tests/test_furniture.gd"

## Inspect real mounted surfaces even in the headless suite. With a device,
## change an opaque target behind each pane and measure it from both sides.
const House := City.Surface.House
const PROBE := Vector3(0.079, -0.135, -0.11)


func _run() -> void:
	if not pool.load_config() or not House.load_parts():
		quit(1)
		return
	var render := DisplayServer.get_name() != "headless"
	if not render and "--render" in OS.get_cmdline_user_args():
		push_error("Run the transmission check with tools/capture.py and a render device")
		quit(1)
		return
	var glass := House.glazing()
	_check(glass.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA, "glass blending")
	_check(glass.cull_mode == BaseMaterial3D.CULL_BACK, "one visible face per pane")
	_check(glass.albedo_color.a > 0.0 and glass.albedo_color.a < 0.2, "glass alpha")
	var profiles := 0
	for part: String in House._parts:
		if not part.ends_with("_light"):
			continue
		var model := House.new()
		model.id = part
		model.add(part, Vector3.ZERO)
		var layer := Node3D.new()
		root.add_child(layer)
		model.attach(layer, pool.materials, glass)
		_check_pane(model, layer.get_child(0), glass)
		layer.free()
		profiles += 1
	_check(profiles >= 7, "seven glazed profiles")
	print("PASS_HOUSE_GLASS_MATERIALS=", not failed)
	if render:
		await _transmission(glass)
	quit(1 if failed else 0)


func _check_pane(model: House, node: MeshInstance3D, glass: StandardMaterial3D) -> void:
	var surface := model.groups.keys().find(House.GLASS)
	if surface < 0:
		_check(false, model.id + " missing pane")
		return
	_check(node.get_active_material(surface) == glass, model.id + " mounted material")
	var pane: House.Batch = model.groups[House.GLASS]
	_check(pane.indices == pane.far, model.id + " glass LOD")
	var front := false
	var back := false
	for i in range(0, pane.indices.size(), 3):
		var a := pane.indices[i]
		var b := pane.indices[i + 1]
		var c := pane.indices[i + 2]
		var hit: Variant = Geometry3D.segment_intersects_triangle(PROBE + Vector3.BACK,
				PROBE + Vector3.FORWARD, pane.vertices[a], pane.vertices[b], pane.vertices[c])
		if hit != null:
			front = front or pane.normals[a].z > 0.99
			back = back or pane.normals[a].z < -0.99
	_check(front and back, model.id + " opposite faces at the optical probe")


func _transmission(glass: StandardMaterial3D) -> void:
	var camera := Camera3D.new()
	camera.fov = 47
	root.add_child(camera)
	var environment := Environment.new()
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color.WHITE
	environment.ambient_light_energy = 0.75
	root.world_3d.environment = environment
	var target := MeshInstance3D.new()
	target.mesh = BoxMesh.new()
	target.scale = Vector3(6, 6, 0.1)
	root.add_child(target)
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	target.material_override = paint
	var count := 0
	for part: String in House._parts:
		if not part.ends_with("_light"):
			continue
		var model := House.new()
		model.id = part
		model.add(part, Vector3.ZERO)
		var layer := Node3D.new()
		root.add_child(layer)
		model.attach(layer, pool.materials, glass)
		for side: int in [-1, 1]:
			camera.position = PROBE + Vector3.BACK * side * 1.39
			camera.look_at(PROBE)
			target.position = PROBE - Vector3.BACK * side * 1.7
			var red := await _sample(paint, Color(1, 0.04, 0.02))
			var blue := await _sample(paint, Color(0.02, 0.04, 1))
			var contrast := minf(red.r - blue.r, blue.b - red.b)
			print("GLASS ", part, " side=", side, " contrast=", contrast)
			_check(contrast > 0.7, part + " target obscured from side " + str(side))
			count += 1
		layer.free()
	_check(count >= 14, "seven profiles seen through both faces")
	print("PASS_HOUSE_GLASS=", not failed)


func _sample(paint: StandardMaterial3D, color: Color) -> Color:
	paint.albedo_color = color
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var shot := root.get_texture().get_image()
	return shot.get_pixelv(shot.get_size()/2)
