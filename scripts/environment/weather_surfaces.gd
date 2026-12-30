extends RefCounted

## Fixed ground samples are shared by material. A live owner keeps its own local sample.
const Survival := preload("res://scripts/environment/survival_finish.gd")
const SimplePickup := preload("res://assets/shaders/pickup_light.gdshader")
const Exposure := preload("res://scripts/environment/weather_exposure.gd")
const Queries := preload("res://scripts/activity/physics_batch.gd")
const MaterialLibrary := preload("res://scripts/materials/material_library.gd")
const Cards := preload("res://scripts/render/crown_impostors.gd")
const RAIN_GAIN := 0.72
const SNOW_GAIN := 0.38
const MELT_WATER := 0.78
const REFERENCE_DRY := 0.075
const SHEEN_SECONDS := 0.6

enum Location { COVERED, OPEN, SUBMERGED }
enum Settled { CHANGING, DRY, SATURATED }

class Deposit:
	var wet := 0.0
	# Bound moisture is part of wet, never an additional source of water.
	var absorbed := 0.0
	var capacity := 0.0

	func configure_absorption(amount: float) -> void:
		capacity = amount * 0.55
		absorbed = minf(wet, capacity)

	func free_water() -> float:
		return clampf((wet - absorbed) / (1.0 - capacity), 0.0, 1.0)
	# The same material also covers steep faces where no snow can melt.
	var liquid_only := 0.0
	var snow := 0.0
	var retention := 1.0
	var slides_off := false
	var dry_rate: float
	var exposed := true

	func _init(rate: float, initial := 0.0, capacity := 1.0) -> void:
		dry_rate = rate
		wet = initial
		liquid_only = initial
		retention = capacity

	func advance(air: Dictionary, dt: float) -> void:
		if Queries.simulation:
			var result: PackedFloat64Array = Queries.simulation.weather_deposit(air, dt, exposed,
					wet, snow, liquid_only, absorbed, retention, dry_rate, capacity, slides_off)
			wet = result[0]
			snow = result[1]
			liquid_only = result[2]
			absorbed = result[3]
			return
		var liquid := float(air.rain) if exposed else 0.0
		var flakes := float(air.snow) if exposed else 0.0
		var drying := dt
		if air.temperature <= 0.0:
			snow = minf(retention, snow + SNOW_GAIN * retention * flakes * dt)
			if slides_off and flakes == 0.0:
				snow = maxf(0.0, snow - 0.30 * dt)
		else:
			liquid += flakes * 0.65
			if snow > 0.0:
				var rate := minf(0.85, float(air.temperature) * 0.06)
				var lost := minf(snow, rate * dt)
				snow -= lost
				wet = minf(1.0, wet + MELT_WATER * lost)
				drying = maxf(0.0, dt - lost / rate)
		if liquid > 0.0:
			var gain := RAIN_GAIN * liquid * dt
			wet = minf(1.0, wet + gain)
			liquid_only = minf(1.0, liquid_only + gain)
		else:
			wet = maxf(0.0, wet - dry_rate * drying)
			liquid_only = maxf(0.0, liquid_only - dry_rate * dt)
		# Water wicks into pores while available. Surface water evaporates first.
		absorbed = minf(wet, move_toward(absorbed, capacity, dt * capacity * 1.8))

	func inspect(key: String, value: float) -> void:
		if key == "wetness":
			wet = value
			liquid_only = value
			absorbed = minf(wet, capacity)
		else:
			snow = retention * value

	func equilibrium() -> Settled:
		if snow == 0.0:
			if wet == 0.0 and liquid_only == 0.0 and absorbed == 0.0:
				return Settled.DRY
			if wet == 1.0 and liquid_only == 1.0 and absorbed == capacity:
				return Settled.SATURATED
		return Settled.CHANGING

	func sample() -> Vector2:
		return Vector2(wet, snow)

	func restore(value: Array) -> void:
		wet = value[0]
		snow = value[1]
		liquid_only = value[2]
		absorbed = value[3] if value.size() > 3 else minf(wet, capacity)

	func save() -> Array:
		return [wet, snow, liquid_only, absorbed]


## Store both published channels with their sample. Avoid creating string keys
## or looking up the same material twice per tick while rain is changing.
class Ground extends Deposit:
	var variants := {}
	var last := Vector3(-1, -1, -1)
	var last_free := -1.0
	var responds_to_sheen := false
	var vegetation := false


