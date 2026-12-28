extends Node
## Island host for Crest rendering, simulation and queries.
const Preview := preload("res://scripts/environment/crest_preview.gd")
const Tiles := preload("res://scripts/environment/crest_mesh.gd")
const CrestCamera := preload("res://scripts/environment/crest_camera.gd")
const AFTER_ANIMATED_WAVES := 1
var crest_preview := Preview.new()
var contacts: Node
var current := Vector2.ZERO
var switching := false
var island_shadows := false
var shore_materials: Array[ShaderMaterial] = []
var sand_material: ShaderMaterial
const Spray := preload("res://scripts/environment/rock_spray.gd")
var _spray: Spray
var mainland_ground: ShaderMaterial
var valley_bed: Dictionary
var _island_reefs := {}
var _mainland_reefs := {}
# Session-wide share of the active preset's shoreline source inside shallow water.
# Island uses strength 2.0, so 7.5% gives the Beach sample's 0.15.
var shallow_shore_share := 0.075:
	set(value):
		shallow_shore_share = clampf(value, 0.0, 1.0)
		crest_preview.set_shallow_shore_share(shallow_shore_share)
		if _pending:
			_pending.set_shallow_shore_share(shallow_shore_share)
var shallow_foam_gain := 1.0:
	set(value):
		shallow_foam_gain = clampf(value, 0.0, 3.0)
		crest_preview.set_shallow_foam_gain(shallow_foam_gain)
		if _pending:
			_pending.set_shallow_foam_gain(shallow_foam_gain)
var _pending: Preview
# Both sides of a preset change bind the same river textures.
var river := preload("res://scripts/environment/island_shallows.gd").new()
var _surface: ShaderMaterial
var _bound := false
var _elapsed := 0.0
var _sun: DirectionalLight3D
var _tiles: Tiles
var _camera: CrestCamera
var _visibility := preload("res://scripts/environment/water_visibility.gd").new()
var schedule_water := true
var local_floaters := true
var presentation_interval := 1


func _ready() -> void:
	get_parent().layers = CrestCamera.WATER_LAYER
	_surface = get_parent().material_override
	contacts.level = _surface.get_shader_parameter("water_level")
	if not RenderingServer.get_rendering_device():
		push_error("Crest requires a RenderingDevice.")
		return
	crest_preview.enable_island_shadows = island_shadows
	crest_preview.start(_surface, self)


## Editing can replace abutments and building lots after the initial upload.
## Keep the previous snapshot immutable until the render thread has consumed it.
func sync_valley_bed(pixels: PackedVector4Array) -> void:
	if valley_bed.is_empty() or valley_bed.pixels == pixels:
		return
	valley_bed = valley_bed.duplicate()
	valley_bed.pixels = pixels.duplicate()
	crest_preview.upload_valley_bed(valley_bed)
	if _pending:
		_pending.upload_valley_bed(valley_bed)


func sync_reefs(mainland: bool, tiles: Dictionary) -> void:
	if is_same(tiles, _mainland_reefs if mainland else _island_reefs):
		return
	if mainland:
		_mainland_reefs = tiles
	else:
		_island_reefs = tiles
	_upload_reefs(crest_preview)
	if _pending:
		_upload_reefs(_pending)


func _upload_reefs(preview: Preview) -> void:
	if preview.sample_name == "Island":
		var tiles := _mainland_reefs.merged(_island_reefs)
		RenderingServer.call_on_render_thread(preview._sim.update_reefs.bind(tiles))


func append_district_bed(bed: Dictionary) -> void:
	crest_preview.append_district_bed(bed)
	if _pending:
		_pending.append_district_bed(bed)


func switch_water(sample: String, district: Node3D, guid: String) -> bool:
	if switching or not crest_preview.ready:
		return false
	var same := sample == crest_preview.sample_name
	if same and (sample != "Island" or crest_preview.enable_island_shadows == island_shadows):
		return true
	switching = true
	var surface := ShaderMaterial.new()
	# The current camera may be using a depth-specific shader.
	surface.shader = preload("res://assets/shaders/environment/crest_surface.gdshader")
	for key in ["water_extent", "bed_height", "water_level", "crest_lake", "crest_bed_center"]:
		surface.set_shader_parameter(key, _surface.get_shader_parameter(key))
	_pending = Preview.new()
	_pending.sample_name = sample
	_pending.enable_island_shadows = island_shadows
	_pending.example_guid = guid
	if district:
		_pending.region_offset = district.global_position
		_pending.has_emitter = is_instance_valid(district.emitter)
	_pending.start(surface, self)
	_upload_reefs(_pending)
	for frame in 180:
		await get_tree().process_frame
		if _pending.ready:
			break
	switching = false
	var loaded := _pending.ready
	if loaded and same:
		# ShadowLod changes GPU allocation. Retain the active controls across that rebuild.
		var slots := preload("res://scripts/environment/crest_presets.gd")
		loaded = slots.restore(_pending, slots.snapshot(crest_preview))
	if not loaded:
		_pending.close()
		_pending = null
		return false
	# Keep the current water live until the replacement publishes its textures.
	var old := crest_preview
	crest_preview = _pending
	_pending = null
	_surface = surface
	get_parent().material_override = surface
	if _camera:
		_camera.set_shore_clip(false)
		_camera.queue_free()
		_camera = null
	_bound = false
	_elapsed = 0.0
	contacts.hulls.clear()
	contacts.wet = false
	contacts.lift = 0.0
	if _spray:
		_spray.queue_free()
		_spray = null
	old.close()
	return true


