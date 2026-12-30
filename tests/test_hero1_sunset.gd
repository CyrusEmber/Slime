extends SceneTree

## Compare both passes in one instance, including a recast after the ash dissipates.
const Hero := preload("res://scripts/hero1/hero1.gd")
const Vespers := preload("res://scripts/hero1/hero1_vespers.gd")

var hero := Hero.new()
var reference: Array[Transform3D] = []
var gap := 0.0
var clearance := 1.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if OS.get_cmdline_user_args().has("--prebuilt"):
		var loader := preload("res://scripts/gen/pilgrim_load.gd").new()
		loader.begin()
		while loader.busy():
			await process_frame
		hero.prepared = loader.take()
		if not loader.preassembled or not hero.prepared.has("fit"):
			push_error("Expected the offline fit, not the GLTF fallback")
			quit(1)
			return
		print("PASS_preassembled=true worker_ms=", loader.elapsed_ms)
	hero.simulate_cape = "--cloth" in OS.get_cmdline_user_args()
	root.add_child(hero)
	hero.set_physics_process(false)
	if not hero.sword or not hero.wearable or not _shadows() or not _guard_fire():
		quit(1)
		return
	if not _chain_distance():
		push_error("Chain sleep, flame clock or wake failed")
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
	if hero.sword.has_method("set_reconstruction") and not _check_reconstruction():
		push_error("Split blade, ash or emissive mask mismatch")
		quit(1)
		return
	if hero.simulate_cape:
		if not hero.wind_receiver:
			push_error("Run --cloth with a rendering device")
			quit(1)
			return
		await process_frame
		hero.set_pose_sleeping(true)
		if hero.wind_receiver.cape.is_processing():
			push_error("The sleeping resident still submits cloth")
			quit(1)
			return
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
	if hero.simulate_cape:
		var asleep := not hero.wind_receiver.cape.is_processing()
		hero.set_pose_sleeping(false)
		if not asleep or not hero.wind_receiver.cape.is_processing():
			push_error("Missing cloth sleep after swing or immediate pose wake")
			quit(1)
			return
		print("PASS_cloth_wake=true")
	print("PASS_sunset=", gap < 0.001 and clearance > 0.0, " grip_m=", gap, " clearance_m=", clearance)
	quit(0 if gap < 0.001 and clearance > 0.0 else 1)


func _chain_distance() -> bool:
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.make_current()
	var at := hero.wearable.global_position
	var phase := hero.wearable._phase
	camera.position = at + Vector3.BACK * 25.0
	hero._physics_process(1.0 / 60.0)
	var ok := hero._chain_asleep and hero.wearable._phase > phase
	camera.position = at + Vector3.BACK * 18.0
	hero._physics_process(1.0 / 60.0)
	ok = ok and hero._chain_asleep
	camera.position = at + Vector3.BACK * 3.0
	hero._physics_process(1.0 / 60.0)
	camera.free()
	return ok and not hero._chain_asleep and hero.wearable.points == hero.wearable.rest


func _steel_heat(blade: MeshInstance3D, inlay: StandardMaterial3D) -> float:
	if inlay:
		return inlay.emission_energy_multiplier
	return blade.get_instance_shader_parameter("blade_heat")


func _check_sword_mist(heat: float) -> bool:
	var mist := hero.sword.get_node("BladeMist") as GPUParticles3D
	var flakes := hero.sword.get_node("Ash") as GPUParticles3D
	var material := mist.process_material as ShaderMaterial
	var end: float = material.get_shader_parameter("mist_end")
	if hero.sword.has_node("EmberGlow") or end <= 0.62 or end > 0.77 \
			or not is_equal_approx(end, mist.material_override.get_shader_parameter("mist_end")) \
			or material.get_shader_parameter("ash_only") or mist.amount != 42 \
			or not flakes.process_material.get_shader_parameter("ash_only") \
			or not is_equal_approx(material.get_shader_parameter("blade_heat"), heat):
		return false
	for label in ["Wheel | fractured collar", "Grip | crossing seam", "Pommel | fluted stone"]:
		var piece := hero.sword.get_node_or_null(label) as MeshInstance3D
		if piece and piece.get_surface_override_material(0):
			return false
	return true


