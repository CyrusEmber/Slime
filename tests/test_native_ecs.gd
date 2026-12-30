extends SceneTree

var passed := true


func _check(ok: bool, label: String) -> void:
	if not ok:
		push_error(label)
		passed = false


func _world() -> RefCounted:
	var ecs: RefCounted = ClassDB.instantiate(&"SlimeECS")
	_check(ecs.define(&"position", Vector3.ZERO, 1), "position")
	_check(ecs.define(&"velocity", Vector3.RIGHT, 0, [&"position"]), "velocity dependency")
	_check(ecs.define(&"hp", 100, 2), "health version")
	_check(ecs.define(&"heat", 0.0, 1), "heat")
	_check(ecs.define(&"sleep", null, 0), "transient tag")
	_check(ecs.define(&"friend", 0, 1, [], true), "reference")
	return ecs


func _regional_sleep() -> void:
	const Activity := preload("res://scripts/activity/runtime.gd")
	var runtime := Activity.new()
	var island := Node3D.new()
	root.add_child(island)
	runtime.attach(island)
	var other := Node3D.new()
	island.add_child(other)
	var first := Node3D.new()
	other.add_child(first)
	first.hide()
	Activity.Objects.bind(other, first, &"hen", 0)
	var neighbor := Activity.register_ranges(other, [first], false)
	var members: Array[Node3D] = []
	for i in 258:
		var actor := Node3D.new()
		island.add_child(actor)
		Activity.Objects.bind(island, actor, &"hen", i)
		actor.position = Vector3.RIGHT * 65.0
		actor.hide()
		members.append(actor)
	var roster := Activity.register_ranges(island, members, false)
	var store := roster.store
	_check(store == runtime.entities and neighbor.store == store, "regional agents share one world")
	var use_native := store.has_method(&"owns_view")
	_check(use_native or OS.get_environment("SLIME_REQUIRE_ACTIVITY_STEPS") != "1",
			"native regional view validation available")
	for enabled in [false, use_native]:
		roster._native_views = enabled
		var last := roster.members[257]
		var original: Activity.Objects = Activity.Objects.lookup(members[257])
		members[257].set_meta(Activity.Objects.META, Activity.Objects.lookup(first))
		_check(not roster.accepts(257, members[257]), "replacement binding rejects an otherwise live view")
		members[257].set_meta(Activity.Objects.META, original)
		_check(roster.accepts(257, members[257]) and store.write(last, &"view", first.get_instance_id())
				and not roster.accepts(257, members[257]), "reject stale view column across blocks")
		_check(store.write(last, &"view", members[257].get_instance_id())
				and store.write(last, &"region", neighbor.region) and not roster.accepts(257, members[257])
				and store.write(last, &"region", roster.region) and roster.accepts(257, members[257]),
				"restored owner accepts the current view")
	roster._native_views = false
	_check(not roster.accepts(0, first) and not roster.accepts(1, members[0]), "reject foreign or swapped views")
	_check(not store.all_asleep(roster.query, roster.region, neighbor.members, [first], Vector3.INF, 4096.0),
			"reject another region")
	neighbor.release()
	_check(roster.query > 0 and roster.all_asleep(members, Vector3.ZERO), "sleep across blocks")
	island.position = Vector3.LEFT
	_check(not roster.all_asleep(members, Vector3.ZERO), "direct probes wake at the world boundary")
	island.position = Vector3.ZERO
	members[256].position.x = 64.0
	_check(not roster.all_asleep(members, Vector3.ZERO), "inclusive wake")
	members[256].position.x = 65.0
	members[5].show()
	_check(not roster.all_asleep(members, Vector3.ZERO), "first hide requires dispatch")
	members[5].hide()
	members.reverse()
	_check(not roster.all_asleep(members, Vector3.ZERO), "roster order changed")
	members.reverse()
	_check(not store.all_asleep(store.compile_query([&"view"]), roster.region, roster.members, members, Vector3.ZERO, 4096.0),
			"probe permission required")
	store.destroy(roster.members[2])
	_check(not roster.all_asleep(members, Vector3.ZERO), "retired member forces local check")
	var transferred := roster.members[257]
	var new_view := Node3D.new()
	island.add_child(new_view)
	_check(store.write(transferred, &"view", new_view.get_instance_id())
			and Activity.Objects.lookup(members[257]).release(island)
			and store.read(transferred, &"view") == new_view.get_instance_id()
			and store.has_component(transferred, &"probe"), "late release preserves replacement view and probe")
	var id := roster.members[0]
	Activity.Objects.lookup(members[0]).release(island)
	_check(not roster.accepts(0, members[0]) and store.alive(id)
			and not store.has_component(id, &"view") and not store.has_component(id, &"probe"),
			"releasing a view leaves its logical agent")
	Activity.Objects.bind(island, members[0], &"hen", 0)
	var replacement := Activity.register_ranges(island, [members[0]], false)
	_check(replacement.accepts(0, members[0]) and not roster.accepts(0, members[0]), "new binding on same node")
	var moved := roster.members[1]
	_check(store.write(moved, &"region", neighbor.region), "transfer before regional teardown")
	roster.release()
	_check(store.alive(moved) and store.destroy(moved), "retire only rows that still belong to this region")
	_check(not store.alive(id) and not Activity.Objects.lookup(members[1]).entity
			and replacement.accepts(0, members[0]), "region retires its rows without clearing a replacement")
	replacement.release()
	island.free()


