extends RefCounted
## 残阳. Pose both versions on the same physics clock, before necklace integration.
const Vespers := preload("res://scripts/hero1/hero1_vespers.gd")
const Necklace := preload("res://scripts/hero1/hero1_necklace.gd")
const GLOW := preload("res://assets/shaders/hero1_sunset.gdshader")
const WAKE := preload("res://assets/shaders/hero1_sunset_ash.gdshader")
const DURATION := 3.42
const HANG := 0.48
const START := 1.37
const STOP := 1.97

var hero: Node3D
var torso: Node3D
var sword: Node3D
var pendant: Necklace
var empowered: bool
var elapsed := 0.0
var _heat: Array[ShaderMaterial] = []
var _ring: ShaderMaterial
var _restore: Array[Callable] = []
var _light: OmniLight3D
var _trail := ImmediateMesh.new()
var _wake: ShaderMaterial
var _path: Array[Transform3D] = []
var _times: Array[float] = []
var _flakes: GPUParticles3D


func _init(actor: Node3D, active: bool) -> void:
	hero = actor
	torso = hero.get_node("Torso")
	sword = hero.sword
	pendant = hero.wearable
	empowered = active
	if empowered:
		_ignite()


func advance(delta: float) -> bool:
	elapsed += delta
	_pose(elapsed)
	if sword.has_method("set_reconstruction"):
		var growing := smoothstep(0.08, START - 0.09, elapsed)
		var remaining := 1.0 - smoothstep(STOP + HANG, DURATION - 0.05, elapsed)
		sword.set_reconstruction(growing * remaining)
	if empowered:
		_burn(elapsed)
		_sweep(elapsed)
	if elapsed < DURATION:
		return false
	if empowered:
		pendant.skill_heat = 0.0
		for undo in _restore:
			undo.call()
	return true


# A planted low cut. Lead the blade with the hips and let the shoulders settle last.
func _pose(t: float) -> void:
	var wind := smoothstep(0.36, 1.19, t)
	var cut := smoothstep(START, STOP, t)
	var recover := 1.0 - smoothstep(2.37, 3.41, t)
	var held := wind * recover
	var turn := (1.35 * smoothstep(1.29, 1.94, t) - 0.64) * held
	turn += 0.08 * held * sin(PI * smoothstep(1.78, 2.34, t))
	var pivot := Vector3(0.0, 0.615, 0.0)
	var spine := Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, 0.046 * held)
	torso.transform = Transform3D(spine, pivot - spine * pivot)
	var gaze := Basis(Vector3.UP, turn * 0.42) * Basis(Vector3.RIGHT, 0.08 * held)
	var neck := Vector3(0.0, 0.977, 0.0)
	hero.get_node("Visor").transform = Transform3D(gaze, torso.transform * neck - gaze * neck)
	# The blade sweeps around the wearer. A fixed radius keeps the point above ground.
	var sweep := lerpf(-0.99, 0.87, cut)
	var rest := Vespers.REST_AXIS.normalized()
	var yaw := lerpf(atan2(-rest.x, -rest.z), sweep, held)
	var lift := lerpf(asin(rest.y), 0.918, held)
	var axis := Basis(Vector3.UP, yaw) * Vector3(0.0, sin(lift), -cos(lift))
	var center := Vespers.REST_CENTER.lerp(Vector3(0.018 - 0.04 * cut, 0.905, 0.231), held)
	Vespers.hold(torso, sword, axis, center, held)


func _glow(tint: Vector3, blade := false) -> ShaderMaterial:
	var glow := ShaderMaterial.new()
	glow.shader = GLOW
	glow.set_shader_parameter("tint", tint)
	glow.set_shader_parameter("blade", blade)
	_heat.append(glow)
	return glow


func _overlay(piece: MeshInstance3D, glow: ShaderMaterial) -> void:
	_restore.append(piece.set_material_overlay.bind(piece.material_overlay))
	piece.material_overlay = glow


func _attach(parent: Node3D, child: Node3D) -> void:
	parent.add_child(child)
	_restore.append(child.queue_free)


func _corona(parent: Node3D, at: Vector3, size: float, tint: Vector3) -> void:
	var flare := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size
	flare.mesh = quad
	flare.position = at
	flare.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := _glow(tint)
	material.set_shader_parameter("corona", true)
	flare.material_override = material
	_attach(parent, flare)


