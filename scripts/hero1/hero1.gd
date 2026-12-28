extends "res://scripts/hero1/hero1_assembly.gd"

const Sunset := preload("res://scripts/hero1/hero1_sunset.gd")
const ARMOR_LAYER := 1 << 10

var wind_receiver: Fabric
var simulate_cape := false
var sword: Node3D
var sunset: Sunset
var _plates: Array[ShaderMaterial] = []
var _sky_energy := -1.0
var _chain_asleep := false
var _cape_asleep := false
var _detailed := true
var _sleeping_particles: Array[GPUParticles3D] = []


func bind_plate(surface: ShaderMaterial) -> void:
	# The island reflection probe is independent of the mesh's optional vertex AO.
	surface.set_shader_parameter("plate_environment", preload("res://assets/textures/hero1/armor_reflections.res"))
	if steel_finish:
		surface.set_shader_parameter("steel_finish", steel_finish)
		surface.set_shader_parameter("baked_steel", true)
	_plates.append(surface)
	if _sky_energy >= 0.0:
		surface.set_shader_parameter("plate_energy", _sky_energy)


func _ready() -> void:
	if simulate_cape and RenderingServer.get_rendering_device():
		wind_receiver = Fabric.new()
		add_child(wind_receiver)
		wind_receiver.start_cape()
	if prepared.has("fit"):
		sword = preload("res://scripts/hero1/hero1_prebuilt.gd").mount(self, prepared.fit, wind_receiver)
		prepared = {}
		if not sword:
			push_error("Failed to mount the preassembled Hero1")
			hide()
			set_physics_process(false)
			return
		_light_armor()
		return
	if not load_latest(false, wind_receiver):
		push_error("Could not load the latest Hero1 assembly for the island.")
		hide()
		set_physics_process(false)
		return
	sword = preload("res://scripts/hero1/hero1_vespers.gd").equip(self, prepared.get("vespers", {}))
	prepared = {}
	if not sword:
		push_error("Could not equip Hero1 with Vespers.")
	_light_armor()


func set_model_detail(enabled: bool) -> void:
	_detailed = enabled
	if enabled and not wind_receiver and RenderingServer.get_rendering_device():
		wind_receiver = Fabric.new()
		add_child(wind_receiver)
		wind_receiver.start_cape()
		for piece: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
			if piece.name != &"Hood" and not String(piece.name).begins_with("Cape | "):
				continue
			for i in piece.mesh.get_surface_count():
				var fabric := piece.get_active_material(i) as ShaderMaterial
				if fabric:
					wind_receiver.bind_motion(piece, fabric)
	if wind_receiver:
		wind_receiver.process_mode = PROCESS_MODE_INHERIT if enabled else PROCESS_MODE_DISABLED
	if enabled:
		for emitter in _sleeping_particles:
			if is_instance_valid(emitter):
				emitter.emitting = true
		_sleeping_particles.clear()
	else:
		_chain_asleep = true
		for emitter: GPUParticles3D in find_children("*", "GPUParticles3D", true, false):
			if emitter.emitting:
				_sleeping_particles.append(emitter)
				emitter.emitting = false


func _light_armor() -> void:
	_sync_plate_energy()
	# Light upward-facing bevels without turning the front of the plate into a second sun.
	var head := get_node("Visor")
	for piece: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		if not piece.mesh or head.is_ancestor_of(piece) or (sword and sword.is_ancestor_of(piece)):
			continue
		for surface in piece.mesh.get_surface_count():
			var metal := piece.get_active_material(surface) as StandardMaterial3D
			if metal and metal.metallic > 0.5:
				piece.layers |= ARMOR_LAYER
				break
	var fill := DirectionalLight3D.new()
	fill.name = "ArmorBounce"
	fill.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	fill.light_cull_mask = ARMOR_LAYER
	fill.light_color = Color("fff0dc")
	fill.light_energy = 0.64
	fill.light_specular = 0.42
	fill.basis = Basis.looking_at(-Vector3(-0.55, 0.90, 0.75))
	add_child(fill)


# Direct world entry has no model stream. Reuse the resident's visibility
# transitions for the solver alone. Wind, root motion and the weapon remain live.
func set_pose_sleeping(sleeping: bool) -> void:
	if not simulate_cape or not wind_receiver or OS.get_environment("SLIME_CAPE_LOD") == "0":
		return
	_cape_asleep = sleeping
	wind_receiver.cape.set_process(not sleeping or sunset != null)


func swing_vespers(empowered := true) -> bool:
	if not sword or sunset or not _detailed:
		return false
	sunset = Sunset.new(self, empowered)
	if _cape_asleep:
		wind_receiver.cape.set_process(true)
	return true


# Debug preview on the island. Shift compares the identical unlit swing.
func _unhandled_key_input(event: InputEvent) -> void:
	if OS.is_debug_build() and event is InputEventKey and event.pressed and not event.echo \
			and event.is_action_pressed("swing_vespers") and not (event.ctrl_pressed or event.alt_pressed or event.meta_pressed):
		if swing_vespers(not event.shift_pressed):
			get_viewport().set_input_as_handled()


func _sync_plate_energy() -> void:
	if not _plates.is_empty():
		var sky := get_world_3d().environment
		if sky and not is_equal_approx(_sky_energy, sky.ambient_light_energy):
			_sky_energy = sky.ambient_light_energy
			for plate in _plates:
				plate.set_shader_parameter("plate_energy", _sky_energy)


func _physics_process(delta: float) -> void:
	_sync_plate_energy()
	if sunset and sunset.advance(delta):
		sunset = null
		if _cape_asleep:
			wind_receiver.cape.set_process(false)
	if wearable and (_detailed or sunset):
		var camera := get_viewport().get_camera_3d()
		var sleep := false
		if camera and not sunset and wearable.skill_heat <= 0.0:
			var at := wearable.global_position
			var distance := camera.global_position.distance_squared_to(at)
			# Keep the chain active near the camera and through a sword swing.
			var limit := 16.0 if _chain_asleep else 20.0
			sleep = distance > limit * limit or (distance > 4.0 and camera.is_position_behind(at))
		if sleep:
			wearable.advance_flame(delta)
		elif _chain_asleep:
			wearable.reset()
		else:
			wearable.advance(delta)
		_chain_asleep = sleep


func weather_pieces() -> Array[MeshInstance3D]:
	var receivers: Array[MeshInstance3D] = []
	for piece: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		if sword and sword.is_ancestor_of(piece):
			continue
		if not piece.visible or piece.mesh == null or piece.name in [&"BrokenSun", &"Helm_Coif"]:
			continue
		receivers.append(piece)
	return receivers
