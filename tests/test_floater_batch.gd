extends "res://tests/batch_case.gd"
## Exercise the Island eligibility rules without a render device or a wave simulation.
const Water := preload("res://scripts/environment/rigid_water_body.gd")
const Visibility := preload("res://scripts/environment/water_visibility.gd")
const Queries := preload("res://scripts/activity/physics_batch.gd")
const Floating := preload("res://scripts/environment/crest_floating.gd")


class Host extends "res://scripts/environment/crest_host.gd":
	func _ready() -> void:
		set_process(false)


class Targets extends Node3D:
	var target: Node3D
	var sea: Host
	var level := 0.0

	func submit_body() -> void:
		pass

	func body_center() -> Vector3:
		return global_position


class TestPickup extends RigidBody3D:
	var water_motion: Water
	var kind := "oats"
	var collect_only := false


class Contact extends Water:
	var hits := 0

	func step(_delta: float, pickup := false) -> bool:
		hits += int(pickup)
		return true


var passed := true


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		passed = false
		push_error(label)


func _time(items: Array[Water], count: int, use_batch: bool) -> float:
	var samples := PackedFloat64Array()
	var resting := 0
	for series in 5:
		var start := Time.get_ticks_usec()
		for repeat in 100:
			var batch := Water.PickupBatch.new() if use_batch else null
			for i in count:
				items[i].pickup_touches_water(batch)
				resting += int(items[i]._resting)
		samples.append((Time.get_ticks_usec() - start) * 0.01)
	_check(resting == 500 * count, "all distant pickups are resting")
	samples.sort()
	return samples[2]


func _pass(items: Array[Water], bodies: Array[RigidBody3D], settled: Water.DryPickups) -> PackedInt32Array:
	var active := settled.select(bodies)
	for index in active:
		items[index].pickup_touches_water(settled.view)
	return active


func _dormant(items: Array[Water], field: Targets, camera: Camera3D) -> void:
	var queries := Water.DryPickups.new()
	if OS.get_environment("SLIME_REQUIRE_ACTIVITY_NATIVE") == "1" and OS.get_environment("SLIME_DRY_PICKUPS") != "0":
		_check(queries.enabled, "native active pickup filter is available")
	var bodies: Array[RigidBody3D] = []
	for item in items:
		item.dry_pickups = queries
		item.clear_rest()
		item._body.sleeping = true
		bodies.append(item._body)
	var host := field.sea
	host.presentation_interval = 1
	camera.global_position = Vector3.ZERO
	field.global_position = Vector3.ZERO
	host.crest_preview.reported_displacement = Vector2.ZERO
	_check(_pass(items, bodies, queries).size() == items.size(), "first pass owns forgetting")
	if not queries.enabled:
		_check(_pass(items, bodies, queries).size() == items.size() and queries.samples.is_empty(),
				"ordinary water checks without a native filter")
		return
	_check(queries.samples.size() == items.size() and _pass(items, bodies, queries).is_empty(), "unchanged dry sleepers")
	var key := bodies[0].get_instance_id()
	camera.global_position.x = 0.01
	_check(host.remote_floater(bodies[0]) and _pass(items, bodies, queries).is_empty(),
			"height still places the camera outside 80 m")
	camera.global_position.y = bodies[0].global_position.y
	_check(not host.remote_floater(bodies[0]), "79.99 m eye separation")
	_check(_pass(items, bodies, queries) == PackedInt32Array([0]) and host.crest_preview._requests.has(key),
			"camera enters 80 m in this step")
	camera.global_position.x = 0.0
	_check(_pass(items, bodies, queries) == PackedInt32Array([0]) and not host.crest_preview._requests.has(key),
			"same step at boundary is not a duplicate forget")
	field.global_position = bodies[0].global_position - Vector3.RIGHT * 24.0
	_check(_pass(items, bodies, queries).is_empty(), "player exactly 24 m away")
	field.global_position.x += 0.01
	_check(_pass(items, bodies, queries) == PackedInt32Array([0]), "player enters range")
	field.global_position = Vector3.ZERO
	_pass(items, bodies, queries)
	host.crest_preview.reported_displacement.y = 1.0
	_check(_pass(items, bodies, queries).size() == items.size() and queries.samples.is_empty(),
			"rising wave at the bottom, even while asleep")
	host.crest_preview.reported_displacement = Vector2.ZERO
	_pass(items, bodies, queries)
	bodies[1].sleeping = false
	bodies[3].position.y = 0.2
	bodies[5].freeze = true
	_check(_pass(items, bodies, queries) == PackedInt32Array([1, 3]), "wake, motion and ownership in order")
	bodies[1].sleeping = true
	bodies[3].position.y = 2.0
	bodies[5].freeze = false
	bodies[5].sleeping = true
	_pass(items, bodies, queries)
	host.switching = true
	_check(_pass(items, bodies, queries).size() == items.size() and queries.samples.is_empty(), "switch forces exact sampling")
	host.switching = false
	items[0].dry_pickups = null
	items[1]._crest.fraction = 0.2
	host.presentation_interval = Visibility.HIDDEN_INTERVAL
	_pass(items, bodies, queries)
	_check(not queries.samples.has(bodies[0]) and not queries.samples.has(bodies[1]),
			"soaking, visible offsets and wet pickups stay with the owner")
	items[1]._crest.fraction = 0.0
	items[0].dry_pickups = queries
	for item in items:
		item.clear_rest()
	_check(queries.samples.is_empty(), "release erases quiet entries")
	host.presentation_interval = 1
	if "--profile" in OS.get_cmdline_user_args():
		for count in [6, 12, 30]:
			var group: Array[RigidBody3D] = bodies.slice(0, count)
			for value in [false, true, true, false]:
				for item in items:
					item.clear_rest()
				queries.enabled = value
				_pass(items, group, queries)
				var start := Time.get_ticks_usec()
				for repeat in 600:
					_pass(items, group, queries)
				print("DRY_US n=", count, " enabled=", value, " cost=", (Time.get_ticks_usec() - start) / 600.0)


