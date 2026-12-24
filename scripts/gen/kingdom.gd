extends Node3D

## The world and compact previews share one city. Lifting
## the section into view keeps the island terrain and ocean out of the chambers.
const Surface = preload("res://scripts/gen/kingdom_surface.gd")
const Depths = preload("res://scripts/gen/kingdom_depths.gd")
const WeatherState = preload("res://scripts/environment/weather_state.gd")
const RayShadows = preload("res://scripts/render/kingdom_ray_shadows.gd")
const MODEL_SCALE := 0.35
const VAULT_SCALE := 0.56

var weather_cover: Array[AABB] = []
var _ground := Node3D.new()
var _depths: Node3D
var _seed: int
var _motion: Surface.Motion
var _weather: WeatherState
var _forge: Transform3D
var _lamps: Array[OmniLight3D] = []
var _dusk := -1.0
var ray_shadows: RayShadows
var paving: Array[Transform3D] = []
var paving_batch: MultiMeshInstance3D
var encounters: Node3D


func preview(center: Vector3, seed_value: int, library: RefCounted, weather: WeatherState,
		full_size := false, playable := false) -> void:
	_weather = weather
	_seed = seed_value
	# RegionPOI receives raw plan coordinates. Play already supplies the lift.
	if full_size and not playable and get_parent() and get_parent().get_parent():
		var landmarks := get_node_or_null("../../EmberLandmarks")
		if landmarks and landmarks.has_method("preview_center"):
			center = landmarks.preview_center(center)
	position = center
	scale = Vector3.ONE if full_size else Vector3.ONE * MODEL_SCALE
	_ground.name = "Surface"
	add_child(_ground)
	var kit := Surface.new()
	if full_size and playable:
		var end_z := center.z + Surface.BRIDGE_START + Surface.BRIDGE_RUN
		kit.bridge_drop = center.y - get_parent().height_at(center.x, end_z) + 0.06
	kit.build(seed_value, full_size and playable)
	if playable:
		_build_solids(_ground, kit.solid_chunks())
		if not kit.ramps.is_empty():
			var ramps := _build_solids(_ground, flight_chunks(kit.ramps))
			ramps.name = "Walkways"
			ramps.add_to_group("grip_ramps")
		if not kit.stairs.is_empty():
			var stairs := _build_solids(_ground, flight_chunks(kit.stairs))
			stairs.name = "Stairs"
			stairs.add_to_group("stair_flights")
	_forge = kit.forge
	kit.attach(_ground)
	for point in kit.lanterns:
		_add_light(point, false)
	for point in kit.hearths:
		_add_light(point, true)
	_update_lamps()
	Surface.bind(_ground, library)
	_motion = kit.motion
	_motion.bind(_ground)
	if full_size and playable:
		ray_shadows = RayShadows.new()
		paving = kit.paving
		paving_batch = _ground.get_node("outpost_masonry_paving")
		paving_batch.layers |= RayShadows.PAVING
	for cover in kit.weather_cover:
		weather_cover.append(global_transform * cover)


func open_depths(resources: Node3D, kiln_settings: Dictionary) -> void:
	_depths = Node3D.new()
	_depths.name = "Depths"
	add_child(_depths)
	_depths.rotation.y = PI
	_depths.scale.y = VAULT_SCALE
	_depths.position.y = Surface.LANDING_Y - Depths.FLOOR_Y * VAULT_SCALE
	var kit := Depths.new()
	kit.build(_seed, true)
	kit.furnish(_depths)
	kit._light(self, Vector3(Surface.ABBEY.x, Surface.TERRACE + 2.6, Surface.ABBEY.y - 1.6),
			Surface.EMBER, 2.25, 6.2)
	for t in [0.25, 0.5, 0.75]:
		var at := Vector3(Surface.CRYPT_X, lerpf(Surface.TERRACE, Surface.CRYPT_FOOT, t),
				lerpf(Surface.CRYPT_START, Surface.CRYPT_END, t))
		kit._light(self, at + Vector3.UP * 1.16, Surface.EMBER, 1.4, 3.6)
	_build_solids(_depths, kit.solid_chunks())
	weather_cover.append(global_transform * AABB(Vector3(-21, -0.24, -18.6), Vector3(42, 0.2, 36)))
	for i in 5:
		var p := Vector3(0, Surface.STREET, Surface.THRESHOLD).lerp(
				Vector3(0, Surface.LANDING_Y, Surface.LANDING), i / 4.0)
		kit._light(self, p + Vector3(0, 1.27, 0), Surface.EMBER, 1.75, 3.8)
	for site in kit.pickups:
		resources.add_item(site.kind, _depths.to_global(site.at))
	encounters = preload("res://scripts/gen/depths_encounters.gd").new()
	encounters.name = "Encounters"
	add_child(encounters)
	encounters.setup(kit.encounters, _depths, resources, get_parent().course.config.route.wall.ram_speed_mps)
	var kiln := preload("res://scripts/gen/slime_kiln.gd").new()
	kiln.name = "Smithy"
	kiln.transform = _forge
	kiln.setup(kiln_settings, resources, true)
	add_child(kiln)


