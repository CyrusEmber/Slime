extends "res://tests/batch_case.gd"

const Heat := preload("res://scripts/slime_forms/heat_field.gd")
var _passed := true


class Family extends Node3D:
	var catalog := {"oil_reaction": {}}
	var _body_frame := -1


class ThermalProbe extends Node:
	var samples := []
	var power := 0.0

	func emit_heat(field: Heat) -> void:
		field.add_flame(Vector3.ZERO, Vector3.UP, 0.25, power)

	func sample_heat(field: Heat, _delta: float) -> void:
		field.sample(self, Vector3.ZERO, 0.1)
		samples.append(field.power)


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		push_error("Heat snapshot: " + label)
		_passed = false


func _run() -> void:
	_separate_worlds()
	var actor := Node3D.new()
	root.add_child(actor)
	actor.hide()
	_boundaries(actor)
	_differential(actor)
	actor.free()
	print("PASS_heat_snapshot=", _passed)
	_case_done(0 if _passed else 1)


func _separate_worlds() -> void:
	const Runtime := preload("res://scripts/activity/runtime.gd")
	const FamilyHeat := preload("res://scripts/slime_forms/family_heat.gd")
	var families: Array[Family] = []
	var probes: Array[ThermalProbe] = []
	for i in 2:
		var family := Family.new()
		root.add_child(family)
		Runtime.new().attach(family)
		families.append(family)
		var probe := ThermalProbe.new()
		family.add_child(probe)
		probe.add_to_group(Heat.GROUP)
		probe.add_to_group(Heat.RECEIVERS)
		probes.append(probe)
	probes[1].power = 7.0
	for family in families:
		var heat := FamilyHeat.new()
		family.add_child(heat)
		family._body_frame = Engine.get_physics_frames()
		heat._physics_process(1.0 / 60)
	_check(probes[0].samples == [0.0] and probes[1].samples == [7.0],
			"independent heat passes at the same coordinates")
	for family in families:
		family.free()


func _boundaries(actor: Node) -> void:
	var center := Vector3(-4.25, 1.0, 3.5)
	for count in [0, 64, 2048]:
		var field := Heat.new({})
		for i in count:
			var remote := Vector3(80.0 + i, 1.0, -20.0)
			field.add_segment(remote, remote, 0.5, 15.0)
		var at := center + Vector3.RIGHT * 0.5
		field.add_segment(at + Vector3.FORWARD * 6.0, at + Vector3.BACK * 6.0, 0.375, 3.0)
		field.add_segment(center, center, 0.5, 20.0, actor)
		var long := center + Vector3.UP * 0.125
		field.add_segment(long + Vector3.LEFT * 4000.0, long + Vector3.RIGHT * 4000.0, 0.06, 9.0, null, true)
		field.seal()
		var warning := field.sample(actor, center, 0.125, Callable(), 0.125)
		_check(field.power == 9.0 and field.point == Vector3.UP * 0.125 and warning == Vector3.RIGHT * 0.5,
				"radius reaches receiver, spark heats, own source excluded")
		_check(field._near(center, 0.125).size() == 3, "remote sources excluded and long segments deduplicated")
		_check(field.flame_offset(actor, center, 0.124) == Vector3.INF and field.power == 9.0,
				"exact warning radius without changing contact")
		var before := field._sources.size()
		field.add_flame(center, center, 0.25, 15.0)
		_check(field._sources.size() == before, "no new emitter in the current snapshot")
	# Tangency on an exclusive upper AABB face. No other segment may
	# expand this block toward the receiver and hide a missing radius.
	var edge := Heat.new({})
	for i in 16:
		var at := center + Vector3.LEFT * (0.5 + i)
		edge.add_segment(at, at, 0.375, 3.0)
	edge.seal()
	var alert := edge.sample(actor, center, 0.125, Callable(), 0.125)
	_check(edge._near(center, 0.125).size() == 8 and edge.power == 3.0 and alert == Vector3.LEFT * 0.5,
			"upper face includes the source and body radii")
	alert = edge.sample(actor, center, 0.1249, Callable(), 0.1249)
	_check(edge.power == 0.0 and alert == Vector3.INF, "coarse padding does not expand exact reach")
	var ties := Heat.new({})
	for axis in [Vector3.RIGHT, Vector3.LEFT]:
		ties.add_segment(axis, axis, 0.75, 4.0)
	for i in 20:
		ties.add_segment(Vector3.UP * 4, Vector3.UP * 5, 0.25, 6.0)
	ties.seal()
	var nearest := ties.sample(actor, Vector3.ZERO, 0.25, Callable(), 0.25)
	_check(ties.point == Vector3.RIGHT * 0.25 and nearest == Vector3.LEFT, "first contact and last warning on ties")
	ties.sample(actor, Vector3.ZERO, 0.0, func(dir): return 0.4 if dir.x < 0.0 else 0.1)
	_check(ties.point.is_equal_approx(Vector3.LEFT * 0.4), "directional body extent")


func _differential(actor: Node) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2485
	var linear := Heat.new({})
	var local := Heat.new({})
	for i in 256:
		var at := _point(rng)
		var to := at if i % 3 == 0 else at + _point(rng) * 0.7
		var radius := rng.randf_range(0.01, 1.0)
		for field in [linear, local]:
			field.add_segment(at, to, radius, 1 + i % 5, actor if i % 11 == 0 else null, i % 4 == 0)
	linear.seal(false)
	local.seal()
	for i in 128:
		var at := _point(rng)
		var radius := rng.randf_range(0.15, 0.9)
		var margin := radius + 0.8
		linear.sample(actor, at, radius)
		var expected := linear.flame_offset(actor, at, margin)
		var actual := local.sample(actor, at, radius, Callable(), margin)
		_check(local.power == linear.power and local.point == linear.point and expected == actual
				and local.flame_offset(actor, at, margin) == expected, "contact and warning at sample %d" % i)


func _point(rng: RandomNumberGenerator) -> Vector3:
	return Vector3(rng.randf_range(-15, 15), rng.randf_range(-1, 1), rng.randf_range(-15, 15))
