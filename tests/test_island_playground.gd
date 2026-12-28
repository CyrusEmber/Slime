extends SceneTree

## Exercise the explicit playground entry and the controls used during play.
const PLAYGROUND := preload("res://scenes/play_test.tscn")
const REVIEW := preload("res://scenes/pcg_test.tscn")
const Hero := preload("res://scripts/hero1/hero1.gd")
const MaterialLibrary := preload("res://scripts/materials/material_library.gd")
const Harvest := preload("res://scripts/environment/harvest_lod.gd")
const SLIME_WATER_SHADER := preload("res://assets/shaders/slime_jelly_water.gdshader")


func _initialize() -> void:
	_check.call_deferred()


func _check() -> void:
	var review := REVIEW.instantiate()
	root.add_child(review)
	var clean := (
		review.find_child("SpaceSlime", true, false) == null
		and review.find_child("Hero1", true, false) == null
		and not review.has_node("PlaygroundTools") and not review.has_node("Slime")
		and review.has_node("Water") and _has_inspection_props(review) and root.get_camera_3d() != null
	)
	var first_view: Transform3D = review.camera.transform
	var key := InputEventKey.new()
	key.pressed = true
	for view in [KEY_2, KEY_3, KEY_4, KEY_1]:
		key.keycode = view
		var before: Transform3D = review.camera.transform
		review._unhandled_input(key)
		clean = clean and not before.is_equal_approx(review.camera.transform)
	clean = clean and first_view.is_equal_approx(review.camera.transform)
	review.free()

	var entry := PLAYGROUND.instantiate()
	# Cover the full assembly first. Restart and F7 then exercise the game default.
	entry.get_node("Islet").pilgrim_armor = true
	root.add_child(entry)
	current_scene = entry
	await process_frame
	if not _is_gameplay(entry):
		push_error("play_test must start directly in survival on the PCG island.")
		quit(1)
		return
	if "--capture" in OS.get_cmdline_user_args():
		for frame in 40:
			await physics_frame
		await RenderingServer.frame_post_draw
		var folder := "res://screenshots/islet/island_playground"
		if DirAccess.make_dir_recursive_absolute(folder) != OK or root.get_texture().get_image().save_png(
				folder.path_join("start.png")) != OK:
			quit(1)
			return
	var world := entry.get_node("Islet")
	var land = world.pcg_plan.valley.mainland
	if not land:
		push_error("New survival games require the laboratory mainland.")
		quit(1)
		return
	var vessel: Vector3 = land.cave.frame * world.Laboratory.VESSEL
	var state = world.course.player_state
	var checkpoint: Vector3 = state.checkpoint
	if Vector2(checkpoint.x - vessel.x, checkpoint.z - vessel.z).length() >= 0.01:
		push_error("New survival checkpoint must be inside the broken vessel.")
		quit(1)
		return
	world.course.resources.respawn(true)
	for tick in 15:
		await physics_frame
	if state.body.body_center().distance_to(checkpoint) >= 1.0:
		push_error("Survival respawn missed the broken vessel.")
		quit(1)
		return
	await _press(KEY_F3)
	var gm := entry.get_node("Islet/WestTerrace/SlimePhysics")
	gm.find_child("Weather", true, false).pressed.emit()
	var entry_ok: bool = entry.get_node("Islet").weather_preset == "rainy"
	var slope_ok := _check_sand_slope(entry.get_node("Islet"))
	print("PASS_sand_slope=", slope_ok)
	entry_ok = entry_ok and slope_ok
	var restart := gm.find_child("Restart", true, false) as Button
	restart.pressed.emit()
	entry_ok = entry_ok and not entry.get_node("Islet").restart_pending
	restart.pressed.emit()
	await process_frame
	await process_frame
	await process_frame
	entry_ok = entry_ok and not is_instance_valid(entry) and _is_gameplay(current_scene)
	var plan = current_scene.get_node("Islet").pcg_plan
	await _press(KEY_F7)
	await process_frame
	var preview := current_scene.get_node("Islet")
	entry_ok = entry_ok and preview.has_node("RegionPOI/Kingdom6") and preview.pcg_plan == plan
	await _press(KEY_F7)
	await process_frame
	entry_ok = entry_ok and _is_gameplay(current_scene) and current_scene.get_node("Islet").pcg_plan == plan
	var restarted := current_scene
	current_scene = null
	if restarted != null:
		restarted.free()

	var island := preload("res://tests/shore_fixture.gd").new()
	root.add_child(island)
	current_scene = island
	await process_frame
	entry_ok = entry_ok and island.has_node("Water") and island.has_node("PlaygroundTools")
	entry_ok = entry_ok and not island.has_node("BeachPatch") and island.has_node("Palms")
	await _press(KEY_T)
	var grade: ShaderMaterial = island.get_node("WeatherRig")._grade
	var rainy: bool = island.weather_preset == "rainy" and float(grade.get_shader_parameter("rain_intensity")) > 0.0
	await _press(KEY_T)
	var clear: bool = island.weather_preset == "sunset" and is_zero_approx(float(grade.get_shader_parameter("rain_intensity")))

	# Sample the logs and respawned slime at the same physics phase. Two
	# render frames can span different numbers of falling ticks.
	await physics_frame
	await _press(KEY_3, physics_frame)
	var end_first := island.get_node("WaterTestLog") as RigidBody3D
	var end_height: float = end_first.water_body.lowest_height()
	var vertical := absf(end_first.global_basis.z.y) > 0.95
	await _press(KEY_4, physics_frame)
	var broadside := island.get_node("WaterTestLog") as RigidBody3D
	var broad_height: float = broadside.water_body.lowest_height()
	var same_drop := (
			vertical and absf(broadside.global_basis.z.y) < 0.05
			and absf(end_height - broad_height) < 0.025)
	await _press(KEY_5, physics_frame)
	var wake := island.get_node("WaterTestLog") as RigidBody3D
	var wake_ok := wake.linear_velocity.x > 0.6

	var first_slime: SoftBody3D = island.player
	var blue_spawn := _is_blue_player(first_slime)
	var first_density: float = first_slime.buoyancy_density()
	await _press(KEY_6, physics_frame)
	var test_density: float = first_slime.buoyancy_density()
	await _press(KEY_2, physics_frame)
	var next_slime: SoftBody3D = island.player
	var blue_respawn := _is_blue_player(next_slime)
	var drop_y: float = next_slime.body_center().y
	var respawn_ok: bool = (
			not is_instance_valid(first_slime) and next_slime.is_inside_tree()
			and (not island.has_node("Ripples") or island.get_node("Ripples").target == next_slime)
			and not is_equal_approx(test_density, first_density)
			and is_equal_approx(next_slime.buoyancy_density(), test_density) and drop_y > 0.7)

	await _press(KEY_7)
	await _press(KEY_7)
	var underwater: bool = island.camera.global_position.y < 0.0
	await _press(KEY_1)
	var follow_ok: bool = (
			island.camera.is_physics_processing()
			and island.camera._target == island.player)
	print("PASS_playground_entry=", clean and entry_ok)
	print("PASS_weather_switch=", rainy and clear)
	print("PASS_drop_stations=", same_drop and wake_ok)
	print("PASS_slime_density=", respawn_ok)
	print("PASS_blue_player=", blue_spawn and blue_respawn)
	print("PASS_camera_views=", underwater and follow_ok)
	var ok := clean and entry_ok and rainy and clear and same_drop and wake_ok
	var passed := ok and respawn_ok and blue_spawn and blue_respawn and underwater and follow_ok
	if passed and OS.get_cmdline_user_args().has("--capture"):
		passed = await _capture()
	quit(0 if passed else 1)


