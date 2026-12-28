extends Node3D
## One translated sample in the shared ocean. Never owns a viewport or renderer.
const Data := preload("res://scripts/environment/crest_data.gd")
const Inputs := preload("res://scripts/environment/crest_source_inputs.gd")
const Bodies := preload("res://scripts/environment/crest_scene_body.gd")
var sea: Node
var tracks := {}
var events: Node
var actors: Array[Bodies] = []
var emitter: Marker3D
var sockets: Array[Marker3D] = []
var source: Dictionary
var elapsed := 0.0
var animated := {}
var attached := {}
var noise := FastNoiseLite.new()
var hidden := {}
var level := 0.0
var bed: Dictionary
var meshes := 0
var captured := false
var viewpoint := Transform3D.IDENTITY
var helm: Bodies
var active := false
var sample := ""


func build(data: Dictionary, guid: String, host: Node, center: Vector2) -> void:
	source = data
	sea = host
	sample = source.paths[guid].get_file().get_basename()
	name = sample
	var rows: Array = source.objects[guid] + source.scenes[guid]
	events = preload("res://scripts/environment/crest_scene_events.gd").new()
	add_child(events)
	events.configure(rows, source, true)
	for row in rows:
		if not _active(row):
			continue
		var s: Dictionary = row.settings
		match row["class"]:
			"SimpleMotion":
				var pivot := Node3D.new()
				add_child(pivot)
				pivot.global_transform = Inputs.world_pose(row).orthonormalized()
				tracks[row.transform.id] = {"pivot": pivot, "origin": pivot.position,
						"velocity": Basis.FLIP_Z * Inputs.source_vector(s._Velocity),
						"spin": -(Basis.FLIP_Z * Inputs.source_vector(s._AngularVelocity)) * PI/180.0}
			"RandomMotion":
				var pivot := Node3D.new()
				add_child(pivot)
				pivot.global_transform = Inputs.world_pose(row).orthonormalized()
				animated[row.transform.id] = {"pivot": pivot, "origin": pivot.position, "settings": s}
			"WaterRenderer":
				level = Inputs.world_pose(row).origin.y
			"DepthProbe":
				bed = {"side": int(s._Resolution), "width": Inputs.world_pose(row).basis.x.length(),
						"faces": PackedVector3Array()}
			"Rigidbody":
				var body := Bodies.new()
				add_child(body)
				body.configure(row, rows, sea)
				actors.append(body)
				if body.player:
					helm = body
					body.player = false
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
				if parent != self:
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
			"Camera":
				viewpoint = Inputs.world_pose(row).orthonormalized()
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
	position = Vector3(center.x, sea.contacts.level - level, center.y)
	if not bed.is_empty():
		var image := Image.create_empty(bed.side, bed.side, false, Image.FORMAT_RF)
		image.fill(Color(-65504, 0, 0))
		var texture := ImageTexture.create_from_image(image)
		preload("res://scripts/environment/islet_graybox.gd").rasterize_bed(texture, bed.faces, bed.width)
		var heights := texture.get_image().get_data().to_float32_array()
		var pixels := PackedVector4Array()
		pixels.resize(heights.size())
		for i in heights.size():
			pixels[i] = Vector4(heights[i] + position.y, 0, 0, 0)
			captured = captured or heights[i] > level
		bed.erase("faces")
		bed.center = center
		bed.pixels = pixels
	for socket in sockets:
		socket.set_meta("previous", socket.global_position)
	if emitter:
		emitter.previous = emitter.global_position
		emitter.map_origin = center
	set_near(false)


func set_near(nearby: bool) -> void:
	active = nearby
	for body in actors:
		body.set_physics_process(nearby)
		if not nearby:
			body.freeze = true


func listen(enabled: bool) -> void:
	events.silent = not enabled
	for player in events.audio.values():
		player.playing = enabled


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
	return self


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
			print_verbose("CREST_FBX ", mesh.get_aabb(), " world=", pose * mesh.get_aabb())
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
	if parent == self and not bed.is_empty():
		bed.faces.append_array(pose * mesh.get_faces())
	if parent == self and sample in ["Main", "Stylized", "Waterfall"] and mesh is not QuadMesh:
		node.create_trimesh_collision()
		node.get_child(-1).collision_layer = PhysicsLayers.SOLID_WORLD


func _process(delta: float) -> void:
	if not active or not sea.crest_preview.ready:
		return
	var selected: bool = sea.crest_preview.sample_name == sample
	var dt := minf(delta, 0.1)
	elapsed += dt
	for track in tracks.values():
		track.pivot.position += track.velocity * dt
		# A linear demo track must stay reachable when revisiting this district.
		if track.pivot.position.distance_to(track.origin) > 72.0:
			track.pivot.position = track.origin
		track.pivot.basis *= Basis.from_euler(track.spin * dt)
	if selected and is_instance_valid(emitter):
		emitter.update_map(dt, sea.crest_preview)
	_animate(dt)
	events.update(elapsed, sea.crest_preview, sea.contacts.level)
	if selected and not attached.is_empty():
		for item in sea.crest_preview.source_inputs:
			if attached.has(item.get("transform_id", "")):
				var binding: Dictionary = attached[item.transform_id]
				if not binding.has("local"):
					binding.local = binding.original * (global_transform.affine_inverse() * item.transform)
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


func _animate(dt: float) -> void:
	for entry in animated.values():
		var pivot: Node3D = entry.pivot
		var s: Dictionary = entry.settings
		var axis := Basis.FLIP_Z * Inputs.source_vector(s._Axis)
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
