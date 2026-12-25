extends Node

## Course-owned voices keep ringing while either participant is hit-stopped.
const Sounds := preload("res://data/GameAudio.tres")
const WorldSurface := preload("res://scripts/environment/world_surface.gd")
const SURFACES := {
	&"soft": "impact_soft", &"metal": "impact_metal",
	&"wood": "impact_wood", &"hard": "impact_hard",
	&"grass": "impact_grass", &"dirt": "impact_dirt", &"sand": "impact_sand",
	&"gel": "impact_gel", &"water": "impact_water", &"rock": "impact_rock", &"ice": "impact_ice",
}
var _last_target_id := 0
var _last_tick := -100
var _whip_splashed := false


func begin_whip() -> void:
	_whip_splashed = false


func already_reported(solid: Node) -> bool:
	return Engine.get_physics_frames() - _last_tick <= 10 and solid.get_parent() != null \
			and solid.get_parent().get_instance_id() == _last_target_id


func surface_of(collider: Object, point: Vector3, shape := -1, weapon := false) -> StringName:
	return WorldSurface.sample(collider, point, shape, weapon).get("material", &"hard")


func on_hit(kind: StringName, _source: Node3D, target: Node3D, point: Vector3,
		_direction: Vector3, magnitude: float) -> void:
	var surface := surface_of(target, point, -1, kind in [&"counter", &"arrow_counter"])
	match kind:
		&"pounce":
			_last_target_id = target.get_instance_id()
			_last_tick = Engine.get_physics_frames()
			# Pounce damage is proportional to reduced mass times closing speed squared.
			play_pair("soft_bump", surface, point, sqrt(maxf(0.0, magnitude) / 3.5))
		&"counter", &"arrow_counter":
			play_pair("guard_release", surface, point, magnitude)
		&"whip", &"whip_surface":
			# One continuous sheet of water can strike several surfaces.
			play_pair("" if _whip_splashed else "water_hit", surface, point, 0.35 * magnitude)
			_whip_splashed = true
		&"marble", &"wall_splash":
			play_pair("water_hit", surface, point, 0.35 * magnitude)


func play_pair(body_cue: String, surface: StringName, at: Vector3, strength: float) -> void:
	if strength <= 0.0:
		return
	var weight := minf(strength, 1.0)
	if not body_cue.is_empty():
		_layer(body_cue, at, weight, lerpf(0.25, 1.05, weight), lerpf(1.12, 0.91, weight))
	_layer(SURFACES.get(surface, "impact_hard"), at, weight,
			lerpf(0.10, 0.96, weight * weight), lerpf(1.18, 0.84, weight))


func scrape(surface: StringName, at: Vector3, strength: float) -> void:
	if strength <= 0.0:
		return
	var id := "move_" + String(surface)
	if id not in Sounds.LOOPS:
		id = "move_rock"
	var voice := Sounds.voice(self, "Scrape", id)
	voice.top_level = true
	voice.global_position = at
	voice.max_distance = 14.0
	voice.pitch_scale *= lerpf(0.9, 1.25, strength)
	voice.play()
	var fade := voice.create_tween()
	fade.tween_property(voice, "volume_linear", db_to_linear(Sounds.db(id)) * strength, 0.025)
	fade.tween_property(voice, "volume_linear", 0.0, 0.14)
	fade.tween_callback(voice.queue_free)


func _layer(id: String, at: Vector3, weight: float, gain: float, pitch: float) -> void:
	var voice := Sounds.voice(self, id.to_pascal_case(), id)
	voice.bus = &"Combat"
	voice.top_level = true
	voice.global_position = at
	voice.volume_linear *= gain
	voice.pitch_scale *= pitch
	voice.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	voice.unit_size = 5.0
	voice.max_db = voice.volume_db
	voice.set_meta(&"limit_near_gain", true)
	voice.max_distance = lerpf(12.0, 36.0, weight)
	voice.attenuation_filter_cutoff_hz = 4200.0
	voice.attenuation_filter_db = -16.0
	voice.finished.connect(voice.queue_free)
	voice.play()