func _detailed(field: Targets) -> void:
	var backend := Queries.simulation
	if not backend:
		return
	var preview := field.sea.crest_preview
	preview.tuning.lift = {"model": 0}
	preview.floating = Floating.settings({"_Probes": [
			{"_Weight": 2.0, "_Position": Vector3(1, 0, 0)},
			{"_Weight": 1.0, "_Position": Vector3(-1, 0, 0)},
			{"_Weight": 1.0, "_Position": Vector3(0, 0, 2)}],
			"_MaximumBuoyancyForce": 10000.0, "_BuoyancyForceStrength": 6.0})
	var bodies: Array[RigidBody3D] = []
	var fractions: Array[float] = []
	for mode in [null, backend]:
		Queries.simulation = mode
		var body := RigidBody3D.new()
		body.collision_layer = 0
		body.collision_mask = 0
		body.gravity_scale = 0.0
		var collider := CollisionShape3D.new()
		collider.shape = SphereShape3D.new()
		body.add_child(collider)
		root.add_child(body)
		bodies.append(body)
		var motion := Water.new()
		motion.configure(body, collider, {}, 1.0, 3.0, field)
		for i in 3:
			preview.sample_fields(body, Vector2.ZERO, 0.5, i)
			preview._samples[preview.probe_key(body, i)] = {
				"AnimatedWavesLod": Vector4(0, 0.35 - i * 0.12, 0, 0),
				"DepthLod": Vector4.ONE, "ClipLod": Vector4(1, 0, 0, 0) if i == 2 else Vector4.ZERO}
		_check(motion.step(1.0 / 60, true), "detailed support")
		fractions.append(motion.submerged_fraction())
		_check(preview._requests[preview.probe_key(body, 0)].position == Vector2(0.2, 0), "probe offset")
	await physics_frame
	await physics_frame
	_check(fractions[0] == fractions[1] and fractions[0] > 0.0, "same immersion")
	_check(bodies[0].linear_velocity == bodies[1].linear_velocity and bodies[0].linear_velocity.y > 0.0
			and bodies[0].angular_velocity == bodies[1].angular_velocity
			and bodies[0].angular_velocity.z != 0.0, "same lift and torque")
	for body in bodies:
		preview.forget_body(body)
		body.free()