func _order_clocks(store: RefCounted) -> void:
	if not store.has_method(&"step_order"):
		_check(OS.get_environment("SLIME_REQUIRE_ACTIVITY_STEPS") != "1", "order processor available")
		return
	var writes := [&"order_left", &"order_elapsed"]
	var fields := [&"region"] + writes
	var query: int = store.compile_query(fields, [], [], [], writes)
	var denied: int = store.compile_query(fields, [], [], [], [&"order_left"])
	var row := {&"region": 8, &"order_left": 0.625, &"order_elapsed": 0.0}
	var old: int = store.spawn(row)
	var second: int = store.spawn(row)
	_check(store.step_order(denied, 8, second, 0.25) < 0 and store.step_order(query, 9, second, 0.25) < 0
			and store.step_order(query, 8, second, -0.25) < 0 and store.read(second, &"order_left") == 0.625
			and store.read(second, &"order_elapsed") == 0.0, "rejected order advance is atomic")
	store.destroy(old)
	var replacement: int = store.spawn(row)
	_check(store.step_order(query, 8, old, 0.25) < 0 and store.step_order(query, 8, second, 0.25) == 0
			and store.read(second, &"order_left") == 0.375 and store.read(replacement, &"order_left") == 0.625,
			"order follows row swap and rejects retired generation")
	_check(store.step_order(query, 8, second, 0.5) == 1 and store.step_order(query, 8, second, 0.5) < 0
			and store.read(second, &"order_left") == 0.0 and store.read(second, &"order_elapsed") == 0.75,
			"last partial order keeps full animation delta once")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not ClassDB.can_instantiate(&"SlimeECS"):
		push_error("Rebuild the editor with engine/build.ps1")
		quit(1)
		return
	_regional_sleep()
	_order_clocks(preload("res://scripts/activity/runtime.gd").new_store())
	_wide_fields()
	var ecs := _world()
	var other := _world()
	_check(ecs.configure(64) and not ecs.configure(0), "explicit test capacity")
	_check(not ecs.define(&"hp", 1, 2) and not ecs.define(&"bad", [], 0), "schema rejection")
	_check(ecs.spawn({"velocity": Vector3.UP}) == 0, "orphan velocity")
	var query: int = ecs.compile_query(["position"], ["velocity", "hp"], ["sleep"], ["heat"], ["position"])
	_check(query > 0 and query == ecs.compile_query(["position"], ["hp", "velocity"], ["sleep"], ["heat"], ["position"]), "query reuse")
	_check(ecs.compile_query(["unknown"]) == 0 and ecs.compile_query(["hp"], [], ["hp"]) == 0, "invalid query")
	var ids: PackedInt64Array = ecs.spawn_many(1031, {"position": Vector3.ZERO, "velocity": Vector3.RIGHT})
	_check(ids.size() == 1031 and ecs.stats().chunks > 1, "multiple chunks")
	if ids.size() != 1031:
		quit(1)
		return
	_check(not ecs.configure(128) and ecs.stats().chunks == 17, "immutable live layout")
	var last := ids[-1]
	_check(ecs.write(last, "position", Vector3.UP) and not ecs.write(last, "position", 0), "typed write")
	var foreign: int = other.spawn({"hp": 1})
	_check(not other.alive(last) and not ecs.alive(foreign) and other.select(query).is_empty(), "world isolation")
	_check(ecs.destroy(ids[0]) and not ecs.destroy(ids[0]), "destroy once")
	var next: int = ecs.spawn({"position": Vector3.LEFT, "hp": 50, "heat": 3.0})
	_check(next != ids[0] and not ecs.alive(ids[0]) and ecs.read(last, "position") == Vector3.UP, "swap repair")
	var frozen: int = ecs.spawn({"position": Vector3.ZERO, "hp": 1, "sleep": null})
	var moving: int = ecs.compile_query(["position", "velocity"], [], ["sleep"], [], ["position"])
	_check(ecs.integrate(ecs.compile_query(["position", "velocity"]), "position", "velocity", 0.5) == -1, "read only")
	_check(ecs.integrate(moving, "position", "velocity", 0.5) == 1030, "native movement")
	_check(ecs.read(last, "position") == Vector3(0.5, 1, 0), "last moved once")
	var found: PackedInt64Array = ecs.select(query)
	_check(found.size() == 1031 and found.has(next) and not found.has(frozen), "late archetypes matched")
	_check(ecs.has_component(frozen, "sleep") and not ecs.has_component(last, "sleep"), "tag membership")
	var projected := 0
	var optional := 0
	for batch in ecs.project(query):
		projected += batch.ids.size()
		_check(batch.ids.size() == batch.columns.position.size(), "aligned snapshot")
		if batch.columns.has("heat"):
			optional += batch.columns.heat.size()
			batch.columns.heat[0] = -42.0
	_check(projected == found.size() and optional == 1 and ecs.read(next, "heat") == 3.0, "optional snapshot isolation")
	_check(not ecs.write_many(PackedInt64Array([next, foreign]), "hp", PackedInt64Array([0, 42]))
			and ecs.read(next, "hp") == 50, "reject partial batch write")
	_check(ecs.write_many(PackedInt64Array([next, frozen]), "hp", PackedInt64Array([11, 12]))
			and ecs.read(frozen, "hp") == 12, "typed scatter")
	_check(not ecs.change(last, {}, ["position"]), "retains dependencies")
	_check(ecs.defer_change(last, {"hp": 71}, ["velocity"]), "enqueue migration")
	_check(ecs.defer_destroy(next) and ecs.destroy(next), "queue stale deletion")
	var replacement: int = ecs.spawn({"hp": 33})
	_check(ecs.read(last, "hp") == null and ecs.flush_changes() == 1 and ecs.alive(replacement), "safe point")
	_check(ecs.read(last, "hp") == 71 and ecs.read(last, "position") == Vector3(0.5, 1, 0), "migration retained data")
	for handle in ecs.select(ecs.compile_query([])):
		_check(ecs.destroy(handle), "clear snapshot of handles")
	_check(ecs.stats().chunks == 0 and ecs.stats().entities == 0, "free all chunks")
	_checked_integrate()
	for mode in 4:
		_meadow_processor(mode)
	_query_policies()
	_chunk_filters()
	_koi_ranges()
	_shared_commands()
	_persistence(ecs)
	_unmounted_restore()
	_stress()
	var timers: int = ecs.compile_query(["heat"], [], [], [], ["heat"])
	var clock: int = ecs.spawn({"heat": 60.0})
	_check(ecs.countdown(timers, "heat", 59).is_empty() and ecs.read(clock, "heat") == 1.0, "timer remains")
	_check(ecs.countdown(timers, "heat", 1) == PackedInt64Array([clock])
			and ecs.countdown(timers, "heat", 1).is_empty(), "exactly one completion")
	print("PASS_NATIVE_ECS=", passed)
	quit(0 if passed else 1)


