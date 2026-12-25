extends SceneTree

const Plants := preload("res://scripts/environment/vegetation_contact.gd")
const State := Plants.State
const Library := preload("res://scripts/materials/material_library.gd")
const Exposure := preload("res://scripts/environment/weather_exposure.gd")
const Surfaces := preload("res://scripts/environment/weather_surfaces.gd")
const Scorch := preload("res://scripts/environment/ground_scorch.gd")
const Regions := preload("res://scripts/gen/poi_regions.gd")
const STEP := 1.0 / 60.0

var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(id: String, passed: bool) -> void:
	print("PASS_", id, "=", passed)
	failed = failed or not passed


func _run() -> void:
	var table: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Library.CONFIG_PATH))
	var library := Library.new()
	var accepted := false
	for invalid in [{"snow_slope": 91}, {"drying_rate": 0}, {"wind_response": "1"},
			{"rain": 1}, {"snow_retention": NAN}, {"wet_darkening": 0.2}, {"roughness_wet": 0.9}]:
		var entry: Dictionary = table.beach_stone.duplicate(true)
		entry.response = invalid
		accepted = library.configure({"test": entry}) or accepted
	_check("response_validation", not accepted and library.load_config())
	var session := root.get_node("WetnessState")
	session.set_wetness(0.7)
	var entry := preload("res://scenes/play_test.tscn").instantiate()
	root.add_child(entry)
	current_scene = entry
	var island := entry.get_node("Islet")
	var weather: Node = island.weather
	var surfaces: RefCounted = weather.surfaces
	var sand: ShaderMaterial = island._material_library.get_material("islet_sand")
	_check("first_draw", is_equal_approx(sand.get_shader_parameter("weather_history").x, 0.7))
	session.set_wetness(0.0)
	_check("manual_reset", is_zero_approx(sand.get_shader_parameter("weather_history").x))
	_materials(island)
	var village: Node3D = island.get_node("WestTerrace/Outpost")
	_residents(island, surfaces, village)
	var under := village.global_position + Vector3(5.24, 0.04, -3.4)
	var outside := under + Vector3.LEFT
	_check("roof", not surfaces.exposure.exposed(under) and surfaces.exposure.exposed(outside)
			and surfaces.exposure.exposed(under + Vector3.UP * 4.0)
			and not surfaces.exposure.exposed(outside - Vector3.UP * 0.6))
	var gate := village.global_position
	var ceiling: Vector3 = island.get_node("WestTerrace/TunnelRoof").global_position
	_check("tunnel_shelter", not surfaces.exposure.exposed(ceiling - Vector3.UP * 0.18)
			and surfaces.exposure.exposed(ceiling + Vector3.UP * 0.18))
	_check("porch_shelter", not surfaces.exposure.exposed(gate + Vector3(-4.96, 0.62, -3.4))
			and surfaces.exposure.exposed(gate + Vector3(-4.67, 0.62, -3.4)))
	_check("gate_shelter", not surfaces.exposure.exposed(gate + Vector3.UP)
			and surfaces.exposure.exposed(gate + Vector3(0, 0.1, 0.82))
			and surfaces.exposure.exposed(gate + Vector3.UP * 5.6))
	_check("bell_shelter", not surfaces.exposure.exposed(gate + Vector3(-2.45, 6.1, -11.2)))
	var boards := BoxMesh.new()
	boards.size = Vector3(0.12, 0.06, 0.12)
	boards.material = island._material_library.get_material("outpost_wood")
	var dry := MeshInstance3D.new()
	var wet := MeshInstance3D.new()
	dry.mesh = boards
	wet.mesh = boards
	island.add_child(dry)
	island.add_child(wet)
	dry.global_position = under
	wet.global_position = outside
	var a = surfaces.register(dry, 0, 0.1)
	var b = surfaces.register(wet, 0, 0.1)
	a.meshes.append(dry)
	b.meshes.append(wet)
	island.adjust_weather({"rain": 1.0})
	weather.advance(1.0)
	_check("individual_wetting", a.wet == 0.0 and is_equal_approx(b.wet, 0.72))
	dry.global_position = outside
	wet.global_position = under
	weather.advance(0.2)
	weather.publish()
	_check("own_deposits", b.wet > a.wet and a.wet > 0 and b.wet < 0.72)
	var incoming: Vector4 = wet.get_instance_shader_parameter("receiver_weather")
	var outgoing: Vector4 = dry.get_instance_shader_parameter("receiver_weather")
	_check("sheltered_impacts", incoming.x > outgoing.x and incoming.z == 0.0 and outgoing.z == 1.0)
	var removed := wet.get_instance_id()
	wet.free()
	var next := Node3D.new()
	island.add_child(next)
	var clean = surfaces.register(next, 0, 0.1)
	_check("removal", clean.wet == 0.0 and not surfaces.moving.has(removed))
	weather.advance(5.0)
	island.adjust_weather({"rain": 0.0})
	weather.advance(1.0)
	_check("different_drying", surfaces.fixed.beach_stone.wet < surfaces.fixed.islet_sand.wet
			and surfaces.fixed.beach_sedge.wet < surfaces.fixed.beach_stone.wet)
	weather.advance(13.0)
	weather.publish()
	_check("wood_stays_wet", session.get_wetness() == 0.0 and surfaces.fixed.outpost_wood.wet > 0.0)
	session.set_wetness(0.0)
	_check("repeat_zero", surfaces.fixed.outpost_wood.wet == 0.0)
	weather.advance(30.0)
	_check("dry_recovery", weather.state.wetness == 0 and a.wet == 0.0)
	# Record exposure changes independently of where live bodies move during playback.
	dry.global_position = under
	next.global_position = outside
	island.adjust_weather({"rain": 1.0})
	weather.begin_recording()
	for tick in 12:
		await physics_frame
	dry.global_position = outside
	next.global_position = under
	for tick in 4:
		await physics_frame
	weather.stop()
	var final_a: Vector2 = a.sample()
	var final_b: Vector2 = clean.sample()
	dry.global_position = under
	next.global_position = under
	weather.replay()
	for tick in weather._frames.size():
		await physics_frame
	_check("local_replay", final_a.x < final_b.x and final_a == a.sample() and final_b == clean.sample())
	weather.stop()
	island.adjust_weather({"rain": 0.0})
	_snow(island, dry, next, under, outside)
	_snow_fire(island)
	for count in [31, 973, 977, 978]:
		_population(island, count)
	_barrier(island)
	_rain_deadlines(island)
	_rebuild_and_hold(island, gate)
	entry.free()
	_preview_cover()
	quit(1 if failed else 0)


