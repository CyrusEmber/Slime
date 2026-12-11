extends SceneTree


func _initialize() -> void:
	var course := preload("res://scripts/gen/phase_one.gd").new()
	course.phase_two = "--phase-two" in OS.get_cmdline_user_args()
	root.add_child.call_deferred(course)
