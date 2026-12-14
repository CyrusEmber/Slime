extends SceneTree
## Build the selected package scene from the local JSON, separately from the island.
const Data := preload("res://scripts/environment/crest_data.gd")
const Inputs := preload("res://scripts/environment/crest_source_inputs.gd")
const Host := preload("res://scripts/environment/crest_host.gd")
const SeaPanel := preload("res://scripts/crest_panel.gd")
const Bodies := preload("res://scripts/environment/crest_scene_body.gd")
var world := Node3D.new()
var camera := Camera3D.new()
var sea := Host.new()
var panel: SeaPanel
var tracks := {}
var events: Node
var actors: Array[Bodies] = []
var emitter: Marker3D
var sockets: Array[Marker3D] = []
var source: Dictionary
var sample := ""
var example := 0
var cycling := false
var all_passed := true
var checking := false
var frames := 0
var elapsed := 0.0
var peak := 0.0
var meshes := 0
var terrain := PackedVector3Array()
var depth_size := 64
var extent := 256.0
var animated := {}
var attached := {}
var noise := FastNoiseLite.new()
var hidden := {}
var level := 0.0
var captured := false


func _initialize() -> void:
	root.window_input.connect(_input)
	_build.call_deferred()


func _build() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--crest-sample="):
			sample = arg.get_slice("=", 1)
		if arg.begins_with("--crest-example=") and frames == 0 and not cycling:
			example = maxi(0, int(arg.get_slice("=", 1)) - 1)
		if arg == "--check-scene":
			checking = true
	source = JSON.parse_string(FileAccess.get_file_as_string(Data.DEFAULT_PATH))
	var guid := ""
	for key in source.get("objects", {}):
		if source.paths[key].ends_with("/" + sample + ".unity"):
			guid = key
	if sample == "Examples" and not source.get("examples", []).is_empty():
		example = mini(example, source.examples.size() - 1)
		guid = source.examples[example]
		sea.crest_preview.example_guid = guid
		root.title = "Crest 5.10   " + source.paths[guid].get_file().get_basename() + "   N / M"
	if guid.is_empty():
		push_error("Missing scene data. Reimport the Crest package.")
		quit(1)
		return
	world.name = sample
	root.add_child(world)
	var rows: Array = source.objects[guid] + source.scenes[guid]
	events = preload("res://scripts/environment/crest_scene_events.gd").new()
	world.add_child(events)
	events.configure(rows, source, checking)
	for row in rows:
		if not _active(row):
			continue
		var s: Dictionary = row.settings
		match row["class"]:
			"SimpleMotion":
				var pivot := Node3D.new()
				world.add_child(pivot)
				pivot.global_transform = Inputs.world_pose(row).orthonormalized()
				tracks[row.transform.id] = {"pivot": pivot, "origin": pivot.position,
						"velocity": Basis.FLIP_Z * Inputs._vec(s._Velocity),
						"spin": -(Basis.FLIP_Z * Inputs._vec(s._AngularVelocity)) * PI/180.0}
			"RandomMotion":
				var pivot := Node3D.new()
				world.add_child(pivot)
				pivot.global_transform = Inputs.world_pose(row).orthonormalized()
				animated[row.transform.id] = {"pivot": pivot, "origin": pivot.position, "settings": s}
			"WaterRenderer":
				level = Inputs.world_pose(row).origin.y
			"DepthProbe":
				depth_size = int(s._Resolution)
				extent = Inputs.world_pose(row).basis.x.length()
			"Rigidbody":
				var body := Bodies.new()
				world.add_child(body)
				body.configure(row, rows, sea)
				actors.append(body)
		if s.get("_Data") is Dictionary and s._Data.get("_DisableRenderer", false):
			hidden[s._Data._Renderer.fileID] = true
	for row in rows:
		if not _active(row) or not row.has("transform"):
			continue
		var pose := Inputs.world_pose(row)
		var parent := _parent_for(row)
		var s: Dictionary = row.settings
		match row["class"]:
			"ClipLodInput", "FoamLodInput", "AnimatedWavesLodInput", "LevelLodInput":
				if parent != world:
					if parent is Bodies and row["class"] == "ClipLodInput":
						parent.clips_interior = true
					var clip := Marker3D.new()
					parent.add_child(clip)
					clip.global_transform = pose
					attached[row.transform.id] = {"node": clip, "original": pose.affine_inverse()}
			"TrailRenderer", "ParticleSystem":
				emitter = preload("res://scripts/environment/crest_foam_emitter.gd").new()
				parent.add_child(emitter)
				emitter.global_transform = pose
				emitter.configure(row, rows, source)
				sea.crest_preview.has_emitter = true
			"Camera":
				parent.add_child(camera)
				camera.global_transform = pose.orthonormalized()
				camera.fov = s["field of view"]
				camera.near = s["near clip plane"]
				camera.far = s["far clip plane"]
				camera.current = true
			"Light":
				var sun := DirectionalLight3D.new()
				world.add_child(sun)
				sun.global_transform = pose.orthonormalized()
				sun.light_energy = s.m_Intensity
				sun.light_color = _color(s.m_Color)
				sun.shadow_enabled = bool(s.m_Shadows.m_Type)
			"MeshRenderer":
				if not hidden.has(row.id):
					_mesh(row, parent, pose)
			"SphereWaterInteraction":
				var marker := Marker3D.new()
				parent.add_child(marker)
				marker.global_transform = pose
				marker.set_meta("settings", s)
				marker.set_meta("previous", pose.origin)
				sockets.append(marker)
	if not camera.is_inside_tree():
		push_error("No imported camera")
		quit(1)
		return
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = PhysicalSkyMaterial.new()
	world.get_world_3d().environment = env
	_water()
	cycling = false
	print("CREST_SCENE ", root.title, " ", sample, " meshes=", meshes, " bodies=", actors.size(),
			" sockets=", sockets.size(), " camera=", camera.global_position, " bed=", captured)