func _residents(island: Node, surfaces: Surfaces, village: Node) -> void:
	var roles := {}
	var slots := {"Hide": "armor_leather", "Welt": "armor_leather", "Chestnut": "island_wood",
			"Steel": "armor_metal", "Brass": "armor_metal", "Pewter": "armor_metal",
			"Madder": "armor_cloth", "Cowl": "armor_cloth", "Quilting": "armor_cloth", "Shadow": "armor_cloth"}
	for person in village.people:
		var guard: Surfaces.Mobile = surfaces.moving[person.body.get_instance_id()]
		var seen := {}
		for piece: MeshInstance3D in person.body.find_children("*", "MeshInstance3D", true, false):
			if not piece.mesh:
				continue
			for i in piece.mesh.get_surface_count():
				var source := piece.mesh.surface_get_material(i)
				if not source or not slots.has(source.resource_name):
					continue
				var id: String = slots[source.resource_name]
				var layer: Surfaces.Mobile = guard if id == "armor_cloth" else guard.layers.get(id)
				var finish := piece.get_active_material(i) as ShaderMaterial
				if layer and finish and finish in layer.materials and is_equal_approx(
						finish.get_shader_parameter("film_strength"), island._material_library.responses[id].film_strength):
					seen[source.resource_name] = true
				else:
					_check("wrong_guard_slot_" + source.resource_name, false)
		roles[person.bow] = true
		print("GUARD_SLOTS bow=", person.bow, " ", seen.keys())
		_check("guard_slots", seen.has_all(slots.keys()))
	_check("both_guard_roles", roles.size() == 2)
	var porous := Surfaces.Deposit.new(0.1)
	porous.configure_absorption(0.9)
	porous.inspect("wetness", 1.0)
	porous.advance({"rain": 0.0, "snow": 0.0, "temperature": 12.0}, 6.0)
	_check("bound_moisture", porous.wet > 0.0 and porous.free_water() == 0.0)
	var damp := porous.save()
	porous.inspect("wetness", 0.0)
	porous.restore(damp)
	_check("bound_replay", porous.save() == damp and porous.free_water() == 0.0)
	var colony: Node = island.course.colony
	var child: Node3D = colony.add_resident(Vector3.ZERO)
	var child_id := child.get_instance_id()
	var companion: Surfaces.Mobile = surfaces.moving[child_id]
	var shell: StandardMaterial3D = child.shell.material_override
	var dry := shell.albedo_color
	companion.exposed = true
	var rain := {"rain": 1.0, "snow": 0.0, "temperature": 8.0}
	companion.advance(rain, 2.0)
	companion.publish()
	_check("companion_wet", shell.albedo_color.r < dry.r and shell.albedo_color.a == dry.a
			and shell.roughness < 0.1 and shell.clearcoat > 0.5)
	companion.exposed = false
	companion.advance(rain, 3.0)
	companion.publish()
	_check("companion_dry", shell.albedo_color == dry and is_zero_approx(shell.clearcoat))
	colony.residents.erase(child)
	if colony.home == child:
		colony.home = null
	child.free()
	_check("companion_removed", not surfaces.moving.has(child_id))


