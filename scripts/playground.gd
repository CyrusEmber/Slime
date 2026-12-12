extends Node3D

const Preset := preload("res://scripts/gen/preset.gd")
const Island := preload("res://scripts/gen/islet.gd")


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if "--crawl" in args:
		add_child(Preset.build("crawl_playground"))
	elif "--alpine" in args:
		add_child(Preset.build("alpine_demo"))
	else:
		var island := Island.new()
		island.name = "Islet"
		island.playable = true
		add_child(island)
