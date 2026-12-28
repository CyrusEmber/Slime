extends MeshInstance3D
## The pendant and guard share the same flame response but move independently.

const FLAME := preload("res://assets/shaders/hero1_flame.gdshader")
const FIRE := preload("res://assets/shaders/hero1_ember.gdshader")

var inset := ShaderMaterial.new()
var _flame := ShaderMaterial.new()
var _ash := GPUParticles3D.new()
var _last_centre := Vector3.ZERO
var _lean := Vector2.ZERO


func setup(guard: bool) -> void:
	var noise := preload("res://scripts/slime_forms/flames.gd").fire_noise()
	inset.shader = FIRE
	inset.set_shader_parameter("fire_noise", noise)
	inset.set_shader_parameter("guard", guard)
	_flame.shader = FLAME
	_flame.set_shader_parameter("fire_noise", noise)
	name = "LivingFlame"
	mesh = _tongues(guard)
	material_override = _flame
	extra_cull_margin = 0.008
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if guard:
		scale = Vector3.ONE * 2.0
	_fit_ash(guard)


func _fit_ash(guard: bool) -> void:
	_ash.name = "GuardAsh" if guard else "PendantAsh"
	# 24 slots at 90% give 1.2 times the former 18 at every heat level.
	_ash.amount = 24
	_ash.lifetime = 1.1
	_ash.preprocess = _ash.lifetime
	_ash.use_fixed_seed = true
	_ash.seed = 791 if guard else 347
	_ash.local_coords = false
	_ash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ash.visibility_aabb = AABB(Vector3(-0.12, -0.08, -0.12), Vector3(0.24, 0.24, 0.24))
	var motion := ShaderMaterial.new()
	motion.shader = preload("res://assets/shaders/hero1_cinders.gdshader")
	motion.set_shader_parameter("guard", guard)
	_ash.process_material = motion
	var chips := ShaderMaterial.new()
	chips.shader = preload("res://assets/shaders/hero1_ash.gdshader")
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 0.34
	quad.material = chips
	_ash.draw_pass_1 = quad
	add_child(_ash)


# Two elliptical sweeps in one surface. Profiles give centre x, height and
# half width in mm. Start the shorter plume above the slit in the brass.
static func _tongues(guard: bool) -> ArrayMesh:
	const SIDES := 12
	const ROWS := 36
	var profiles := [
		[Vector3(-3.5, -4.8, 0), Vector3(-3.4, -2.0, 1.9), Vector3(-2.2, 0.4, 3.1),
			Vector3(-0.4, 2.8, 3.2), Vector3(0.4, 5.6, 2.3), Vector3(-0.1, 8.3, 1.3),
			Vector3(-1.1, 10.9, 0)],
		[Vector3(2.2, -1.7, 0), Vector3(3.9, -0.3, 1.5), Vector3(4.5, 1.0, 2.0),
			Vector3(4.6, 2.3, 1.8), Vector3(4.4, 3.7, 1.3), Vector3(4.1, 5.1, 0.8),
			Vector3(4.6, 6.5, 0)],
	]
	# Vespers has two unbroken tongues open on both faces. Coordinates
	# below use half scale so the flow retains the same relative wavelength.
	if guard:
		profiles = [
			[Vector3(-4.4, -3.0, 0), Vector3(-3.9, 0, 1.8), Vector3(-2.1, 2.3, 2.5),
				Vector3(0.1, 4.7, 2.7), Vector3(1.5, 7, 2.0), Vector3(1.3, 9.5, 1.25),
				Vector3(0.1, 12.1, 0)],
			[Vector3(-1.7, -8.1, 0), Vector3(-0.4, -5.4, 1.6), Vector3(1.9, -3, 2.4),
				Vector3(4.4, -0.5, 2.4), Vector3(5.3, 1.9, 1.65), Vector3(5.7, 4.0, 1.2),
				Vector3(6.6, 6.6, 0)],
		]
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var index := 0
	for side in profiles.size():
		var profile: Array = profiles[side]
		for row in ROWS + 1:
			var h := float(row) / ROWS
			var u := h * (profile.size() - 1)
			var i := mini(floori(u), profile.size() - 2)
			var a: Vector3 = profile[i]
			var p := a.cubic_interpolate(profile[i + 1], profile[maxi(0, i - 1)],
					profile[mini(i + 2, profile.size() - 1)], u - i)
			for j in SIDES:
				var angle := TAU * j / SIDES
				var offset := Vector2(cos(angle), sin(angle)) * p.z
				var z := 3.65 + 0.169 * p.y + 0.65 * offset.y
				if guard:
					z = sin(angle) * minf(3.5, p.z * 2.7)
				surface.set_uv(Vector2(cos(angle), h))
				surface.set_uv2(Vector2(side, sin(angle)))
				surface.add_vertex(Vector3(p.x + offset.x, p.y, z) * 0.001)
				if row > 0:
					var k := index - j + (j + 1) % SIDES
					for corner: int in [index - SIDES, k - SIDES, index, index, k - SIDES, k]:
						surface.add_index(corner)
				index += 1
	return surface.commit()


func advance(delta: float, phase: float, speed: float, flicker: float, energy: float,
		tint: Color, skill_heat: float) -> void:
	var centre := global_position
	if delta > 0.0:
		var local := global_basis.orthonormalized().transposed()
		var draft := local * (Vector3.UP - (centre - _last_centre) / delta * 0.32)
		_lean = _lean.lerp(Vector2(draft.x, draft.z).limit_length(), 1.0 - exp(-13.0 * delta * speed))
	else:
		_lean = Vector2.ZERO
	_last_centre = centre
	for material: ShaderMaterial in [inset, _flame]:
		material.set_shader_parameter("energy", energy)
		material.set_shader_parameter("flame_color", tint)
		material.set_shader_parameter("phase", phase)
		material.set_shader_parameter("flicker", flicker)
	_flame.set_shader_parameter("lean", _lean)
	_flame.set_shader_parameter("skill_heat", skill_heat)
	visible = energy > 0.0
	_ash.speed_scale = speed
	_ash.emitting = visible
	_ash.process_material.set_shader_parameter("heat", skill_heat)