func _wide_fields() -> void:
	var store := SlimeECS.new()
	_check(store.configure(2) and store.define("region", 0, 1) and store.define("paused", null, 0), "base and tag")
	var original := store.spawn({"region": 17, "paused": null}, "old")
	var first_query := store.compile_query(["region", "paused"])
	var before := store.stats()
	_check(before.components == 2 and before.fields == 1 and before.column_bytes == 32
			and store.project(first_query)[0].columns.has("paused"), "tag membership costs no data column")
	for bad in [{}, {"x": 1, "y": []}, {"x": 1, "y": null}, {"x": NAN}, {"x": Vector3.INF},
			{"": 3}, {"y.z": 2}, {3: 7}]:
		_check(not store.define_group("Flight", bad) and not store.compile_query(["Flight.x"]), "reject whole descriptor")
	_check(not store.define_group("Flight", {"x": 1}, 1) and not store.define_group("Flight", {"x": 1}, 0, ["missing"])
			and not store.define_group("region", {"x": 1}) and store.stats() == before, "no partial publication")
	# f0, f64 and f128 would alias if truncated to one 64-bit word.
	var defaults := {}
	for i in 129:
		defaults["f%d" % i] = i
	defaults.merge({"position": Vector3.ZERO, "velocity": Vector3.RIGHT, "timer": 0.5})
	_check(store.define_group("Flight", defaults, 0, ["region"])
			and store.define_group("Memo", {"speed": 2.0}, 0, ["Flight"])
			and store.stats().components == 4 and store.stats().fields == 134, "independent component and field space")
	_check(not store.define("Flight.f1", 0, 0) and not store.define_group("Flight", {"missing": 3})
			and not store.define("wrong", 0, 0, ["Flight.f1"])
			and not store.spawn({"Flight": null}) and not store.spawn({"region": 7, "Memo.speed": 1.0})
			and not store.spawn({"region": 7, "Flight.f64": 3, "Flight.position": Vector3.INF})
			and not store.spawn({"region": 7, "Flight.unknown": 1}), "no field dependencies or malformed attachments")
	_check(store.compile_query(["paused", "region"]) == first_query and store.read(original, "Flight.f128") == null
			and not store.write(original, "Flight.f128", 55), "late definition preserves old layouts and query identity")
	var main := ["region", "Flight.position", "Flight.velocity", "Flight.f128"]
	var q := store.compile_query(main, [], ["paused"], ["Memo.speed"], ["Flight.position", "Flight.f128"], 3)
	var reversed := main.duplicate()
	reversed.reverse()
	var read_only := store.compile_query(main, [], ["paused"], ["Memo.speed"], [], 3)
	var alias_query := store.compile_query(["Flight.f0", "Flight.f64"], [], [], [], ["Flight.f0"])
	_check(q > 0 and read_only > 0 and q != read_only
			and q == store.compile_query(reversed, [], ["paused"], ["Memo.speed"], ["Flight.f128", "Flight.position"], 3)
			and q != store.compile_query(main, [], ["paused"], ["Memo.speed"], ["Flight.position", "Flight.f128"], 2)
			and alias_query != store.compile_query(["Flight.f0", "Flight.f64"], [], [], [], ["Flight.f64"])
			and store.compile_query(["Flight.f0"]) != store.compile_query(["Flight.f128"])
			and not store.compile_query(["Flight"], [], [], [], ["Flight.position"])
			and not store.compile_query(main, [], [], ["Memo.speed"], ["Memo.speed"]), "qualified permission and policy identity")
	var ids := store.spawn_many(5, {"region": 4, "Flight": null})
	var last := ids[-1]
	_check(store.count(q) == 5 and store.has_component(last, "Flight") and not store.has_component(last, "Flight.f128")
			and store.read(last, "Flight.f128", q) == 128 and store.read(last, "Flight.f128", alias_query) == null
			and store.read(last, "Flight.f64", q) == null and store.read(last, "Memo.speed", q) == null
			and store.read(last, "Flight.f64", alias_query) == 64 and store.project(store.compile_query(["Flight"]))[0].columns.is_empty(),
			"membership alone grants no data")
	_check(not store.write(last, "Flight.f128", 66, alias_query) and not store.write(last, "Flight.f64", 66, alias_query)
			and not store.write(last, "Flight.f128", 66, read_only) and not store.write(last, "Flight.f128", 66, 0)
			and not store.write_many(ids, "Flight.f128", PackedInt64Array([1, 2, 3, 4, 5]), alias_query)
			and store.read(last, "Flight.f128") == 128 and store.write(last, "Flight.f128", 900, q)
			and store.integrate(read_only, "Flight.position", "Flight.velocity", 1.0) < 0
			and store.integrate(q, "Flight.position", "Flight.velocity", 1.0) == 5, "denied aliases and typed integration")
	var blocked := store.spawn({"region": 4, "Flight.f128": 51, "paused": null})
	_check(not store.write_many(PackedInt64Array([last, blocked]), "Flight.f128", PackedInt64Array([1, 2]), q)
			and store.read(last, "Flight.f128") == 900 and store.read(blocked, "Flight.f128") == 51
			and store.read(blocked, "Flight.f128", q) == null, "late row denial rejects entire scatter")
	_check(store.destroy(ids[0]) and store.read(last, "Flight.f128") == 900
			and store.change(last, {"Memo.speed": 3.5}, []) and store.read(last, "Memo.speed", q) == 3.5
			and store.read(last, "Flight.position") == Vector3.RIGHT and store.read(last, "Flight.f128") == 900,
			"all fields survive cross-block swap and relocation")
	_check(not store.change(last, {}, ["Flight.f0"]) and not store.change(last, {}, ["Flight"])
			and not store.change(last, {"Flight.f0": 4}, []) and not store.change(last, {}, ["region"])
			and store.read(last, "Flight.f0") == 0 and store.read(last, "Memo.speed") == 3.5, "rollback retains dependencies")
	var optional := 0
	for batch in store.project(q):
		_check(batch.columns.has("Flight.position") and not batch.columns.has("Flight.timer")
				and not batch.columns.has("Flight.f64"), "projection cannot see a sibling")
		if batch.columns.has("Memo.speed"):
			optional += batch.ids.size()
			batch.columns[&"Memo.speed"][0] = 99.0
	_check(optional == 1 and store.read(last, "Memo.speed") == 3.5
			and store.count(store.compile_query(["region"], ["Memo", "paused"])) == 3, "optional and any match by component")
	var work := store.compile_query(["region", "Flight.f128", "Flight.timer"], [], ["paused"], [], ["Flight.timer"], 3)
	_check(store.select_due(work, "Flight.f128", 0).is_empty() and store.select_due(work, "Flight.f0", 1000).is_empty()
			and store.write_many(PackedInt64Array([last]), "Flight.f128", PackedInt64Array([0]), q)
			and store.select_due(work, "Flight.f128", 0) == PackedInt64Array([last]), "high deadline invalidation")
	_check(store.countdown(work, "Flight.timer", 1.0, "region", 4).size() == 4
			and store.countdown(work, "Flight.timer", 1.0, "region", 4).is_empty()
			and store.write(last, "Flight.timer", 0.25, work)
			and store.countdown(work, "Flight.timer", 0.25) == PackedInt64Array([last]), "high timer invalidation")
	_check(store.defer_change(last, {}, ["region"]) and store.defer_change(last, {}, ["Memo", "Flight"])
			and not store.restore(store.snapshot()) and store.flush_changes() == 1
			and store.read(last, "Flight.position") == null and store.read(last, "Memo.speed") == null
			and store.change(last, {"Flight.velocity": Vector3.UP}, []) and store.read(last, "Flight.timer") == 0.5
			and store.read(last, "Flight.position") == Vector3.ZERO, "safe point and fresh component defaults")
	var key := store.spawn({"region": 7, "Flight.f128": 42, "Memo.speed": 0.1}, "new")
	var saved: Dictionary = bytes_to_var(var_to_bytes(store.snapshot()))
	_check(saved.rows.size() == 2 and saved.versions.Flight == 0 and not saved.versions.has("Flight.f128")
			and saved.rows[1].values.size() == 1, "snapshot uses component names without transient contents")
	var broken := saved.duplicate(true)
	broken.rows[1].values["Flight.f128"] = 12
	_check(not store.restore(broken) and store.read(key, "Flight.f128") == 42 and store.alive(original),
			"failed restore preserves original generation")
	_check(store.restore(saved) and not store.alive(key) and store.count(q) == 1
			and store.read(store.resolve_key("new"), "Memo.speed", q) == 2.0
			and store.read(store.resolve_key("new"), "Flight.f128", q) == 128
			and store.select_due(work, "Flight.f128", 0).is_empty(), "restore resolves fields afresh and resets row masks")
	_wide_processors(store)


