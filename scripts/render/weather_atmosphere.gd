extends Node3D

## Spatial effects share the island clock. Camera motion only changes projection.
const Air := preload("res://scripts/environment/optical_layers.gd")
const Sounds := preload("res://data/GameAudio.tres")
const Contacts := preload("res://scripts/environment/crest_contacts.gd")
const SAMPLE_RATE := 16000
const MIRROR_LAYER := 2

var mist := MultiMeshInstance3D.new()
var bolt := MeshInstance3D.new()
var _water: MeshInstance3D
var _state: RefCounted
var _mist := ShaderMaterial.new()
var _arc := ShaderMaterial.new()
var _sound: AudioStreamWAV
var _voices: Array[AudioStreamPlayer3D] = []
var _last_strike := -INF
var _last_point := Vector3.INF
var _paused := false


func setup(island: Node3D, state: RefCounted, exposure: RefCounted) -> void:
	_state = state
	_water = island.get_node("Water")
	process_priority = 151
	process_physics_priority = 180
	set_physics_process(false)
	_mist.shader = preload("res://assets/shaders/environment/weather_mist.gdshader")
	_arc.shader = preload("res://assets/shaders/environment/weather_bolt.gdshader")
	_mist.set_shader_parameter("water_level", island._environment_settings.water.level)
	mist.name = "LowMist"
	set_exposure(island, exposure)
	mist.material_override = _mist
	bolt.name = "Lightning"
	bolt.material_override = _arc
	bolt.extra_cull_margin = 2.0
	for part in [mist, bolt]:
		part.visible = false
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(part)
		Air.register_air(part, true)
		part.layers |= MIRROR_LAYER
	if island.playable:
		_sound = thunder_sample()
		if not Sounds.thunder:
			Sounds.set(&"thunder", _sound)
		state.thunder.connect(_thunder)
	set_process(false)


func set_exposure(island: Node3D, exposure: RefCounted) -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 19073
	var level: float = island._environment_settings.water.level
	var data := MultiMesh.new()
	data.transform_format = MultiMesh.TRANSFORM_3D
	data.use_custom_data = true
	data.mesh = QuadMesh.new()
	var points := PackedVector3Array()
	for row in range(-7, 8):
		for col in range(-7, 8):
			var xz: Vector2 = island.ORIGIN + Vector2(col, row) * 3.0
			xz += Vector2(random.randf_range(-1.0, 1.0), random.randf_range(-1.0, 1.0))
			var y := maxf(level, island.height_at(xz.x, xz.y))
			var point := Vector3(xz.x, y + random.randf_range(0.23, 0.54), xz.y)
			if exposure.exposed(point):
				points.append(point)
	data.instance_count = points.size()
	for i in points.size():
		data.set_instance_transform(i, Transform3D(Basis.IDENTITY, points[i]))
		data.set_instance_custom_data(i, Color(random.randf_range(4.3, 7.1),
				random.randf_range(0.95, 1.68), random.randf_range(0.64, 1.0)))
	data.custom_aabb = AABB(Vector3(-35, -2, -35), Vector3(70, 12, 70))
	mist.multimesh = data


func publish() -> void:
	var pulse: float = _state.flash_strength()
	mist.visible = _state.air.fog > 0.0
	if mist.visible:
		_mist.set_shader_parameter("density", _state.air.fog)
		_mist.set_shader_parameter("pulse", pulse)
	bolt.visible = pulse > 0.001
	if bolt.visible:
		if _last_strike != _state.flash_time or _last_point != _state.flash_point:
			_last_strike = _state.flash_time
			_last_point = _state.flash_point
			bolt.global_position = _last_point
			bolt.mesh = _channel(_last_point, _last_strike)
		_arc.set_shader_parameter("pulse", pulse)
		_arc.set_shader_parameter("reduced_flash", _state.reduced_flash)
	if _paused != _state.held:
		_paused = _state.held
		for voice in _voices:
			voice.stream_paused = _paused
		set_physics_process(_paused and not _voices.is_empty())
	set_process(mist.visible or bolt.visible)


func _physics_process(_delta: float) -> void:
	# AudioStreamPlayer3D queues play for its first physics update. A hold
	# can arrive after play() but before the playback object exists.
	for voice in _voices:
		if not voice.stream_paused:
			voice.stream_paused = true