func _check_sand_slope(island: Node3D) -> bool:
	# Follow the open sand beyond the reef, where the old shelf was nearly flat.
	var space := island.get_world_3d().direct_space_state
	var center: Vector2 = island.ORIGIN
	if island.height_at(center.x, center.y) >= -1.0:
		return false
	for axis in [Vector2(3.65, 0), Vector2(0, 2.75), Vector2(-3.65, 0), Vector2(0, -2.75)]:
		var shore: Vector2 = center + axis
		var bank: Vector2 = center + 1.5 * axis
		if absf(island.height_at(shore.x, shore.y)) > 0.01 or island.height_at(bank.x, bank.y) < 0.5:
			return false
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
				Vector3(shore.x, 2, shore.y), Vector3(shore.x, -2, shore.y)))
		if hit.is_empty() or absf(hit.position.y) > 0.1:
			return false
	var previous := 0.0
	for z in [-8, -12, -16, -20]:
		var point: Vector2 = island.scale_point(Vector2(4, z))
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
			Vector3(point.x, 0, point.y), Vector3(point.x, island.bed_floor() - 1.0, point.y)))
		if hit.is_empty() or not island.get_node("SandPoint").is_ancestor_of(hit.collider):
			return false
		var y: float = hit.position.y
		print("Sand z=", z, " collision=", y, " bed=", island.height_at(point.x, point.y))
		if y > previous - 0.5 or absf(y - island.height_at(point.x, point.y)) > 0.1:
			return false
		previous = y
	return true