## Keep imported skinning materials, maps and transparent gel passes intact.
class Finish:
	var material: StandardMaterial3D
	var tint: Color
	var roughness: float
	var profile: Dictionary

	func _init(source: StandardMaterial3D, response: Dictionary) -> void:
		material = source.duplicate()
		tint = source.albedo_color
		roughness = source.roughness
		profile = response

	func apply(amount: float) -> void:
		material.albedo_color = tint.darkened(profile.wet_darkening * amount)
		material.roughness = lerpf(roughness, minf(roughness, profile.roughness_wet), amount)
		material.clearcoat = 0.72 * amount
		material.clearcoat_roughness = 0.08


class Mobile extends Deposit:
	var finishes: Array[Finish] = []
	var owner: Node3D
	var history_id: int
	var meshes: Array[GeometryInstance3D] = []
	var height := 0.0
	var pickup_mesh: MeshInstance3D
	var uses_center := false
	var uses_water_level := false
	var shelter_at := Vector3.INF
	var shelter_map: Exposure
	var open_sky := false
	var last := Vector4(-1, -1, -1, -1)
	var last_free := -1.0
	var settled := Settled.CHANGING
	# One transform and one exposure sample, even on a mixed-material assembly.
	var layers: Dictionary[String, Mobile] = {}
	var materials: Array[ShaderMaterial] = []

	func position() -> Vector3:
		if pickup_mesh:
			return pickup_mesh.global_position
		var point: Vector3 = owner.body_center() if uses_center else owner.global_position
		return point + Vector3.UP * height

	func advance(air: Dictionary, dt: float) -> void:
		settled = Settled.CHANGING
		super(air, dt)
		for id in layers:
			layers[id].exposed = exposed
			layers[id].advance(air, dt)

	func inspect(key: String, value: float) -> void:
		settled = Settled.CHANGING
		super(key, value)
		for id in layers:
			layers[id].inspect(key, value)

	func save() -> Array:
		var data := super()
		if not layers.is_empty():
			var samples := {}
			for id in layers:
				samples[id] = layers[id].save()
			data.append(samples)
		return data

	func restore(value: Array) -> void:
		settled = Settled.CHANGING
		super(value)
		for id in layers:
			layers[id].restore(value[4][id] if value.size() > 4 else [0.0, 0.0, 0.0])

	func publish() -> void:
		settled = equilibrium()
		for id in layers:
			var layer := layers[id]
			layer.exposed = exposed
			layer.publish()
			if layer.settled != settled:
				settled = Settled.CHANGING
		var value := Vector4(wet, snow, float(exposed), liquid_only)
		if last == value and last_free == free_water():
			return
		last = value
		last_free = free_water()
		for finish in finishes:
			finish.apply(wet)
		if not materials.is_empty():
			for material in materials:
				material.set_shader_parameter(&"wearer_weather", value)
				material.set_shader_parameter(&"surface_water", last_free)
		else:
			for mesh in meshes:
				if is_instance_valid(mesh):
					mesh.set_instance_shader_parameter(&"receiver_weather", value)
					if capacity > 0.0:
						mesh.set_instance_shader_parameter(&"mobile_water", last_free)


var _host: Node3D
var _pickup_materials := {}
# Includes paused inventory. Only moving participates in ticks, inspection and replay.
var _pickups: Dictionary[int, Mobile] = {}
var exposure := Exposure.new()
var fixed: Dictionary[String, Ground] = {}
var moving: Dictionary[int, Mobile] = {}
var reference := Deposit.new(REFERENCE_DRY)
var _library: MaterialLibrary
var _session: Node
var _water_level := 0.0
var _contacts: Node
var _state: RefCounted
var _writing := false
var _rebuilding: Mobile
var sheen := 0.0
var _previous_sheen := -1.0
# Sleep only after the final dry or fully saturated sample reaches the renderer.
# Recovery uses the actual deposits, including slower-drying fabric layers.
var incremental := OS.get_environment("SLIME_SURFACE_IDLE") != "0"
var _fixed_settled := Settled.CHANGING


