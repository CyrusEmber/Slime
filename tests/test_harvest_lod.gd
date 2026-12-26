extends SceneTree

## Forward+ modes: capture for all four LODs, transitions for automatic switching,
## fidelity for transitions plus the original high-poly reference.
const Plant := preload("res://scripts/environment/harvest_lod.gd")
const LIMITS := {
	"plant_berry_bush": [80000, 16000, 3200, 300],
	"plant_wheat": [45000, 13000, 2600, 120],
	"plant_chia": [72000, 15000, 2200, 250],
	"plant_fungi": [34000, 8000, 1600, 120],
}
const OUTPUT := "res://screenshots/harvest/lod/"
# Per cut, minimum silhouette IoU and maximum foreground RGB MAE in either view.
# Guard against regressions from the measured 720p sheets, including sparse wheat.
const SWITCH_LIMITS := {
	"plant_berry_bush": [Vector2(0.95, 15), Vector2(0.93, 19), Vector2(0.83, 40)],
	"plant_wheat": [Vector2(0.90, 16), Vector2(0.80, 27), Vector2(0.70, 35)],
	"plant_chia": [Vector2(0.95, 14), Vector2(0.92, 20), Vector2(0.82, 45)],
	"plant_fungi": [Vector2(0.97, 11), Vector2(0.94, 15), Vector2(0.78, 39)],
}
var _ok := true


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		_ok = false


func _triangles(mesh: ArrayMesh) -> int:
	var arrays := mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	_check(not indices.is_empty() and indices.size() % 3 == 0, "Incomplete triangles")
	_check(points.size() == arrays[Mesh.ARRAY_NORMAL].size(), "Missing normals")
	_check(points.size() == arrays[Mesh.ARRAY_COLOR].size(), "Missing colors")
	var material := mesh.surface_get_material(0) as ShaderMaterial
	_check(material != null and material.shader == Plant.SURFACE, "Missing harvest shader")
	var seen := {}
	for i in range(0, indices.size(), 3):
		var face := []
		for j in 3:
			var index := indices[i + j]
			if index < 0 or index >= points.size():
				_check(false, "Index out of range")
				return 0
			face.append(points[index])
		face.sort()
		var a: Vector3 = face[1] - face[0]
		var b: Vector3 = face[2] - face[0]
		var normal := a.cross(b)
		_check(normal.is_finite() and normal.length_squared() > 0.0, "Degenerate triangle")
		_check(not seen.has(face), "Duplicate triangle")
		seen[face] = true
	return indices.size() / 3


func _check_surfaces(mesh: ArrayMesh, slots: Array) -> void:
	var colors: PackedColorArray = mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var present := {}
	for color in colors:
		present[roundi(color.a * 255.0)] = true
	for slot in slots:
		_check(present.has(slot), "Lost Blender surface " + str(slot))


func _check_oil_plant() -> void:
	var oil := Plant.new()
	if not oil.setup("plant_oil_fruit"):
		_check(false, "Missing oil plant")
		oil.free()
		return
	var budgets := [12000, 5000, 1800, 450]
	var high = load(Plant.HIGH % "plant_oil_fruit")
	var previous := 1000000
	for level in 4:
		oil.select_level(level)
		var faces := _triangles(oil.base.mesh)
		_check(faces > 0 and faces < previous and faces <= budgets[level], "Oil plant LOD budget")
		_check(oil.base.mesh.get_aabb().end.y > 2.0, "Oil canopy must stay above grass")
		if level == 0:
			_check_surfaces(oil.base.mesh, [0, 2, 6])
			_check(faces == _triangles(high.bases[0]), "Oil plant near mesh matches the bake")
		previous = faces
	oil.free()