func _active(row: Dictionary) -> bool:
	return bool(row.enabled) and bool(row.get("active", true))


func _parent_for(row: Dictionary) -> Node3D:
	for pose in [row.transform] + row.get("ancestors", []):
		for actor in actors:
			if actor.matches(row, pose.id):
				return actor
		if events.tracks.has(pose.id):
			return events.tracks[pose.id].node
		if animated.has(pose.id):
			return animated[pose.id].pivot
		if tracks.has(pose.id):
			return tracks[pose.id].pivot
	return world


func _color(c: Dictionary) -> Color:
	return Color(c.r, c.g, c.b, c.a)


func _mesh(row: Dictionary, parent: Node3D, pose: Transform3D) -> void:
	var mesh: Mesh
	match row.mesh.get("fileID", ""):
		"10202": mesh = BoxMesh.new()
		"10206": mesh = CylinderMesh.new()
		"10207": mesh = SphereMesh.new()
		"10208": mesh = CapsuleMesh.new()
		"10209":
			var plane := PlaneMesh.new()
			plane.size = Vector2.ONE * 10.0
			mesh = plane
		"10210": mesh = QuadMesh.new()
		_:
			if not source.paths.get(row.mesh.get("guid", ""), "").ends_with("/Island.fbx"):
				push_error("Unsupported mesh " + str(row.mesh))
				return
			var doc := FBXDocument.new()
			var state := FBXState.new()
			var path := Data.DEFAULT_PATH.get_base_dir().path_join("Island.fbx")
			if doc.append_from_file(ProjectSettings.globalize_path(path), state) != OK:
				push_error("Cannot load the package island mesh")
				return
			var scene := doc.generate_scene(state)
			var nodes := scene.find_children("*", "MeshInstance3D", true, false)
			if not nodes.is_empty():
				mesh = nodes[0].mesh
			scene.free()
			if mesh == null:
				push_error("Empty island FBX")
				return
			pose.basis = pose.basis.scaled(Vector3.ONE * float(row.mesh.scale))
			print("CREST_FBX ", mesh.get_aabb(), " world=", pose * mesh.get_aabb())
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.name = row.name
	parent.add_child(node)
	node.global_transform = pose
	var materials: Array = row.settings.m_Materials
	for i in mini(materials.size(), mesh.get_surface_count()):
		var props: Dictionary = source.prop_materials.get(materials[i].get("guid", ""), {})
		if props.is_empty():
			continue
		var mat := StandardMaterial3D.new()
		mat.albedo_color = _color(props.get("_BaseColor", props.get("_Color", {"r":1,"g":1,"b":1,"a":1})))
		mat.roughness = 1.0 - float(props.get("_Smoothness", 0.5))
		mat.metallic = props.get("_Metallic", 0.0)
		node.set_surface_override_material(i, mat)
	meshes += 1
	if depth_size > 64 and parent == world:
		terrain.append_array(pose * mesh.get_faces())