func setup(island: Node3D, state: RefCounted) -> void:
	_fixed_settled = Settled.CHANGING
	_state = state
	_water_level = island._environment_settings.water.level
	_contacts = island.get_node_or_null("Ripples")
	_session = island.get_node("/root/WetnessState")
	_session.inspected.connect(_inspect_wetness)
	_library = island._material_library
	var plants := island.get_node_or_null("SurvivalLandscape")
	if plants:
		var boxes: Array[AABB] = island.course.settlement_cover.duplicate()
		var roof := island.get_node("WestTerrace/TunnelRoof")
		for part in roof.find_children("*", "MeshInstance3D", true, false):
			boxes.append(part.global_transform * part.get_aabb())
		set_cover(boxes, island)
	_host = island
	island.set_meta(Survival.SERVICE, self)
	island.get_tree().node_added.connect(_added)
	reference.wet = state.wetness
	for id in _library.responses:
		if id in ["armor_metal", "armor_cloth", "armor_leather", "slime_gel", "slime_rock", "island_wood",
				"animal_coat", "pickup_body"]:
			continue
		var profile: Dictionary = _library.responses[id]
		var sample := Ground.new(profile.drying_rate, state.wetness, profile.snow_retention)
		sample.configure_absorption(profile.absorption)
		sample.responds_to_sheen = id in ["beach_sedge", "beach_frond", "beach_bark"]
		# Only shared fixed plants. Mobile receivers have independent deposits.
		sample.vegetation = id in ["beach_frond", "beach_sedge", "valley_meadow"]
		fixed[id] = sample
	for node in island.get_tree().get_nodes_in_group(Survival.GROUP):
		_added(node)
	if plants:
		plants.set_exposure(exposure)
		var player: Node = island.course.player_state
		player.rebuilding_body.connect(_preserve_body)
		player.form_changed.connect(_body_changed)
		_body_changed(player.form_id, player.body)
		if island.pilgrim_armor:
			_bind_knight(island.get_node("WestTerrace/Hero1"))
		if island.course.colony:
			var colony: Node = island.course.colony
			colony.resident_added.connect(_bind_companion)
			for child in colony.residents:
				_bind_companion(child)
		_bind_course(island)


func set_cover(boxes: Array[AABB], island: Node3D = null) -> void:
	exposure = Exposure.new()
	var extended := island != null and "valley_region" in island and is_instance_valid(island.valley_region)
	for box in boxes:
		exposure.add_cover(box, extended)
	if extended:
		for box: AABB in island.valley_region.weather_cover:
			exposure.add_remote_cover(box)
	exposure.build()
	for id in _library.responses:
		exposure.bind(_library.get_material(id))
	for sample in fixed.values():
		for variant in sample.variants.values():
			exposure.bind(variant)


func _added(node: Node) -> void:
	if node.has_meta(Survival.GROUP) and _host.is_ancestor_of(node):
		bind_survival(node)


func bind_survival(node: Node3D) -> void:
	var id: String = node.get_meta(Survival.GROUP)
	if not _library.has_material(id):
		return
	if id == "armor_cloth":
		_bind_resident(node)
	elif id == "animal_coat":
		var coat := _register_profile(node, node.get_meta(&"coat_height"), id)
		coat.slides_off = true
		var material := _library.get_material(id).duplicate() as ShaderMaterial
		coat.materials.append(material)
		for part in node.find_children("*", "MeshInstance3D", true, false):
			part.material_override = material
			coat.meshes.append(part)
		coat.publish()
	elif id == "pickup_body":
		var visual := node as MeshInstance3D
		if not visual:
			visual = node.get_child(1) as MeshInstance3D
		var source := visual.mesh.surface_get_material(0)
		if not _pickup_materials.has(source):
			var skin: ShaderMaterial
			if source is StandardMaterial3D:
				skin = ShaderMaterial.new()
				skin.shader = SimplePickup
				skin.set_shader_parameter("pigment", source.albedo_color)
				skin.set_shader_parameter("use_vertex_tint", source.vertex_color_use_as_albedo)
				skin.set_shader_parameter("glint_enabled", false)
			else:
				skin = source.duplicate()
				skin.shader = preload("res://scripts/slime_forms/pickup_light.gd").mobile_harvest
			_library.apply_response(skin, id)
			_pickup_materials[source] = skin
		# Keep the override slot free for the near glint and refraction passes.
		visual.set_surface_override_material(0, _pickup_materials[source])
		var key := node.get_instance_id()
		if _pickups.has(key):
			return
		var item := _register_profile(node, 0.0, id)
		item.pickup_mesh = visual
		item.meshes.append(visual)
		_pickups[key] = item
		node.visibility_changed.connect(_pickup_visibility.bind(key))
		if visual.is_inside_tree():
			_pickup_visibility(key)
		else:
			visual.tree_entered.connect(_pickup_visibility.bind(key), CONNECT_ONE_SHOT)
	elif id == "harvest":
		node.material_override = _library.get_material(id)
	elif node.has_meta(Survival.BATCH):
		if node is MeshInstance3D or node is MultiMeshInstance3D:
			_bind_variant(node, fixed[id], id)
		else:
			# One pass on region construction. Never register a tick per branch or joint.
			for part in node.find_children("*", "GeometryInstance3D", true, false):
				_bind_variant(part, fixed[id], id)
	else:
		node.material_override = _library.get_material(id)
		node.set_instance_shader_parameter(&"weather_tint", node.get_meta(&"finish_tint"))


