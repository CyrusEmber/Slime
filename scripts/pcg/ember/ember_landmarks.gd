extends Node3D

const Church = preload("res://scripts/pcg/ember/church.gd")
const Effects = preload("res://scripts/pcg/ember/ember_effects.gd")
const OFFSET := Vector3(0, 36, -12)
const RADIUS := 7.5

var weather_cover: Array[AABB] = []
var sources: Array[Dictionary] = []
var offerings := PackedVector3Array()
var diagnostic := ""
var _batch: Node3D
var _effects: Effects
var _origin: Vector3
var _settlement: Array[AABB] = []


static func describe(capital: Dictionary) -> Dictionary:
	if not capital.get("center") is Vector3 or not capital.center.is_finite() or not capital.get("seed") is int:
		return {}
	var origin: Vector3 = capital.center + Vector3.UP * Church.LIFT
	return {"version": 1, "skyline": Church.skyline(origin), "corona_center": origin + OFFSET,
			"corona_radius": RADIUS, "lots": Church.lots(), "seed": capital.seed}


func preview_center(raw: Vector3) -> Vector3:
	return _origin if _batch and _origin.is_equal_approx(raw + Vector3.UP * Church.LIFT) else raw


func rebuild(profile: Dictionary, sites: Array[Dictionary], library: RefCounted,
		weather: RefCounted, playable: bool) -> bool:
	diagnostic = _validate(profile, sites, library, weather)
	if not diagnostic.is_empty():
		push_warning("EmberLandmarks: " + diagnostic)
		return false
	var kit := Church.new()
	var origin: Vector3 = profile.corona_center - OFFSET
	var next: Array[Dictionary] = [kit.capital(origin, profile.seed)]
	for site in sites:
		next.append(kit.external(site))
	var batch := Node3D.new()
	kit.attach(batch)
	preload("res://scripts/pcg/forest_hlod.gd").attach_town(batch, kit.trees, library, playable)
	Church.bind(batch, library)
	var walls := batch.get_node_or_null("outpost_masonry_chapel_block") as MultiMeshInstance3D
	if walls:
		var stone := walls.material_override.duplicate() as ShaderMaterial
		stone.shader = preload("res://assets/shaders/environment/chapel_stone.gdshader")
		stone.set_shader_parameter("limestone", preload("res://assets/textures/chapel_stone.res"))
		walls.material_override = stone
	for point in kit.hearths:
		var lamp := OmniLight3D.new()
		lamp.position = point + Vector3.UP * 0.43
		lamp.light_color = Church.EMBER
		lamp.light_energy = 2.8
		lamp.omni_range = 6.5
		lamp.distance_fade_enabled = true
		lamp.distance_fade_begin = 16.0
		lamp.distance_fade_length = 8.0
		batch.add_child(lamp)
	if playable:
		var body := StaticBody3D.new()
		body.collision_layer = PhysicsLayers.SOLID_WORLD
		batch.add_child(body)
		for faces in kit.solid_chunks():
			var shape := ConcavePolygonShape3D.new()
			shape.backface_collision = true
			shape.set_faces(faces)
			var collider := CollisionShape3D.new()
			collider.shape = shape
			body.add_child(collider)
	var effects := Effects.new()
	batch.add_child(effects)
	effects.build(profile, next)
	if _batch:
		_batch.free()
	_remove_cover()
	_origin = origin
	_batch = batch
	_effects = effects
	weather_cover = kit.weather_cover
	var host := get_parent()
	if playable and host and "course" in host and host.course:
		_settlement = host.course.settlement_cover
		_settlement.append_array(weather_cover)
	sources = next
	offerings.clear()
	for site in sites:
		if site.kind == "chapel":
			offerings.append(site.frame * Church.OFFERING)
	add_child(batch)
	return true


func _remove_cover() -> void:
	for box in weather_cover:
		_settlement.erase(box)
	_settlement = []


func _exit_tree() -> void:
	_remove_cover()


func play_resonance(body: Node3D) -> void:
	if _effects:
		_effects.pulse(body)


func solar_effects() -> Effects:
	return _effects


static func _validate(profile: Dictionary, sites: Array[Dictionary], library: RefCounted,
		weather: RefCounted) -> String:
	if not profile.get("version") is int or profile.version != 1:
		return "expected profile version 1"
	if not profile.get("corona_center") is Vector3 or not profile.corona_center.is_finite() \
			or not profile.get("seed") is int or not profile.get("corona_radius") is float \
			or profile.corona_radius != RADIUS or not profile.get("lots") is Dictionary \
			or profile.lots != Church.lots() or not profile.get("skyline") is PackedVector3Array:
		return "invalid v1 descriptor, call describe again"
	var targets := Church.skyline(profile.corona_center - OFFSET)
	if profile.skyline.size() != targets.size():
		return "invalid skyline length"
	for i in targets.size():
		if not targets[i].is_equal_approx(profile.skyline[i]):
			return "skyline mismatch at %d" % i
	if not weather or not library or not library.has_method("has_material") \
			or not library.has_material(Church.MASONRY) or not library.has_material(Church.TIMBER):
		return "expected kingdom weather and masonry/wood library"
	var ids := {}
	for site in sites:
		if not site.get("id") is int or not site.get("seed") is int:
			return "site needs integer id and seed"
		if ids.has(site.id):
			return "duplicate site id %d" % site.id
		ids[site.id] = true
		if not site.get("kind") is String or not profile.lots.has(site.kind):
			return "site %d needs chapel or cathedral" % site.id
		if not site.get("frame") is Transform3D or not site.frame.is_finite():
			return "site %d needs finite frame" % site.id
		var basis: Basis = site.frame.basis
		if not basis.y.is_equal_approx(Vector3.UP) or not basis.is_equal_approx(basis.orthonormalized()) \
				or not is_equal_approx(basis.determinant(), 1.0):
			return "site %d needs unscaled yaw" % site.id
	return ""