func _water() -> void:
	var image := Image.create_empty(depth_size, depth_size, false, Image.FORMAT_RF)
	image.fill(Color(-65504, 0, 0))
	var bed := ImageTexture.create_from_image(image)
	if not terrain.is_empty():
		preload("res://scripts/environment/islet_graybox.gd").rasterize_bed(bed, terrain, extent)
		for height in bed.get_image().get_data().to_float32_array():
			if height > level:
				captured = true
				break
	var surface := ShaderMaterial.new()
	surface.shader = preload("res://assets/shaders/environment/crest_surface.gdshader")
	surface.set_shader_parameter("bed_height", bed)
	surface.set_shader_parameter("water_extent", extent)
	surface.set_shader_parameter("water_level", level)
	var water := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	# Preserve a fine central grid and expand the outer cells to the camera horizon.
	surface.set_shader_parameter("crest_horizon", camera.far)
	plane.size = Vector2.ONE * 64.0
	plane.subdivide_width = 511
	plane.subdivide_depth = 511
	water.mesh = plane
	water.material_override = surface
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	water.extra_cull_margin = camera.far
	water.visible = false
	world.add_child(water)
	sea.contacts = preload("res://scripts/environment/crest_contacts.gd").new()
	world.add_child(sea.contacts)
	sea.contacts.sea = sea
	water.add_child(sea)


func _process(delta: float) -> bool:
	if cycling:
		return false
	frames += 1
	if checking and frames > 900:
		quit(1)
	if not sea.crest_preview.ready:
		return false
	if not panel:
		panel = SeaPanel.new()
		root.add_child(panel)
		panel.setup_crest(sea.crest_preview)
		panel.hide()
	var dt := minf(delta, 0.1)
	elapsed += dt
	for track in tracks.values():
		track.pivot.position += track.velocity * dt
		track.pivot.basis *= Basis.from_euler(track.spin * dt)
	if is_instance_valid(emitter):
		emitter.update_map(dt, sea.crest_preview)
	_animate(dt)
	events.update(elapsed, sea.crest_preview, level)
	if not attached.is_empty():
		for item in sea.crest_preview.source_inputs:
			if attached.has(item.transform_id):
				var binding: Dictionary = attached[item.transform_id]
				if not binding.has("local"):
					binding.local = binding.original * item.transform
				item.transform = binding.node.global_transform * binding.local
		sea.crest_preview.set_inputs(sea.crest_preview.area_inputs)
	for socket in sockets:
		var pos := socket.global_position
		var v: Vector3 = (pos - socket.get_meta("previous")) / maxf(dt, 0.00001)
		socket.set_meta("previous", pos)
		var sphere: Dictionary = socket.get_meta("settings").duplicate()
		var id := socket.get_instance_id()
		sea.crest_preview.sample_fields(socket, Vector2(pos.x, pos.z), sphere._Radius)
		sphere.merge({"position": pos, "radius": sphere._Radius, "velocity": v, "query_id": id})
		sea.contacts.hulls[id] = sphere
	if checking:
		_check()
	return false


func _animate(dt: float) -> void:
	for entry in animated.values():
		var pivot: Node3D = entry.pivot
		var s: Dictionary = entry.settings
		var axis := Basis.FLIP_Z * Inputs._vec(s._Axis)
		var perpendicular := Vector3.UP.cross(axis).normalized()
		var phase := Vector2.from_angle(s._Frequency * elapsed) * 0.5 + Vector2.ONE * 0.5
		noise.noise_type = FastNoiseLite.TYPE_PERLIN
		noise.frequency = 1.0
		var offset := axis * noise.get_noise_2dv(phase)
		offset += perpendicular * s._OrthogonalMotion * noise.get_noise_2d(1.0-phase.y, phase.x)
		pivot.position = entry.origin + offset * minf(s._Amplitude, s._Amplitude * elapsed)
		var t: float = elapsed * s._RotationFrequency
		var turn := Vector3(-sin(t), -sin(t*0.83), sin(t*1.14)) * deg_to_rad(s._RotationVelocity) * dt
		pivot.basis *= Basis.from_euler(turn)


