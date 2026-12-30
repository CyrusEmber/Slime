extends SceneTree

## Every case starts with a fresh store. The serial actor is the motion reference.
const Activity := preload("res://scripts/activity/runtime.gd")
const School := preload("res://scripts/biomes/lake/school.gd")
const Actor := preload("res://scripts/biomes/lake/actor.gd")
const Schedule := preload("res://scripts/activity/schedule.gd")
const GROUPS := {
	&"KoiSchoolMember": [&"order", &"member", &"origin", &"surface"],
	&"LakeMotion": [&"position", &"speed", &"yaw", &"phase"],
	&"KoiBehavior": [&"action", &"elapsed", &"clock", &"cooldown", &"flee", &"fed"],
}

var _ok := true


func _check(valid: bool, label: String) -> void:
	if not valid:
		push_error(label)
		_ok = false


func _initialize() -> void:
	var previous := OS.get_environment("SLIME_ECS_LAKE_LOOKUPS")
	OS.set_environment("SLIME_ECS_LAKE_LOOKUPS", "1")
	for grouped in [false, true]:
		var fields := Activity.LakeFields.new(grouped)
		var defaults := fields.inputs.duplicate()
		defaults.merge(fields.state)
		for group in GROUPS:
			for suffix in GROUPS[group]:
				var expected := StringName((group + "." if grouped else "koi_") + suffix)
				_check(fields.key[suffix] == expected and defaults.erase(expected), "Missing or repeated field " + suffix)
		_check(defaults.is_empty(), "Unmapped koi value")
		var store := Activity.new_store(fields)
		_check(store.configure(1) and store.stats().fields == 31 and store.stats().components == (23 if grouped else 34)
				and bool(store.compile_query([&"LakeMotion"])) == grouped
				and bool(store.compile_query([&"koi_speed"])) != grouped, "one layout per store")
		_replay(store, fields)
		_check(store.stats().column_bytes == 140, "three vectors, eleven scalars, region and handle")
		if grouped:
			_wide_motion(fields)
	_late_school()
	OS.set_environment("SLIME_ECS_LAKE_LOOKUPS", previous)
	print("PASS_lake_reference=", _ok)
	quit(0 if _ok else 1)


func _wide_motion(fields: Activity.LakeFields) -> void:
	# Both fields exceed 63. Speed and position share a bit in any truncated mask.
	var store := SlimeECS.new()
	var padding := {}
	var motion := {&"position": Vector3.ZERO}
	for i in 63:
		padding["p%d" % i] = 0
		motion["m%d" % i] = 0
	motion.merge(Activity.LakeFields.MOTION)
	_check(store.define_group("Padding", padding) and store.define(&"region", 0, 0)
			and store.define_group(&"KoiSchoolMember", Activity.LakeFields.SCHOOL, 0, [&"region"])
			and store.define_group(&"LakeMotion", motion)
			and store.define_group(&"KoiBehavior", Activity.LakeFields.BEHAVIOR, 0, [&"KoiSchoolMember", &"LakeMotion"]),
			"wide lake schema")
	_check(not store.spawn({"KoiSchoolMember": null}) and not store.spawn({"KoiBehavior": null})
			and not store.spawn({"region": 1, "KoiSchoolMember": null, "KoiBehavior": null})
			and not store.spawn({"region": 1, "LakeMotion": null, "KoiBehavior": null}), "school dependencies")
	var independent := store.spawn({"LakeMotion": null})
	_check(independent and store.destroy(independent) and store.define("agent", null, 0), "independent motion lifetime")
	var bird := store.spawn({"agent": null, "region": 1, "LakeMotion": null})
	var read_speed := store.compile_query(["LakeMotion.speed"], [], [], [], ["LakeMotion.speed"])
	_check(bird and store.write(bird, "LakeMotion.speed", 1.25, read_speed)
			and store.read(bird, "LakeMotion.position", read_speed) == null
			and not store.write(bird, "LakeMotion.position", Vector3.UP, read_speed)
			and store.read(bird, "LakeMotion.position") == Vector3.ZERO
			and store.project(read_speed)[0].columns.keys() == [&"LakeMotion.speed"], "speed grants no position access")
	var writes := [&"LakeMotion.position", &"LakeMotion.speed", &"LakeMotion.yaw", &"LakeMotion.phase"]
	var scoped := store.compile_query([&"agent", &"region"] + writes, [], [&"KoiSchoolMember", &"KoiBehavior"], [], writes)
	var pose := [null, null, null]
	_check(store.step_swan(scoped, 1, bird, Vector3.RIGHT, 1.25, 0.2, pose)
			and pose[0] == Vector3.RIGHT * 0.25 and is_equal_approx(pose[2], 1.5)
			and store.read(bird, "LakeMotion.speed", scoped) == 1.25, "high swan columns retain their units")
	_replay(store, fields)