func _bind_variant(part: GeometryInstance3D, sample: Ground, id: String) -> void:
	var source: Material
	if part is MeshInstance3D and part.mesh and part.mesh.get_surface_count() == 1:
		source = part.get_active_material(0)
	elif part is MultiMeshInstance3D and part.multimesh:
		var mesh: Mesh = part.multimesh.mesh
		if not mesh or mesh.get_surface_count() != 1:
			return
		source = part.material_override if part.material_override else mesh.surface_get_material(0)
	else:
		return
	var key: Array
	if source is StandardMaterial3D and _opaque(source):
		if source.albedo_texture or source.normal_enabled:
			return
		key = [source.albedo_color, source.roughness, source.metallic, source.cull_mode, source.vertex_color_use_as_albedo,
				source.vertex_color_is_srgb, source.backlight_enabled, source.backlight]
	elif source is ShaderMaterial and source.shader == preload("res://assets/models/biomes/forest/leaves.gdshader"):
		key = [source.shader]
	else:
		return
	if not sample.variants.has(key):
		var surface := ShaderMaterial.new()
		if source is StandardMaterial3D:
			surface.shader = preload("res://assets/shaders/environment/biome_leaf.gdshader") \
					if source.cull_mode == BaseMaterial3D.CULL_DISABLED else preload("res://assets/shaders/environment/biome_solid.gdshader")
			surface.set_shader_parameter("base_tint", source.albedo_color)
			surface.set_shader_parameter("roughness_dry", source.roughness)
			surface.set_shader_parameter("metal", source.metallic)
			surface.set_shader_parameter("use_vertex_tint", source.vertex_color_use_as_albedo)
			surface.set_shader_parameter("vertex_srgb", source.vertex_color_is_srgb)
			if source.backlight_enabled:
				surface.set_shader_parameter("leaf_backlight", source.backlight)
		else:
			surface.shader = source.shader
		_library.apply_response(surface, id)
		exposure.bind(surface)
		# A regenerated region can arrive after the dry or saturated batch has settled.
		surface.set_shader_parameter("weather_history", sample.last)
		surface.set_shader_parameter("surface_water", sample.last_free)
		sample.variants[key] = surface
	part.material_override = sample.variants[key]


func _pickup_visibility(key: int) -> void:
	var item := _pickups.get(key) as Mobile
	if not item:
		return
	if not item.owner.is_visible_in_tree():
		moving.erase(key)
		item.shelter_map = null
		return
	moving[key] = item
	var location := _location(item)
	item.exposed = location == Location.OPEN
	if location == Location.SUBMERGED and not _state.held:
		item.inspect("cover", 0.0)
	item.publish()


func close() -> void:
	if is_instance_valid(_host):
		_host.remove_meta(Survival.SERVICE)
		if _host.is_inside_tree() and _host.get_tree().node_added.is_connected(_added):
			_host.get_tree().node_added.disconnect(_added)
	for key in _pickups:
		_pickups[key].owner.visibility_changed.disconnect(_pickup_visibility.bind(key))
	_pickups.clear()
	_pickup_materials.clear()
	if is_instance_valid(_session) and _session.inspected.is_connected(_inspect_wetness):
		_session.inspected.disconnect(_inspect_wetness)
	moving.clear()


func register(owner: Node3D, sample_height: float, drying_rate: float) -> Mobile:
	var id := owner.get_instance_id()
	var receiver := Mobile.new(drying_rate)
	receiver.owner = owner
	receiver.uses_center = owner.has_method(&"body_center")
	receiver.uses_water_level = owner.has_method(&"weather_water_level")
	receiver.history_id = id
	receiver.height = sample_height
	receiver.exposed = _location(receiver) == Location.OPEN
	moving[id] = receiver
	owner.tree_exiting.connect(_remove.bind(id), CONNECT_ONE_SHOT)
	return receiver