func _pickup_steps(field: Targets) -> void:
	if not Queries.pickups:
		_check(OS.get_environment("SLIME_REQUIRE_ACTIVITY_STEPS") != "1", "Native pickup steps available")
		return
	var preview := field.sea.crest_preview
	var items := []
	var expected := []
	var specials := []
	var dry := Water.DryPickups.new()
	for i in 6:
		var body := TestPickup.new()
		var collider := CollisionShape3D.new()
		collider.shape = SphereShape3D.new()
		body.add_child(collider)
		root.add_child(body)
		body.position = Vector3(i, 0.5 if i == 2 else 0.2, -i)
		items.append(body)
		var motion := Contact.new()
		motion.passive = true
		motion.configure(body, collider, {}, 1.0, 3.0, field)
		motion.dry_pickups = dry if i < 5 else null
		body.water_motion = motion
		if i < 4:
			preview.sample_fields(body, Vector2.ZERO, 0.1)
			preview._samples[body.get_instance_id()] = {"ClipLod": Vector4(0.5 if i == 1 else 0.0, 0, 0, 0),
					"AnimatedWavesLod": Vector4.ZERO, "DepthLod": Vector4.ZERO if i == 3 else Vector4.ONE}
		expected.append(motion.pickup_touches_water())
		if i == 4:
			preview.forget_body(body)
		elif i < 4:
			preview._requests[body.get_instance_id()].position = Vector2.INF
		motion.flow_velocity = Vector3.RIGHT
	Queries.pickups.pickup_step(items, PackedInt32Array([5, 1, 2, 4, 3, 0]), null, 1.0 / 60,
			func(item): specials.append(item))
	_check(specials == [items[5]], "Special pickup stays with the owner")
	for i in 5:
		var item: TestPickup = items[i]
		var motion: Contact = item.water_motion
		_check(motion.hits == int(expected[i]) and (expected[i] or motion.flow_velocity == Vector3.ZERO),
				"Native wet, dry, clip and depth boundaries")
		var request: Dictionary = preview._requests[item.get_instance_id()]
		_check(request.position == Vector2(i, -i) and request.width == 0.5, "Fresh or renewed centre")
	# A sleeping pickup in view may move across the exact rest threshold.
	var batch := Water.PickupBatch.new()
	batch.source = field.sea
	batch.available = true
	batch.hidden = true
	batch.distance_sq = 80.0 * 80.0
	batch.player = Vector3.ZERO
	var sleeper: TestPickup = items[1]
	sleeper.sleeping = true
	for distance in [79.99, 80.0, 79.99]:
		sleeper.position = Vector3(distance, 0, 0)
		Queries.pickups.pickup_step(items, PackedInt32Array([1]), batch, 1.0 / 60, Callable())
		_check(sleeper.water_motion._resting == (distance >= 80.0)
				and preview._requests.has(sleeper.get_instance_id()) == (distance < 80.0),
				"Native pickup crosses rest boundary and renews its registration")
	batch.eye = Vector3.LEFT * 100
	for distance in [23.99, 24.0, 24.01, 23.99]:
		sleeper.position = Vector3(distance, 0, 0)
		Queries.pickups.pickup_step(items, PackedInt32Array([1]), batch, 1.0 / 60, Callable())
		_check(batch.remote(sleeper.position) == (distance >= 24.0)
				and sleeper.water_motion._resting == batch.remote(sleeper.position),
				"Player distance keeps the same inclusive rest boundary")
	batch.eye = Vector3.ZERO
	_pass_inputs(field, items, batch)
	var space := field.get_world_3d().direct_space_state
	var order := PackedInt32Array([1, 0]) # Only script-approved indices reach the ray query.
	var distances := PackedFloat64Array([1.0, 1.0, 1.0])
	var ranks := {items[0]: 2, items[1]: 10, items[2]: 42}
	var result: Vector2i = Queries.pickups.ordered_pickup(space, ranks, items, order, distances,
			Vector3.UP, 1.0, 0, RID())
	_check(result == Vector2i(1, 2), "Eligible ties preserve loose ownership order")
	ranks.erase(items[1])
	result = Queries.pickups.ordered_pickup(space, ranks, items, order, distances,
			Vector3.UP, 1.0, 0, RID())
	_check(result == Vector2i(0, 2), "Packed bodies stay indexed but cannot win")
	ranks[items[1]] = 10
	ranks[items[0]] = 1 << 33
	result = Queries.pickups.ordered_pickup(space, ranks, items, order, distances,
			Vector3.UP, 1.0, 0, RID())
	_check(result == Vector2i(0, 2), "Re-release uses 64-bit order, not the sample index")
	for item in items:
		preview.forget_body(item)
		item.free()


