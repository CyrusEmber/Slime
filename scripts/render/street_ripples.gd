extends RefCounted

## Gameplay contacts use simulation time, independently of the weather clock.
const SLOTS := [&"street_wave_a", &"street_wave_b", &"street_wave_c"]
const LIFETIME := 0.82

var _waves := [Vector4.ZERO, Vector4.ZERO, Vector4.ZERO]
var _index := 0
var _owner_id := 0
var _last := Vector2.ZERO
var _airborne := 0.0
var _blocks: MultiMeshInstance3D
var _city: Node3D
var _player: Node


func setup(city: Node3D, player: Node) -> void:
	_city = city
	_player = player
	_blocks = city.paving_batch
	_blocks.set_instance_shader_parameter(&"street_paving", 1.0)


func advance(delta: float) -> void:
	if not is_instance_valid(_blocks) or not is_instance_valid(_player):
		return
	var body: Node3D = _player.body
	if not is_instance_valid(body):
		_clear()
		return
	var wet = _blocks.material_override.get_shader_parameter("weather_history")
	if not _blocks.is_visible_in_tree() or not wet is Vector3 or wet.x <= 0.35:
		_clear()
		return
	var center: Vector3 = body.body_center()
	var point := Vector2(center.x, center.z)
	if body.get_instance_id() != _owner_id:
		_clear()
		_owner_id = body.get_instance_id()
		_last = point
	for i in SLOTS.size():
		var wave: Vector4 = _waves[i]
		if wave.w > 0.0:
			wave.z += delta
			_set_wave(i, wave if wave.z < LIFETIME else Vector4.ZERO)
	if not body.body_is_grounded():
		_airborne += delta
		return
	var landed := _airborne >= 0.10
	_airborne = 0.0
	var travel := point.distance_to(_last)
	if not landed and travel < 0.19:
		return
	_last = point
	var foot := center - Vector3.UP * float(body.body_extent(Vector3.DOWN))
	var local := _city.to_local(foot)
	if absf(local.x) > 20.0 or local.z < -3.0 or local.z > 11.0 or absf(local.y - 0.1) > 0.24:
		return
	# Only examine the recipe on an actual step or landing. Accept narrow slab joints.
	for pose: Transform3D in _city.paving:
		if absf(pose.origin.z - local.z) > 0.6 or absf(pose.origin.x - local.x) > 0.6:
			continue
		var hit := pose.affine_inverse() * local
		if absf(hit.x) <= 0.58 and absf(hit.z) <= 0.60:
			_set_wave(_index, Vector4(point.x, point.y, 0.0, 0.24 if landed else 0.13))
			_index = (_index + 1) % SLOTS.size()
			return


func _set_wave(index: int, wave: Vector4) -> void:
	_waves[index] = wave
	_blocks.set_instance_shader_parameter(SLOTS[index], wave)


func _clear() -> void:
	if _owner_id == 0:
		return
	for i in SLOTS.size():
		_set_wave(i, Vector4.ZERO)
	_owner_id = 0
	_airborne = 0.0