func _run() -> void:
	_check_oil_plant()
	var args := OS.get_cmdline_user_args()
	var view := SubViewport.new()
	view.size = Vector2i(1600, 400)
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var camera := Camera3D.new()
	view.add_child(camera)
	camera.current = true
	camera.set_orthogonal(3.55, 0.05, 250.0)
	camera.position = Vector3(0, 3.2, 10)
	camera.look_at(Vector3(0, 1.23, 0))
	var plants: Array[Plant] = []
	for id: String in LIMITS:
		_check(not ResourceLoader.has_cached(Plant.DATA % id), "Unexpected preload " + id)
	for id: String in LIMITS:
		var plant := Plant.new()
		view.add_child(plant)
		plant.position.x = (plants.size() - 1.5) * 3.4
		plants.append(plant)
		if not plant.setup(id):
			push_error("Missing harvest resource for " + id)
			quit(1)
			return
		for other: String in LIMITS:
			var loaded := ResourceLoader.has_cached(Plant.DATA % other)
			_check(loaded == (LIMITS.keys().find(other) < plants.size()), "Per-species load " + other)
		var copy := Plant.new()
		_check(copy.setup(id) and copy.base.mesh == plant.base.mesh, "Share the same species mesh")
		copy.free()
		var expected := int({"plant_berry_bush": 7, "plant_fungi": 3}.get(id, 0))
		_check(plant.items.size() == expected, id + " item count")
		var anchors := []
		for item in plant.items:
			anchors.append(item.transform)
		if expected:
			plant.items[0].hide()
		var previous := 1000000
		var totals := []
		for lod in 4:
			plant.select_level(lod)
			var count := _triangles(plant.base.mesh)
			if expected:
				count += _triangles(plant.items[0].mesh) * expected
				_check(not plant.items[0].visible, "Harvested item returned")
			for i in plant.items.size():
				_check(plant.items[i].transform == anchors[i], "Anchor changed")
				_check(plant.items[i].mesh == plant.items[0].mesh, "Unshared mesh")
			_check(count > 0 and count <= LIMITS[id][lod] and count < previous, id + " budget")
			previous = count
			totals.append(count)
		if expected:
			plant.items[0].show()
		plant.select_level(0)
		_check_surfaces(plant.base.mesh, [0, 7])
		match id:
			"plant_berry_bush":
				_check_surfaces(plant.base.mesh, [1])
				_check_surfaces(plant.items[0].mesh, [2])
			"plant_wheat":
				_check_surfaces(plant.base.mesh, [3])
			"plant_fungi":
				_check_surfaces(plant.items[0].mesh, [4, 5, 6])
		print(id, " triangles=", totals)
	# Drive automatic selection in both directions, including multi-level jumps.
	for projection in [Camera3D.PROJECTION_ORTHOGONAL, Camera3D.PROJECTION_PERSPECTIVE]:
		camera.projection = projection
		camera.fov = 53.13
		camera.rotation = Vector3.ZERO
		for lod in [0, 1, 2, 3, 2, 1, 0, 3, 0]:
			var span: float = [4.0, 13.0, 34.0, 98.0][lod]
			camera.size = span
			camera.position = Vector3(0, 1.2, span)
			await process_frame
			await process_frame
			for plant in plants:
				_check(plant.level == lod, "Unexpected automatic LOD at span " + str(span))
		print("projection=", projection, " automatic LOD 012321030 checked")
	# Sweep each threshold from both sides, then jitter inside the dead band.
	camera.set_orthogonal(4.0, 0.05, 250.0)
	var heights := {}
	for plant in plants:
		var bounds := plant.base.mesh.get_aabb()
		for item in plant.items:
			bounds = bounds.merge(item.transform * item.mesh.get_aabb())
		heights[plant] = bounds.size.y
	for boundary in 3:
		for direction in 2:
			var expected := boundary + direction
			for factor in [1.18 if direction == 0 else 0.82, 0.96, 1.04, 0.96]:
				for plant in plants:
					var height: float = heights[plant]
					plant.scale = Vector3.ONE * camera.size * Plant.BOUNDARIES[boundary] * factor / height
				await process_frame
				await process_frame
				for plant in plants:
					_check(plant.level == expected, "LOD jitter at boundary " + str(boundary))
	for plant in plants:
		plant.scale = Vector3.ONE
	print("Hysteresis checked at all three boundaries")
	if "capture" in args:
		await _capture(view, camera, plants)
		await process_frame
	if "transitions" in args or "fidelity" in args:
		if DisplayServer.get_name() == "headless":
			_check(false, "Visual comparisons require desktop rendering")
		else:
			_setup_studio(view, camera)
			await _compare_transitions(view, camera, plants)
			if "fidelity" in args:
				await _compare_reference(view, camera, plants)
	print("PASS_HARVEST_LOD=", _ok)
	quit(0 if _ok else 1)


func _setup_studio(view: SubViewport, camera: Camera3D) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT))
	view.size = Vector2i(1280, 720)
	view.msaa_3d = Viewport.MSAA_4X
	camera.set_orthogonal(7.0, 0.05, 300.0)
	camera.position = Vector3(0, 2.9, 10.0)
	camera.look_at(Vector3.ZERO)
	var sky := Environment.new()
	sky.background_mode = Environment.BG_COLOR
	sky.background_color = Color("eadbc7")
	sky.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.ambient_light_color = Color("d8e3ff")
	sky.ambient_light_energy = 0.56
	camera.environment = sky
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-44, 47, 0)
	key.light_color = Color("ffdeb3")
	key.light_energy = 1.34
	key.shadow_enabled = true
	view.add_child(key)


