extends SceneTree


func _initialize() -> void:
	var course := preload("res://scripts/gen/phase_one.gd").new()
	root.add_child.call_deferred(course)
