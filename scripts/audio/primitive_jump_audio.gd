extends RefCounted

## Each pair holds short releases and longer impacts, with three independent takes.
const Sounds := preload("res://data/GameAudio.tres")
const BANKS := {
	&"grass": [preload("res://assets/audio/primitive/grass_lift.res"), preload("res://assets/audio/primitive/grass_land.res")],
	&"dirt": [preload("res://assets/audio/primitive/dirt_lift.res"), preload("res://assets/audio/primitive/dirt_land.res")],
	&"sand": [preload("res://assets/audio/primitive/sand_lift.res"), preload("res://assets/audio/primitive/sand_land.res")],
	&"rock": [preload("res://assets/audio/primitive/rock_lift.res"), preload("res://assets/audio/primitive/rock_land.res")],
	&"wood": [preload("res://assets/audio/primitive/wood_lift.res"), preload("res://assets/audio/primitive/wood_land.res")],
	&"metal": [preload("res://assets/audio/primitive/metal_lift.res"), preload("res://assets/audio/primitive/metal_land.res")],
	&"water": [preload("res://assets/audio/primitive/water_lift.res"), preload("res://assets/audio/primitive/water_land.res")],
	&"soft": [preload("res://assets/audio/primitive/soft_lift.res"), preload("res://assets/audio/primitive/soft_land.res")],
	&"gel": [preload("res://assets/audio/primitive/gel_lift.res"), preload("res://assets/audio/primitive/gel_land.res")],
	&"ice": [preload("res://assets/audio/primitive/ice_lift.res"), preload("res://assets/audio/primitive/ice_land.res")],
}


var _last_land := -1
var _last_weight := 0.0
var _last_material := &""


func play(body: AudioStreamPlayer3D, lift: bool, at: Vector3, surface: Dictionary,
		weight: float, host: Node3D) -> void:
	if surface.is_empty():
		return
	var material: StringName = surface.material
	if lift:
		_last_land = -1
		body.volume_db = Sounds.db("jump") - 2.0
	else:
		# An unpowered, weaker bounce on the same surface just ripples the gel.
		var now := Engine.get_physics_frames()
		var echo := _last_land >= 0 and now - _last_land <= Engine.physics_ticks_per_second * 0.5 \
				and material == _last_material and weight < _last_weight
		body.volume_db -= 16.0 if echo else 2.0
		if echo:
			return
		_last_land = now
		_last_material = material
		_last_weight = weight
	var depth: float = surface.water_depth
	# CourseAudio owns entry splashes. Keep the bed audible in the shallows.
	var cover := smoothstep(0.0, 0.22, depth)
	if material != &"water" and cover > 0.0:
		_layer(host, &"water", lift, at, weight, cover * 0.64)
	_layer(host, material if BANKS.has(material) else &"rock", lift, at, weight, 1.0 - cover * 0.78)


static func _layer(host: Node3D, material: StringName, lift: bool, at: Vector3,
		weight: float, gain: float) -> void:
	var cue := "jump" if lift else "squish"
	var voice := AudioStreamPlayer3D.new()
	voice.name = "SurfaceLift" if lift else "SurfaceLand"
	voice.set_meta(&"jump_surface", material)
	voice.set_meta(&"takeoff", lift)
	voice.stream = BANKS[material][0 if lift else 1]
	voice.top_level = true
	voice.pitch_scale = Sounds.pitch(cue) * lerpf(1.06, 0.94, weight)
	var level := lerpf(0.55, 1.0, weight) if lift else lerpf(0.18, 1.0, weight)
	# Keep the wet texture behind the elastic body, even on a gel surface.
	if material == &"gel" or material == &"soft":
		level *= 0.42
	voice.volume_db = Sounds.db(cue) + linear_to_db(level * gain)
	voice.max_db = voice.volume_db
	voice.unit_size = 5.0
	voice.max_distance = lerpf(10.0, 18.0 if lift else 26.0, weight)
	voice.attenuation_filter_cutoff_hz = 4800.0
	voice.attenuation_filter_db = -14.0
	host.add_child(voice)
	voice.global_position = at
	voice.finished.connect(voice.queue_free)
	voice.play()