func _wide_processors(store: SlimeECS) -> void:
	_check(store.define("agent", null, 0) and store.define("view", 0, 0)
			and store.define("scheduled", 0, 0, ["view"]) and store.define("actor_phase", 0, 0, ["scheduled"])
			and store.define("decision_tick", -1, 0, ["actor_phase"]) and store.define("pose_elapsed", 0.0, 0, ["actor_phase"])
			and store.define("order_left", 0.0, 0, ["region"]) and store.define("order_elapsed", 0.0, 0, ["region"])
			and store.define("flight_time", 0.0, 0, ["agent", "view"]), "late processor fields")
	_order_clocks(store)
	var actor := ["agent", "view", "scheduled", "actor_phase"]
	var base := store.compile_query(actor)
	var writes := ["decision_tick", "pose_elapsed"]
	var clocks := store.compile_query(actor + writes, [], [], [], writes)
	var denied := store.compile_query(actor + writes, [], [], [], ["pose_elapsed"])
	var rates := [60, 30, 10, 1, 0]
	_check(store.configure_actors(base, 4.0, 64.0, {"routine": rates, "pose": rates}), "schedule on high columns")
	var host := Node3D.new()
	root.add_child(host)
	var notifier := VisibleOnScreenNotifier3D.new()
	host.add_child(notifier)
	var id := store.spawn_actor(clocks, notifier, 3)
	_check(id and not store.spawn_actor(denied, notifier, 3) and store.near_actor(clocks, id, notifier, 7, Vector3.ZERO) == 1
			and store.begin_actor_decision(denied, id, notifier, 7) < 0 and store.read(id, "decision_tick") == -1
			and store.begin_actor_decision(clocks, id, notifier, 7) >= 0 and store.near_actor(clocks, id, notifier, 7, Vector3.ZERO) == 0,
			"late decision writes require permission")
	var flight := store.compile_query(["agent", "view", "flight_time"], [], [], [], ["flight_time"])
	var route := Curve3D.new()
	route.add_point(Vector3.ZERO)
	route.add_point(Vector3.RIGHT)
	var output := []
	output.resize(6)
	_check(store.change(id, {"flight_time": 0.0}, [])
			and not store.step_flight(clocks, id, host, route, null, 0.125, false, 0.0, 1.0, 5.0, 1.0, output)
			and store.step_flight(flight, id, host, route, null, 0.125, false, 0.0, 1.0, 5.0, 1.0, output)
			and store.read(id, "flight_time") == 0.125 and output[0] == 0.125
			and store.read(id, "decision_tick") == 7, "late flight columns after relocation")
	host.free()