func _remove(id: int) -> void:
	if _pickups.has(id):
		_pickups[id].owner.visibility_changed.disconnect(_pickup_visibility.bind(id))
		_pickups.erase(id)
	moving.erase(id)


func _preserve_body(previous: Node3D) -> void:
	_rebuilding = moving.get(previous.get_instance_id())


func _register_profile(owner: Node3D, height: float, id: String) -> Mobile:
	var profile: Dictionary = _library.responses[id]
	var receiver := register(owner, height, profile.drying_rate)
	receiver.retention = profile.snow_retention
	receiver.configure_absorption(profile.absorption)
	return receiver


func _body_changed(form: String, body: Node3D) -> void:
	var previous := _rebuilding
	_rebuilding = null
	if form == "fire" or not is_instance_valid(body):
		return
	var rock := form in ["rock", "stone"]
	var id := "slime_rock" if rock else "slime_gel"
	var receiver := _register_profile(body, 0.24, id)
	receiver.slides_off = not rock
	if previous:
		receiver.history_id = previous.history_id
		receiver.restore(previous.save())
	if form == "rock":
		var surface := body.get_node("RockSurface")
		var stone: MeshInstance3D = surface.stone
		for i in stone.mesh.get_surface_count():
			var source := stone.get_active_material(i) as StandardMaterial3D
			if _opaque(source):
				stone.set_surface_override_material(i, _solid(source, id))
		receiver.meshes.append(stone)
	elif form == "stone":
		receiver.meshes.append(body.get_node("StoneArmor/RockPlates"))
	else:
		for mesh in body.find_children("*", "SoftBody3D", true, false):
			receiver.meshes.append(mesh)
		# The cage is hidden in GPU play. Instance uniforms belong to each
		# draw, even though the cage and its visible skin share a material.
		var skin := body.get_node_or_null("GelSkin") as MeshInstance3D
		if skin:
			receiver.meshes.append(skin)
	if form != "rock":
		for mesh in receiver.meshes:
			var material := mesh.get_active_material(0) as ShaderMaterial
			if material:
				_library.apply_response(material, id)
	receiver.publish()


static func _opaque(source: StandardMaterial3D) -> bool:
	return source and not source.emission_enabled and source.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED


func _solid(source: StandardMaterial3D, id: String) -> ShaderMaterial:
	var surface := ShaderMaterial.new()
	var two_sided := source.cull_mode == BaseMaterial3D.CULL_DISABLED
	if id.begins_with("armor_") and not source.albedo_texture and not source.normal_enabled \
			and not source.vertex_color_use_as_albedo:
		surface.shader = preload("res://assets/shaders/environment/hero1_solid_two_sided.gdshader") \
				if two_sided else preload("res://assets/shaders/environment/hero1_solid.gdshader")
	else:
		surface.shader = preload("res://assets/shaders/environment/weather_solid_two_sided.gdshader") \
				if two_sided else _library.get_material(id).shader
		surface.set_shader_parameter("use_vertex_tint", source.vertex_color_use_as_albedo)
	_library.apply_response(surface, id)
	surface.set_shader_parameter("base_tint", source.albedo_color)
	surface.set_shader_parameter("roughness_dry", source.roughness)
	surface.set_shader_parameter("metal", source.metallic)
	if source.albedo_texture:
		surface.set_shader_parameter("base_texture", source.albedo_texture)
	if source.normal_enabled and source.normal_texture:
		surface.set_shader_parameter("normal_texture", source.normal_texture)
		surface.set_shader_parameter("normal_amount", source.normal_scale)
	exposure.bind(surface)
	return surface


func _bind_companion(child: Node3D) -> void:
	var receiver := _register_profile(child, 0.1, "slime_gel")
	var finish := Finish.new(child.shell.material_override, _library.responses.slime_gel)
	finish.material.clearcoat_enabled = true
	child.shell.material_override = finish.material
	receiver.finishes.append(finish)
	receiver.publish()