func abbey_hint(at: Vector3) -> String:
	var offset := (Vector2(at.x, at.z) - Surface.ABBEY).abs()
	if at.y > Surface.TERRACE and offset.x < 2.7 and offset.y < 6.0:
		return "Abbey   ·   Turn right beside the altar for the sanctuary"
	if absf(at.x - Surface.CRYPT_X) < Surface.CRYPT_WIDTH / 2 and at.z > Surface.CRYPT_START \
			and at.z < Surface.CRYPT_END and at.y < Surface.TERRACE:
		return "Sanctuary   ·   Follow the slope down to the crystal"
	return ""


static func flight_chunks(faces: PackedVector3Array) -> Array[PackedVector3Array]:
	# Each authored flight is a pair of triangles sharing a diagonal.
	var chunks: Array[PackedVector3Array] = []
	for i in range(0, faces.size(), 6):
		chunks.append(faces.slice(i, i + 6))
	return chunks


func _build_solids(layer: Node3D, chunks: Array[PackedVector3Array]) -> StaticBody3D:
	# Bake the vault scale into the faces, leaving the physics body unscaled.
	var body := StaticBody3D.new()
	body.name = layer.name + "Collision"
	add_child(body)
	for faces in chunks:
		var shape := ConcavePolygonShape3D.new()
		shape.backface_collision = true
		shape.set_faces(layer.transform * faces)
		var collider := CollisionShape3D.new()
		collider.shape = shape
		body.add_child(collider)
	return body


func _add_light(point: Vector3, hearth: bool) -> void:
	var lamp := OmniLight3D.new()
	lamp.position = point
	lamp.light_color = Surface.EMBER
	# Godot light ranges are in world metres even in the miniature tour.
	lamp.omni_range = (3.8 if hearth else 2.4) * scale.x
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = 14.0 * scale.x
	lamp.distance_fade_shadow = 4.0 * scale.x
	lamp.distance_fade_length = 8.0 * scale.x
	lamp.shadow_opacity = 0.78
	lamp.shadow_bias = 0.06
	lamp.shadow_normal_bias = 0.65
	lamp.add_to_group(&"kingdom_shadow_candidates")
	lamp.light_specular = 0.42
	lamp.light_volumetric_fog_energy = 0.18
	lamp.light_energy = 1.65 * scale.x * scale.x
	_ground.add_child(lamp)
	if not hearth:
		_lamps.append(lamp)


func _update_lamps() -> void:
	var env := get_world_3d().environment
	var dusk := 0.0
	if env and env.sky:
		dusk = env.sky.get_meta(&"island_dusk", 0.0)
	if is_equal_approx(_dusk, dusk):
		return
	_dusk = dusk
	for lamp in _lamps:
		lamp.light_energy = 0.68 * dusk * scale.x * scale.x
		lamp.visible = dusk > 0.0


func _process(delta: float) -> void:
	if _motion and _ground.is_visible_in_tree():
		_update_lamps()
		if ray_shadows:
			var env := get_world_3d().environment
			var enabled := env != null and env.sky != null and bool(env.sky.get_meta(&"kingdom_rt", false))
			if enabled:
				ray_shadows.begin(_ground, _motion)
			ray_shadows.update(enabled)
		_motion.advance(delta, _weather.air.wind_speed)


func _exit_tree() -> void:
	if ray_shadows:
		ray_shadows.finish()


func cutaway(enabled: bool) -> void:
	set_process(not enabled)
	if enabled and not _depths:
		_depths = Node3D.new()
		_depths.name = "Depths"
		add_child(_depths)
		var kit := Depths.new()
		kit.build(_seed)
		kit.furnish(_depths)
	_ground.visible = not enabled
	if _depths:
		_depths.visible = enabled
