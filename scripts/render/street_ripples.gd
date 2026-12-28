extends RefCounted

const Impacts := preload("res://scripts/environment/surface_impacts.gd")
const Action := Impacts.Action
const Tracks := preload("res://scripts/render/snow_tracks.gd")

var impacts := Impacts.new()
var snow := Tracks.new()
var _weather: Node
var _player: Node
var _materials: Array[ShaderMaterial] = []
var _owner_id := 0
var _last := Vector3.ZERO
var _last_support := Vector3.ZERO
var _airborne := 0.0
var _fall := 0.0
var _pounced := false
var _launching := false
var _supported := false
var _published := false
var enabled := false
var steps := 0
var landings := 0


func setup(island: Node) -> void:
	_weather = island.weather
	snow.water_level = island._environment_settings.water.level
	impacts.contact.connect(snow.record)
	_player = island.course.player_state
	var city: Node3D = island.course.colony.kingdom
	if city and not city.paving.is_empty():
		for batch in [city.paving_batch] + city.paving_cuts:
			batch.set_instance_shader_parameter(&"street_paving", 1.0)
			if batch.material_override not in _materials:
				_materials.append(batch.material_override)
	for id in ["islet_sand", "valley_ground"]:
		if island._material_library.has_material(id):
			_materials.append(island._material_library.get_material(id))


func _wet() -> bool:
	for material in _materials:
		var wet = material.get_shader_parameter(&"weather_history")
		if wet is Vector3 and wet.x > 0.30:
			return true
	return false


func _on_pounce() -> void:
	_pounced = true


func advance(delta: float) -> void:
	var covered := snow.sample_materials(_materials)
	if covered and _weather:
		snow.exposure = _weather.surfaces.exposure
	var new_snow := covered and not snow.enabled
	snow.advance(delta, covered, _weather.state.air.snow if covered and _weather else 0.0)
	impacts.liquid = _wet()
	enabled = is_instance_valid(_player) and (covered or impacts.liquid)
	if not enabled:
		if _owner_id or impacts.active:
			impacts.clear()
		_owner_id = 0
		_supported = false
		_airborne = 0.0
		_fall = 0.0
		_pounced = false
		return
	impacts.advance(delta)
	var body: Node3D = _player.body
	if not is_instance_valid(body) or not body.is_visible_in_tree():
		_owner_id = 0
		impacts.clear_player()
		return
	var foot: Vector4 = _player.surface_contact()
	var at := Vector3(foot.x, foot.y, foot.z)
	if snow.enabled and (new_snow or body.get_instance_id() != _owner_id) and body.body_is_grounded():
		snow.record(at, Vector3.ZERO, foot.w, Action.STEP, true, Impacts.Shape.SLIME)
	if body.get_instance_id() != _owner_id:
		_owner_id = body.get_instance_id()
		impacts.clear_player()
		var soft := body.get_node_or_null("Slime")
		if soft and soft.has_signal(&"pounced") and not soft.is_connected(&"pounced", _on_pounce):
			soft.connect(&"pounced", _on_pounce)
		_launching = false
		_supported = body.body_is_grounded()
		_last_support = at
		_last = at
		_airborne = 0.0
		_fall = 0.0
		_pounced = false
		return
	sample_player(delta, at, body.body_velocity(), foot.w, body.body_is_grounded(), _pounced)
	_pounced = false


func sample_player(delta: float, at: Vector3, velocity: Vector3, radius: float,
		grounded: bool, pounced: bool) -> void:
	var travel := Vector2(at.x - _last.x, at.z - _last.z).length()
	if pounced:
		_launching = true
		impacts.emit(_last_support, velocity, radius, Action.POUNCE, true)
		_last = at
	if not grounded:
		if _supported and not _launching and velocity.y > 0.8:
			impacts.emit(_last_support, velocity, radius, Action.LAUNCH, true)
		_airborne += delta
		_fall = maxf(_fall, -velocity.y)
		_supported = false
		return
	var landed := _airborne >= 0.10
	if _airborne > 0.0 or velocity.y <= 0.0:
		_launching = false
	_airborne = 0.0
	_supported = true
	_last_support = at
	if landed:
		velocity.y = -_fall
		impacts.emit(at, velocity, radius, Action.LAND, true)
		landings += 1
		_last = at
	elif not pounced and travel >= 0.19:
		impacts.emit(at, velocity, radius, Action.SLIDE, true)
		steps += 1
		_last = at
	_fall = 0.0


func publish(host: Node = null, eye := Vector3.ZERO) -> void:
	if host:
		snow.publish(host, eye, _materials)
	var show := impacts.liquid and impacts.active > 0
	if not show and not _published:
		return
	for material in _materials:
		if show:
			material.set_shader_parameter(&"puddle_sources", impacts.waves)
			material.set_shader_parameter(&"puddle_motion", impacts.motion)
		if show != _published:
			material.set_shader_parameter(&"puddle_active", show)
	_published = show