func _pass_inputs(field: Targets, items: Array, batch: Water.PickupBatch) -> void:
	var preview := field.sea.crest_preview
	var id: int = items[3].get_instance_id()
	var motion: Contact = items[3].water_motion
	var wet := {"ClipLod": Vector4.ZERO, "AnimatedWavesLod": Vector4.ZERO, "DepthLod": Vector4.ONE}
	var change := func(item: TestPickup):
		_check(item == items[5], "only the special pickup runs the script callback")
		preview._samples = preview._samples.duplicate()
		preview._samples[id] = wet
		preview._requests = preview._requests.duplicate(true)
		preview._requests[id].position = Vector2.INF
	preview._samples.erase(id)
	var before := motion.hits
	motion._float_rest._elapsed = 0.5
	Queries.pickups.pickup_step(items, PackedInt32Array([2, 3, 5, 3]), batch, 1.0 / 60, change)
	_check(motion.hits == before + 1 and motion._float_rest._elapsed == 0.0
			and preview._requests[id].position == Vector2(3, -3),
			"dry reset and replacement tables take effect within one pass")
	var other := Targets.new()
	root.add_child(other)
	other.sea = Host.new()
	other.add_child(other.sea)
	var second := other.sea.crest_preview
	second.ready = true
	second.sample_fields(items[3], Vector2.INF, 0.1)
	motion._ripple_field = other
	var hits := motion.hits
	Queries.pickups.pickup_step(items, PackedInt32Array([2, 3]), batch, 1.0 / 60, Callable())
	_check(motion.hits == hits and second._requests[id].position == Vector2(3, -3),
			"consecutive pickups use their own provider")
	motion._ripple_field = field
	second.forget_body(items[3])
	other.free()


func _pickup_hulls(host: Host) -> void:
	if not Queries.hulls:
		_check(OS.get_environment("SLIME_REQUIRE_ACTIVITY_STEPS") != "1", "native pickup hulls available")
		return
	var contacts := preload("res://scripts/environment/crest_contacts.gd").new()
	contacts.sea = host
	var preview := host.crest_preview
	preview.tuning.lift = {"model": 0}
	for side in [-1, 1]:
		preview.hull_inputs.append({"transform": {"position": {"x": 1.23, "y": -0.2, "z": side * 3.5}},
				"settings": {"_Radius": 0.43, "_Weight": 1.25}})
	var body := RigidBody3D.new()
	root.add_child(body)
	body.position = Vector3(1, 2, 3)
	body.angular_velocity = Vector3(0.3, -0.5, 0.1)
	body.linear_velocity = Vector3.LEFT
	var pose := Transform3D(Basis(Vector3.UP, 0.43), Vector3(1.1, 2.0, 3.0))
	var size := Vector3(0.4, 0.7, 0.5)
	var first := contacts.hull_key(body, 0)
	var last := contacts.hull_key(body, 1)
	contacts.submit_body(body, pose, size, true)
	_check(preview._requests.has(first) and preview._requests.has(last), "new hulls register through script")
	contacts.hulls.clear()
	contacts.submit_body(body, pose, size)
	var reference := contacts.hulls.duplicate(true)
	var expected := preview._requests.duplicate(true)
	contacts.hulls.clear()
	preview._requests[first].position = Vector2.INF
	preview._requests[last].body += 1
	_check(not Queries.hulls.pickup_hulls(body, pose, size, preview.hull_inputs, Floating.HULL_PROBE_BASE,
			preview._requests, contacts.hulls) and contacts.hulls.is_empty()
			and preview._requests[first].position == Vector2.INF, "foreign final socket leaves first untouched")
	preview._requests[last].body -= 1
	_check(Queries.hulls.pickup_hulls(body, pose, size, preview.hull_inputs, Floating.HULL_PROBE_BASE,
			preview._requests, contacts.hulls) and contacts.hulls == reference and preview._requests == expected,
			"native position, width, generation, frame, velocity and settings match script")
	if "--profile" in OS.get_cmdline_user_args():
		for trial in 6:
			for native in [false, true, true, false]:
				var start := Time.get_ticks_usec()
				for repeat in 1000:
					contacts.submit_body(body, pose, size, native)
				var elapsed := Time.get_ticks_usec() - start
				_check(contacts.hulls == reference and preview._requests == expected, "repeat hull equivalence")
				print("MICRO ", JSON.stringify({"trial": trial, "native": native, "hull_us": elapsed / 1000.0}))
	preview.forget_body(body)
	preview.hull_inputs.clear()
	body.free()
	contacts.free()


