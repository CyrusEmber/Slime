extends "res://tests/batch_case.gd"

const Kit := preload("res://scripts/gen/outpost_architecture.gd")


func _initialize() -> void:
	_run.call_deferred()


func _shared() -> WeakRef:
	var jobs: Array[Thread] = []
	var passed := true
	for i in 8:
		var thread := Thread.new()
		if thread.start(Kit._stone_module) != OK:
			passed = false
			break
		jobs.append(thread)
	var meshes := []
	for job in jobs:
		meshes.append(job.wait_to_finish())
		passed = passed and meshes.back() == meshes.front()
	print("shared=", passed)
	var old: WeakRef = weakref(meshes.front())
	var left := Kit.new()
	var right := Kit.new()
	passed = passed and left._shapes.block == right._shapes.block and left._shapes.block == meshes[0]
	passed = passed and left._glow != right._glow and left._shapes.box != right._shapes.box
	left._glow.albedo_color = Color.BLUE
	passed = passed and right._glow.albedo_color.is_equal_approx(Kit.EMBER)
	print("isolated=", passed)
	var new_version := Kit._stone_module(Kit.STONE_REVISION + 1)
	passed = passed and new_version != meshes[0] and new_version.get_faces() == right._shapes.block.get_faces()
	print("reload=", passed, " refs=", meshes[0].get_reference_count())
	jobs.clear()
	meshes.clear()
	left = null
	passed = passed and old.get_ref() == right._shapes.block
	right = null
	return old if passed else null


func _run() -> void:
	var old := _shared()
	var passed := old != null and old.get_ref() == null
	print("released=", passed)
	var held := Kit._stone_module()
	var n := 200
	var start := Time.get_ticks_usec()
	for i in n:
		Kit._cut_stone()
	var build := float(Time.get_ticks_usec() - start) / n
	start = Time.get_ticks_usec()
	for i in n:
		passed = held == Kit._stone_module() and passed
	print("SHARING workers=", 8, " independent_us=", build,
			" shared_us=", float(Time.get_ticks_usec() - start) / n, " vertices=", held.surface_get_array_len(0),
			" indices=", held.surface_get_array_index_len(0))
	print("PASS_activity_sharing=", passed)
	_case_done(0 if passed else 1)