## Bind rendering resources without advancing waves, contacts or the game clock.
func prepare_presentation() -> void:
	if not crest_preview.ready:
		return
	_bind_surface()
	var camera := get_viewport().get_camera_3d()
	if camera:
		var controls: Dictionary = crest_preview.tuning.camera.duplicate()
		controls.level = crest_preview.tuning.fields.level
		# Estimate depth from the still surface. follow_view() would enqueue
		# wave probes and change the live camera tracking state.
		controls.surface_y = contacts.level + controls.level
		crest_preview.prepare_grid(camera.global_position, controls.surface_y)
		_follow_beach()
		RenderingServer.call_on_render_thread(crest_preview._sim.prepare_reef_bed)
		_position_grid(camera, controls)
		_camera.update_view(camera, controls, _sun, crest_preview.volume_absorption)


func warm_air_view() -> bool:
	if not _camera or not RenderingServer.get_rendering_device() or not ClassDB.class_exists(&"SlimeAirView"):
		return false
	return _camera.optics.warm_air(_camera, get_viewport().get_camera_3d(), _surface)


## Use the displacement already submitted for the landing support query.
func prepare_waterline() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera and _camera and crest_preview.simulation_frames > 0:
		# Support may have recentered the cascades after the queued view job.
		var origin := (get_parent() as Node3D).global_position
		if not Vector2(origin.x, origin.z).is_equal_approx(crest_preview.view_center):
			prepare_presentation()
		_camera.draw_waterline(camera)


func _bind_surface() -> void:
	if not is_instance_valid(_sun):
		# Layer-specific fills can enter the tree before the island sun.
		for light: DirectionalLight3D in get_parent().get_parent().find_children("*", "DirectionalLight3D", true, false):
			if light.light_cull_mask & CrestCamera.WATER_LAYER:
				_sun = light
				break
	if is_instance_valid(_sun) and _sun.is_visible_in_tree():
		var rgb := _sun.light_color.srgb_to_linear()
		_surface.set_shader_parameter("sun_direction", _sun.global_basis.z.normalized())
		_surface.set_shader_parameter("sun_radiance", Vector3(rgb.r, rgb.g, rgb.b) * _sun.light_energy)
	else:
		_surface.set_shader_parameter("sun_radiance", Vector3.ZERO)
	if not _bound:
		_bound = true
		if crest_preview.sample_name == "Island":
			_spray = Spray.new()
			add_child(_spray)
			crest_preview._sim.impacts.connect(_spray.receive, CONNECT_DEFERRED)
		for ground in [sand_material, mainland_ground]:
			if ground:
				ground.set_shader_parameter("swash_history", crest_preview.swash_history)
		for key in ["displacement", "absorption", "scattering", "albedo", "flow", "foam_map"]:
			_surface.set_shader_parameter("crest_" + key, crest_preview.get(key))
		var water := get_parent() as MeshInstance3D
		_tiles = Tiles.new()
		water.mesh = _tiles.build(crest_preview.renderer)
		water.ignore_occlusion_culling = true
		water.show()
		# A preview can close before the first GPU result. Own the camera as soon as it exists.
		_camera = CrestCamera.new()
		_camera.shore_materials = shore_materials
		add_child(_camera)
		_camera.setup(_surface, crest_preview)