func _materials(island: Node3D) -> void:
	var surfaces: Surfaces = island.weather.surfaces
	var library: Library = island._material_library
	var course := island.get_node("WestTerrace")
	var knight := course.get_node("Hero1")
	var armor: Surfaces.Mobile = surfaces.moving[knight.get_instance_id()]
	var cloth := armor.layers["armor_cloth"]
	var leather := armor.layers["armor_leather"]
	var total := armor.materials.size() + cloth.materials.size() + leather.materials.size()
	_check("owner_material_cache", total < armor.meshes.size() and not leather.materials.is_empty()
			and not cloth.materials.is_empty() and not armor.materials.is_empty())
	var seen := {}
	var mapped := true
	for id in ["armor_metal", "armor_leather", "armor_cloth"]:
		var layer: Surfaces.Mobile = armor.layers.get(id, armor)
		var profile: Dictionary = library.responses[id]
		mapped = mapped and layer.retention == profile.snow_retention and layer.dry_rate == profile.drying_rate
		for material in layer.materials:
			mapped = mapped and not seen.has(material) and _matches(material, profile)
			seen[material] = true
	_check("profile_bindings", mapped)
	var pauldron := knight.find_child("Pauldron_R", true, false) as MeshInstance3D
	var inlay := pauldron.get_active_material(0) as ShaderMaterial
	var mask := inlay.get_shader_parameter("gold_mask") as Texture2D if inlay else null
	_check("right_pauldron_inlay", inlay in armor.materials
			and inlay.shader == preload("res://assets/shaders/environment/hero1_inlay.gdshader")
			and mask != null and mask.get_size() == Vector2(2048, 2048)
			and mask.get_image().get_format() == Image.FORMAT_R8
			and pauldron.mesh.get_surface_count() == 4
			and (pauldron.mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_TEX_UV) != 0)
	var preserved := true
	var two_sided := 0
	var single_sided := 0
	var cloth_pass := false
	for part: MeshInstance3D in armor.meshes:
		for i in part.mesh.get_surface_count():
			var source := part.mesh.surface_get_material(i) as StandardMaterial3D
			var bound := part.get_active_material(i) as ShaderMaterial
			if not source or not bound or not seen.has(bound):
				continue
			if bound.shader == preload("res://scripts/hero1_wool.gdshader"):
				cloth_pass = bound in cloth.materials
			var double := bound.shader == preload("res://assets/shaders/environment/hero1_solid_two_sided.gdshader")
			if double or bound.shader == preload("res://assets/shaders/environment/hero1_solid.gdshader"):
				if double:
					two_sided += 1
				else:
					single_sided += 1
				var tint := source.albedo_color
				if part.name == &"Helm_Visor" and i == 0:
					tint *= Color(0.46, 0.40, 0.37)
				preserved = preserved and double == (source.cull_mode == BaseMaterial3D.CULL_DISABLED) \
						and bound.get_shader_parameter("base_tint") == tint \
						and is_equal_approx(bound.get_shader_parameter("metal"), source.metallic)
				if source.resource_name.contains(" | Cordovan"):
					preserved = preserved and bound in leather.materials
				if source.resource_name.contains(" | Doublet"):
					preserved = preserved and bound in cloth.materials
	_check("original_surface", preserved and two_sided > 0 and single_sided > 0 and cloth_pass)
	var textured := StandardMaterial3D.new()
	textured.albedo_texture = GradientTexture1D.new()
	var fallback := surfaces._solid(textured, "armor_metal")
	_check("armor_texture_fallback", fallback.shader == library.get_material("armor_metal").shader
			and fallback.get_shader_parameter("base_texture") == textured.albedo_texture)
	textured.albedo_texture = null
	textured.normal_enabled = true
	textured.normal_texture = GradientTexture1D.new()
	fallback = surfaces._solid(textured, "armor_leather")
	_check("armor_normal_fallback", fallback.get_shader_parameter("normal_texture") == textured.normal_texture)
	textured.normal_enabled = false
	textured.vertex_color_use_as_albedo = true
	textured.cull_mode = BaseMaterial3D.CULL_DISABLED
	fallback = surfaces._solid(textured, "armor_cloth")
	_check("armor_color_fallback", fallback.shader == preload("res://assets/shaders/environment/weather_solid_two_sided.gdshader")
			and fallback.get_shader_parameter("use_vertex_tint") == true)
	var saved := surfaces.snapshot()
	armor.exposed = true
	armor.inspect("wetness", 1.0)
	armor.inspect("cover", 1.0)
	armor.advance({"temperature": -3.0, "rain": 0.0, "snow": 0.0}, 1.0)
	armor.publish()
	_check("independent_drying", cloth.wet > leather.wet and leather.wet > armor.wet
			and armor.snow > cloth.snow and cloth.snow > leather.snow
			and cloth.materials[0].get_shader_parameter("wearer_weather") == cloth.last
			and leather.materials[0].get_shader_parameter("wearer_weather") == leather.last)
	var wet := surfaces.snapshot()
	armor.inspect("wetness", 0.0)
	armor.inspect("cover", 0.0)
	surfaces.restore(wet)
	_check("replay_all_layers", surfaces.snapshot() == wet)
	surfaces.restore(saved)
	surfaces.publish()
	var wall := course.get_node("BrittleWall/Surface") as MeshInstance3D
	var roof := course.get_node("TunnelRoof/Surface") as MeshInstance3D
	_check("course_opaque_only", wall.material_override == library.get_material("island_stone")
			and wall.material_override.get_shader_parameter("use_vertex_tint")
			and roof.get_active_material(0) is StandardMaterial3D)
	var kiln := course.get_node("Kiln")
	var clay := 0
	for part in kiln.get_children():
		if part is MeshInstance3D and part.material_override == library.get_material("kiln_clay"):
			clay += 1
	_check("clay_no_flames", clay > 0 and kiln._flames[0].get_active_material(0).emission_enabled)
	var box := course.get_node("Box")
	var log_body := island.get_node("Driftwood")
	var timber: Surfaces.Mobile = surfaces.moving[box.get_instance_id()]
	var wood: Surfaces.Mobile = surfaces.moving[log_body.get_instance_id()]
	_check("wood_receivers", wood != timber and timber.meshes[0] == box.get_node("BoxMesh")
			and _matches(timber.meshes[0].material_override, library.responses.island_wood)
			and wood.meshes[0].material_override.get_shader_parameter("use_vertex_tint")
			and wood.dry_rate == timber.dry_rate and timber.dry_rate == library.responses.island_wood.drying_rate)