func _process(_delta: float) -> void:
	var active := []
	if mist.visible:
		active.append(_mist)
	if bolt.visible:
		active.append(_arc)
	var waves := Contacts.bind_view(_water.material_override, active)
	_mist.set_shader_parameter("has_waves", waves)


static func _channel(point: Vector3, at: float) -> ImmediateMesh:
	var random := RandomNumberGenerator.new()
	random.seed = hash([point, at])
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var path := PackedVector3Array()
	var end := Vector3(0.0, -point.y, 0.0)
	var start := Vector3(random.randf_range(-4.0, 4.0), 26.0, random.randf_range(-2.0, 2.0))
	for i in 39:
		var t := i / 38.0
		var p := start.lerp(end, t)
		var zigzag := sqrt(maxf(0, sin(t * PI)))
		p.x += (sin(t * 14.0) * 1.42 + random.randfn(0, 0.36)) * zigzag
		p.z += (sin(t * 20.0) + random.randfn(0, 0.33)) * zigzag
		path.append(p)
	_strip(mesh, path, 1.0, 1.0)
	for index in [8, 14, 18, 23, 29, 33]:
		var branch := PackedVector3Array([path[index]])
		var sign_x := -1.0 if index in [8, 18, 29] else 1.0
		for step in 8:
			branch.append(branch[-1] + Vector3(sign_x * random.randf_range(-0.16, 0.94),
					-random.randf_range(0.18, 0.66), random.randf_range(-0.58, 0.58)))
		_strip(mesh, branch, 0.55, 0.82)
	mesh.surface_end()
	return mesh


static func _strip(mesh: ImmediateMesh, path: PackedVector3Array, width: float, strength: float) -> void:
	for i in range(1, path.size()):
		for corner in [0, 1, 2, 2, 1, 3]:
			var j: int = i - 1 + (corner >> 1)
			var tangent := path[mini(j + 1, path.size() - 1)] - path[maxi(0, j - 1)]
			var t := float(j) / (path.size() - 1)
			var taper := 1.0 - t * (0.82 if width < 1.0 else 0.36)
			mesh.surface_set_color(Color(width * taper, strength * taper, 1.0))
			mesh.surface_set_normal(tangent.normalized())
			mesh.surface_set_uv(Vector2(corner & 1, t))
			mesh.surface_add_vertex(path[j])


static func thunder_sample() -> AudioStreamWAV:
	# A short crack followed by diffuse low-frequency rolls. Use a private
	# generator so a sound can never perturb weather or gameplay randomness.
	var random := RandomNumberGenerator.new()
	random.seed = 44701
	var pcm := PackedByteArray()
	var count := int(2.6 * SAMPLE_RATE)
	pcm.resize(count * 2)
	var low := 0.0
	var mid := 0.0
	for i in count:
		var t := float(i) / SAMPLE_RATE
		var noise := random.randf_range(-1.0, 1.0)
		low += (noise - low) * 0.033
		mid += (noise - mid) * 0.18
		var rumble := low * 3.62 * exp(-1.36 * t) * (0.77 + 0.23 * sin(t * 15.2))
		var crack := mid * (exp(-8.0 * t) + 0.36 * exp(-19.0 * absf(t - 0.20)))
		var fade := smoothstep(0.0, 0.008, t) * (1.0 - smoothstep(2.1, 2.6, t))
		pcm.encode_s16(i * 2, int(tanh(rumble + crack) * fade * 26700.0))
	var sample := AudioStreamWAV.new()
	sample.format = AudioStreamWAV.FORMAT_16_BITS
	sample.mix_rate = SAMPLE_RATE
	sample.data = pcm
	return sample


func _thunder(point: Vector3) -> void:
	var voice := AudioStreamPlayer3D.new()
	Sounds.bind_voice(voice, "thunder")
	voice.unit_size = 68.0
	voice.max_db = -3.0
	voice.pitch_scale *= 0.83 + 0.20 * absf(sin(point.x + point.z))
	add_child(voice)
	_voices.append(voice)
	voice.global_position = point
	voice.finished.connect(_release.bind(voice), CONNECT_ONE_SHOT)
	voice.play()


func _release(voice: AudioStreamPlayer3D) -> void:
	_voices.erase(voice)
	voice.queue_free()


func reset_playback() -> void:
	set_physics_process(false)
	for voice in _voices:
		voice.stop()
		voice.queue_free()
	_voices.clear()