func _replay(store: SlimeECS, fields: Activity.LakeFields) -> void:
	var key := fields.key
	var writes := fields.state.keys()
	var required := [&"region"] + fields.inputs.keys() + writes
	var query := fields.query(store, 0)
	var restricted := writes.duplicate()
	restricted.erase(key.position)
	var denied := store.compile_query(required, [], [], [], restricted, 0)
	var site := {"species": "koi", "transform": Transform3D.IDENTITY, "surface": 0.0}
	var fish := Actor.new(site)
	var nest := Vector3.RIGHT * 6.0
	var swan := Actor.new({"species": "swan", "transform": Transform3D(Basis.IDENTITY, nest),
			"landing": nest + Vector3.RIGHT})
	var row := fields.state.duplicate()
	row.merge(fields.inputs)
	row[&"region"] = 1
	row[key.position] = fish.pos
	var id := store.spawn(row)
	var ids := PackedInt64Array([id])
	var delta := 1.0 / Engine.physics_ticks_per_second
	var target := {"id": 7, "pos": nest, "form": "water", "speed": 0.0, "splash": false}
	var initial: int = store.stats().lake_lookups
	_check(fields.query(store, 0) == query and store.stats().lake_lookups == initial, "reuse compiled access")
	var records := []
	for tick in 12:
		var prior: Vector3 = store.read(id, key.position)
		_check(denied > 0 and denied != query and School.new().step(store, denied, 1, ids, delta, [], []).is_empty()
				and store.read(id, key.position) == prior, "Denied write mutated position")
		var output := School.new().step(store, query, 1, ids, delta, [target], [])
		if output.size() != School.Row.STRIDE:
			_check(false, "Koi batch rejected")
			return
		fish.step(delta, [target], Callable())
		swan.step(delta, [target], Callable())
		var koi := {&"position": store.read(id, key.position), &"speed": store.read(id, key.speed),
				&"yaw": store.read(id, key.yaw), &"phase": store.read(id, key.phase)}
		var bird := {&"position": swan.pos, &"speed": swan._speed, &"yaw": swan.yaw, &"phase": swan.phase}
		_check(fish.pos.is_equal_approx(koi.position) and is_equal_approx(fish._speed, koi.speed)
				and is_equal_approx(fish.yaw, koi.yaw) and is_equal_approx(fish.phase, koi.phase),
				"Native and serial motion differ at step %d" % tick)
		_check(swan.action == "warn" and fish.action == "school", "Species decisions changed")
		records.append([koi, bird])
	_lookup_delta(store, initial, "koi")
	for pair in records:
		for x in [-63.0, 66.0, 74.0]:
			var center: Vector3 = Vector3.RIGHT * x
			var active: bool = pair.any(func(m): return m.position.distance_squared_to(center) <= Schedule.FAR_SQ)
			_check(active == (x < 74.0), "Mixed range replay")

func _lookup_delta(store: SlimeECS, initial: int, label: String) -> void:
	var runtime := OS.get_environment("SLIME_ECS_LAKE_RESOLVE") == "runtime"
	var count: int = store.stats().lake_lookups - initial
	print(label, " compilation=", initial, " execution=", count)
	_check(count > 0 if runtime else (initial > 0 and count == 0), label + " resolution boundary")


func _late_school() -> void:
	var store := SlimeECS.new()
	_check(store.define("agent", null, 0) and store.define("region", 0, 0)
			and store.define_group("LakeMotion", Activity.LakeFields.MOTION), "motion without school")
	var writes := ["LakeMotion.position", "LakeMotion.yaw", "LakeMotion.speed", "LakeMotion.phase"]
	var core := ["agent", "region"]
	var writer := store.compile_query(core + writes, [], [], [], writes)
	var reader := store.compile_query(core, [], [], ["LakeMotion.position"])
	var denied := store.compile_query(core + writes, [], [], [], writes.slice(0, 3))
	var values := {"agent": null, "region": 5, "LakeMotion": null}
	var old := store.spawn(values)
	var bird := store.spawn(values)
	var initial: int = store.stats().lake_lookups
	var out := [null, null, null]
	_check(writer != denied and store.destroy(old) and store.define_group("KoiSchoolMember", Activity.LakeFields.SCHOOL)
			and store.define_group("KoiBehavior", Activity.LakeFields.BEHAVIOR)
			and store.compile_query(core + writes, [], [], [], writes) == writer, "stable after tag addition and swap")
	var ids := PackedInt64Array([bird])
	for i in 6:
		_check(store.step_swan(writer, 5, bird, Vector3.RIGHT, 1, 0.1, out)
				and store.lake_in_range(reader, 5, ids, [null], out[0], 0.0) == 1
				and not store.step_swan(denied, 5, bird, Vector3.LEFT, 1, 0.1, out)
				and not store.step_swan(writer, 5, old, Vector3.RIGHT, 1, 0.1, out), "current ordered motion lease")
	for tag in ["KoiSchoolMember", "KoiBehavior"]:
		_check(store.change(bird, {tag: null}, [])
				and not store.step_swan(writer, 5, bird, Vector3.LEFT, 1, 0.1, out)
				and store.change(bird, {}, [tag]), "late koi exclusion")
	_lookup_delta(store, initial, "swan_and_range")