static func resident_finish(source: StandardMaterial3D) -> String:
	match source.resource_name:
		"Hide", "Welt":
			return "armor_leather"
		"Chestnut":
			return "island_wood"
		"Steel", "Pewter", "Brass":
			return "armor_metal"
		"Madder", "Cowl", "Quilting", "Shadow":
			return "armor_cloth"
	return "armor_metal" if source.metallic >= 0.4 else "armor_cloth"


func _bind_resident(body: Node3D) -> void:
	var receiver := _register_profile(body, 1.22, "armor_cloth")
	var shared := {}
	for piece: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		if not piece.mesh:
			continue
		for i in piece.mesh.get_surface_count():
			var source := piece.get_active_material(i) as StandardMaterial3D
			if not _opaque(source):
				continue
			if not shared.has(source):
				var id := resident_finish(source)
				var profile: Dictionary = _library.responses[id]
				var finish := _solid(source, id)
				shared[source] = finish
				if id == "armor_cloth":
					receiver.materials.append(finish)
				else:
					if not receiver.layers.has(id):
						receiver.layers[id] = Mobile.new(profile.drying_rate, 0.0, profile.snow_retention)
						receiver.layers[id].configure_absorption(profile.absorption)
					receiver.layers[id].materials.append(finish)
			piece.set_surface_override_material(i, shared[source])
	receiver.publish()


func _bind_knight(knight: Node3D) -> void:
	var receiver := _register_profile(knight, 1.44, "armor_metal")
	for id in ["armor_leather", "armor_cloth"]:
		var profile: Dictionary = _library.responses[id]
		receiver.layers[id] = Mobile.new(profile.drying_rate, 0.0, profile.snow_retention)
		receiver.layers[id].configure_absorption(profile.absorption)
	if "presentation" in knight:
		knight.presentation.changed.connect(_knight_visual.bind(receiver))
		knight = knight.presentation.visual
	_knight_visual(knight, receiver)


func _knight_visual(knight: Node3D, receiver: Mobile) -> void:
	# Keep the anchor's exposure and deposits through unload and re-entry.
	receiver.meshes.clear()
	receiver.materials.clear()
	receiver.last = Vector4(-1, -1, -1, -1)
	for layer: Mobile in receiver.layers.values():
		layer.materials.clear()
		layer.last = receiver.last
	if not knight:
		return
	var shared := {}
	for piece: MeshInstance3D in knight.weather_pieces():
		receiver.meshes.append(piece)
		for i in piece.mesh.get_surface_count():
			# Keep the inner visor and the hollow face on their original passes.
			if piece.name == &"Helm_Visor" and i >= 2:
				continue
			var original := piece.get_active_material(i)
			if shared.has(original):
				piece.set_surface_override_material(i, shared[original])
				continue
			var source := original as StandardMaterial3D
			var fabric := original as ShaderMaterial
			var id := "armor_metal"
			var surface: ShaderMaterial
			if _opaque(source):
				if knight.finish_name(source) == "Doublet":
					id = "armor_cloth"
				elif source.metallic < 0.4:
					id = "armor_leather"
				surface = _solid(source, id)
				if id == "armor_metal":
					surface.set_shader_parameter("plate_polish", knight.plate_polish(source))
				piece.set_surface_override_material(i, surface)
			elif fabric and fabric.shader == preload("res://assets/shaders/environment/hero1_inlay.gdshader"):
				surface = fabric
				_library.apply_response(surface, id)
				exposure.bind(surface)
			elif fabric and fabric.shader in [preload("res://scripts/hero1/hero1_assembly_cloth.gdshader"),
					preload("res://scripts/hero1/hero1_cape.gdshader"), preload("res://scripts/hero1/hero1_wool.gdshader")]:
				id = "armor_cloth"
				surface = fabric
				_library.apply_response(surface, id)
			else:
				continue
			if id == "armor_metal" and surface.get_shader_parameter("plate_polish"):
				knight.bind_plate(surface)
			shared[original] = surface
			var layer: Mobile = receiver.layers.get(id, receiver)
			layer.materials.append(surface)
		preload("res://scripts/render/armor_batch.gd").combine(piece, receiver.materials)
	receiver.publish()