func _matches(material: ShaderMaterial, profile: Dictionary) -> bool:
	if profile.film_strength > 0:
		for key in ["absorption", "film_strength", "film_roughness", "film_specular"]:
			var bound: Variant = material.get_shader_parameter(key)
			if not bound is float or not is_equal_approx(bound, profile[key]):
				return false
	for field in ["snow_retention", "snow_slope", "wet_darkening", "roughness_wet"]:
		if not is_equal_approx(material.get_shader_parameter(field), profile[field]):
			return false
	return true


func _rebuild_and_hold(island: Node3D, gate: Vector3) -> void:
	var player: Node = island.course.player_state
	var weather: Node = island.weather
	var surfaces: Surfaces = weather.surfaces
	var outside := gate + Vector3(0, 0.5, 1.3)
	player.spawn("primitive", outside)
	var id: int = player.body.get_instance_id()
	weather.change({"rain": 1.0, "snow": 1.0, "temperature": -2.0})
	weather.advance(1.0)
	var first: Surfaces.Mobile = surfaces.moving[id]
	var history := first.save()
	var snapshot := surfaces.snapshot()
	_check("growth", player.resize(player.volume_ratio + 0.015))
	var grown: Surfaces.Mobile = surfaces.moving[player.body.get_instance_id()]
	_check("gel_optics", _matches(grown.meshes[0].get_active_material(0), island._material_library.responses.slime_gel))
	_check("growth_keeps_deposits", first.wet > 0.0 and first.snow > 0.0 and not surfaces.moving.has(id)
			and grown.save() == history and grown.meshes[0].get_instance_shader_parameter("receiver_weather") == grown.last)
	player.rebuild_body()
	var rebuilt: Surfaces.Mobile = surfaces.moving[player.body.get_instance_id()]
	weather.advance(1.0)
	surfaces.restore(snapshot)
	_check("rebuild_replay", rebuilt.save() == history and rebuilt.history_id == id)
	player.spawn("primitive", outside)
	var fresh: Surfaces.Mobile = surfaces.moving[player.body.get_instance_id()]
	_check("fresh_body", fresh.history_id != id and fresh.sample() == Vector2.ZERO)
	var contacts: Node = surfaces._contacts
	if contacts:
		contacts.wet = true
		contacts.lift = fresh.position().y - surfaces._water_level + 0.04
		weather.advance(STEP)
		_check("soft_local_waterline", not fresh.exposed and fresh.snow == 0.0 and fresh.wet == 0.0)
	player.spawn("rock", outside)
	var rock: Surfaces.Mobile = surfaces.moving[player.body.get_instance_id()]
	weather.advance(0.5)
	var before := rock.save()
	weather.inspect("held", 1.0)
	player.body.global_position = gate + Vector3.UP * 0.50
	weather.advance(STEP)
	weather.publish()
	_check("hold_walk_in", not rock.exposed and rock.save() == before and rock.last.z == 0.0)
	player.body.global_position = outside
	weather.advance(STEP)
	weather.publish()
	_check("hold_walk_out", rock.exposed and rock.save() == before and rock.last.z == 1.0)
	weather.inspect("held", 0.0)
	if player.body._buoyancy._crest:
		player.body._buoyancy._crest.surface_lift = rock.position().y - surfaces._water_level + 0.04
		weather.advance(STEP)
		_check("rigid_local_waterline", not rock.exposed and rock.snow == 0.0)
	player.spawn("stone", outside)
	var plates := player.body.get_node("StoneArmor/RockPlates") as MeshInstance3D
	_check("stone_optics", _matches(plates.get_active_material(0), island._material_library.responses.slime_rock))
	player.spawn("fire", outside)
	_check("fire_excluded", not surfaces.moving.has(player.body.get_instance_id()))