func _unmounted_restore() -> void:
	var store := _world()
	_check(store.define(&"rng_state", 0, 1), "persistent RNG column")
	var rng := RandomNumberGenerator.new()
	rng.seed = 2485
	for i in 13:
		rng.randi()
	var id: int = store.spawn({&"rng_state": rng.state, &"heat": 0.5, &"sleep": null}, "den/animal")
	var snapshot: Dictionary = bytes_to_var(var_to_bytes(store.snapshot()))
	var expected := PackedInt64Array()
	for i in 64:
		expected.append(rng.randi())
	_check(store.restore(snapshot) and not store.alive(id), "reload without a view")
	var fresh: int = store.resolve_key("den/animal")
	var resumed := RandomNumberGenerator.new()
	resumed.state = store.read(fresh, &"rng_state")
	var values := PackedInt64Array()
	for i in 64:
		values.append(resumed.randi())
	_check(values == expected, "resume exact random sequence")
	_check(store.read(fresh, &"heat") == 0.5 and store.has_component(fresh, &"sleep")
			and not snapshot.rows[0].values.has("sleep"), "preserve layout and clock without transient payload")


func _chunk_filters() -> void:
	var both := SlimeECS.FILTER_FRAGMENT | SlimeECS.FILTER_ROW_MASK
	for mode in [0, SlimeECS.FILTER_FRAGMENT, SlimeECS.FILTER_ROW_MASK, both]:
		for capacity in [1, 65, 256, 4096]:
			var store := SlimeECS.new()
			_check(store.configure(capacity) and store.set_chunk_filter(mode), "filter configuration")
			_check(not store.set_chunk_filter(4) and store.chunk_filter_stats().mode == mode, "reject unknown flags")
			store.define(&"decision", 0, 1)
			store.define(&"pose", 0, 1)
			store.define(&"owner", 0, 1)
			store.define(&"excluded", null, 0)
			var query := store.compile_query([&"decision", &"pose", &"owner"], [], [&"excluded"])
			var ids := store.spawn_many(capacity + 5, {&"decision": 60, &"pose": 0, &"owner": 1})
			var last := ids[-1]
			_check(store.select_due(query, &"decision", 59).is_empty(), "no early decisions")
			_check(store.select_due(query, &"pose", 0) == ids, "independent pose schedule, full and tail")
			_check(store.select_due(query, &"decision", 59).is_empty(), "still sleeping")
			var info := store.chunk_filter_stats()
			var skip := bool(mode & SlimeECS.FILTER_FRAGMENT)
			_check(info.examined == (ids.size() if mode == 0 else 0) and info.skipped == (info.ranges if skip else 0),
					"fragment skips all inactive chunks")
			_check(info.reused == (info.ranges if mode == SlimeECS.FILTER_ROW_MASK else 0),
					"mask-only reuse without fragment skip")
			_check(store.select_due(query, &"decision", 60) == ids, "exact deadline")
			_check(store.select_due(query, &"decision", 59).is_empty(), "rewind invalidates future bits")
			store.write(last, &"owner", 2)
			var wake := PackedInt64Array([ids[0], last])
			if capacity > 64:
				wake.insert(1, ids[63])
				wake.insert(2, ids[64])
				wake.insert(3, ids[maxi(65, capacity - 1)])
			var ticks := PackedInt64Array()
			ticks.resize(wake.size())
			ticks.fill(12)
			_check(store.write_many(wake, &"decision", ticks), "batch wake after summary")
			_check(store.select_due(query, &"decision", 12, &"owner", 2) == PackedInt64Array([last]),
					"foreign region excluded")
			_check(store.select_due(query, &"decision", 12) == wake, "word boundaries, sparse, tail")
			info = store.chunk_filter_stats()
			_check(info.selected == wake.size() and (info.words > 0) == bool(mode & SlimeECS.FILTER_ROW_MASK),
					"mask path actually ran")
			_check(store.select_due(query, &"decision", 59) == wake and store.select_due(query, &"decision", 60) == ids,
					"expire a nonempty mask at the next deadline")
			store.write(last, &"owner", 3)
			_check(store.select_due(query, &"decision", 60, &"owner", 2).is_empty(),
					"cached all-selected mask cannot leak into another region")
			_check(store.select_due(store.compile_query([&"pose"]), &"decision", 60).is_empty(),
					"query cannot reach undeclared field")
			store.select_due(query, &"decision", 1)
			store.write(ids[1], &"decision", 1)
			_check(store.select_due(query, &"decision", 1) == PackedInt64Array([ids[1]]), "immediate wake")
			store.write(ids[1], &"decision", 70)
			store.select_due(query, &"decision", 1)
			store.write(last, &"decision", 1)
			store.destroy(ids[1])
			_check(store.select_due(query, &"decision", 1) == PackedInt64Array([last]), "swap across chunks")
			store.change(last, {&"excluded": null}, [])
			_check(store.select_due(query, &"decision", 1).is_empty(), "migrated out")
			store.change(last, {}, [&"excluded"])
			_check(store.select_due(query, &"decision", 1) == PackedInt64Array([last]), "migrated back")