func _check_reconstruction() -> bool:
	var blade := hero.sword.get_node("01 · Blade | Folded steel, ash and cinders") as MeshInstance3D
	var ash := hero.sword.get_node("01b · Ash | 灰烬剑身") as MeshInstance3D
	var gathering := hero.sword.get_node("GatheringAsh") as GPUParticles3D
	var mist := hero.sword.get_node("BladeMist") as GPUParticles3D
	var inlay: StandardMaterial3D
	for i in blade.mesh.get_surface_count():
		if blade.get_active_material(i).resource_name == "VP.Enamel | Ember":
			inlay = blade.get_active_material(i)
	var baked := blade.get_active_material(0) as ShaderMaterial
	if baked:
		if not baked.get_shader_parameter("silver") or not baked.get_shader_parameter("baked"):
			return false
		if hero.sword.has_node("Wheel | fractured collar"):
			if not is_equal_approx(baked.get_shader_parameter("emission_scale"), 2.1):
				return false
			print("PASS_vespers_baked_emission=true")
		for key in ["pigment", "relief"]:
			var atlas := baked.get_shader_parameter(key) as Texture2D
			if not atlas or atlas.get_size() != Vector2(768, 4864):
				return false
	elif not inlay or not inlay.emission_enabled:
		return false
	if _steel_heat(blade, inlay) != 0.0:
		return false
	var heat := 0.0
	for i in ash.mesh.get_surface_count():
		var layer := ash.get_active_material(i) as ShaderMaterial
		if not layer or layer.shader != preload("res://assets/shaders/hero1_reconstruction.gdshader"):
			return false
		if baked:
			if layer.get_shader_parameter("silver") or not layer.get_shader_parameter("baked") \
					or layer.get_shader_parameter("pigment") != baked.get_shader_parameter("pigment"):
				return false
		else:
			heat = maxf(heat, layer.get_shader_parameter("coal"))
	if (not baked and heat < 1.0) or blade.mesh == ash.mesh or ash.visible:
		return false
	for requested: float in [-1.0, 0.5, 2.0, 0.25, 0.0]:
		hero.sword.set_reconstruction(requested)
		var p := clampf(requested, 0.0, 1.0)
		if not _check_sword_mist(ash.get_instance_shader_parameter("blade_heat")):
			return false
		if not blade.visible or ash.visible != (p > 0.0) or gathering.visible != (p > 0.0 and p < 1.0) \
				or ash.get_instance_shader_parameter("reconstruction") != p \
				or gathering.process_material.get_shader_parameter("reconstruction") != p \
				or mist.visible != (p > 0.0) or mist.process_material.get_shader_parameter("reconstruction") != p:
			return false
	hero.sword.set_reconstruction(1.0)
	var lit: float = ash.get_instance_shader_parameter("blade_heat")
	var steel := _steel_heat(blade, inlay)
	hero.sword._process(0.8)
	hero.sword.set_reconstruction(1.0)
	var cooling: float = ash.get_instance_shader_parameter("blade_heat")
	if cooling <= 0.0 or cooling >= lit or _steel_heat(blade, inlay) >= steel or not _check_sword_mist(cooling):
		return false
	hero.sword._process(1.0)
	if _steel_heat(blade, inlay) != 0.0 or ash.get_instance_shader_parameter("blade_heat") != 0.0 \
			or not _check_sword_mist(0.0):
		return false
	hero.sword.set_skill_heat(1.0)
	if _steel_heat(blade, inlay) <= steel or ash.get_instance_shader_parameter("blade_heat") <= lit \
			or not _check_sword_mist(1.0):
		return false
	hero.sword.set_skill_heat(0.0)
	hero.sword.set_reconstruction(0.0)
	print("PASS_vespers_reconstruction=true")
	return true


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
	var caps: Array[Node3D] = []
	var initial: Array[Transform3D] = []
	if OS.get_cmdline_user_args().has("--hero1-finish") or OS.get_cmdline_user_args().has("--hero1-shoulders"):
		for suffix in ["", "R"]:
			var cap := hero.get_node_or_null("Torso/Shoulder" + suffix) as Node3D
			if not cap or cap.get_child_count() < 2 or cap.transform.is_equal_approx(Transform3D.IDENTITY):
				return false
			caps.append(cap)
			initial.append(cap.transform)
	var event := InputEventKey.new()
	event.keycode = KEY_O
	event.physical_keycode = KEY_O
	event.pressed = true
	event.shift_pressed = not active
	hero._unhandled_key_input(event)
	if not hero.sunset or hero.sunset.empowered != active or hero.swing_vespers():
		return false
	if hero.simulate_cape and not hero.wind_receiver.cape.is_processing():
		return false
	for frame in 216:
		hero._physics_process(1.0 / 60.0)
		for i in caps.size():
			var rotation := caps[i].basis.get_rotation_quaternion()
			var delta := rotation.angle_to(initial[i].basis.get_rotation_quaternion())
			if frame == 75 and delta < deg_to_rad(1.0):
				push_error("Pauldron did not move relative to the torso")
				return false
			if frame == 215 and not caps[i].transform.is_equal_approx(initial[i]):
				push_error("Pauldron did not return to its grip pose")
				return false
		if hero.sword.has_method("set_reconstruction"):
			var p: float = hero.sword.progress
			if frame == 215 and not _check_sword_mist(0.0):
				return false
			if frame == 99 and active and hero.sword.extension.get_instance_shader_parameter("blade_heat") < 0.99:
				return false
			if (frame in [38, 174] and not (p > 0.0 and p < 1.0)) \
					or (frame == 99 and p != 1.0) or (frame == 215 and p != 0.0):
				return false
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
