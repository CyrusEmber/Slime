extends SceneTree

## Reference columns and real bindings are separate workloads. No substitute ECS.
const Objects := preload("res://scripts/world/world_object.gd")
const VELOCITY := Vector3(1, 2, 3)
const DT := 1.0 / 60.0


func _initialize() -> void:
	for count in [1000, 10000, 100000]:
		for trial in 4:
			var sample := _sample(count)
			if sample.is_empty():
				quit(1)
				return
			sample.trial = trial
			print("MICRO ", JSON.stringify(sample))
	print("PASS_ECS_MEASURE=true")
	quit(0)


func _sample(count: int) -> Dictionary:
	var host := Node3D.new()
	var nodes: Array[Node3D] = []
	for i in count:
		nodes.append(Node3D.new())
	var data := {"count": count, "cpu": OS.get_processor_name(), "debug": OS.is_debug_build()}
	var before := OS.get_static_memory_usage()
	var start := Time.get_ticks_usec()
	for i in count:
		if not Objects.bind(host, nodes[i], &"test", i):
			return {}
	data.bind_us = Time.get_ticks_usec() - start
	data.bind_bytes = OS.get_static_memory_usage() - before
	start = Time.get_ticks_usec()
	for node in nodes:
		if not Objects.lookup(node).release(host):
			return {}
	data.release_us = Time.get_ticks_usec() - start
	data.after_release_bytes = OS.get_static_memory_usage() - before
	for node in nodes:
		node.free()
	host.free()
	before = OS.get_static_memory_usage()
	start = Time.get_ticks_usec()
	var positions := PackedVector3Array()
	var velocities := PackedVector3Array()
	positions.resize(count)
	velocities.resize(count)
	velocities.fill(VELOCITY)
	data.column_setup_us = Time.get_ticks_usec() - start
	data.column_bytes = OS.get_static_memory_usage() - before
	start = Time.get_ticks_usec()
	for step in 30:
		for i in count:
			positions[i] += velocities[i] * DT
	data.move30_us = Time.get_ticks_usec() - start
	start = Time.get_ticks_usec()
	var found := 0
	for pos in positions:
		if pos.x > 0.25:
			found += 1
	data.scan_us = Time.get_ticks_usec() - start
	if found != count or not positions[-1].is_equal_approx(VELOCITY * 0.5):
		return {}
	return data