func _compare_transitions(view: SubViewport, camera: Camera3D, plants: Array[Plant]) -> void:
	# Approach the same projected size from opposite sides of the hysteresis band.
	for angle in [0.0, 0.89]:
		var path := "switch.png" if angle == 0.0 else "switch_side.png"
		var sheet := Image.create_empty(1280, 864, false, Image.FORMAT_RGBA8)
		var y := 0
		for cut in Plant.BOUNDARIES.size():
			var height: int = [242, 122, 68][cut]
			var span: float = 2.25 / Plant.BOUNDARIES[cut]
			for i in plants.size():
				var plant := plants[i]
				plant.set_process(true)
				plant.rotation.y = angle
				plant.scale = Vector3.ONE * 2.25 / plant._height
				plant.position = Vector3(span * (i - 1.5) * 320 / 720, -1.12, 0)
			for side in 2:
				camera.size = span * (0.81 if side == 0 else 1.23)
				await process_frame
				await process_frame
				camera.size = span
				await RenderingServer.frame_post_draw
				await RenderingServer.frame_post_draw
				for plant in plants:
					_check(plant.level == cut + side, "Incorrect automatic level " + path)
				var image := view.get_texture().get_image()
				image.convert(Image.FORMAT_RGBA8)
				var crop := Rect2i(0, 360 - height / 2, 1280, height)
				sheet.blit_rect(image, crop, Vector2i(0, y + side * height))
			for i in plants.size():
				var id: String = LIMITS.keys()[i]
				_compare_pair(sheet, Rect2i(i * 320, y, 320, height), Vector2i(0, height),
						SWITCH_LIMITS[id][cut], "%s %s %d->%d" % [id, path, cut, cut + 1])
			y += 2 * height
		_check(sheet.save_png(OUTPUT + path) == OK, "Transition capture failed")


func _compare_reference(view: SubViewport, camera: Camera3D, plants: Array[Plant]) -> void:
	var file := FileAccess.open(OUTPUT + "reference.bin", FileAccess.READ)
	if not file or file.get_buffer(4).get_string_from_ascii() != "HAR2":
		_check(false, "Build the high-poly reference first")
		return
	camera.size = 7.0
	camera.position.y += 1.22
	var sources: Array[Node3D] = []
	for i in plants.size():
		var plant := plants[i]
		plant.set_process(false)
		plant.scale = Vector3.ONE
		plant.select_level(0)
		plant.position = Vector3((i % 2 - 0.5) * 5.4, 0, (floori(i / 2.0) - 0.5) * 3.5 / sin(atan(0.29)))
		var source := Node3D.new()
		source.position = plant.position
		view.add_child(source)
		for part in file.get_32():
			var axes := file.get_buffer(48).to_vector3_array()
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = file.get_buffer(file.get_32()).to_vector3_array()
			arrays[Mesh.ARRAY_NORMAL] = file.get_buffer(file.get_32()).to_vector3_array()
			arrays[Mesh.ARRAY_COLOR] = file.get_buffer(file.get_32()).to_color_array()
			arrays[Mesh.ARRAY_INDEX] = file.get_buffer(file.get_32()).to_int32_array()
			var original := ArrayMesh.new()
			original.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			var obj := MeshInstance3D.new()
			obj.transform = Transform3D(axes[0], axes[1], axes[2], axes[3])
			obj.mesh = original
			obj.material_override = plant.base.mesh.surface_get_material(0)
			source.add_child(obj)
		sources.append(source)
	file.close()
	for angle in [0.0, 0.89]:
		var sheet := Image.create_empty(1520, 720, false, Image.FORMAT_RGBA8)
		for side in 2:
			for i in plants.size():
				sources[i].visible = side == 0
				plants[i].visible = side == 1
				sources[i].rotation.y = angle
				plants[i].rotation.y = angle
			for frame in 5:
				await RenderingServer.frame_post_draw
			var image := view.get_texture().get_image()
			image.convert(Image.FORMAT_RGBA8)
			for col in 2:
				var x := roundi(640 + (col - 0.5) * 5.4 * 720 / 7.0) - 190
				sheet.blit_rect(image, Rect2i(x, 0, 380, 720), Vector2i(760 * col + 380 * side, 0))
		var path := "engine.png" if angle == 0 else "engine_side.png"
		_check(sheet.save_png(OUTPUT + path) == OK, "Fidelity capture failed")
		for i in plants.size():
			var origin := Vector2i((i % 2) * 760, floori(i / 2.0) * 360)
			_compare_pair(sheet, Rect2i(origin, Vector2i(380, 360)), Vector2i(380, 0),
					Vector2(0.97, 10.0), str(LIMITS.keys()[i]) + " " + path)
		if angle > 0.0:
			# Interior patches in the fixed 720p side view, away from silhouettes.
			_check_texture(sheet, Rect2i(118, 569, 21, 13), "chia veins")
			_check_texture(sheet, Rect2i(896, 476, 84, 24), "cap mottling")
			_check_texture(sheet, Rect2i(906, 535, 57, 11), "stem fibres")


