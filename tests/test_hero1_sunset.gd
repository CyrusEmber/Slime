extends SceneTree

## Compare both passes in one instance, including a recast after the ash dissipates.
const Hero := preload("res://scripts/hero1.gd")
const Vespers := preload("res://scripts/hero1_vespers.gd")

var hero := Hero.new()
var reference: Array[Transform3D] = []
var gap := 0.0
var clearance := 1.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.add_child(hero)
	hero.set_physics_process(false)
	if not hero.sword or not hero.wearable or not _shadows() or not _guard_fire():
		quit(1)
		return
	var pose := hero.sword.global_transform
	var glow := hero.sword.get_node("Fire | rising") as MeshInstance3D
	var base := hero.sword.get_node("Ash") as GPUParticles3D
	var mist := hero.sword.get_node_or_null("BladeMist") as GPUParticles3D
	if not mist or not mist.local_coords or not mist.emitting or mist.amount >= base.amount \
			or not mist.process_material.get_shader_parameter("mist") \
			or mist.process_material == base.process_material or not mist.material_override:
		push_error("Keep the light mist on the blade, separate from the drifting ash")
		quit(1)
		return
	if base.amount % 2 != 0:
		push_error("Blade particles need equal slots for ash and embers")
		quit(1)
		return
	var motion := base.process_material
	var flame := hero.wearable.flame_energy
	for active in [false, true, true]:
		if not _swing(active, glow):
			push_error("Sunset swing, grip or light mismatch")
			quit(1)
			return
		await process_frame
		if hero.sunset or hero.wearable.skill_heat != 0.0 or not _guard_fire() or hero.wearable.flame_energy != flame \
				or not hero.sword.global_transform.is_equal_approx(pose) or glow.material_overlay \
				or hero.has_node("SunsetWake") or hero.sword.has_node("ShedAsh") \
				or base.process_material != motion or not base.emitting:
			push_error("Vespers did not return to idle")
			quit(1)
			return
	print("PASS_sunset=", gap < 0.001 and clearance > 0.0, " grip_m=", gap, " clearance_m=", clearance)
	quit(0 if gap < 0.001 and clearance > 0.0 else 1)


func _guard_fire() -> bool:
	var guard := hero.sword.get_node_or_null("LivingFlame") as MeshInstance3D
	var pendant := hero.wearable.pendant.get_node("LivingFlame") as MeshInstance3D
	if not guard or not guard.visible or guard.material_override == pendant.material_override:
		return false
	var ash := guard.get_node_or_null("GuardAsh") as GPUParticles3D
	if not ash or ash.local_coords or not ash.emitting or ash.amount != 24:
		return false
	for label in ["Fire | rising", "Fire | renewal"]:
		var face := hero.sword.get_node(label) as MeshInstance3D
		if not face.position.is_equal_approx(guard.position):
			return false
		for i in face.mesh.get_surface_count():
			var name := face.mesh.surface_get_material(i).resource_name
			var metal := name.get_slice(" | ", 1) in ["Burnished edge", "Rolled gold", "Return"]
			if metal != (face.get_surface_override_material(i) == null):
				return false
	for material: ShaderMaterial in [guard.material_override, pendant.material_override]:
		if not is_equal_approx(material.get_shader_parameter("skill_heat"), hero.wearable.skill_heat):
			return false
	return is_equal_approx(ash.process_material.get_shader_parameter("heat"), hero.wearable.skill_heat)


func _shadows() -> bool:
	var armor := false
	var weapon := false
	for part: MeshInstance3D in hero.find_children("*", "MeshInstance3D", true, false):
		var mesh := part.mesh as ArrayMesh
		if not mesh:
			continue
		if mesh.shadow_mesh:
			push_error("Unexpected auxiliary Hero1 shadow mesh on %s" % part.name)
			return false
		if part.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			continue
		if hero.sword.is_ancestor_of(part):
			weapon = true
		elif hero.get_node("Torso").is_ancestor_of(part):
			armor = true
	print("PASS_original_shadow_casters=", armor and weapon)
	return armor and weapon


func _swing(active: bool, glow: MeshInstance3D) -> bool:
	var event := InputEventKey.new()
	event.keycode = KEY_O
	event.pressed = true
	event.shift_pressed = not active
	hero._unhandled_key_input(event)
	if not hero.sunset or hero.sunset.empowered != active or hero.swing_vespers():
		return false
	for frame in 216:
		hero._physics_process(1.0 / 60.0)
		var pose := hero.sword.global_transform
		if not active:
			reference.append(pose)
		elif not pose.is_equal_approx(reference[frame]):
			return false
		clearance = minf(clearance, pose.origin.y)
		for side: int in [1, -1]:
			var suffix := "" if side == 1 else "R"
			var hand := hero.get_node("Torso/Hand" + suffix) as Node3D
			var forearm := hero.get_node("Torso/Forearm" + suffix) as Node3D
			var wrist := Vespers.WRIST * Vector3(side, 1, 1)
			var palm := Vespers.PALM * Vector3(side, 1, 1)
			gap = maxf(gap, hand.to_global(wrist).distance_to(forearm.to_global(wrist)))
			gap = maxf(gap, hand.to_global(palm).distance_to(pose * Vector3(0, 0.931 + 0.038 * side, 0)))
		if frame == 99:
			if not _guard_fire():
				return false
			var trail := hero.get_node_or_null("SunsetWake") as MeshInstance3D
			if not active:
				if trail or glow.material_overlay or hero.wearable.skill_heat > 0:
					return false
			else:
				var lit := glow.material_overlay as ShaderMaterial
				var shed := hero.sword.get_node_or_null("ShedAsh") as GPUParticles3D
				var idle := hero.sword.get_node("Ash") as GPUParticles3D
				if not lit or hero.wearable.skill_heat < 0.99 or not trail or not shed:
					return false
				if shed.amount % 2 != 0 or shed.process_material.shader != idle.process_material.shader \
						or not shed.process_material.get_shader_parameter("sweep"):
					return false
				if absf(lit.get_shader_parameter("phase").x - hero.wearable.skill_heat) > 0.001:
					return false
	return true