func _bind_course(island: Node3D) -> void:
	var course := island.get_node("WestTerrace")
	var box := course.get_node("Box/BoxMesh") as MeshInstance3D
	_bind_wood(box.get_parent(), box, box.position.y + box.get_aabb().end.y)
	var log_body := island.get_node_or_null("Driftwood")
	if log_body:
		_bind_wood(log_body, log_body.get_child(0), log_body.RADIUS)
	for body in course.get_children():
		var wall := body.get_node_or_null("Surface") as MeshInstance3D
		if body is StaticBody3D and wall:
			_bind_fixed(wall, "island_stone")
	var kiln := course.get_node("Kiln") as Node3D
	var heat := kiln.to_global(Vector3(0.0, 0.26, 0.54))
	_library.get_material("kiln_clay").set_shader_parameter("hearth", Vector4(heat.x, heat.y, heat.z, 0.87))
	for piece in kiln.get_children():
		if piece is MeshInstance3D:
			_bind_fixed(piece, "kiln_clay")
	var river := island.get_node_or_null("OceanRegions/River")
	if river:
		_bind_fixed(river.terrain_mesh, "river_bank")


func _bind_wood(owner: Node3D, mesh: MeshInstance3D, height: float) -> void:
	var source := mesh.get_active_material(0) as StandardMaterial3D
	mesh.material_override = _solid(source, "island_wood")
	mesh.material_override.set_shader_parameter("joinery", 1.0)
	var receiver := _register_profile(owner, height, "island_wood")
	receiver.meshes.append(mesh)
	receiver.publish()


func _bind_fixed(mesh: MeshInstance3D, id: String) -> void:
	var source := mesh.get_active_material(0) as StandardMaterial3D
	if not _opaque(source):
		return
	var material := _library.get_material(id)
	if source.vertex_color_use_as_albedo:
		material.set_shader_parameter("use_vertex_tint", true)
	mesh.material_override = material
	mesh.set_instance_shader_parameter("weather_tint", source.albedo_color)


func _inspect_wetness(value: float) -> void:
	if not _writing:
		inspect("wetness", value)
		publish()


func inspect(key: String, value: float) -> void:
	_fixed_settled = Settled.CHANGING
	reference.inspect(key, value)
	_state.set(key, value)
	for sample in fixed.values():
		sample.inspect(key, value)
	for sample in moving.values():
		if sample.exposed:
			sample.inspect(key, value)


func _location(receiver: Mobile) -> Location:
	var point := receiver.position()
	var level := _water_level
	# Waves can move even when the receiver is still. Keep the body's
	# existing water observation independent of the static roof lookup.
	if not receiver.pickup_mesh:
		if receiver.uses_water_level:
			level = receiver.owner.weather_water_level()
		elif _contacts and _contacts.wet and is_instance_valid(_contacts.target) and (
				receiver.owner == _contacts.target or receiver.owner.is_ancestor_of(_contacts.target)):
			level += _contacts.lift
	if point.y <= level:
		return Location.SUBMERGED
	# position() includes pickup socket offsets. set_cover replaces the map.
	if receiver.shelter_map != exposure or receiver.shelter_at != point:
		receiver.shelter_map = exposure
		receiver.shelter_at = point
		receiver.open_sky = exposure.exposed(point)
	return Location.OPEN if receiver.open_sky else Location.COVERED


func sample_exposure() -> Dictionary:
	var result := {}
	for id in moving:
		result[moving[id].history_id] = _location(moving[id])
	return result


## Hold stops accumulation and drying, but the player can still walk under a roof.
func refresh_exposure(recorded := {}) -> void:
	_update_moving(recorded, 0.0, Settled.CHANGING)


func _update_moving(recorded: Dictionary, delta: float, goal: Settled) -> void:
	var replay := not recorded.is_empty()
	var stable := incremental and not replay and goal != Settled.CHANGING
	var contact: bool = is_instance_valid(_contacts) and _contacts.wet
	var receivers: Array = moving.values()
	if stable and Queries.simulation:
		receivers = Queries.simulation.weather_active(receivers, exposure, _water_level, goal, contact)
		stable = false
	for receiver: Mobile in receivers:
		# A settled surface above water can reuse its exact roof sample. Read
		# the live socket even for sleeping bodies. Replay may have changed exposure.
		if stable and receiver.settled == (goal if receiver.exposed else Settled.DRY) \
				and receiver.shelter_map == exposure and receiver.open_sky == receiver.exposed \
				and receiver.shelter_at.y > _water_level:
			if receiver.pickup_mesh:
				if receiver.pickup_mesh.global_position == receiver.shelter_at:
					continue
			elif not contact and not receiver.uses_water_level and not receiver.uses_center \
					and receiver.owner.global_position + Vector3.UP * receiver.height == receiver.shelter_at:
				continue
		var location: Location
		if replay and recorded.has(receiver.history_id):
			location = recorded[receiver.history_id]
		else:
			location = _location(receiver)
		receiver.exposed = location == Location.OPEN
		if location == Location.SUBMERGED and not _state.held and (
				not incremental or receiver.settled == Settled.CHANGING):
			receiver.inspect("cover", 0.0)
		if delta > 0.0:
			var local_goal := goal if receiver.exposed else Settled.DRY
			if not incremental or local_goal == Settled.CHANGING or receiver.settled != local_goal:
				receiver.advance(_state.air, delta)