func _check_texture(sheet: Image, patch: Rect2i, label: String) -> void:
	# Adjacent-pixel contrast on the display image. Flat vertex colors can
	# score well on whole-plant differences when BOTH meshes lose the grain.
	var contrasts := []
	for offset in [0, 380]:
		var total := 0.0
		for y in range(patch.position.y, patch.end.y):
			for x in range(patch.position.x, patch.end.x - 1):
				var a := sheet.get_pixel(x + offset, y).get_luminance()
				var b := sheet.get_pixel(x + offset + 1, y).get_luminance()
				total += absf(a - b)
		contrasts.append(255.0 * total / ((patch.size.x - 1) * patch.size.y))
	var ratio: float = contrasts[1] / maxf(contrasts[0], 0.001)
	print(label, " local contrast [source, LOD0]=", contrasts)
	_check(minf(contrasts[0], contrasts[1]) >= 5.5 and ratio >= 0.7 and ratio <= 1.3,
			"Unexpected local texture contrast on " + label)


func _compare_pair(sheet: Image, area: Rect2i, offset: Vector2i, limits: Vector2, label: String) -> void:
	var background := sheet.get_pixel(0, 0)
	var overlap := 0
	var foreground := 0
	var error := 0.0
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var a := sheet.get_pixel(x, y)
			var b := sheet.get_pixel(x + offset.x, y + offset.y)
			var da := a - background
			var db := b - background
			var in_a := maxf(absf(da.r), maxf(absf(da.g), absf(da.b))) > 12.5 / 255.0
			var in_b := maxf(absf(db.r), maxf(absf(db.g), absf(db.b))) > 12.5 / 255.0
			if in_a or in_b:
				foreground += 1
				overlap += int(in_a and in_b)
				error += absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b)
	var iou := float(overlap) / maxi(foreground, 1)
	var mae := 255.0 * error / (3 * maxi(foreground, 1))
	print(label, " IoU=", iou, " RGB_MAE=", mae)
	_check(iou >= limits.x and mae <= limits.y, "Image comparison outside limits " + label)


func _capture(view: SubViewport, camera: Camera3D, plants: Array[Plant]) -> void:
	if DisplayServer.get_name() == "headless":
		_check(false, "Capture needs desktop rendering")
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT))
	var sky := Environment.new()
	sky.background_mode = Environment.BG_COLOR
	sky.background_color = Color("dfc9b2")
	sky.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.ambient_light_color = Color("ecf1ff")
	sky.ambient_light_energy = 0.68
	camera.environment = sky
	var light := DirectionalLight3D.new()
	view.add_child(light)
	light.rotation_degrees = Vector3(-42, 48, 0)
	light.light_color = Color("ffe2ac")
	light.light_energy = 1.65
	light.shadow_enabled = true
	camera.set_orthogonal(3.55, 0.05, 250.0)
	camera.position = Vector3(0, 3.2, 10)
	camera.look_at(Vector3(0, 1.23, 0))
	var sheet := Image.create_empty(1600, 1600, false, Image.FORMAT_RGBA8)
	for lod in 4:
		for plant in plants:
			plant.set_process(false)
			plant.select_level(lod)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var frame := view.get_texture().get_image()
		frame.convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(frame, Rect2i(Vector2i.ZERO, view.size), Vector2i(0, lod * 400))
		print("forced LOD", lod, " primitives=", view.get_render_info(
				Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME),
				" calls=", view.get_render_info(
				Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME))
	_check(sheet.save_png(OUTPUT + "godot.png") == OK, "Could not save sheet")
	light.queue_free()
