extends SceneTree

const OUTPUT := "res://assets/audio/primitive/"
const MATERIALS := ["grass", "rock", "wood", "sand", "dirt", "metal", "water", "soft", "gel", "ice"]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or args[1] not in ["body", "surfaces"] or DirAccess.make_dir_recursive_absolute(OUTPUT) != OK:
		quit(1)
		return
	var materials := ["body"] if args[1] == "body" else MATERIALS
	for material: String in materials:
		for action: String in ["lift", "land"]:
			var label := material + "_" + action
			var pool := AudioStreamRandomizer.new()
			pool.playback_mode = AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS
			pool.random_pitch = 1.035
			for i in 3:
				var path := args[0].path_join("%s_%d.wav" % [label, i])
				var clip := AudioStreamWAV.load_from_file(path)
				if not clip or clip.stereo or clip.get_length() <= 0.05:
					push_error(path)
					quit(1)
					return
				pool.add_stream(i, clip)
			if ResourceSaver.save(pool, OUTPUT + label + ".res") != OK:
				push_error(label)
				quit(1)
				return
	quit(0)