func _process(delta: float) -> void:
	if not crest_preview.ready:
		return
	_bind_surface()
	var controls: Dictionary = crest_preview.tuning.camera.duplicate()
	controls.level = crest_preview.tuning.fields.level
	_surface.set_shader_parameter("_Crest_FoamBioluminescenceEnabled", bool(controls.glow))
	_elapsed += minf(delta, 0.1)
	_surface.set_shader_parameter("crest_time", _elapsed)
	var camera := get_viewport().get_camera_3d()
	if camera:
		controls.surface_y = crest_preview.follow_view(camera, delta, contacts.level)
	if camera and crest_preview.enabled_layers.has("ShadowLod"):
		var vp := camera.get_camera_projection() * Projection(camera.get_camera_transform().affine_inverse())
		var eye := camera.global_position
		var distance := _sun.directional_shadow_max_distance if is_instance_valid(_sun) else 0.0
		var sun := _sun.global_basis.z.normalized() if is_instance_valid(_sun) else Vector3.DOWN
		var slope := Vector2(sun.x, sun.z) / maxf(0.0001, sun.y)
		# The simulation reads the receiver rendered at the end of the previous frame.
		var receiver: Vector3 = crest_preview.visibility.receiver.position
		crest_preview.shadow_view = PackedVector4Array([vp.x, vp.y, vp.z, vp.w,
				Vector4(eye.x, eye.y, eye.z, distance), Vector4(_sun.directional_shadow_fade_start if is_instance_valid(_sun) else 0.0,
						slope.x, slope.y, float(sun.y > 0.0 and _sun.shadow_enabled and _sun.is_visible_in_tree())),
				Vector4(receiver.x, receiver.z, 0, 0)])
		crest_preview.visibility.follow(crest_preview.view_center)
		var soft: bool = bool(crest_preview.tuning.shadow._DynamicSoftShadows)
		var factor: float = crest_preview.renderer._ShadowLod._SoftJitterExtinctionFactor if soft else 1.0
		_surface.set_shader_parameter("crest_soft_shadow_factor", factor)
	current = Vector2(crest_preview.tuning.fields.flow_x, crest_preview.tuning.fields.flow_z)
	if is_instance_valid(contacts.target):
		contacts.radius = crest_preview.tuning.interaction._Radius
	presentation_interval = _presentation_interval(camera, controls)
	_follow_beach()
	var publish := crest_preview.step(delta, contacts, presentation_interval)
	if camera and publish:
		crest_preview.publish_grid()
		_position_grid(camera, controls)
	_camera.update_view(camera, controls, _sun, crest_preview.volume_absorption)
	if camera and publish:
		_camera.draw_waterline(camera)


func _follow_beach() -> void:
	crest_preview.follow_beach(valley_bed)
	var patch := crest_preview.beach_center
	if _spray:
		_spray.follow(crest_preview.view_center, patch, crest_preview.tuning)
	var width: float = _surface.get_shader_parameter("shallow_width")
	if sand_material:
		sand_material.set_shader_parameter("swash_center", patch)
		sand_material.set_shader_parameter("swash_width", width)
	if mainland_ground:
		mainland_ground.set_shader_parameter("swash_center", patch)
		mainland_ground.set_shader_parameter("swash_width", width if patch != Vector2.ZERO else 0.0)


func _position_grid(camera: Camera3D, controls: Dictionary) -> void:
	var center := crest_preview.view_center
	get_parent().global_position = Vector3(center.x, 0, center.y)
	var eye := camera.global_position - Vector3(center.x, contacts.level + controls.level, center.y)
	var distance := INF
	if controls.volume and controls.culling and camera.global_position.y - controls.surface_y <= -5.0:
		var density := crest_preview.volume_absorption
		distance = -log(clampf(controls.limit, 0.000001, 0.01)) / maxf(0.0001, density[density.min_axis_index()])
	var displacement := crest_preview.reported_displacement
	var margin := Vector3(displacement.x, displacement.y, displacement.x)
	if crest_preview.enabled_layers.has("DynamicWavesLod"):
		var waves: Dictionary = crest_preview.tuning.dynamic
		margin += Vector3(waves._HorizontalDisplace, waves.get("_VerticalDisplacementCullingContributions", 5.0),
				waves._HorizontalDisplace)
	get_parent().mesh = _tiles.visible_mesh(eye, crest_preview.base_scale, margin, distance)
	var far := camera.far
	if is_inf(distance) and get_parent().layers & camera.cull_mask and get_parent().is_visible_in_tree():
		# Require a crossing inside the ordinary rings, before the horizon
		# skirt and the far plane. Leave the near-horizontal band untouched.
		var reach := minf(far - 1.0, 16.0 * crest_preview.base_scale)
		if reach > 0.0:
			controls.sky_slope = maxf(0.15, (margin.y - eye.y + 1.0) / reach)
	get_parent().custom_aabb = AABB(Vector3(-far, -far, -far), Vector3.ONE * (2.0 * far))


func _presentation_interval(camera: Camera3D, controls: Dictionary) -> int:
	# The depth probe only advises distant presentation. Near the coast,
	# uncertain inputs and custom water cameras always get a fresh frame.
	if not schedule_water or not camera or switching or not crest_preview.regions \
			or crest_preview.sample_name != "Island" or controls.mirror or island_shadows \
			or camera.projection != Camera3D.PROJECTION_PERSPECTIVE or contacts.wet \
			or not contacts.boiling.is_empty() or not crest_preview.area_inputs.is_empty():
		_visibility.detach()
		return 1
	var upper := surface_upper_bound()
	if camera.global_position.y < upper + 3.0 or (is_instance_valid(contacts.target) \
			and contacts.target.body_center().y < upper + contacts.radius):
		_visibility.detach()
		return 1
	return _visibility.interval(camera, upper)