func _is_gameplay(entry: Node) -> bool:
	if entry == null or entry.has_node("Course") or not entry.has_node("Islet"):
		return false
	var island := entry.get_node("Islet")
	return (
		island.has_node("SurvivalLandscape/BeachPatch") and island.has_node("Water")
		and island.has_node("WestTerrace/Colony") and island.course.active
		and island.has_node("Kingdom6") and island.has_node("WestTerrace/Outpost")
		and island.pcg_plan.buildings.any(func(site): return site.kind == "village")
		and _has_pilgrim(island)
		and island.course.player_state.form_id == "primitive" and island.camera._target == island.course.player
		and not island.has_node("Palms") and not island.has_node("SlimeCargo") and not island.has_node("Slime")
	)


func _has_vespers(hero: Hero) -> bool:
	const Vespers := preload("res://scripts/hero1/hero1_vespers.gd")
	var sword := hero.sword
	if not sword or not sword.is_visible_in_tree() or sword.position.y <= 0.0:
		return false
	var ash := sword.get_node_or_null("Ash") as GPUParticles3D
	if not ash or not ash.emitting or ash.local_coords or not ash.draw_pass_1 or not ash.process_material:
		return false
	for side in [1, -1]:
		var suffix := "" if side == 1 else "R"
		var hand := hero.get_node_or_null("Torso/Hand" + suffix) as Node3D
		var forearm := hero.get_node_or_null("Torso/Forearm" + suffix) as Node3D
		if not hand or not forearm or not hand.has_node("Glove_" + ("L" if side == 1 else "R")):
			return false
		var mirror := Vector3(side, 1, 1)
		var grip := sword.to_local(hand.to_global(Vespers.PALM * mirror))
		var wrist := Vespers.WRIST * mirror
		if grip.distance_to(Vector3(0, 0.931 + side * 0.038, 0)) > 0.001 \
				or forearm.to_global(wrist).distance_to(hand.to_global(wrist)) > 0.001:
			return false
	return true


func _has_armor_finish(hero: Hero) -> bool:
	var fill := hero.get_node_or_null("ArmorBounce") as DirectionalLight3D
	var chest := hero.get_node_or_null("Torso/Breast_Shell") as MeshInstance3D
	if not fill or not chest or fill.light_energy <= 0.0 or fill.light_energy >= 1.0:
		return false
	if fill.sky_mode != DirectionalLight3D.SKY_MODE_LIGHT_ONLY or fill.light_cull_mask & 1:
		return false
	if not (chest.layers & fill.light_cull_mask):
		return false
	for path in ["Visor/Hood", "Visor/Helm_Visor", "Visor/Helm_Coif", "Torso/Cape | Folded mantle"]:
		var mesh := hero.get_node_or_null(path) as MeshInstance3D
		if not mesh or mesh.layers & fill.light_cull_mask:
			return false
	var steel := chest.get_active_material(0) as ShaderMaterial
	var gold := chest.get_active_material(1) as ShaderMaterial
	var pauldron := hero.get_node("Torso").find_child("Pauldron_R", true, false) as MeshInstance3D
	var inlay := pauldron.get_active_material(0) as ShaderMaterial
	if not inlay or inlay.get_shader_parameter("inlay_tint") != Hero.INLAY:
		return false
	if OS.get_cmdline_user_args().has("--hero1-finish"):
		if not hero.has_baked_ao or not hero.steel_finish or not steel or not gold \
				or not steel.get_shader_parameter("baked_steel") or gold.get_shader_parameter("baked_steel") \
				or steel.get_shader_parameter("steel_finish") != hero.steel_finish \
				or inlay.get_shader_parameter("steel_finish") != hero.steel_finish:
			return false
	return steel and gold and steel.get_shader_parameter("plate_environment") is Cubemap \
			and inlay.get_shader_parameter("plate_environment") == steel.get_shader_parameter("plate_environment") \
			and is_equal_approx(steel.get_shader_parameter("roughness_dry"), 0.428) \
			and steel.get_shader_parameter("plate_polish") == 1.0 \
			and gold.get_shader_parameter("plate_polish") == 0.0 \
			and gold.get_shader_parameter("base_tint") == Hero.GILT["Rolled gold"] \
			and is_equal_approx(gold.get_shader_parameter("roughness_dry"), 0.319)