func _koi_ranges() -> void:
	const Activity := preload("res://scripts/activity/runtime.gd")
	const School := preload("res://scripts/biomes/lake/school.gd")
	var store := Activity.new_store()
	store.configure(65)
	store.set_chunk_filter(SlimeECS.FILTER_FRAGMENT | SlimeECS.FILTER_ROW_MASK)
	var fields := Activity.LakeFields.new()
	var key := fields.key
	var query := fields.query(store, 3)
	var initial: int = store.stats().get("lake_lookups", -1)
	_check(fields.query(store, 3) == query and fields.query(store, 0) != query, "processor query cache and filter")
	var compiled: int = store.stats().get("lake_lookups", -1)
	var groups: Array[PackedInt64Array] = []
	var row := fields.state.duplicate()
	row.merge(fields.inputs)
	for total in [1, 10, 100]:
		while groups.size() < total:
			var members := PackedInt64Array()
			row[&"region"] = groups.size() + 1
			for i in 30:
				row[key.order] = i
				row[key.member] = i % 3
				members.append(store.spawn(row))
			groups.append(members)
		var examined := 0
		var validated := 0
		for index in total:
			var ids := groups[index]
			var batch := School.new().step(store, query, index + 1, ids, 0.125, [], [])
			var info := store.chunk_filter_stats()
			_check(batch.size() == ids.size() * School.Row.STRIDE and info.selected == ids.size(),
					"complete koi range")
			examined += info.examined
			validated += info.validated
		_check(examined == total * 30 and validated == total * 60, "region-local linear visits %d" % total)
		_check(store.read(groups[-1][0], key.clock) == 0.125, "single region advance")
	if initial >= 0 and OS.get_environment("SLIME_ECS_LAKE_RESOLVE") != "runtime":
		_check(compiled > initial and store.stats().lake_lookups == compiled, "no region-dependent query resolution")
	var wrong := groups[1].duplicate()
	wrong[-1] = groups[2][-1]
	var t: float = store.read(wrong[0], key.clock)
	_check(School.new().step(store, query, 2, wrong, 1.0, [], []).is_empty()
			and store.read(wrong[0], key.clock) == t, "late foreign handle rejects the whole range")
	# Prime a different query's all-zero masks, then let the school write
	# through its checked batch. Only the first region wakes again.
	for field in [key.clock, key.speed]:
		var timer := store.compile_query([field], [], [], [], [field], 3)
		_check(store.countdown(timer, field, 10.0).size() == 3000
				and store.countdown(timer, field, 10.0).is_empty(), "cache zero lake timers")
	_check(not School.new().step(store, query, 1, groups[0], 0.125, [], []).is_empty(), "restart one school")
	for field in [key.clock, key.speed]:
		var timer := store.compile_query([field], [], [], [], [field], 3)
		_check(store.countdown(timer, field, 1.0) == groups[0], "lake write invalidates %s mask" % field)


func _shared_commands() -> void:
	var store := preload("res://scripts/activity/runtime.gd").new_store()
	var a := store.spawn({&"region": 1})
	var b := store.spawn({&"region": 2})
	var regions := store.compile_query([&"region"])
	_check(store.defer_destroy(a) and store.defer_change(b, {&"spent": 1}, [])
			and store.defer_change(a, {&"spent": 1}, []), "queue interleaved regions")
	_check(store.count(regions) == 2 and not store.has_component(b, &"spent"),
			"readers see original layout until owner commits")
	_check(store.flush_changes() == 2 and not store.alive(a) and store.read(b, &"spent") == 1
			and store.flush_changes() == 0, "reject stale write without replaying valid commands")


func _query_policies() -> void:
	var store := SlimeECS.new()
	store.define(&"next", 0, 1)
	store.define(&"owner", 0, 1)
	store.define(&"timer", 0.0, 1)
	var names := [&"next", &"owner", &"timer"]
	var queries := PackedInt64Array()
	for mode in range(-1, 4):
		var q := store.compile_query(names, [], [], [], [&"timer"], mode)
		_check(q > 0 and not q in queries and q == store.compile_query(names, [], [], [], [&"timer"], mode),
				"policy is part of immutable query identity")
		queries.append(q)
	_check(store.compile_query(names, [], [], [], [&"timer"]) == queries[0]
			and not store.compile_query(names, [], [], [], [&"timer"], 4)
			and not store.compile_query(names, [], [], [], [&"timer"], -2)
			and store.stats().queries == 5, "legacy default and invalid policies")
	var a := store.spawn({&"next": 10, &"owner": 1, &"timer": 1.0}, "a")
	var b := store.spawn({&"next": 11, &"owner": 2, &"timer": 2.0}, "b")
	var data := store.snapshot()
	for default_mode in [3, 0]:
		_check(store.set_chunk_filter(default_mode), "change store default")
		for i in [4, 1, 0, 3, 2]:
			var policy: int = default_mode if i == 0 else i - 1
			var q := queries[i]
			_check(store.select_due(q, &"next", 9).is_empty() and store.chunk_filter_stats().mode == policy,
					"independent effective query policy")
			_check(store.select(q).size() == 2 and store.count(q) == 2, "selection remains unfiltered")
			_check(store.countdown(q, &"timer", 0.25, &"owner", 1).is_empty()
					and store.chunk_filter_stats().mode == policy, "timer query policy")
			_check(store.read(a, &"timer") == 0.75 and store.read(b, &"timer") == 2.0, "timer region guard")
			_check(store.countdown(q, &"timer", 1.0, &"owner", 1) == PackedInt64Array([a])
					and store.countdown(q, &"timer", 1.0, &"owner", 1).is_empty(), "timer expires once")
			store.write(a, &"timer", 1.0)
		_check(store.restore(data), "restore with policy queries")
		a = store.resolve_key("a")
		b = store.resolve_key("b")
	var q := queries[4]
	store.countdown(q, &"timer", 4.0)
	store.countdown(q, &"timer", 1.0)
	store.countdown(q, &"timer", 1.0)
	_check(store.chunk_filter_stats().skipped == 1, "quiet timer block skipped")
	store.write_many(PackedInt64Array([b]), &"timer", PackedFloat64Array([0.25]))
	_check(store.countdown(q, &"timer", 0.5) == PackedInt64Array([b]), "bulk timer wake invalidates summary")