func surface_upper_bound() -> float:
	return contacts.level + float(crest_preview.tuning.fields.level) + crest_preview.reported_displacement.y + 0.5


func _remote_distance_squared() -> float:
	if not local_floaters or not schedule_water or switching or not crest_preview.regions \
			or crest_preview.sample_name != "Island" or not crest_preview.example_guid.is_empty() \
			or not crest_preview.area_inputs.is_empty():
		return INF
	return 80.0 * 80.0 if presentation_interval == 1 else 32.0 * 32.0


## Snapshot only the test inputs common to all passive pickups in this pass.
func sample_floater_range(batch: RefCounted) -> void:
	batch.distance_sq = _remote_distance_squared()
	var camera := get_viewport().get_camera_3d()
	if not camera or is_inf(batch.distance_sq):
		batch.distance_sq = INF
		return
	batch.eye = camera.global_position
	if is_instance_valid(contacts.target):
		batch.player = contacts.target.body_center()
	batch.hidden = presentation_interval == Preview.Visibility.HIDDEN_INTERVAL
	if crest_preview.ready:
		batch.upper = surface_upper_bound()


func remote_floater(body: RigidBody3D) -> bool:
	var distance_sq := _remote_distance_squared()
	if is_inf(distance_sq):
		return false
	var camera := get_viewport().get_camera_3d()
	var point := body.global_position
	if not camera or camera.global_position.distance_squared_to(point) < distance_sq:
		return false
	if is_instance_valid(contacts.target) and contacts.target.body_center().distance_squared_to(point) < 24.0 * 24.0:
		return false
	return true


func buoyancy_period(body: RigidBody3D, sample_data: Dictionary, size: Vector3) -> float:
	if not remote_floater(body) or not sample_data.valid or size.length() > 1.0 \
			or sample_data.depth <= maxf(0.1, size.y * 0.6) \
			or body.linear_velocity.length_squared() >= 1.0 or body.angular_velocity.length_squared() >= 64.0:
		return 0.0
	var period := Preview.REMOTE_SECONDS
	# On the swash front, a few centimetres can change which end is afloat.
	# Refresh the single centre more frequently until the body clears the shore.
	if sample_data.depth < maxf(0.5, size.z) or absf(sample_data.surface_velocity.y) > 0.5:
		period = Preview.REMOTE_SECONDS
	elif presentation_interval == Preview.Visibility.HIDDEN_INTERVAL \
			and body.linear_velocity.length_squared() < 0.04 and body.angular_velocity.length_squared() < 1.0:
		period = Preview.HIDDEN_SECONDS
	else:
		period = Preview.FAR_SECONDS
	var age: int = Engine.get_physics_frames() - sample_data.tick
	return period if age <= ceili(period * Engine.physics_ticks_per_second) + 7 else 0.0


func sample(body: Node3D, at: Vector2, radius: float, include_clipped := false) -> Dictionary:
	var support: bool = body == contacts.target and (crest_preview.regions != null or crest_preview.sample_name == "Island")
	var probe := 0 if support else -1
	var result := crest_preview.sample_fields(body, at, radius, probe)
	if result.is_empty():
		if body == contacts.target:
			contacts.wet = false
			contacts.lift = 0.0
		return {"valid": false, "height": 0.0, "slope": Vector2.ZERO,
				"normal": Vector3.UP, "velocity": Vector2.ZERO, "depth": 0.0, "tick": -1}
	var wave: Vector4 = result.AnimatedWavesLod
	var depth := maxf(0.0, result.DepthLod.x + wave.y)
	var wet: bool = depth > 0.0 and (include_clipped or result.ClipLod.x < 0.5)
	var sample_data := {"valid": wet, "height": wave.y if wet else 0.0, "depth": depth if wet else 0.0,
			"slope": result.slope, "normal": result.normal, "tick": result.tick,
			"surface_velocity": result.surface_velocity, "velocity": Vector2(result.FlowLod.x, result.FlowLod.y)}
	if body == contacts.target:
		contacts.wet = wet
		contacts.lift = sample_data.height
		if support:
			var incident: bool = crest_preview.floating_box._Layer == AFTER_ANIMATED_WAVES
			sample_data.support_height = result.after_animated.y if incident else result.AnimatedWavesLod.y
			sample_data.support_velocity = crest_preview.player_support_velocity(body, probe, result, incident)
	return sample_data


func _exit_tree() -> void:
	_visibility.close()
	if _pending:
		_pending.close()
	crest_preview.close()
	RenderingServer.call_on_render_thread(river.close)