func advance(delta: float, recorded_exposure := {}) -> void:
	if delta <= 0.0 or _state.held:
		return
	reference.advance(_state.air, delta)
	var target := float(_state.air.rain)
	sheen = move_toward(sheen, target, delta / (SHEEN_SECONDS if target > 0.0 else 6.0))
	_state.wetness = reference.wet
	_state.cover = reference.snow
	# A settled surface can only stay still under matching precipitation.
	var goal := Settled.CHANGING
	if incremental and float(_state.air.snow) == 0.0:
		goal = Settled.SATURATED if target > 0.0 else Settled.DRY
	if goal == Settled.CHANGING or _fixed_settled != goal:
		_fixed_settled = Settled.CHANGING
		for id in fixed:
			fixed[id].advance(_state.air, delta)
	# Even a dry receiver can move under a roof or cross the water line.
	_update_moving(recorded_exposure, delta, goal)


func publish() -> void:
	if _session.get_wetness() != reference.wet:
		_writing = true
		_session.set_wetness(reference.wet)
		_writing = false
	if not incremental or _fixed_settled == Settled.CHANGING or sheen != _previous_sheen:
		_publish_fixed()
	for id in moving:
		var receiver := moving[id]
		if not incremental or receiver.settled == Settled.CHANGING or receiver.last.z != float(receiver.exposed):
			receiver.publish()


func _publish_fixed() -> void:
	var first := true
	var sheen_changed := sheen != _previous_sheen
	for id in fixed:
		var sample := fixed[id]
		if first:
			_fixed_settled = sample.equilibrium()
			first = false
		elif _fixed_settled != Settled.CHANGING and _fixed_settled != sample.equilibrium():
			_fixed_settled = Settled.CHANGING
		var value := Vector3(sample.wet, sample.snow, sample.liquid_only)
		var free := sample.free_water()
		var change_sheen := sheen_changed and sample.responds_to_sheen
		if value == sample.last and free == sample.last_free and not change_sheen:
			continue
		var surface := _library.get_material(id)
		if sample.vegetation:
			var dry := sample.equilibrium() == Settled.DRY and (not sample.responds_to_sheen or sheen == 0.0)
			var shader := _library.vegetation_shader(surface.shader, dry)
			if shader != surface.shader:
				surface.shader = shader
		if free != sample.last_free:
			surface.set_shader_parameter(&"surface_water", free)
			for variant in sample.variants.values():
				variant.set_shader_parameter(&"surface_water", free)
			sample.last_free = free
		if value != sample.last:
			surface.set_shader_parameter(&"weather_history", value)
			for variant in sample.variants.values():
				variant.set_shader_parameter(&"weather_history", value)
			if surface.has_meta(Cards.KEY):
				surface.get_meta(Cards.KEY).uniform(&"weather_history", value)
			sample.last = value
		if change_sheen:
			surface.set_shader_parameter(&"rain_sheen", sheen)
	_previous_sheen = sheen


func snapshot() -> Dictionary:
	# Keep the double precision accumulators across a replay.
	var result := {"reference": reference.save(), "fixed": {}, "moving": {}, "sheen": sheen}
	for id in fixed:
		result.fixed[id] = fixed[id].save()
	for id in moving:
		result.moving[moving[id].history_id] = [moving[id].save(), moving[id].exposed]
	return result


func restore(data: Dictionary) -> void:
	_fixed_settled = Settled.CHANGING
	sheen = data.sheen
	reference.restore(data.reference)
	for id in fixed:
		fixed[id].restore(data.fixed[id])
	for id in moving:
		var values: Array = data.moving.get(moving[id].history_id, [[0.0, 0.0, 0.0], moving[id].exposed])
		moving[id].restore(values[0])
		moving[id].exposed = values[1]
