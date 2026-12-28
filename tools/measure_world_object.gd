extends SceneTree

## Paired GPU probe. Only the binding step changes between the two paths.
const Objects := preload("res://scripts/world/world_object.gd")
const Batch := preload("res://scripts/environment/mesh_batch.gd")
const Cap := preload("res://scripts/biomes/meadow/bounce_mushroom.gd")
const Models := preload("res://assets/models/biomes/meadow/creatures.gd")
const COUNT := 128
var meshes := Models.mushroom()
var groups: Array[Dictionary] = []
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var library := Batch.MaterialLibrary.new()
	var recipes := Batch.PropRecipes.new()
	if not library.load_config() or not recipes.load_config(library):
		quit(1)
		return
	var rows: Array[Dictionary] = []
	for i in 4096:
		var at := Vector3(i % 64 - 32, 0, floori(i / 64.0) - 32)
		rows.append({"asset": "stone" if i % 3 == 0 else "tuft", "seed": 2485 + i,
				"transform": Transform3D(Basis.IDENTITY, at)})
	groups = Batch.group_placements(rows, recipes, library)
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position = Vector3(0, 23, 38)
	camera.look_at(Vector3.ZERO)
	for pair in 6:
		var first := await _sample(pair % 2 == 0)
		var second := await _sample(pair % 2 != 0)
		if pair == 0:
			continue
		for key in ["nodes", "batches", "draws", "releases", "retained"]:
			if first[key] != second[key] or first.draws == 0 or first.retained != 0:
				push_error("World object mismatch: " + key)
				failed = true
		print("SAMPLE ", JSON.stringify(first))
		print("SAMPLE ", JSON.stringify(second))
	quit(1 if failed else 0)


func _sample(bound: bool) -> Dictionary:
	for i in 4:
		await RenderingServer.frame_post_draw
	var initial := Performance.get_monitor(Performance.OBJECT_COUNT)
	var memory := OS.get_static_memory_usage()
	var nodes := get_node_count()
	var start := Time.get_ticks_usec()
	var host := Node3D.new()
	root.add_child(host)
	for group in groups:
		host.add_child(Batch.build_group(group))
	var caps: Array[Cap] = []
	for i in COUNT:
		var cap := Cap.new()
		cap.position = Vector3((i % 16 - 8) * 2, 0, floori(i / 16.0) * 2)
		var record := {"species": "bounce_mushroom", "id": str(i), "transform": cap.transform}
		if bound:
			Objects.mount(host, cap, record)
		else:
			host.add_child(cap)
		cap.setup(meshes, true)
		caps.append(cap)
	var result := {"bound": bound, "setup_us": Time.get_ticks_usec() - start,
			"nodes": get_node_count() - nodes, "batches": groups.size()}
	for i in 6:
		await RenderingServer.frame_post_draw
	result.draws = Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	result.objects = Performance.get_monitor(Performance.OBJECT_COUNT) - initial
	result.bytes = OS.get_static_memory_usage() - memory
	start = Time.get_ticks_usec()
	for step in 180:
		for cap in caps:
			var clear := step == 0 or step == 30
			cap.sample(1, 1.41 if clear else Cap.HEIGHT - cap.depth, 0,
					-4.0 if clear else 0.0, 1.0, 1.0 / 60)
	result.step_us = (Time.get_ticks_usec() - start) / 180.0
	result.releases = caps[0].releases
	caps.clear()
	host.free()
	for i in 6:
		await RenderingServer.frame_post_draw
	result.retained = Performance.get_monitor(Performance.OBJECT_COUNT) - initial
	result.residual_bytes = OS.get_static_memory_usage() - memory
	return result