func _has_front_wrap(mantle: MeshInstance3D) -> bool:
	# The nape alone also has folds. Check visible wool in front of the two gorget plates.
	for surface in mantle.mesh.get_surface_count():
		var material := mantle.get_active_material(surface) as ShaderMaterial
		if not material or material.shader != preload("res://scripts/hero1/hero1_wool.gdshader"):
			continue
		var data := mantle.mesh.surface_get_arrays(surface)
		var points: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
		for index in data[Mesh.ARRAY_INDEX]:
			var p := points[index]
			if absf(p.x) < 0.012 and p.y > 0.915 and p.y < 0.96 and p.z > 0.100:
				return true
	return false


func _has_pilgrim(island: Node) -> bool:
	const Pilgrim := preload("res://scripts/gen/pilgrim_load.gd")
	if not island.pilgrim_armor:
		var resident := island.get_node_or_null("WestTerrace/Hero1")
		var worker := island.get_node_or_null("WestTerrace/DailyLife/Pilgrim0") as Area3D
		return resident is Pilgrim.Resident \
				and worker and worker.rig.character == resident and worker.collision_layer != 0 \
				and not resident.find_children("*", "MultiMeshInstance3D", true, false).is_empty() \
				and not resident.has_node("ArmorBounce") and not resident.has_node("Torso")
	const Files := preload("res://addons/hero1_export/files.gd")
	for key: String in Files.SOURCES:
		if not Files.resolve(key).get("batched", false):
			push_error("Expected an up-to-date game export for Hero1 " + key)
			return false
	var hero := island.get_node_or_null("WestTerrace/Hero1") as Hero
	if not hero or not hero.visible or not hero.wearable or not hero.wearable.ring:
		return false
	if not _has_vespers(hero) or not _has_armor_finish(hero):
		return false
	var folder := "res://production/models/hero1/assembly/"
	var profile: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder + "part.json"))
	if hero.version != profile.current or hero.digest != profile.exports.center.sha256:
		return false
	for part: String in ["Visor/Hood", "Torso/Cape | Folded mantle", "Torso/Cape | Ashen Pilgrim"]:
		var mesh := hero.get_node_or_null(part) as MeshInstance3D
		var hood := part == "Visor/Hood"
		var upper := part != "Torso/Cape | Ashen Pilgrim"
		if not mesh or not mesh.visible or not mesh.mesh or mesh.mesh.get_surface_count() == 0:
			return false
		for slot in (1 if upper else mesh.mesh.get_surface_count()):
			var fabric := mesh.get_active_material(slot) as ShaderMaterial
			if not fabric or fabric.shader != preload("res://scripts/hero1/hero1_wool.gdshader") \
					or fabric.get_shader_parameter("upper") != upper \
					or (fabric.get_shader_parameter("simulate") == true) != (hero.wind_receiver != null) \
					or fabric.get_shader_parameter("hood") != hood \
					or fabric.get_shader_parameter("linen") != preload("res://assets/textures/hero1/linen_data.png"):
				return false
		if not upper:
			continue
		if not hood and not _has_front_wrap(mesh):
			return false
		var data := mesh.mesh.surface_get_arrays(0)
		var count := (data[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		if not mesh.visible or mesh.skin or not count or not data[Mesh.ARRAY_TANGENT]:
			return false
		# Both the hood facing and the scarf's return folds need the second UV channel.
		if not data[Mesh.ARRAY_TEX_UV2] or data[Mesh.ARRAY_TEX_UV2].size() != count:
			return false
		var fold_data: PackedVector2Array = data[Mesh.ARRAY_TEX_UV2]
		var has_fold := false
		for uv in fold_data:
			if (hood and uv.x > 0.0 and uv.x < 8.0) \
					or (not hood and uv.x > 920.0 and uv.x < 1020.0 and uv.y > 0.1):
				has_fold = true
				break
		if not has_fold:
			return false
	var visor := hero.get_node_or_null("Visor/Helm_Visor") as MeshInstance3D
	var coif := hero.get_node_or_null("Visor/Helm_Coif") as MeshInstance3D
	if not visor or not coif or not hero.has_node("Torso/Cape | Ashen Pilgrim"):
		return false
	var face := coif.get_surface_override_material(0) as ShaderMaterial
	var halo := coif.get_node_or_null("BrokenSun") as MeshInstance3D
	return (
		face and face.shader == preload("res://assets/shaders/hero1_hollow.gdshader")
		and not visor.get_surface_override_material(2)
		and halo and halo.position.z < 0 and halo.material_override is ShaderMaterial
		and halo.material_override.shader == preload("res://assets/shaders/hero1_halo.gdshader")
		and is_equal_approx(hero.global_position.y, island.height_at(hero.global_position.x, hero.global_position.z))
	)


func _has_inspection_props(island: Node) -> bool:
	if island.has_node("Palms") or island.inspection_props == null:
		return false
	var library: MaterialLibrary = island._material_library
	var config: Dictionary = preload(MaterialLibrary.CONFIG_PATH).to_row()
	var expected := {}
	# Resolve the recipe independently of the material assigned to the rendered batch.
	for variants in island.inspection_props._recipes._variants.values():
		for parts in variants:
			for part in parts:
				var id: String = part.material_id
				var finish := library.get_material(id)
				# Dry weather substitutes a generated variant of the configured shader.
				if not finish or not finish.shader or library.vegetation_shader(
						finish.shader, false).resource_path != config[id].shader:
					push_error("Inspection material does not match configuration: " + id)
					return false
				for level in part.levels:
					expected[level] = finish
	for label in ["BeachPatch", "Meadow", "Deadwood", "Understory", "Strandline", "Wall", "Reef", "SeabedDetail"]:
		var region := island.get_node_or_null(label)
		if region == null or region.get_child_count() == 0:
			return false
		for child in region.get_children():
			var batch := child as MultiMeshInstance3D
			if batch == null or batch.multimesh == null:
				return false
			if batch.multimesh.instance_count == 0 and not _fully_masked(island, batch):
				return false
			var material := batch.material_override as ShaderMaterial
			var mesh := batch.multimesh.mesh
			if mesh == null or material == null or material.shader == null:
				return false
			var required: ShaderMaterial = expected.get(mesh)
			if label == "Understory":
				# WeatherSurfaces binds the shared harvest finish to these groups.
				if mesh.get_surface_count() == 0 or material.shader != Harvest.SURFACE:
					return false
				required = library.get_material("harvest")
			if material != required:
				push_error("Unexpected inspection material on %s: %s" % [batch.get_path(), material.shader.resource_path])
				return false
	return true


func _fully_masked(island: Node, batch: MultiMeshInstance3D) -> bool:
	# A preview edit can mask every original placement without removing the batch.
	for source in island.inspection_props._lod.batches:
		if source.node != batch:
			continue
		for pose: Transform3D in source.transforms:
			if not island.pcg_plan.masked(Vector2(pose.origin.x, pose.origin.z)):
				return false
		return not source.transforms.is_empty()
	return false


func _is_blue_player(slime: SoftBody3D) -> bool:
	var material := slime.get_surface_override_material(0) as ShaderMaterial
	if material == null or material.shader != SLIME_WATER_SHADER:
		return false
	var tint: Color = material.get_shader_parameter("base_color")
	return (
			tint.b > tint.g and tint.g > tint.r
			and material.get_shader_parameter("rest_positions") is Texture2D
			and slime.water_enabled and not slime.surface_grounding)


func _capture() -> bool:
	var directory := ProjectSettings.globalize_path("res://screenshots/islet/island_playground")
	if DirAccess.make_dir_recursive_absolute(directory) != OK:
		return false
	await _press(KEY_T)
	await _press(KEY_4)
	for frame in 32:
		await physics_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image == null or image.save_png(directory.path_join("rainy_drop.png")) != OK:
		return false
	await _press(KEY_7)
	await _press(KEY_7)
	for frame in 4:
		await RenderingServer.frame_post_draw
	image = root.get_texture().get_image()
	return image != null and image.save_png(directory.path_join("underwater.png")) == OK


func _press(key: Key, frame: Signal = process_frame) -> void:
	var event := InputEventKey.new()
	event.pressed = true
	event.keycode = key
	event.physical_keycode = key
	root.push_input(event, true)
	await frame
	await frame
