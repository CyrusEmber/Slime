extends SceneTree

const VELOCITY := Vector3(1, 2, 3)
const DT := 1.0 / 60.0


func _initialize() -> void:
	if not ClassDB.can_instantiate(&"SlimeECS"):
		quit(1)
		return
	if "--sparse" in OS.get_cmdline_user_args():
		_measure_sparse()
		return
	for count in [1000, 10000, 100000]:
		for trial in 4:
			for i in 3:
				var size: int = [64, 256, 1024][(trial + i) % 3]
				var sample := _sample(count, size)
				if sample.is_empty():
					quit(1)
					return
				sample.trial = trial
				print("NATIVE ", JSON.stringify(sample))
	for trial in 4:
		var saved := _roundtrip(10000)
		if saved.is_empty():
			quit(1)
			return
		saved.trial = trial
		print("NATIVE ", JSON.stringify(saved))
	print("PASS_NATIVE_MEASURE=true")
	quit(0)


## Compare capacity waste at equal row count without relying on timers.
func _measure_sparse() -> void:
	for size in [64, 256, 1024]:
		for groups in [1, 32]:
			var store := SlimeECS.new()
			if not store.configure(size) or not store.define("position", Vector3.ZERO, 0) \
					or not store.define("velocity", VELOCITY, 0):
				quit(1)
				return
			var moving := store.compile_query(["position", "velocity"], [], [], [], ["position"])
			for bit in 5:
				if not store.define("tag%d" % bit, null, 0):
					quit(1)
					return
			for signature in groups:
				var values := {"position": Vector3.ZERO, "velocity": VELOCITY}
				for bit in 5:
					if signature & (1 << bit):
						values["tag%d" % bit] = null
				if store.spawn_many(1024 / groups, values).size() != 1024 / groups:
					quit(1)
					return
			var layout := store.stats()
			var ids := store.select(moving)
			if layout.archetypes != groups or ids.size() != 1024 \
					or store.integrate(moving, "position", "velocity", DT) != 1024 \
					or store.destroy_many(ids) != 1024 or store.stats().chunks != 0:
				quit(1)
				return
			print("NATIVE ", JSON.stringify(layout))
	print("PASS_SPARSE=true")
	quit(0)


func _roundtrip(count: int) -> Dictionary:
	var store := SlimeECS.new()
	store.define("health", 100, 1)
	store.define("position", Vector3.ZERO, 1)
	for i in count:
		if not store.spawn({"position": Vector3(i, 0, 0), "health": i % 100}, str(i)):
			return {}
	var start := Time.get_ticks_usec()
	var payload := var_to_bytes(store.snapshot())
	var encoded := Time.get_ticks_usec() - start
	start = Time.get_ticks_usec()
	if not store.restore(bytes_to_var(payload)):
		return {}
	var decoded := Time.get_ticks_usec() - start
	if store.read(store.resolve_key(str(count - 1)), "health") != (count - 1) % 100:
		return {}
	return {"count": count, "encode_us": encoded, "decode_us": decoded, "payload_bytes": payload.size()}


func _sample(count: int, capacity: int) -> Dictionary:
	var ecs: RefCounted = ClassDB.instantiate(&"SlimeECS")
	if not ecs.configure(capacity):
		return {}
	if not ecs.define("position", Vector3.ZERO, 1) or not ecs.define("velocity", VELOCITY, 0):
		return {}
	if not ecs.define("stop", null, 0):
		return {}
	var data := {"count": count, "cpu": OS.get_processor_name(), "debug": OS.is_debug_build()}
	var query: int = ecs.compile_query(["position", "velocity"], [], ["stop"], [], ["position"])
	var before := OS.get_static_memory_usage()
	var start := Time.get_ticks_usec()
	var ids: PackedInt64Array = ecs.spawn_many(count, {"position": Vector3.ZERO, "velocity": VELOCITY})
	data.spawn_us = Time.get_ticks_usec() - start
	data.static_delta = OS.get_static_memory_usage() - before
	data.layout = ecs.stats()
	if ids.size() != count:
		return {}
	start = Time.get_ticks_usec()
	for step in 30:
		if ecs.integrate(query, "position", "velocity", DT) != count:
			return {}
	data.move30_us = Time.get_ticks_usec() - start
	start = Time.get_ticks_usec()
	var found: PackedInt64Array = ecs.select(query)
	data.select_us = Time.get_ticks_usec() - start
	start = Time.get_ticks_usec()
	var blocks: Array = ecs.project(query)
	data.project_us = Time.get_ticks_usec() - start
	if blocks.size() != data.layout.chunks:
		return {}
	if found.size() != count or not ecs.read(ids[-1], "position").is_equal_approx(VELOCITY * 0.5):
		return {}
	start = Time.get_ticks_usec()
	for i in range(0, count, 10):
		if not ecs.change(ids[i], {"stop": null}, []):
			return {}
	data.migrate_tenth_us = Time.get_ticks_usec() - start
	if ecs.select(query).size() != count - count / 10:
		return {}
	start = Time.get_ticks_usec()
	if ecs.destroy_many(ids) != count or ecs.stats().chunks:
		return {}
	data.destroy_us = Time.get_ticks_usec() - start
	return data
