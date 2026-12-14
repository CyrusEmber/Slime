extends SceneTree

const Profile := preload("res://scripts/environment/sea_profile.gd")


func _initialize() -> void:
	var config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/environment.json")).water.sea
	var path := "user://sea_profile_test_%d.json" % OS.get_process_id()
	var profile := Profile.new(config, false, path)
	var ok: bool = config.default == "Lagoon" and profile.presets.size() == 6
	profile.select("Lake", 0.0, true)
	profile.change("gain", -9.0, 0)
	profile.change("chop", 0.85, 13)
	profile.change("mute", true, 1)
	profile.change("layers", 2)
	profile.advance(0.25)
	ok = ok and profile.save()
	var loaded := Profile.new(config, true, path)
	loaded.select("Lake", 0.0)
	ok = ok and loaded.state.layers == 2 and loaded.state.seed == 1234
	loaded.change("layers", 3)
	loaded.advance(0.25)
	ok = ok and loaded.state.gain[0] == -9.0 and loaded.state.mute[1] and loaded.state.chop[13] == 0.85
	loaded.select("Storm", 3.0)
	loaded.advance(1.5)
	ok = ok and loaded.state.wind > config.profiles.Lake.wind and loaded.state.wind < config.profiles.Storm.wind
	loaded.advance(1.5)
	ok = ok and loaded.state.wind == config.profiles.Storm.wind
	loaded.select("Lake", 3.0, true)
	loaded.advance(3.0)
	ok = ok and loaded.state.gain[0] == 0.0 and not loaded.state.mute[1] and loaded.state.seed == 1234
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("PASS_sea_profiles=", ok)
	quit(0 if ok else 1)