func _ignite() -> void:
	# Add to the existing crack strata. Leave the steel planes and carbon islands exposed.
	var red := _glow(Vector3(7.0, 0.013, 0.002), true)
	var hot := _glow(Vector3(9.0, 0.29, 0.011), true)
	var bed := _glow(Vector3(2.1, 0.004, 0.001), true)
	var coal := _glow(Vector3(0.32, 0.001, 0.0), true)
	var edge := _glow(Vector3(1.4, 0.24, 0.025), true)
	var sun := _glow(Vector3(6.8, 1.25, 0.055))
	for piece in sword.get_children():
		if not piece is MeshInstance3D:
			continue
		if piece.name.begins_with("Fire | "):
			_overlay(piece, sun)
		if not piece.name.begins_with("01") or sword.has_method("set_skill_heat"):
			continue
		for i in piece.mesh.get_surface_count():
			var source: Material = piece.get_active_material(i)
			if source is ShaderMaterial and source.shader == preload("res://assets/shaders/hero1_vespers_baked.gdshader"):
				# Keep the reveal mask in the same pass as the fissure glow.
				var baked := source.duplicate() as ShaderMaterial
				_heat.append(baked)
				_restore.append(piece.set_surface_override_material.bind(i, piece.get_surface_override_material(i)))
				piece.set_surface_override_material(i, baked)
				continue
			var pass_material: ShaderMaterial
			match source.resource_name:
				"VP.Cinders | Charcoal":
					pass_material = coal
				"VP.Sword | Cutting edge":
					pass_material = edge
				"VP.Sword | Ash bed", "VP.Cinders | Wash", "VP.Fire | buried":
					pass_material = bed
				"VP.Cinders | Banked", "VP.Cinders | Deep", "VP.Cinders | Carmine", "VP.Sword | Ember":
					pass_material = red
				"VP.Cinders | Vermilion", "VP.Cinders | Amber", "VP.Cinders | White coal", "VP.Sword | Spark":
					pass_material = hot
				_:
					continue
			var layer := source.duplicate() as Material
			layer.next_pass = pass_material
			_restore.append(piece.set_surface_override_material.bind(i, piece.get_surface_override_material(i)))
			piece.set_surface_override_material(i, layer)
	_ring = _glow(Vector3(4.6, 0.96, 0.035))
	for piece in pendant.pendant.get_children():
		if piece is MeshInstance3D and piece.name.begins_with("Sun | "):
			_overlay(piece, _ring)
	_corona(pendant.pendant, Necklace.EYE + Necklace.DROP + Vector3.BACK * 0.009,
			0.155, Vector3(1.9, 0.34, 0.022))
	_corona(sword, Vector3(0, 0.808, 0.023), 0.192, Vector3(1.45, 0.19, 0.01))
	_light = OmniLight3D.new()
	_light.position = Vector3(0, 0.66, 0.016)
	_light.light_color = Color("ff3212")
	_light.light_energy = 0.0
	_light.omni_range = 0.5
	_light.light_specular = 0.25
	_attach(sword, _light)


func _burn(t: float) -> void:
	var pulse := smoothstep(0.48, 0.76, t) * (0.65 + 0.35 * smoothstep(1.17, 1.53, t))
	var fade := 1.0 - smoothstep(2.11, 2.9, t)
	pendant.skill_heat = pulse * fade
	if sword.has_method("set_skill_heat"):
		sword.set_skill_heat(pendant.skill_heat)
	_light.light_energy = 0.32 * pendant.skill_heat
	var phase := Vector2(pendant.skill_heat, smoothstep(2.06, 2.77, t))
	for layer in _heat:
		layer.set_shader_parameter("phase", phase)
	_ring.set_shader_parameter("phase", Vector2(pulse * (1.0 - smoothstep(1.97, 2.36, t)), 0.0))


func _start_trail() -> void:
	var strip := MeshInstance3D.new()
	strip.name = "SunsetWake"
	strip.mesh = _trail
	strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_wake = ShaderMaterial.new()
	_wake.shader = WAKE
	var ash := sword.get_node("Ash") as GPUParticles3D
	_wake.set_shader_parameter("field", preload("res://scripts/slime_forms/flames.gd").fire_noise())
	strip.material_override = _wake
	_attach(hero, strip)
	# One short burst in world space. The original idle emitter keeps its own clock.
	_flakes = ash.duplicate()
	_flakes.name = "ShedAsh"
	_flakes.process_material = ash.process_material.duplicate()
	_flakes.process_material.set_shader_parameter("sweep", true)
	_flakes.preprocess = 0.0
	_flakes.amount = 410
	_flakes.fixed_fps = 60
	_flakes.lifetime = STOP - START
	_flakes.one_shot = true
	_flakes.visibility_aabb = AABB(Vector3.ONE * -2.0, Vector3.ONE * 4.0)
	_attach(sword, _flakes)
	_flakes.restart()


func _sweep(t: float) -> void:
	if t < START or t > STOP + HANG + 0.1:
		return
	if not _wake:
		_start_trail()
	# Store the moving blade in world space, so a halted sword cannot pull the ash back.
	if t <= STOP:
		_path.append(sword.global_transform)
		_times.append(t)
	while not _times.is_empty() and t - _times[0] > HANG:
		_times.pop_front()
		_path.pop_front()
	_trail.clear_surfaces()
	if _path.size() < 2:
		return
	var local := hero.global_transform.affine_inverse()
	_trail.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in _path.size():
		var age := (t - _times[i]) / HANG
		var phase := (_times[i] - START) / (STOP - START)
		var pose := local * _path[i]
		for end in [0.0, 1.0]:
			_trail.surface_set_uv(Vector2(phase, end))
			_trail.surface_set_color(Color(age, 0.0, 0.0))
			_trail.surface_add_vertex(pose * Vector3(0, end * 0.72, 0) + Vector3.UP * age * age * 0.13)
	_trail.surface_end()
