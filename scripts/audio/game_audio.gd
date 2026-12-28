extends "res://scripts/audio/sound_mix.gd"
## Edit data/GameAudio.tres. Players belong to the course or physical sound source.

@export_group("战斗")
@export var whip: AudioStream
@export var marble: AudioStream
@export var water_hit: AudioStream
@export var arrow: AudioStream
@export var guard_brace: AudioStream
@export var guard_block: AudioStream
@export var guard_release: AudioStream
@export var pounce: AudioStream

@export_group("生物")
@export var flee: AudioStream
@export var bite: AudioStream
@export var birth: AudioStream
@export var delivery: AudioStream

@export_group("天气")
@export var rain: AudioStream
@export var wind: AudioStream
@export var canopy: AudioStream
@export_range(-60, 6, 0.5, "suffix:dB") var canopy_db := -10.0
@export_custom(PROPERTY_HINT_NONE, "suffix:m") var canopy_range := Vector2(3, 15)
@export var snow: AudioStream
@export var thunder: AudioStream

@export_group("建筑")
@export var build: AudioStream
@export var kiln: AudioStream
@export var ceramic: AudioStream
@export var break_wall: AudioStream

@export_group("界面操作")
@export var ui_open: AudioStream
@export var ui_close: AudioStream
@export var ui_select: AudioStream
@export var ui_accept: AudioStream
@export var ui_deny: AudioStream

@export_group("背包")
@export var pack_open: AudioStream
@export var pack_close: AudioStream
@export var pack_move: AudioStream
@export var pack_swap: AudioStream
@export var pack_space: AudioStream
@export var pack_store: AudioStream
@export var pack_take: AudioStream
@export var spit: AudioStream

@export_group("采集")
@export var pick_fruit: AudioStream
@export var pick_grain: AudioStream
@export var pick_fungus: AudioStream
@export var pick_stone: AudioStream
@export var pick_clay: AudioStream

@export_group("种植")
@export var plant_bed: AudioStream
@export var sprout: AudioStream
@export var ripe: AudioStream
@export var harvest: AudioStream

@export_group("制作")
@export var grind: AudioStream
@export var pulp: AudioStream
@export var soak: AudioStream
@export var blend: AudioStream
@export var substrate: AudioStream

@export_group("水域")
@export var swim: AudioStream
@export var dive: AudioStream

@export_group("形态切换")
@export var shift_primitive: AudioStream
@export var shift_water: AudioStream
@export var shift_fire: AudioStream
@export var shift_stone: AudioStream
@export var shift_rock: AudioStream
@export var shift_ice: AudioStream
@export var shift_resonance: AudioStream

@export_group("蓄力")
@export var charge: AudioStream
@export var charged: AudioStream
@export var bow_draw: AudioStream

@export_group("碰撞")
const Resonance := preload("res://scripts/audio/impact_resonance.gd")
@export var impact_soft: AudioStream = Resonance.render(&"soft")
@export var impact_wood: AudioStream = Resonance.render(&"wood")
@export var impact_metal: AudioStream = Resonance.render(&"metal")
@export var impact_hard: AudioStream = Resonance.render(&"hard")
@export var impact_grass: AudioStream
@export var impact_dirt: AudioStream
@export var impact_sand: AudioStream
@export var impact_rock: AudioStream
@export var impact_water: AudioStream
@export var impact_gel: AudioStream
@export var impact_ice: AudioStream
@export var soft_bump: AudioStream
@export var stone_hit: AudioStream
@export var ice_hit: AudioStream
@export var tree_fall: AudioStream

@export_group("燃烧")
@export var ignite: AudioStream
@export var blaze: AudioStream
@export var brush_fire: AudioStream
@export var snuff: AudioStream

@export_group("受伤")
@export var scald: AudioStream
@export var fall_hurt: AudioStream
@export var companion_hurt: AudioStream
@export var stagger: AudioStream
@export var hurt: AudioStream

@export_group("死亡")
@export var death: AudioStream
@export var revive: AudioStream

@export_group("地面移动")
@export var crawl: AudioStream
@export var gel_press: AudioStream
@export var gel_peel: AudioStream
@export var air_rush: AudioStream
@export var move_grass: AudioStream
@export var move_dirt: AudioStream
@export var move_sand: AudioStream
@export var move_rock: AudioStream
@export var move_wood: AudioStream
@export var move_metal: AudioStream
@export var move_water: AudioStream
@export var move_soft: AudioStream
@export var move_gel: AudioStream
@export var move_ice: AudioStream
@export_range(-60, 6, 0.5, "suffix:dB") var crawl_db := -14.0
@export var roll: AudioStream
@export_range(-60, 6, 0.5, "suffix:dB") var roll_db := -11.0

