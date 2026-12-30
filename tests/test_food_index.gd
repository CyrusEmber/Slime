extends "res://tests/batch_case.gd"

const Fixture := preload("res://tests/food_fixture.gd")
var _passed := true


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		push_error("Food index: " + label)
		_passed = false


func _run() -> void:
	var field := Fixture.land(root)
	_land(field)
	field.free()
	_retained_targets()
	_competing_diners()
	_transform_and_density()
	print("PASS_food_index=", _passed)
	_case_done(0 if _passed else 1)


func _compare(field: Fixture.Land, expected: Array, label: String) -> void:
	field.bag.local_food = false
	var reference := field.observe()
	field.bag.local_food = true
	var actual := field.observe()
	_check(actual == reference and actual == expected, label + " " + str([actual, reference, expected]))


func _retained_targets() -> void:
	var field := Fixture.land(root)
	var bag := field.bag
	var wild := field.meal(Vector3.RIGHT)
	var fixed := field.meal(Vector3.LEFT, true)
	field.rabbit._search_food(0.0)
	field.meadow._food = field.meadow._find_food(Vector3.ZERO, 4.0)
	field.trip._target = field.trip._find_berry(Vector3.ZERO)
	_check(field.rabbit._rabbit_food == wild and field.meadow._food == wild and field.trip._target == fixed,
			"three observers retain their own diet")
	var old := wild.entity
	bag.restore_identity(wild, "food/next-wild")
	bag.restore_identity(fixed, "food/next-fixed")
	_check(old != wild.entity and field.rabbit._rabbit_food == null and field.meadow._food == null
			and field.trip._target == null and not bag.consume_loose(wild, old),
			"reusing the same node with a new generation cancels all old intents")
	_compare(field, [fixed, wild, wild, wild, fixed], "only a fresh decision may select the new generation")
	field.free()


func _competing_diners() -> void:
	var field := Fixture.land(root)
	var bear := Fixture.Valley.Forest.Actor.new()
	bear.add_child(bear.pose)
	bear.species = "brown_bear"
	field.add_child(bear)
	var item := field.meal(Vector3.RIGHT * 0.9)
	var bag := field.bag
	var events := []
	bear.contact.connect(func(action, target):
		if action == "feed":
			events.append([target.entity, bag.is_loose(target), bag.consume_loose(target)])
	)
	var choice := field.valley._sense(bear)
	_check(choice.get("sweet") == item and bag.hold_loose(item, field), "another diner acts first")
	bear._bear(1.0 / 60.0, choice)
	_check(bag.return_held(item, field) and events.is_empty(), "rejected food emits no meal")
	choice = field.valley._sense(bear)
	bag.restore_identity(item, "food/next-bear")
	bear._bear(1.0 / 60.0, choice)
	_check(events.is_empty() and bag.is_loose(item), "stale bear decision cannot claim a rebound item")
	field.position = Vector3.RIGHT * 20.0
	choice = field.valley._sense(bear)
	_check(choice.get("sweet") == item, "bear reads the committed world center in a translated habitat")
	bear._bear(1.0 / 60.0, choice)
	_check(events == [[item.entity, false, false]] and item.is_queued_for_deletion(),
			"one feed notification follows the winning transfer")
	field.free()