func _meadow_processor(mode: int) -> void:
	var store := preload("res://scripts/activity/runtime.gd").new_store()
	_check(store.configure(2), "small processor blocks")
	var columns := [&"region", &"tree_order", &"tree_position", &"tree_shake", &"regrow"]
	var readonly := store.compile_query(columns, [], [], [], [&"regrow"])
	var query := store.compile_query(columns, [], [], [], [&"tree_shake", &"regrow"], mode)
	var row := {&"region": 1, &"tree_order": 0, &"tree_position": Vector3.ZERO,
			&"tree_shake": 0.75, &"regrow": 0.5}
	var removed := store.spawn(row)
	row.tree_order = 1
	row.tree_position = Vector3(64, 0, 0)
	var edge := store.spawn(row)
	row.region = 2
	var foreign := store.spawn(row)
	row.region = 1
	row.tree_order = 2
	row.tree_position = Vector3(64.01, 0, 0)
	var far := store.spawn(row)
	row.tree_order = 3
	row.tree_position = Vector3.ZERO
	row.tree_shake = 0.125
	var last := store.spawn(row)
	_check(store.destroy(removed) and store.defer_destroy(foreign), "swap and defer")
	_check(store.step_meadow(readonly, 1, 0.25, Vector3.ZERO, 4096).is_empty()
			and store.step_meadow(query, 1, NAN, Vector3.ZERO, 4096).is_empty()
			and store.read(edge, &"regrow") == 0.5 and store.read(last, &"tree_shake") == 0.125,
			"processor rejects partial writes and invalid input before mutation")
	var batch := store.step_meadow(query, 1, 0.25, Vector3.ZERO, 4096)
	_check(store.chunk_filter_stats().mode == mode, "meadow query policy")
	_check(batch.size() == 3 and batch[0].is_empty() and batch[1] == PackedInt64Array([1, 3])
			and batch[2] == PackedFloat64Array([0.5, 0.0]), "inclusive boundary and stable pose pairs")
	_check(store.read(far, &"tree_shake") == 0.5 and store.read(far, &"regrow") == 0.25
			and store.read(foreign, &"regrow") == 0.5 and store.read(foreign, &"tree_shake") == 0.75,
			"far clocks advance, foreign clocks untouched")
	batch = store.step_meadow(query, 1, 0.25, Vector3(65, 0, 0), 4096)
	_check(batch.size() == 3 and batch[0].size() == 3 and batch[0].has(2)
			and batch[1] == PackedInt64Array([1, 2]) and batch[2] == PackedFloat64Array([0.25, 0.25]),
			"reenter with elapsed shake and advance all timers")
	batch = store.step_meadow(query, 1, 1.0, Vector3.ZERO, 4096)
	_check(batch.size() == 3 and batch[0].is_empty() and batch[2].is_empty() and store.flush_changes() == 1
			and not store.alive(foreign), "once-only completion and explicit structural barrier")
	var observer := Vector3(1000, 0, 0)
	for tick in 3:
		batch = store.step_meadow(query, 1, 0.125, observer, 4096)
		_check(batch[0].is_empty() and batch[1].is_empty(), "far quiet block")
	if mode & SlimeECS.FILTER_FRAGMENT:
		_check(store.chunk_filter_stats().skipped == 4, "both clocks skipped on both blocks")
	store.write_many(PackedInt64Array([edge]), &"tree_position", PackedVector3Array([observer + Vector3.RIGHT * 64]))
	batch = store.step_meadow(query, 1, 0.125, observer, 4096)
	_check(batch[1] == PackedInt64Array([1]), "position change refreshes quiet bounds at inclusive radius")
	store.write(edge, &"tree_shake", 0.25)
	store.write(far, &"regrow", 0.125)
	batch = store.step_meadow(query, 1, 0.125, observer, 4096)
	_check(batch[0] == PackedInt64Array([2]) and batch[2] == PackedFloat64Array([0.125]),
			"hidden growth and visible shake both wake on a write")
	store.step_meadow(store.compile_query(columns, [], [], [], [&"tree_shake", &"regrow"], 0),
			1, 0.125, observer, 4096)
	batch = store.step_meadow(query, 1, 0.125, observer, 4096)
	_check(batch[0].is_empty() and batch[2].is_empty(), "another query can expire a cached timer")


func _checked_integrate() -> void:
	var store := _world()
	store.configure(1)
	var move: int = store.compile_query(["position", "velocity"], [], [], [], ["position"])
	var first: int = store.spawn({"position": Vector3.LEFT, "velocity": Vector3.UP}, "first")
	var huge := Vector3(3e38, 0, 0)
	var last: int = store.spawn({"position": huge, "velocity": huge}, "last")
	_check(store.count(move) == 2 and store.count(0) == -1, "query count")
	_check(store.integrate(move, "position", "velocity", 1.0) == -1, "reject late overflow")
	_check(store.read(first, "position") == Vector3.LEFT and store.read(last, "position") == huge
			and store.restore(store.snapshot()), "no partial integration and still restorable")
	var mixed := _world()
	var q: int = mixed.compile_query(["position", "velocity"], [], [], [], ["position"])
	var ids: PackedInt64Array = mixed.spawn_many(4, {"position": Vector3.ZERO, "velocity": Vector3.UP})
	_check(mixed.write(ids[1], "velocity", Vector3(0, 0, -3e38))
			and mixed.integrate(q, "position", "velocity", 2.0) == -1
			and mixed.read(ids[0], "position") == Vector3.ZERO
			and mixed.read(ids[-1], "position") == Vector3.ZERO, "negative overflow within a chunk")
	_check(mixed.integrate(q, "position", "velocity", 1e300) == -1
			and mixed.integrate(q, "position", "velocity", 0.5) == 4, "large step rejected without poisoning rows")
	_check(mixed.write_many(ids, "position", PackedVector3Array([huge, -huge, Vector3.ZERO, Vector3.ZERO]))
			and mixed.write_many(ids, "velocity", PackedVector3Array([-huge, huge, Vector3.UP, Vector3.ZERO]))
			and mixed.integrate(q, "position", "velocity", 1.0) == 4, "large opposite signs can cancel")
	var scatter := _world()
	var moving: int = scatter.compile_query(["position", "velocity"], [], [], [], ["position"])
	var rows: PackedInt64Array = scatter.spawn_many(2, {"position": Vector3.ZERO, "velocity": Vector3.UP})
	_check(scatter.write_many(rows, "velocity", PackedVector3Array([huge, Vector3.RIGHT]))
			and scatter.integrate(moving, "position", "velocity", 1.0) == 2
			and scatter.integrate(moving, "position", "velocity", 1.0) == -1
			and scatter.read(rows[1], "position") == Vector3.RIGHT, "scatter and integrated bounds")
	var timers: int = store.compile_query(["hp", "heat"], [], [], [], ["heat"])
	var a: int = store.spawn({"hp": 1, "heat": 0.5})
	var b: int = store.spawn({"hp": 2, "heat": 0.5})
	_check(store.countdown(timers, "heat", 1.0, "hp", 1) == PackedInt64Array([a])
			and store.read(b, "heat") == 0.5, "only matching owner advances")