func _preview_cover() -> void:
	var island := preload("res://scenes/pcg_test.tscn").instantiate()
	root.add_child(island)
	var weather: Node = island.weather
	island.set_weather("sleet")
	weather.advance(2.0)
	weather.publish()
	var frozen: Dictionary = weather.state.snapshot()
	var plan := Regions.new()
	# Read the example directly. Never load or change the owner's local draft.
	if not plan.read_file("res://tests/poi_regions.json"):
		_check("preview_plan", false)
		island.free()
		return
	var props: RefCounted = island.inspection_props
	props.preview_regions(plan)
	if plan.buildings.is_empty():
		_check("preview_building", false)
		island.free()
		return
	var gate: Vector3 = plan.buildings[0].gate
	var courtyard := gate + Vector3(2.45, 0.1, -1.55)
	var cover: Exposure = weather.surfaces.exposure
	_check("preview_roof", not cover.exposed(gate + Vector3.UP)
			and not cover.exposed(gate + Vector3(5.24, 0.05, -3.4))
			and cover.exposed(courtyard) and not cover.exposed(courtyard - Vector3.UP))
	var rain: Node = weather.precipitation
	var materials := [rain._rain.material_override, rain._snow.material_override,
			island.get_node("Water").material_override, island._material_library.get_material("outpost_wood"),
			island._material_library.get_material("outpost_masonry"), island._material_library.get_material("islet_sand")]
	props.preview_regions(plan)
	_check("reuse_preview_map", weather.surfaces.exposure == cover)
	plan.regions[0].kind = "city"
	props.preview_regions(plan)
	cover = weather.surfaces.exposure
	_check("preview_city", not cover.exposed(courtyard) and cover.texture != null)
	for material: ShaderMaterial in materials:
		_check("bound_shelter", material.get_shader_parameter("weather_shelter") == cover.texture)
	plan.regions[0].kind = "kingdom"
	props.preview_regions(plan)
	var city := island.find_child("Kingdom*", true, false) as Node3D
	cover = weather.surfaces.exposure
	_check("kingdom_gate", city != null and not cover.exposed(city.to_global(Vector3(0, 1, 9.1)))
			and cover.exposed(city.to_global(Vector3(0, 1, 0)))
			and cover.exposed(city.to_global(Vector3(0, 5, 9.1))))
	plan.regions[0].rx = 1.0
	props.preview_regions(plan)
	cover = weather.surfaces.exposure
	_check("removed_shelter", plan.buildings.is_empty() and cover.exposed(courtyard)
			and cover.exposed(gate + Vector3.UP) and cover.texture == null)
	for material: ShaderMaterial in materials:
		_check("unbound_shelter", material.get_shader_parameter("weather_bounds") == Vector4.ZERO
				and material.get_shader_parameter("weather_shelter") == null)
	_check("preview_keeps_sample", weather.state.snapshot() == frozen)
	island.free()