func _land(field: Fixture.Land) -> void:
	var first := field.meal(Vector3.RIGHT)
	var second := field.meal(Vector3.LEFT)
	var ripe := field.meal(Vector3.RIGHT * 1.5, true)
	var later := field.meal(Vector3.LEFT * 1.5, true)
	var protected := field.meal(Vector3.RIGHT * 0.7)
	protected.cultivated = true
	_compare(field, [later, first, first, first, protected], "first wild berry and last ripe berry")
	var bag := field.bag
	_check(bag.hold_loose(first, field) and not field.rabbit._edible(field.rabbit._rabbit_food),
			"a retained target is revalidated without waiting for the next search")
	_compare(field, [later, second, second, second, protected], "packed object stays spatially registered")
	_check(bag.return_held(first, field) and bag.hold_loose(ripe, field) and bag.return_held(ripe, field),
			"return both foods in changed order")
	_compare(field, [ripe, second, second, second, protected], "re-release changes ties")
	_check(bag.consume_loose(protected), "remove protected item")
	_compare(field, [ripe, second, second, second, first], "player picks the last same-distance item")
	field.activity.watch(&"food", true)
	var queries := Fixture.Resources.Queries.pickups
	var winner := bag._nearby(["berry"])
	Fixture.Resources.Queries.pickups = null
	var fallback := bag._nearby(["berry"])
	Fixture.Resources.Queries.pickups = queries
	var probes: Dictionary = field.activity.snapshot().audit.food
	_check(winner == first and winner == fallback and probes.player_script > 0
			and (not queries or probes.player_native == probes.player_script) and probes.scan_rows == 0,
			"native and script membership probes agree")
	field.activity.watch(&"food", false)
	var wall := StaticBody3D.new()
	wall.collision_layer = PhysicsLayers.SOLID_WORLD
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.1, 2, 1)
	shape.shape = box
	wall.add_child(shape)
	wall.position = Vector3.RIGHT * 0.5
	field.add_child(wall)
	_compare(field, [later, second, second, second, second], "vision and pickup rays reject blocked ties")
	field.trip.adult.position = Vector3.RIGHT
	_compare(field, [null, second, second, second, second], "both outing sight lines must be clear")
	field.trip.adult.position = Vector3.ZERO
	second.position = Vector3.LEFT * 8
	_compare(field, [later, null, null, first, later], "bear's original range test needs no ray")
	wall.free()
	first.position = Vector3.RIGHT * 7
	_check(field.meadow._find_food(Vector3.ZERO, 4.0) == null, "cross-cell move is visible immediately")


func _transform_and_density() -> void:
	var host := Node3D.new()
	root.add_child(host)
	var activity := Fixture.Resources.Activity.new()
	activity.attach(host)
	var bag := Fixture.mount(host)
	bag.transform = Transform3D(Basis(Vector3.UP, 0.78) * Basis.from_scale(Vector3(-0.25, 1.0, 2.0)),
			Vector3(-13.0, 9.0, 29.0))
	var junk := bag.add_item("stone", Vector3.ZERO)
	var a := bag.add_item("berry", Vector3.RIGHT * 4.25)
	var b := bag.add_item("berry", Vector3.LEFT * 4.25)
	_check(bag.hold_loose(junk, host), "release one spatial row")
	junk.free()
	_check(bag._pickup_index.slot(b.handle) == 0 and bag.food_candidates(bag.global_position, 1.25) == [a, b],
			"inverse nonuniform reflected transform and dense swap")
	_check(bag.food_candidates(Vector3.ZERO, 1.25, true).is_empty(), "local burrow bounds remain local")
	_check(bag.hold_loose(a, host) and bag.return_held(a, host), "reverse insertion order")
	var backend := Fixture.Resources.Queries.pickups
	for query in [backend, null]:
		Fixture.Resources.Queries.pickups = query
		var key := a.object_key
		a.object_key = b.object_key
		_check(bag.food_candidates(bag.global_position, 1.25) == [b], "wrong binding key cannot claim a grid row")
		a.object_key = key
		a._in_transfer = true
		_check(bag.food_candidates(bag.global_position, 1.25) == [b], "a pending transfer cannot be observed")
		a._in_transfer = false
		_check(bag._entities.write(a.entity, &"view", b.get_instance_id())
				and bag.food_candidates(bag.global_position, 1.25) == [b]
				and bag._entities.write(a.entity, &"view", a.get_instance_id()), "reject a rebound view")
	Fixture.Resources.Queries.pickups = backend
	var prior := {}
	var count := 0
	for population in [0, 64, 512, 2048]:
		while count < population:
			var far := bag.add_item("berry", Vector3(80 + count, 0, -180))
			far.freeze = true
			count += 1
		activity.watch(&"food", true)
		var hits := bag.food_candidates(bag.global_position, 1.25)
		var stats: Dictionary = activity.snapshot().audit.food
		print("FOOD_REMOTE ", population, " ", stats)
		_check(hits == [b, a] and stats.candidates == 2 and stats.membership == 2 and stats.scan_rows == 0
				and stats.native_membership == (2 if backend else 0)
				and stats.searches == 1 and stats.cells > 0 and (prior.is_empty() or stats == prior),
				"constant local work as remote population grows")
		prior = stats
		activity.watch(&"food", false)
	host.free()