func _stress() -> void:
	var store := _world()
	store.configure(7)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2485
	var awake: int = store.compile_query(["hp"], [], ["sleep"])
	var live := PackedInt64Array()
	var reference := {}
	for iteration in 4000:
		var op := rng.randi_range(0, 4)
		if live.is_empty() or op < 2:
			var id: int = store.spawn({"hp": iteration})
			live.append(id)
			reference[id] = iteration
		else:
			var index := rng.randi_range(0, live.size() - 1)
			var id := live[index]
			if op == 2:
				_check(store.destroy(id) and not store.alive(id), "stress destroy")
				live.remove_at(index)
				reference.erase(id)
			else:
				var sleeping: bool = reference[id] < 0
				_check(store.change(id, {} if sleeping else {"sleep": null}, ["sleep"] if sleeping else []),
						"stress tag toggle")
				reference[id] = -1 - reference[id]
		if iteration % 73 == 0:
			var expected := {}
			for id in reference:
				if reference[id] >= 0:
					expected[id] = reference[id]
			for id in store.select(awake):
				_check(expected.has(id) and store.read(id, "hp") == expected[id], "stress query row")
				expected.erase(id)
			_check(expected.is_empty(), "stress missing rows")
	_check(store.destroy_many(live) == live.size() and store.stats().chunks == 0, "stress teardown")
	var limit := SlimeECS.new()
	for i in 63:
		_check(limit.define(str(i), null, 0), "register tag")
	_check(not limit.define("overflow", null, 0) and limit.spawn({"62": null}) > 0, "signature capacity")
	const Activity := preload("res://scripts/activity/runtime.gd")
	for grouped in [false, true]:
		var world := Activity.new_store(Activity.LakeFields.new(grouped))
		var stable := world.compile_query([&"region"])
		var held := world.spawn({&"region": 42})
		_check(world.stats().components == (23 if grouped else 34) and world.stats().fields == 31,
				"world signature and independent fields")
		for i in (40 if grouped else 29):
			_check(world.define("reserved%d" % i, null, 0), "world membership headroom")
		_check(not world.define("excess", null, 0) and not world.define_group("Extra", {"x": 0})
				and not world.compile_query(["excess"]) and not world.spawn({"excess": null})
				and world.select(stable) == PackedInt64Array([held]), "capacity rejection preserves compiled world queries")


func _persistence(ecs: RefCounted) -> void:
	var a: int = ecs.spawn({"position": Vector3.UP, "velocity": Vector3.LEFT, "friend": 0}, "a")
	var b: int = ecs.spawn({"friend": a, "hp": 13}, "b")
	_check(ecs.write(a, "friend", b) and ecs.spawn({"hp": 7}, "a") == 0, "persistent keys")
	ecs.spawn({"hp": 22})
	var before: int = ecs.compile_query(["friend"])
	_check(ecs.snapshot(0).is_empty() and ecs.snapshot(ecs.compile_query(["position"])).is_empty(),
			"invalid filter or cross-selection reference")
	var excluded: int = ecs.spawn({"heat": 5.0}, "other")
	var data: Dictionary = bytes_to_var(var_to_bytes(ecs.snapshot(before)))
	_check(not data.versions.has("heat") and ecs.alive(excluded) and ecs.snapshot().rows.size() == 3,
			"query snapshot excludes foreign rows and schema")
	ecs.destroy(excluded)
	_check(data.rows.size() == 2, "temporary skipped")
	for failure in ["duplicate", "missing", "version", "unknown", "wrong_type"]:
		var bad := data.duplicate(true)
		match failure:
			"duplicate": bad.rows.append(bad.rows[0])
			"missing": bad.rows[0].values.friend = "gone"
			"version": bad.versions.hp += 1
			"unknown": bad.rows[0].values.other = 42
			"wrong_type": bad.rows[1].values.hp = Vector3.UP
		_check(not ecs.restore(bad) and ecs.read(a, "friend") == b and ecs.alive(b), failure)
	var due: int = ecs.compile_query(["hp", "friend"])
	ecs.set_chunk_filter(3)
	ecs.write(b, "hp", 99)
	_check(ecs.select_due(due, "hp", 13).is_empty(), "cache before restore")
	_check(ecs.restore(data) and not ecs.alive(a) and not ecs.alive(b), "fresh handles")
	_check(ecs.select(before).size() == 2 and ecs.stats().capacity == 64, "reindex queries on restore")
	var first: int = ecs.resolve_key("a")
	var second: int = ecs.resolve_key("b")
	_check(ecs.select_due(due, "hp", 13) == PackedInt64Array([second]), "restore drops summary and old bits")
	_check(ecs.read(first, "friend") == second and ecs.read(second, "friend") == first, "cycle")
	_check(ecs.read(first, "velocity") == Vector3.RIGHT and ecs.read(second, "hp") == 13, "defaults and data")
	_check(ecs.destroy(second) and ecs.snapshot().is_empty(), "reject dangling reference")