func _snow(island: Node3D, one: Node3D, two: Node3D, under: Vector3, outside: Vector3) -> void:
	var weather: Node = island.weather
	var samples: RefCounted = weather.surfaces
	var a: Surfaces.Mobile = samples.moving[one.get_instance_id()]
	var b: Surfaces.Mobile = samples.moving[two.get_instance_id()]
	weather.advance(30.0)
	one.global_position = outside
	two.global_position = under
	var start: float = island.height_at(outside.x, outside.z)
	island.adjust_weather({"temperature": 0.0, "snow": 1.0})
	weather.advance(1.0)
	var first := a.snow
	_check("zero_retains", first > 0.0 and b.snow == 0.0 and a.wet == 0.0 and not weather.precipitation._tail)
	_check("material_cover", samples.fixed.beach_stone.snow > samples.fixed.beach_bark.snow)
	one.global_position = under
	two.global_position = outside
	island.adjust_weather({"temperature": -3.0, "snow": 0.0})
	weather.advance(45.0)
	_check("cold_history", a.snow == first and b.snow == 0.0)
	island.adjust_weather({"temperature": 4.0})
	weather.advance(0.5)
	_check("melt_on_ledge", a.snow > 0.0 and a.snow < first and a.wet > 0.0 and a.liquid_only == 0.0
			and b.wet == 0.0 and b.snow == 0.0)
	weather.advance(1.5)
	var dry_time := 2.0 - first / 0.24
	_check("depletion", a.snow == 0 and is_equal_approx(a.wet, first * Surfaces.MELT_WATER - dry_time * 0.1))
	weather.advance(10.0)
	_check("thaw_dry", a.wet == 0 and b.wet == 0 and island.height_at(outside.x, outside.z) == start)
	island.adjust_weather({"rain": 0.1, "snow": 0.4, "temperature": 2.0})
	weather.advance(0.5)
	_check("warm_mix", b.wet > 0.1 * Surfaces.RAIN_GAIN * 0.5 and b.snow == 0.0 and a.wet == 0.0)
	island.adjust_weather({"temperature": -1.0})
	weather.advance(50.0)
	_check("mixed_bounds", b.wet == 1 and b.snow == 1 and samples.fixed.beach_stone.snow <= 1)
	two.global_position = Vector3(-3.2, -0.3, 2.8)
	var submerged: Dictionary = samples.sample_exposure()
	weather.advance(STEP)
	_check("dive_sheds_cover", not b.exposed and b.snow == 0.0)
	two.global_position = outside
	weather.advance(1.0, submerged)
	_check("replay_dive", not b.exposed and b.snow == 0.0)
	weather.advance(STEP)
	_check("new_flakes_only", b.exposed and is_equal_approx(b.snow, 0.4 * Surfaces.SNOW_GAIN * STEP))
	var gel := Surfaces.Deposit.new(0.48, 0.0, 0.26)
	gel.slides_off = true
	var glass := Surfaces.Deposit.new(0.1, 0.0, 0.0)
	for material in [gel, glass]:
		material.advance(weather.state.air, 10.0)
	_check("trace", gel.snow > 0 and glass.snow == 0)
	island.adjust_weather({"snow": 0.0, "rain": 0.0})
	gel.advance(weather.state.air, 1.0)
	_check("gel_sheds", gel.snow == 0)


