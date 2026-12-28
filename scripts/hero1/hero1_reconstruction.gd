extends Node3D

## Only attached to the split sword. Both meshes keep the guard as their local origin.
const FRONT := preload("res://assets/shaders/hero1_reconstruction.gdshader")
const HEAT := {"Charcoal": 0.12, "Deep": 0.48, "Carmine": 0.75, "Vermilion": 1.0, "Amber": 1.6}
const COOL_SECONDS := 1.65

var extension: MeshInstance3D
var _steel: MeshInstance3D
var progress := 1.0
var _gather: GPUParticles3D
var _drift: GPUParticles3D
var _mist: GPUParticles3D
var _enamel: Array[StandardMaterial3D] = []
var _cooling := 0.0
var _skill := 0.0


func bind_blade(emission_scale := 0.0) -> void:
	set_process(false)
	_steel = get_node("01 · Blade | Folded steel, ash and cinders")
	extension = get_node("01b · Ash | 灰烬剑身")
	var baked := _steel.get_active_material(0) as StandardMaterial3D
	if baked.resource_name == "VP.Baked | Split":
		for piece in [_steel, extension]:
			var layer := ShaderMaterial.new()
			layer.shader = FRONT
			layer.set_shader_parameter("baked", true)
			layer.set_shader_parameter("silver", piece == _steel)
			layer.set_shader_parameter("emission_scale", emission_scale)
			layer.set_shader_parameter("pigment", baked.albedo_texture)
			layer.set_shader_parameter("relief", baked.roughness_texture)
			piece.set_surface_override_material(0, layer)
		set_reconstruction(progress)
		return
	for i in _steel.mesh.get_surface_count():
		var base := _steel.get_active_material(i) as StandardMaterial3D
		if base.resource_name not in ["VP.Enamel | Garnet", "VP.Enamel | Ember"]:
			continue
		var inlay := base.duplicate() as StandardMaterial3D
		inlay.emission_enabled = true
		inlay.emission = Color("ff3006") if base.resource_name.ends_with("Ember") else Color("b20c03")
		_enamel.append(inlay)
		_steel.set_surface_override_material(i, inlay)
	for i in extension.mesh.get_surface_count():
		var source := extension.get_active_material(i) as StandardMaterial3D
		var finish := ShaderMaterial.new()
		finish.shader = FRONT
		finish.resource_name = source.resource_name
		finish.set_shader_parameter("tint", source.albedo_color)
		finish.set_shader_parameter("metal", source.metallic)
		finish.set_shader_parameter("rough", source.roughness)
		var label := source.resource_name.get_slice(" | ", 1).get_slice(".", 0)
		finish.set_shader_parameter("coal", HEAT.get(label, 0.0))
		extension.set_surface_override_material(i, finish)
	set_reconstruction(progress)


func bind_ash(drift: GPUParticles3D, mist: GPUParticles3D) -> void:
	_drift = drift
	_mist = mist
	drift.process_material.set_shader_parameter("ash_only", true)
	# Local +Y starts at the tip. Leave the broken sun and the grip clear.
	const MIST_END := 0.77
	mist.process_material.set_shader_parameter("mist_end", MIST_END)
	mist.material_override.set_shader_parameter("mist_end", MIST_END)
	mist.amount = 42
	_gather = drift.duplicate()
	_gather.name = "GatheringAsh"
	_gather.local_coords = true
	_gather.amount = 164
	_gather.lifetime = 0.46
	_gather.preprocess = _gather.lifetime
	_gather.fixed_fps = 60
	_gather.process_material = drift.process_material.duplicate()
	_gather.process_material.set_shader_parameter("gather", true)
	add_child(_gather)
	set_reconstruction(progress)


func set_reconstruction(value: float) -> void:
	var previous := progress
	progress = clampf(value, 0.0, 1.0)
	if progress > previous:
		_cooling = COOL_SECONDS
	elif progress == 0.0:
		_cooling = 0.0
	if progress != previous:
		set_process(_cooling > 0.0 and (progress == 1.0 or progress < previous))
	extension.visible = progress > 0.0
	extension.set_instance_shader_parameter("reconstruction", progress)
	if _gather:
		_gather.visible = progress > 0.0 and progress < 1.0
		_gather.emitting = _gather.visible
		_gather.process_material.set_shader_parameter("reconstruction", progress)
		for emitter in [_mist, _drift]:
			emitter.visible = progress > 0.0
			emitter.process_material.set_shader_parameter("reconstruction", progress)
	_apply_heat()


func _process(delta: float) -> void:
	_cooling = maxf(_cooling - delta, 0.0)
	_apply_heat()
	if _cooling == 0.0:
		set_process(false)


func set_skill_heat(value: float) -> void:
	_skill = clampf(value, 0.0, 1.0)
	_apply_heat()


func _apply_heat() -> void:
	# A completed blade cools even if the animation keeps sending progress = 1.
	var forge := smoothstep(0.0, 0.24, progress) * smoothstep(0.0, COOL_SECONDS, _cooling)
	var heat := lerpf(0.58 * forge, 1.0, _skill)
	extension.set_instance_shader_parameter("blade_heat", heat)
	_steel.set_instance_shader_parameter("blade_heat", heat)
	for inlay in _enamel:
		inlay.emission_energy_multiplier = 5.5 * heat
	if _drift:
		_drift.process_material.set_shader_parameter("blade_heat", heat)
		_mist.process_material.set_shader_parameter("blade_heat", heat)
