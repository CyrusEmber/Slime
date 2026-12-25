extends SceneTree

const ROOT := "res://assets/audio/"
const MATERIALS := ["grass", "dirt", "sand", "rock", "wood", "metal", "water", "soft", "gel", "ice"]
const SHOTS := ["guard_brace", "guard_block", "guard_release", "pounce", "water_exit"]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or args[1] not in ["extract", "pack"]:
		quit(1)
		return
	quit(0 if (_extract(args[0]) if args[1] == "extract" else _pack(args[0])) else 1)


func _extract(folder: String) -> bool:
	for material: String in MATERIALS:
		var bank := load(ROOT + "primitive/" + material + "_land.res") as AudioStreamRandomizer
		for i in 3:
			var clip := bank.get_stream(i) as AudioStreamWAV
			if clip.save_to_wav(folder.path_join("bed_%s_%d.wav" % [material, i])) != OK:
				return false
	return true


func _pack(folder: String) -> bool:
	var target := ROOT + "contact/"
	if DirAccess.make_dir_recursive_absolute(target) != OK:
		return false
	for id: String in SHOTS:
		var pool := AudioStreamRandomizer.new()
		pool.playback_mode = AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS
		pool.random_pitch = 1.035
		for i in 3:
			var clip := AudioStreamWAV.load_from_file(folder.path_join("%s_%d.wav" % [id, i]))
			if not clip or clip.stereo or clip.get_length() < 0.1:
				return false
			pool.add_stream(i, clip)
		if ResourceSaver.save(pool, target + id + ".res") != OK:
			return false
	for material: String in MATERIALS + ["air"]:
		var id := "air_rush" if material == "air" else "move_" + material
		var clip := AudioStreamOggVorbis.load_from_file(folder.path_join(id + ".ogg"))
		if not clip or clip.get_length() < 1.0:
			return false
		clip.loop = true
		if ResourceSaver.save(clip, target + id + ".res") != OK:
			return false
	return true