func _snow_fire(island: Node3D) -> void:
	var stand := Plants.new()
	island.add_child(stand)
	var origin := Vector3.UP * 20.0
	var palm := origin + Vector3.RIGHT * 3.0
	stand.add_plant(Transform3D(Basis.IDENTITY, origin), {"arch": 0.2, "height": 0.26}, false)
	stand.add_plant(Transform3D(Basis.IDENTITY, palm),
			{"height": 1.8, "lean": 0.0, "bow": 0.0, "radius": 0.10, "span": 0.8}, true)
	var tree := stand.plants[palm]
	var grass := stand.plants[origin]
	stand.ignite(palm, palm, 0.01)
	island.adjust_weather({"rain": 0.001})
	stand.step(STEP)
	stand.ignite(tree.zones[-1].end, tree.zones[-1].end, 0.1)
	_check("one_tick_crown", tree.state == State.WET and stand._burning.is_empty())
	island.adjust_weather({"rain": 0.0, "snow": 1.0, "temperature": -3.0})
	stand.step(5.9)
	stand.ignite(origin, origin, 0.01)
	_check("snow_protected", grass.state == State.WET)
	stand.step(0.2)
	stand.ignite(origin, origin, 0.01)
	var ground := ShaderMaterial.new()
	ground.shader = preload("res://assets/shaders/environment/islet_sand.gdshader")
	var marks := Scorch.new(ground, stand.plants)
	marks.draw(stand._burning, stand._clock, true)
	_check("snow_ignition", grass.state == State.BURNING and marks._until.has(grass))
	island.adjust_weather({"temperature": 12.0})
	stand.step(0.2)
	_check("no_thaw_rescue", grass.state == State.BURNING)
	stand.step(grass.lifetime)
	marks.draw(stand._burning, stand._clock, true)
	marks.draw(stand._burning, stand._clock + 7.9, false)
	_check("char_under_snow", marks._until.has(grass) and grass.state == State.CHARRED)
	marks.draw(stand._burning, stand._clock + 8.1, false)
	_check("snow_scorch_expiry", not marks._until.has(grass) and grass.state == State.CHARRED)
	stand.free()
	island.set_weather("sunset")


func _population(island: Node3D, count: int) -> void:
	var plants := Plants.new()
	island.add_child(plants)
	for i in count:
		plants._rain_order.append(Plants.Plant.new())
	var ok := true
	for duration in [12, 12, 12, 60, 1]:
		if duration == 12 and plants._clock > 8.0:
			plants._rain_order.reverse()
		var last := plants._rain_order[-1]
		last.change(State.BURNING)
		plants._burning[last] = true
		island.adjust_weather({"rain": 0.02})
		for tick in duration:
			plants.step(0.6 if duration == 1 else STEP)
			if tick in [0, 11, 35, 44, 59]:
				ok = ok and plants._wet.size() == count and plants._burning.is_empty() and last.state == State.WET
		island.adjust_weather({"rain": 0.0})
		plants.step(5.9)
		ok = ok and plants._wet.size() == count
		plants.step(0.2)
		ok = ok and plants._wet.is_empty()
	_check("rain_batch_%d" % count, ok)
	plants.free()


