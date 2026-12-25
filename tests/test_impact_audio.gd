extends "res://tests/slime_physics_fixture.gd"

const Sounds := preload("res://data/GameAudio.tres")
const ImpactAudio := preload("res://scripts/audio/impact_audio.gd")


func _run() -> void:
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.make_current()
	var impacts := ImpactAudio.new()
	root.add_child(impacts)
	var feedback := preload("res://scripts/slime_forms/hit_feedback.gd").new()
	root.add_child(feedback)
	feedback.hit.connect(impacts.on_hit)
	var target := Node3D.new()
	root.add_child(target)
	var solid := Node3D.new()
	target.add_child(solid)
	var at := Vector3(1.5, 0.0, -4.0)
	target.set_meta(&"impact_material", &"soft")
	feedback.report(&"pounce", camera, target, at, Vector3.FORWARD, 0.35)
	var light := impacts.get_child(0) as AudioStreamPlayer3D
	_check(impacts.get_child_count() == 2 and light.stream == Sounds.soft_bump
			and impacts.get_child(1).stream == Sounds.impact_soft, "gel_soft")
	_check(impacts.already_reported(solid), "no_solid_echo")
	target.set_meta(&"impact_material", &"metal")
	target.set_meta(&"weapon_material", &"wood")
	feedback.report(&"pounce", camera, target, at, Vector3.FORWARD, 3.5)
	var heavy := impacts.get_child(2) as AudioStreamPlayer3D
	_check(heavy.stream == light.stream and impacts.get_child(3).stream == Sounds.impact_metal, "gel_armour")
	_check(heavy.volume_db > light.volume_db and heavy.pitch_scale < light.pitch_scale, "weight")
	_check(heavy.max_distance > light.max_distance and heavy.max_distance == 36.0
			and heavy.attenuation_model == AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
			and heavy.attenuation_filter_db < 0.0 and heavy.max_db <= heavy.volume_db + 0.01, "attenuation")
	feedback.report(&"counter", camera, target, at, Vector3.FORWARD, 1.0)
	_check(impacts.get_child(4).stream == Sounds.guard_release
			and impacts.get_child(5).stream == Sounds.impact_wood, "weapon_material")
	feedback.report(&"marble", camera, target, at, Vector3.FORWARD, 1.0)
	_check(impacts.get_child(6).stream == Sounds.water_hit and impacts.get_child(7).stream == Sounds.impact_metal, "water_armour")
	for voice: AudioStreamPlayer3D in impacts.get_children():
		_check(voice.top_level and voice.global_position == at, "contact_point")
	impacts.play_pair("ice_hit", &"hard", at, 0.0)
	_check(impacts.get_child_count() == 8, "silent_zero")
	impacts.begin_whip()
	feedback.report(&"whip", camera, target, at, Vector3.FORWARD, 2.0)
	target.set_meta(&"impact_material", &"soft")
	feedback.report(&"whip", camera, target, at, Vector3.LEFT, 2.0)
	_check(impacts.get_child_count() == 11 and impacts.get_child(9).stream == Sounds.impact_metal
			and impacts.get_child(10).stream == Sounds.impact_soft, "one_splash_two_materials")
	impacts.begin_whip()
	feedback.report(&"whip", camera, target, at, Vector3.RIGHT, 2.0)
	_check(impacts.get_child(11).stream == Sounds.water_hit, "next_swing")
	Sounds.tune("soft_bump", Sounds.db("soft_bump") + 2.0, 0.0)
	_check(is_equal_approx(heavy.max_db, heavy.volume_db), "live_trim")
	Sounds.reset_cue("soft_bump")
	for material: StringName in [&"grass", &"dirt", &"sand", &"water", &"gel", &"rock", &"ice"]:
		impacts.play_pair("", material, at, 0.65)
		var pool := preload("res://scripts/audio/primitive_jump_audio.gd").BANKS[material][1] as AudioStream
		_check(impacts.get_child(-1).stream == pool, "surface_" + material)
	impacts.play_pair("", &"unmarked", at, 1.0)
	_check(impacts.get_child(-1).stream == Sounds.impact_hard, "hard_fallback")
	var count := impacts.get_child_count()
	impacts.scrape(&"wood", at, 0.0)
	_check(impacts.get_child_count() == count, "no_scrape_head_on")
	impacts.scrape(&"wood", at, 0.8)
	var scrape := impacts.get_child(-1) as AudioStreamPlayer3D
	_check(scrape.playing and scrape.stream == Sounds.move_wood and scrape.global_position == at, "scrape")
	await _ticks(90)
	_check(impacts.get_child_count() == 0 and not impacts.already_reported(solid), "release")
	quit(1 if _failed else 0)