func _run() -> void:
	var field := Targets.new()
	root.add_child(field)
	var host := Host.new()
	field.sea = host
	field.target = field
	field.add_child(host)
	host.contacts = field
	host.crest_preview.regions = field
	host.crest_preview.tuning = {"fields": {"level": 0.0}}
	host.crest_preview.ready = true
	_pickup_hulls(host)
	_pickup_steps(field)
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position = Vector3.UP * 2.0
	camera.make_current()
	var items: Array[Water] = []
	for i in 30:
		var body := RigidBody3D.new()
		root.add_child(body)
		var collider := CollisionShape3D.new()
		collider.shape = SphereShape3D.new()
		body.add_child(collider)
		body.position = Vector3(80 + i, 2, 0)
		body.sleeping = true
		var motion := Water.new()
		motion.passive = true
		motion.configure(body, collider, {}, 1.0, 3.0, field)
		items.append(motion)
	for n in [1, 3, 6, 30]:
		print("PASSIVE count=", n, " single_us=", _time(items, n, false), " batch_us=", _time(items, n, true))
	var first := items[0]
	var id := first._body.get_instance_id()
	for interval in [1, 3, Visibility.HIDDEN_INTERVAL]:
		host.presentation_interval = interval
		var limit := 80.0 if interval == 1 else 32.0
		for d in [limit - 0.01, limit, limit + 0.01]:
			first._body.position.x = d
			first.pickup_touches_water(Water.PickupBatch.new())
			_check(first._resting == (d >= limit) and first._resting == host.remote_floater(first._body), "eye boundary")
	host.presentation_interval = 1
	first._body.position.x = 80.0
	for offset in [23.99, 24.0, 24.01]:
		field.position = first._body.position - Vector3.RIGHT * offset
		first.pickup_touches_water(Water.PickupBatch.new())
		_check(first._resting == (offset >= 24.0), "player boundary")
	host.crest_preview.reported_displacement.y = 1.0
	first.pickup_touches_water(Water.PickupBatch.new())
	_check(not first._resting and host.crest_preview._requests.has(id), "rising waves")
	host.crest_preview.reported_displacement.y = 0.0
	first.pickup_touches_water(Water.PickupBatch.new())
	_check(first._resting and not host.crest_preview._requests.has(id), "settled again")
	host.switching = true
	first.pickup_touches_water(Water.PickupBatch.new())
	_check(not first._resting, "preset changed")
	host.switching = false
	first._body.sleeping = false
	first.pickup_touches_water(Water.PickupBatch.new())
	_check(not first._resting, "dynamic body")
	_dormant(items, field, camera)
	for motion in items:
		motion._body.free()
	await _detailed(field)
	camera.free()
	host.crest_preview.ready = false
	field.free()
	print("PASS_FLOATER_BATCH=", passed)
	_case_done(0 if passed else 1)