func _check() -> void:
	var result := sea.crest_preview.sample_fields(world, Vector2.ZERO, 0.1)
	if not result.is_empty():
		peak = maxf(peak, absf(result.DynamicWavesLod.x))
	if elapsed < (3.0 if not actors.is_empty() else (2.0 if sample == "Ripples" else 1.0)):
		return
	var ok: bool = not result.is_empty() and camera.current and sea.get_parent().visible
	if sample == "Examples":
		var current := sea.crest_preview
		match current.sample_name:
			"Examples_TrailRenderer", "Examples_ParticlesRenderer":
				ok = ok and is_instance_valid(emitter) and emitter.published
			"Examples_ShaderGraphInput":
				ok = ok and current.source_inputs.any(func(item): return item.layer == "AnimatedWavesLod" and item.value.w == 6)
			"Examples_Wake":
				ok = ok and tracks.size() == 2 and sockets.size() == 1 and "DynamicWavesLod" in current.enabled_layers
			"Examples_Color":
				ok = ok and current.source_inputs.size() >= 2 and "AbsorptionLod" in current.enabled_layers and "ScatteringLod" in current.enabled_layers
			"Examples_Albedo":
				ok = ok and "AlbedoLod" in current.enabled_layers and not current.source_inputs.is_empty()
			"Examples_OverrideGlobalWaves":
				ok = ok and current.source_inputs.any(func(item): return item.layer == "AnimatedWavesLod" and item.value.w == 7)
			"Examples_WavePatch":
				ok = ok and current.has_fft and current.selected == "Wind Waves"
			"Examples_VaryingWaterLevel":
				ok = ok and "LevelLod" in current.enabled_layers and not current.source_inputs.is_empty()
	if sample == "Examples" and sea.crest_preview.sample_name.begins_with("Examples_Audio"):
		ok = ok and events.updates > 0 and not events.audio.is_empty()
		print("CREST_AUDIO ", events.audio.size(), " streams, ", events.updates, " updates")
	if sample == "Ripples":
		ok = ok and peak > 0.0
	if sample == "Wakes":
		ok = ok and sockets.size() == 5 and tracks.size() == 1
		ok = ok and tracks.values()[0].pivot.position.z < tracks.values()[0].origin.z - 1.0
	if sample in ["Boats", "Boat"]:
		ok = ok and actors.size() == 5 and actors.any(func(body): return body.was_wet)
		for body in actors:
			print("CREST_BODY ", body.name, " wet=", body.was_wet, " position=", body.global_position,
					" control=", body.control, " player=", body.player)
			ok = ok and body.global_position.is_finite() and not body.freeze and body.was_wet
			ok = ok and not body.find_children("*", "CollisionShape3D", false, false).is_empty()
	if sample == "Boat":
		print("CREST_BOAT_INPUTS ", sea.crest_preview.source_inputs.size(), " attached=", attached.size())
		ok = ok and sea.crest_preview.source_inputs.size() == 4 and attached.size() == 1
	if sample == "Waterfall":
		ok = ok and sea.crest_preview.source_inputs.size() == 6 and result.get("LevelLod", Vector4.ZERO).x > 4.9
	if sample == "Main":
		ok = ok and meshes == 2
	if sample in ["Main", "Stylized"]:
		ok = ok and captured
	print("CREST_SCENE_CHECK ", sample, " peak=", peak, " ", ok)
	all_passed = all_passed and ok
	if sample == "Examples" and example + 1 < source.examples.size():
		_cycle(1)
	else:
		quit(0 if all_passed else 1)


func _cycle(direction: int) -> void:
	if cycling or not sea.crest_preview.ready:
		return
	cycling = true
	example = wrapi(example + direction, 0, source.examples.size())
	panel.queue_free()
	world.queue_free()
	await process_frame
	await process_frame
	panel = null
	world = Node3D.new()
	camera = Camera3D.new()
	sea = Host.new()
	tracks.clear()
	actors.clear()
	sockets.clear()
	animated.clear()
	attached.clear()
	hidden.clear()
	terrain.clear()
	captured = false
	depth_size = 64
	extent = 256.0
	elapsed = 0
	peak = 0
	frames = 0
	meshes = 0
	_build()


func _input(event: InputEvent) -> void:
	if cycling:
		return
	if sample == "Examples" and not checking and event is InputEventKey and not event.pressed:
		if event.keycode in [KEY_N, KEY_M]:
			_cycle(-1 if event.keycode == KEY_N else 1)
			return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_TAB and panel:
		panel.visible = not panel.visible