@export_group("吞入与消化")
@export var swallow: AudioStream
@export_range(-60, 6, 0.5, "suffix:dB") var swallow_db := -3.0
@export var digest: AudioStream
@export_range(-60, 6, 0.5, "suffix:dB") var digest_db := -2.0

@export_group("水与营地")
@export var splash: AudioStream
@export var water_exit: AudioStream
@export_range(-60, 6, 0.5, "suffix:dB") var splash_db := -1.0
@export var surf: AudioStream
@export var pile_slap: AudioStream
@export_range(-60, 6, 0.5, "suffix:dB") var pile_slap_db := -9.0
@export var sand_wash: AudioStream
@export_range(-60, 6, 0.5, "suffix:dB") var sand_wash_db := -7.0
@export_custom(PROPERTY_HINT_NONE, "suffix:m") var surf_range := Vector2(3, 9)
@export_range(-60, 6, 0.5, "suffix:dB") var surf_db := -10.0
@export var campfire: AudioStream
@export_range(-60, 6, 0.5, "suffix:dB") var campfire_db := -8.0
@export_range(1, 40, 0.5, "suffix:m") var campfire_range := 18.0

@export_group("起跳与落地")
@export_range(-60, 6, 0.5, "suffix:dB") var jump_db := 0.0
@export_range(-60, 6, 0.5, "suffix:dB") var land_db := 0.0
@export var jump: AudioStream
@export var squish: AudioStream
@export var water_jump: AudioStream
@export var water_land: AudioStream
@export var fire_jump: AudioStream
@export var fire_land: AudioStream
@export var stone_jump: AudioStream
@export var stone_land: AudioStream
@export var rock_land: AudioStream
@export var ice_land: AudioStream


func voice(parent: Node, label: String, id: String) -> AudioStreamPlayer3D:
	var sound := AudioStreamPlayer3D.new()
	sound.name = label
	sound.unit_size = 5.0
	bind_voice(sound, id)
	parent.add_child(sound)
	return sound


## Interface feedback should stay centered even when the camera moves.
func play_ui(parent: Node, id: String) -> void:
	var sound := AudioStreamPlayer.new()
	bind_voice(sound, id)
	parent.add_child(sound)
	sound.finished.connect(sound.queue_free)
	sound.play()


## Only background sources with fixed positions opt in. No camera visibility test.
const AMBIENT_EVENTS := ["sprout", "ripe", "delivery", "grind", "tree_fall", "ceramic"]


func _ambient(sound: AudioStreamPlayer3D) -> void:
	var runtime := preload("res://scripts/activity/runtime.gd").find(sound)
	if not runtime or not runtime.voices.register(sound):
		sound.play()


func play_at(parent: Node, id: String, at: Vector3, strength := 1.0) -> void:
	var sound := voice(parent, id.to_pascal_case(), id)
	sound.top_level = true
	sound.global_position = at
	sound.max_distance = 28.0
	sound.volume_linear *= strength
	sound.finished.connect(sound.queue_free)
	if id in AMBIENT_EVENTS:
		_ambient(sound)
	else:
		sound.play()


## The kiln and outpost hearth have permanent flames, even between interactions.
func hearth(parent: Node3D, offset: Vector3) -> void:
	var sound := voice(parent, "Hearth", "campfire")
	sound.position = offset
	sound.max_distance = campfire_range
	sound.volume_linear = db_to_linear(db("campfire")) * 0.48
	_ambient(sound)


## Track the fuel state separately from playback, including fades and live replacements.
func fire_loop(sound: AudioStreamPlayer3D, at: Vector3, strength: float, delta: float,
		ignite_sound := true) -> void:
	var lit := strength > 0.0
	if lit:
		sound.global_position = at
	if lit != sound.get_meta(&"lit", false):
		sound.set_meta(&"lit", lit)
		if not lit or ignite_sound:
			play_at(sound.get_parent(), "ignite" if lit else "snuff", sound.global_position)
	if lit or sound.playing:
		fade_loop(sound, strength, delta / 0.18)


## Shared by spatial mono loops and the stereo surf bed. Fade in linear amplitude.
func fade_loop(sound: Node, strength: float, step: float, ambient := false) -> void:
	if not sound.stream:
		return
	var gain := db_to_linear(sound.get_meta(&"mix_db"))
	var level := move_toward(sound.volume_linear, gain * strength, gain * step)
	const Voices := preload("res://scripts/audio/virtual_voices.gd")
	# A dB round trip can leave ~3e-8 after a complete fade.
	if level <= 0.0 or (ambient and strength <= 0.0 and is_zero_approx(level)):
		if ambient and sound.has_meta(Voices.KEY):
			sound.get_meta(Voices.KEY).stop(sound)
		elif sound.playing:
			sound.stop()
		sound.volume_linear = 0.0
		return
	sound.volume_linear = level
	if not sound.playing:
		if not ambient:
			sound.play()
		elif not sound.has_meta(Voices.KEY):
			_ambient(sound)
