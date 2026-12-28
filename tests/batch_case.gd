extends SceneTree

var batch_finished: Callable


func _start_play(full_detail := false, plan: RefCounted = null) -> Node:
	# Load gameplay resources only when a case actually needs the play entry.
	if has_meta(&"batch_driver"):
		if not has_meta(&"play_fixture"):
			set_meta(&"play_fixture", load("res://tests/play_fixture.gd").new())
		current_scene = get_meta(&"play_fixture").instantiate(self, full_detail, plan)
	else:
		var entry: Node = load("res://scenes/play_test.tscn").instantiate()
		if plan:
			entry.get_node("Islet").pcg_plan = plan
			entry.get_node("Islet").playable = true
		root.add_child(entry)
		current_scene = entry
	return current_scene


func _case_done(code := 0) -> void:
	if batch_finished.is_valid():
		batch_finished.call_deferred(code)
	else:
		quit(code)