func _rain_deadlines(island: Node3D) -> void:
	var row := Plants.new()
	island.add_child(row)
	var origin := Vector3.UP * 20.0
	for i in 3:
		row.add_plant(Transform3D(Basis.IDENTITY, origin + Vector3.RIGHT * i), {"arch": 0.2, "height": 0.26}, false)
	var first := row.plants[origin]
	var second := row.plants[origin + Vector3.RIGHT]
	var third := row.plants[origin + Vector3.RIGHT * 2.0]
	third.change(State.CHARRED)
	island.adjust_weather({"rain": 0.01})
	row.step(STEP)
	var first_tick := row._wet.duplicate()
	for i in 420:
		row.step(STEP)
	_check("shared_deadline", first_tick == row._wet and row._wet.size() == 2 and row._next_expiry == INF
			and first.state == State.WET and third.state == State.CHARRED)
	var mask := Exposure.new()
	mask.add_cover(AABB(origin + Vector3(-0.3, 2, -0.3), Vector3(0.6, 0.1, 0.6)))
	mask.build()
	row.set_exposure(mask)
	row.step(Plants.WET_SECONDS - STEP)
	_check("moved_under_cover", first.state == State.WET)
	row.step(STEP)
	_check("covered_deadline", first.state == State.DRY and second.state == State.WET)
	island.adjust_weather({"rain": 0.0})
	row.step(5.9)
	island.adjust_weather({"rain": 0.5})
	row.step(0.1)
	island.adjust_weather({"rain": 0.0})
	row.step(Plants.WET_SECONDS - STEP)
	_check("rain_restart", second.state == State.WET)
	row.step(STEP)
	_check("exact_expiry", second.state == State.DRY and row._wet.is_empty())
	row.free()


func _barrier(island: Node3D) -> void:
	var row := Plants.new()
	island.add_child(row)
	var point := Vector3.UP * 20
	var mask := Exposure.new()
	for x: float in [0.0, 0.22, 0.44]:
		var origin := point + Vector3.RIGHT * x
		row.add_plant(Transform3D(Basis.IDENTITY, origin), {"arch": 0.2, "height": 0.26}, false)
		if x != 0.22:
			mask.add_cover(AABB(origin + Vector3(-0.08, 2, -0.08), Vector3(0.16, 0.1, 0.16)))
	mask.build()
	row.set_exposure(mask)
	var plants := row.plants.values()
	island.adjust_weather({"rain": 0.8})
	row.ignite(point, point, 0.005)
	island.weather.inspect("held", 1.0)
	var frozen: Dictionary = island.weather.state.snapshot()
	island.weather.advance(1.1)
	row.step(1.1)
	_check("contact_while_held", island.weather.state.snapshot() == frozen and plants[1].state == State.WET)
	island.weather.inspect("held", 0.0)
	_check("rain_barrier", plants[0].state == State.BURNING and plants[1].state == State.WET
			and plants[2].state == State.DRY)
	row.wet(point, point, 0.005)
	row.step(6.1)
	_check("sheltered_dry", plants[0].state == State.DRY and plants[1].state == State.WET)
	island.adjust_weather({"rain": 0.0})
	row.wet(point, point, 0.005)
	row.step(4)
	row.wet(point, point, 0.005)
	row.step(1.9)
	_check("both_protected", plants[0].state == State.WET and plants[1].state == State.WET)
	row.step(0.2)
	_check("local_refresh", plants[0].state == State.WET and plants[1].state == State.DRY)
	row.step(3.8)
	row.ignite(point, point, 0.005)
	_check("protected_at_9_9", plants[0].state == State.WET)
	row.step(0.2)
	row.ignite(point, point, 0.005)
	_check("dry_at_10_1", plants[0].state == State.BURNING)
	row.free()
