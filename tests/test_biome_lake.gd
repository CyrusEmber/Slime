extends "res://tests/batch_case.gd"

const Lake := preload("res://scripts/biomes/lake/region.gd")
const School := preload("res://scripts/biomes/lake/school.gd")
const Actor := Lake.Actor
const Survey := preload("res://scripts/biomes/lake/survey.gd")
const Rules := preload("res://scripts/gen/poi_regions.gd")
const DT := 1.0 / 60
const Provider := preload("res://tests/mainland_provider.gd")
var _passed := true


func _check(ok: bool, label: String) -> void:
	if not ok:
		push_error("Lake: " + label)
		_passed = false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var survey := Survey.new()
	var roster := survey.roster
	_check(roster.trees.size() == 3 and roster.animals.size() == 3 and roster.monsters.keys() == ["crystal_jellyfish"]
			and survey.entries.size() == 7, "roster")
	var lab: Node3D = load("res://scenes/pcg_test.tscn").instantiate()
	var game: Node = load("res://scenes/play_test.tscn").instantiate()
	var play := game.get_node("Islet")
	var env: Dictionary = preload("res://data/environment/environment.tres").to_row()
	for host in [lab, play]:
		host._island_scale = 2.0
		host._stretch = Vector2(env.west.stretch[0], env.west.stretch[1])
	for value in [2485, 76]:
		var plan := Rules.new()
		_check(plan.read_file(Rules.WORLD), "read plan")
		var data := plan.draft()
		data.valley.terrain_seed = value
		data.valley.mode = "mainland"
		_check(plan.parse(data), "parse mainland")
		plan.valley.mainland.provider = Provider
		plan.capital_island = lab.is_pcg_entry()
		_check(lab.generate_plan(plan, 0.0), "preview survey")
		var playable := Rules.new()
		_check(playable.parse(data), "play plan")
		playable.valley.mainland.provider = Provider
		playable.capital_island = play.is_pcg_entry()
		_check(play.generate_plan(playable, 0.0), "play survey")
		var rows := survey.sample(plan)
		var result := survey.resolve(rows)
		var actual := survey.sample(playable)
		actual.reverse()
		_check(survey.resolve(actual) == result, "both entries agree on placements and rejections " + str(value))
		rows.reverse()
		_check(result == survey.resolve(rows), "stable order")
		var species := {}
		for item in result.records:
			species[item.species] = item.at
		print("LAKE ", value, " ", species)
		_check(species.size() == 7, "real positive sample " + str(value))
		_survey_contract(survey, rows, result, plan)
		if species.size() != 7:
			continue
		_actions(result)
		_sensing(result)
		_school_food(_site(result, "koi"))
		_live_food(result)
		_interrupted_school(result)
		_mixed_range(result)
		for mode in 4:
			_school_motion(result, mode)
		if value == 2485:
			_school_registration(_site(result, "koi"))
			await _models(result, survey)
			_encounters(result)
			await _pulse(result)
	lab.free()
	game.free()
	if "--lake-play" in OS.get_cmdline_user_args():
		await _live()
	print("PASS_biome_lake=", _passed)
	_case_done(0 if _passed else 1)


func _site(result: Dictionary, species: String) -> Dictionary:
	for r in result.records:
		if r.species == species:
			return r
	return {}


func _sensing(result: Dictionary) -> void:
	var runtime := Lake.Activity.new()
	var host := Node3D.new()
	root.add_child(host)
	runtime.attach(host)
	for species in ["swan", "pond_turtle", "crystal_jellyfish"]:
		var lake := Lake.new()
		host.add_child(lake)
		var site := _site(result, species)
		lake.build({"records": [site]}, lake)
		lake.set_physics_process(false)
		var actual := lake.actors[0]
		var expected := Actor.new(site, 0)
		var group := lake._animals
		var target := _target(20, actual.pos)
		var other := _target(21, actual.pos)
		var visible := func(_a, _b): return true
		if species == "swan":
			target.pos = site.landing
			other.pos = site.landing
			var bird := Actor.new(site, 0)
			bird.step(DT, [target, other], visible)
			_check(bird._focus == target.id, "nest keeps first tie")
		elif species == "pond_turtle":
			target.bottom = actual.pos.y + Actor.SHELL_TOP
			_check(actual._on_shell(target), "deck admits contact")
			target.rising = true
			_check(not actual._on_shell(target), "deck rejects rising target")
		else:
			target.pos = actual.pos + Vector3.RIGHT * Actor.REACH
			_check(actual._exposed(target, visible), "submerged inclusive reach")
			target.pos.y = site.surface
			_check(not actual._exposed(target, visible), "exclude water surface")
		var equal := true
		for tick in 180:
			target.pos = site.landing if species == "swan" else expected.pos
			target.bottom = expected.pos.y + Actor.SHELL_TOP
			target.rising = tick % 11 == 0
			target.mass = 1.5 if tick % 47 == 0 else 0.9
			var targets := [target, other] if tick % 23 == 0 else [target]
			expected.step(DT, targets, visible, Vector3.INF, true)
			actual.step(DT, targets, visible, Vector3.INF, true)
			equal = equal and expected.pos == actual.pos and expected.action == actual.action \
					and expected.rider == actual.rider and expected.events == actual.events \
					and expected.elapsed == actual.elapsed and expected._cooldown == actual._cooldown
		_check(equal, "registered actor preserves ordered events "+species)
		lake.free()
		_check(group.members.is_empty(), "retire regional bindings")
	host.free()


func _models(result: Dictionary, survey: Survey) -> void:
	var lake := Lake.new()
	root.add_child(lake)
	lake.build(result)
	_check(not lake.is_physics_processing() and lake.shells.is_empty(), "preview stays still")
	var before := []
	for actor in lake.actors:
		before.append(actor.pos)
	lake.koi_filter = SlimeECS.FILTER_FRAGMENT | SlimeECS.FILTER_ROW_MASK
	lake.build(result, lake)
	lake.set_physics_process(false)
	for i in lake.actors.size():
		_check(before[i] == lake.actors[i].pos, "play matches preview")
	var builder := Lake.Trees.new()
	for id: String in survey.roster.trees:
		var site := _site(result, id).duplicate()
		var bounds := []
		site.transform = Transform3D.IDENTITY
		for variant in 3:
			var tree := builder.build(site, variant, true)
			root.add_child(tree)
			var trunk := tree.get_child(0)
			var mesh: Mesh = trunk.get_node("Wood").mesh
			_check(mesh.get_aabb() not in bounds, "distinct silhouette " + id)
			bounds.append(mesh.get_aabb())
			_check(trunk.get_child_count() >= 5 and trunk.get_child(2).shape is ConvexPolygonShape3D,
					"support hulls " + id)
			await physics_frame
			await physics_frame
			_check(not lake.visible_path(Vector3(-1, 0.24, 0), Vector3(1, 0.24, 0)), "solid trunk " + id)
			if id == "pond_cypress":
				_check(lake.visible_path(Vector3(0, 0.19, 0.86), Vector3(0, 0.19, 2.25))
						and lake.visible_path(Vector3(0, 0.19, 1), Vector3(0, 2, 1)), "open swim gap")
			if id == "lake_shore_pine":
				var launch: Vector3 = tree.get_meta("launch")
				_check(not lake.visible_path(launch + Vector3.UP, launch - Vector3.UP * 0.4)
						and lake.visible_path(launch + Vector3.BACK, launch + Vector3.BACK - Vector3.UP * 4),
						"supported launch and clear plunge")
			tree.free()
	var deck: Actor = lake.shells.keys()[0]
	var first := _target(11, deck.pos + Vector3.UP * 0.68)
	var second := _target(12, first.pos)
	var boarded := lake.advance(DT, [first, second], [], lake.visible_path)
	_check(not first.has("on_shell") and not second.has("on_shell"), "read-only rider snapshots")
	_check(deck.rider == 11 and boarded.filter(func(e): return e.kind == "board").size() == 1,
			"only one competing rider")
	_check(lake.shells[deck].collision_layer == PhysicsLayers.SOLID_WORLD, "support blocks camera")
	lake.interrupt(deck)
	_check(not deck.rider and lake.shells[deck].collision_layer == 0, "support disappears on interruption")
	deck.resume()
	_pose_delivery(lake)
	_filter_recovery(lake)
	_regional_views(lake)
	var fish := []
	for i in lake.actors.size():
		if lake.actors[i].species == "koi" and lake.actors[i].index == 0:
			fish.append(lake.rigs[i])
	if fish.size() >= 2:
		_check(fish[0].get_node("Tail").mesh == fish[1].get_node("Tail").mesh, "shared meshes")
		fish[0].get_node("Tail").rotation.y = 0.8
		_check(fish[1].get_node("Tail").rotation.y != 0.8, "independent poses")
	lake.free()


func _regional_views(lake: Lake) -> void:
	var group := lake._animals
	_check(group.members.size() == lake.actors.size(), "roster follows repaired school")
	for i in lake.actors.size():
		var actor := lake.actors[i]
		var rig := lake.rigs[i]
		var view: Lake.WorldObject = Lake.WorldObject.lookup(rig)
		var handle := group.members[i]
		_check(group.accepts(i, rig) and view.entity == handle, "surviving animal keeps its own view")
		if actor.koi_id:
			_check(handle == actor.koi_id, "school and regional identity agree")
			continue
		var previous := actor.clock
		var last := rig.position + Vector3.ONE
		rig.position = last
		view.entity = -1
		lake.advance(DT, [], [], Callable())
		_check(rig.position == last and actor.clock == previous + DT, "stale rig skips pose only")
		view.entity = handle
		_check(group.store.write(handle, &"view", lake.get_instance_id()), "replace ECS view only")
		lake.advance(DT, [], [], Callable())
		_check(rig.position == last and not group.accepts(i, rig), "stale ECS view cannot consume the pose")
		_check(group.store.write(handle, &"view", rig.get_instance_id()), "restore ECS view")
		lake.advance(DT, [], [], Callable())
		_check(rig.position == actor.pos, "valid rig receives latest pose")


func _pose_delivery(lake: Lake) -> void:
	var fish: Actor = lake.actors.filter(func(a): return a.koi_id != 0)[0]
	var rig := lake.rigs[lake.actors.find(fish)]
	var binding = Lake.WorldObject.lookup(rig)
	var last := rig.position
	rig.hide()
	var threat := _target(919, fish.origin)
	threat.splash = true
	var events := lake.advance(DT, [threat], [], Callable())
	_check(rig.position == last and fish.pos != last and fish.koi_pose_pending
			and events.any(func(e): return e.kind == "scatter" and e.target == 919),
			"hidden school still moves and scatters immediately")
	rig.show()
	binding.entity = -1
	lake.advance(DT, [], [], Callable())
	_check(rig.position == last and fish.koi_pose_pending, "old rig cannot receive a new snapshot")
	binding.entity = fish.koi_id
	lake.advance(DT, [], [], Callable())
	_check(rig.position == fish.pos and not fish.koi_pose_pending, "rebind displays latest motion")
	lake.interrupt(fish)
	lake.advance(DT, [], [], Callable())
	rig.position += Vector3.ONE
	last = rig.position
	lake.advance(DT, [], [], Callable())
	_check(rig.position == last and not fish.koi_pose_pending, "paused pose only applied once")
	rig.hide()
	lake.advance(DT, [], [], Callable())
	rig.show()
	lake.advance(DT, [], [], Callable())
	_check(rig.position == fish.pos, "paused rig refreshes when visible again")
	fish.resume()
	lake.advance(DT, [], [], Callable())
	_check(rig.position == fish.pos and fish.events.is_empty(), "resume without event replay")


func _filter_recovery(lake: Lake) -> void:
	var store := lake._koi
	store.set_chunk_filter(0)
	var school := lake.actors.filter(func(a): return a.species == "koi")
	var survivor: Actor = school.back()
	var retired: Actor = school[1]
	var previous := survivor.clock
	store.destroy(retired.koi_id)
	lake.advance(DT, [], [], Callable())
	_check(not retired.enabled and not retired.koi_id and not lake.actors.has(retired)
			and survivor.clock == previous + DT and lake.actors.size() == lake.rigs.size(),
			"stale handle retires, survivors advance once")
	previous = survivor.clock
	var independent := {}
	for actor in lake.actors:
		if actor.enabled and not actor.koi_id:
			independent[actor] = actor.clock
	lake._transport = Vector3.RIGHT
	lake.locks[17] = DT
	survivor.events.append({"kind": "feed"})
	lake.advance(DT, [], [null], Callable())
	_check(lake._transport == Vector3.ZERO and not lake.locks.has(17) and survivor.events.is_empty()
			and survivor.clock == previous, "rejected fish snapshot cannot freeze locks or replay transport")
	for actor: Actor in independent:
		_check(actor.clock == independent[actor] + DT, "independent lake actor continues after rejection")
	lake.advance(DT, [], [], Callable())
	_check(survivor.clock == previous + DT, "resume once on valid input")


func _school_registration(site: Dictionary) -> void:
	var lake := Lake.new()
	root.add_child(lake)
	var activity := Lake.Activity.new()
	activity.attach(lake)
	var store := activity.entities
	var all := store.compile_query([])
	var unrelated := store.spawn({&"agent": null})
	lake.koi_filter = 4
	lake.build({"records": [site]}, lake)
	_check(not lake._koi and store.count(all) == 1, "invalid school query leaves no rows")
	lake.koi_filter = 0
	var last := lake.actors.back() as Actor
	last.site = site.duplicate()
	last.site.surface = NAN
	_check(not lake._register_school() and store.count(all) == 1 and store.alive(unrelated),
			"late spawn failure rolls back only this school")
	for i in lake.actors.size():
		_check(not lake.actors[i].koi_id and not Lake.WorldObject.lookup(lake.rigs[i]).entity,
				"no partial school published")
	last.site = site
	var view: Lake.WorldObject = Lake.WorldObject.lookup(lake.rigs.back())
	view.entity = unrelated
	_check(not lake._register_school() and view.entity == unrelated and store.count(all) == 1,
			"registration cannot take over a replacement view")
	view.entity = 0
	_check(lake._register_school() and store.count(all) == 4, "retry registration")
	var members := lake._members.duplicate()
	_check(lake._register_school() and lake._members == members and store.count(all) == 4,
			"repeat registration keeps existing handles")
	# The serial control in the paired callback must still pay for the same
	# identity and pose checks. It never advances the inactive native clock.
	var previous := last.clock
	var native_time: float = store.read(last.koi_id, activity.lake_fields.key.clock)
	lake._koi = null
	for actor in lake.actors:
		actor.koi_store = null
	lake.advance(DT, [], [], Callable())
	_check(last.clock == previous + DT and store.read(last.koi_id, activity.lake_fields.key.clock) == native_time
			and lake._animals.accepts(2, lake.rigs[2]) and view.entity == last.koi_id
			and lake.rigs[2].position == last.pos, "serial control keeps the same regional pose guard")
	lake.clear()
	_check(not last.koi_id and store.count(all) == 1 and store.alive(unrelated), "serial control retires all rows")
	lake.free()


func _school_food(site: Dictionary) -> void:
	var lake := Lake.new()
	root.add_child(lake)
	lake.build({"records": [site]}, lake)
	var reference: Array[Actor] = []
	for member in Lake.GROUP.koi:
		reference.append(Actor.new(site, member))
	_check(lake.actors.size() == reference.size(), "full school")
	var center := reference[0].origin
	center.y = site.surface
	var left := center + Vector3.LEFT * 0.25
	var right := center + Vector3.RIGHT * 0.25
	_check(left.distance_squared_to(center) == right.distance_squared_to(center), "equal food distances")
	for food: Array in [[left, right], [right, left], [left, center], []]:
		var expected := Vector3.INF
		if not food.is_empty():
			expected = center if center in food else food.front()
		for tick in 36:
			lake.advance(DT, [], food, Callable())
			for i in lake.actors.size():
				reference[i].step(DT, [], Callable(), expected)
				var fish := lake.actors[i]
				_check(fish.pos == reference[i].pos and fish.action == reference[i].action
						and fish.events == reference[i].events, "school respects food order and expiry")
				var pitch := -0.35 * smoothstep(0, 0.28, fish.elapsed) if fish.action == "feed" else 0.0
				_check(lake.rigs[i].position == fish.pos and is_equal_approx(lake.rigs[i].rotation.x, pitch),
						"stationary feeding completes its blend and resets on exit")
		_check((reference[0].action == "feed") == (not food.is_empty()), "feeding follows the current snapshot")
	lake.free()


func _live_food(result: Dictionary) -> void:
	var host := Node3D.new()
	root.add_child(host)
	var activity := Lake.Activity.new()
	activity.attach(host)
	var bag := preload("res://tests/food_fixture.gd").mount(host)
	var records := {"records": result.records.filter(func(r): return r.species == "koi")}
	var live := Lake.new()
	var serial := Lake.new()
	var legacy := Lake.new()
	for lake: Lake in [live, serial, legacy]:
		host.add_child(lake)
		lake.build(records, live if lake == live else null, bag)
	_check(live._koi != null and serial._koi == null, "exercise both food backends")
	var origins := {}
	for actor in live.actors:
		origins[actor.origin] = true
	var origin := live.actors[0].origin
	var center := origin
	center.y = live.actors[0].site.surface
	var left := bag.add_item("berry", center + Vector3.LEFT * 0.25)
	var right := bag.add_item("oatcake", center + Vector3.RIGHT * 0.25)
	var blocked := bag.add_item("apple", center)
	blocked.collect_only = true
	bag.add_item("stone", center)
	bag.add_item("apple", center + Vector3.UP * 0.17)
	bag.add_item("berry", center + Vector3.RIGHT * 1.25)
	_check(live._school_meals().get(origin) == left.position, "first equal floating food")
	activity.watch(&"food", true)
	var watch: Dictionary = activity.audit.food
	for tick in 44:
		var points := []
		match tick:
			0:
				points = [left.position, right.position]
			1:
				_check(bag.hold_loose(left, live), "first item packed during old refresh")
				points = [right.position]
			2:
				right.position += Vector3.RIGHT * 8
			3:
				blocked.collect_only = false
				points = [center]
				live._members.reverse() # Rejected preflight retries the same sample.
			4:
				_check(bag.consume_loose(blocked), "food removed while still in the index")
			5:
				right.position -= Vector3.RIGHT * 8
				_check(bag.return_held(left, live), "food re-released")
				points = [right.position, left.position]
			_:
				points = [right.position, left.position]
		var searches: int = watch.searches
		var events := live._advance_feeding(DT, [], Callable())
		_check(watch.searches - searches == origins.size(), "one search per live origin including retry")
		var other := serial._advance_feeding(DT, [], Callable())
		var expected := legacy.advance(DT, [], points, Callable())
		_check(events == expected and other == expected, "current school food and ordered events")
		for i in live.actors.size():
			var ref := legacy.actors[i]
			for fish: Actor in [live.actors[i], serial.actors[i]]:
				_check(fish.pos == ref.pos and fish.action == ref.action and fish.events == ref.events
						and fish.clock == ref.clock, "same current input at food tick %d" % tick)
	_check(watch.scan_rows == 0 and live._food.is_empty() and live._food_update == 0.0,
			"no global or retained live sample")
	var before: int = watch.searches
	live._player = null
	live._physics_process(DT)
	for actor in live.actors:
		live.interrupt(actor)
	_check(live._school_meals().is_empty() and watch.searches == before, "inactive schools do not poll")
	activity.watch(&"food", false)
	host.free()


func _school_motion(result: Dictionary, mode: int) -> void:
	var host := Node3D.new()
	root.add_child(host)
	var activity := Lake.Activity.new()
	activity.attach(host)
	var store := activity.entities
	_check(store.set_chunk_filter(3 - mode), "independent store default")
	var records := {"records": result.records.filter(func(r): return r.species == "koi")}
	var other := Lake.new()
	var lake := Lake.new()
	var reference := Lake.new()
	for region: Lake in [other, lake, reference]:
		host.add_child(region)
		region.koi_filter = mode if region == lake else 3 - mode
		region.build(records, null if region == reference else region)
	var count := lake.actors.size()
	_check(count > 0 and store.count(lake._query) == count * 2 and lake._query != other._query and not reference._koi,
			"play schools share world storage, preview adds no rows")
	var first := lake.actors[0]
	var id := first.koi_id
	_check(Lake.WorldObject.lookup(lake.rigs[0]).entity == id and store.alive(id), "fish view identity")
	var fields := activity.lake_fields
	var readonly := store.compile_query(fields.inputs.keys() + fields.state.keys() + [&"region"])
	var bad_order := lake._members.duplicate()
	bad_order.reverse()
	for invalid in [School.new().step(store, readonly, lake.get_instance_id(), lake._members, DT, [], []),
			School.new().step(store, lake._query, lake.get_instance_id(), bad_order, DT, [], []),
			School.new().step(store, lake._query, lake.get_instance_id(), lake._members, DT, [{}], []),
			School.new().step(store, lake._query, lake.get_instance_id(), lake._members, DT, [], [], {first.origin: Vector3.INF}),
			School.new().step(store, lake._query, lake.get_instance_id(), lake._members, DT, [], [], {1: first.origin}),
			School.new().step(store, lake._query, lake.get_instance_id(), lake._members, DT, [], [first.origin],
					{first.origin: first.origin}),
			School.new().step(store, lake._query, lake.get_instance_id(), lake._members, NAN, [], [])]:
		_check(invalid.is_empty() and store.read(id, activity.lake_fields.key.clock) == 0.0, "reject whole invalid batch")
	var paused := Actor.KOI_ACTIONS.find("paused")
	var rows := store.school_rows(lake._query, lake.get_instance_id(), lake._members, paused)
	var malformed := rows.duplicate()
	malformed[School.Row.CLOCK] = 99.0
	malformed[rows.size() - School.Row.STRIDE + School.Row.SPEED] = NAN
	_check(store.school_rows(lake._query, lake.get_instance_id(), lake._members, paused, malformed).is_empty()
			and store.read(id, fields.key.clock) == 0.0, "malformed final row rolls back the whole batch")
	var last_id := lake._members[-1]
	_check(store.write(last_id, &"region", other.get_instance_id()), "transfer a live row")
	var lost: Actor = lake.actors[count - 1]
	var watched := [fields.key.speed, fields.key.action, fields.key.cooldown, fields.key.elapsed]
	var inspect := func(field): return store.read(last_id, field)
	var before_transfer := watched.map(inspect)
	lost.interrupt()
	lost.resume()
	rows[School.Row.CLOCK] = 99.0
	_check(store.school_rows(lake._query, lake.get_instance_id(), lake._members, paused, rows).is_empty()
			and store.read(id, fields.key.clock) == 0.0 and before_transfer == watched.map(inspect),
			"foreign row rejects stale actions and whole commit")
	_check(store.write(last_id, &"region", lake.get_instance_id()), "return live row")
	lost.action = "school"
	lost._cooldown = 0.0
	var center := first.origin
	center.y = first.site.surface
	var a := _target(0, center)
	var b := _target(18, center)
	var seen := {}
	for tick in 900:
		if tick == 15:
			_check(store.read(other.actors[0].koi_id, activity.lake_fields.key.clock) == 0.0, "other region stays frozen")
			other.free() # Swap-remove rows ahead of this school.
		if tick == 50:
			lake.interrupt(first)
			reference.interrupt(reference.actors[0])
		if tick == 60:
			first.resume()
			reference.actors[0].resume()
		a.splash = tick in [12, 63, 220]
		b.speed = 2.0 if a.splash else 0.0
		a.form = "solid" if tick == 330 else "water"
		var food := [center] if tick < 190 else []
		var expected := reference.advance(DT, [a, b], food, Callable())
		var events := lake.advance(DT, [a, b], food, Callable())
		_check(events == expected, "ordered koi events at %d" % tick)
		for i in count:
			var fish := lake.actors[i]
			var ref := reference.actors[i]
			seen[fish.action] = true
			if fish.pos != ref.pos or fish.action != ref.action or fish.clock != ref.clock \
					or fish.elapsed != ref.elapsed or not is_equal_approx(fish.yaw, ref.yaw) \
					or not is_equal_approx(fish.phase, ref.phase) or fish.events != ref.events:
				_check(false, "koi %d tick %d %s vs %s" % [i, tick,
						[fish.pos, fish.action, fish.phase, fish.yaw], [ref.pos, ref.action, ref.phase, ref.yaw]])
				host.free()
				return
	_check(seen.has_all(["dart", "feed", "school", "breach", "recover"]), "full koi cycle")
	var query := lake._query
	host.remove_child(lake)
	host.add_child(lake)
	_check(not store.alive(id) and store.alive(first.koi_id) and not first.enabled
			and store.read(first.koi_id, activity.lake_fields.key.clock) == first.clock, "reattach preserves paused school")
	id = first.koi_id
	first.resume()
	reference.interrupt(reference.actors[0])
	reference.actors[0].resume()
	lake.advance(DT, [], [], Callable())
	reference.advance(DT, [], [], Callable())
	_check(first.pos == reference.actors[0].pos and first.phase == reference.actors[0].phase,
			"reattached motion resumes from the last pose")
	lake.build(records, lake)
	_check(not store.alive(id) and store.count(query) == count, "rebuild retires old school")
	for actor in lake.actors:
		lake.interrupt(actor)
	lake.advance(DT, [], [], Callable())
	lake.advance(DT, [], [], Callable())
	var info := store.chunk_filter_stats()
	_check(info.mode == mode and info.selected == 0 and info.skipped == int(bool(mode & SlimeECS.FILTER_FRAGMENT)),
			"paused school skips only with a valid fragment")
	lake.actors[-1].resume()
	lake.advance(DT, [], [], Callable())
	info = store.chunk_filter_stats()
	_check(info.selected == 1 and (info.words > 0) == bool(mode & SlimeECS.FILTER_ROW_MASK)
			and lake.actors[-1].clock == DT and lake.actors[0].clock == 0, "single wake inside quiet chunk")
	host.remove_child(lake)
	_check(store.count(query) == 0 and not Lake.WorldObject.lookup(lake.rigs[0]).entity,
			"region teardown releases koi and view handles")
	lake.free()
	host.free()


func _mixed_range(result: Dictionary) -> void:
	var runtime := Lake.Activity.new()
	if not runtime.lake_fields.swans:
		return
	var host := Node3D.new()
	root.add_child(host)
	runtime.attach(host)
	var lake := Lake.new()
	host.add_child(lake)
	lake.build({"records": [_site(result, "koi"), _site(result, "swan"), _site(result, "pond_turtle")]}, lake)
	lake.set_physics_process(false)
	var store := runtime.entities
	var ids := lake._animals.members
	var region := lake.get_instance_id()
	var fish := lake.actors[0]
	var bird := lake.actors[3]
	var turtle := lake.actors[5]
	var query := lake._range_query
	var mixed := store.compile_query([&"LakeMotion.position"])
	var denied := store.compile_query([&"agent", &"region"])
	var speed := store.compile_query([&"agent", &"region", &"LakeMotion.speed"], [], [], [], [&"LakeMotion.speed"])
	var writes := [&"LakeMotion.position", &"LakeMotion.speed", &"LakeMotion.yaw", &"LakeMotion.phase"]
	var broad := store.compile_query([&"agent", &"region"] + writes, [], [], [], writes)
	_check(query and store.count(mixed) == 5 and store.count(query) == 6 and store.count(lake._query) == 3
			and bird.swan_motion and bird.swan_id == ids[3] and store.count(bird.swan_motion.query) == 2
			and not bird.koi_id and not fish.swan_id and not turtle.swan_motion
			and not store.has_component(bird.swan_id, &"KoiSchoolMember")
			and not store.has_component(bird.swan_id, &"KoiBehavior"), "motion is shared, behavior is disjoint")
	if not bird.swan_motion:
		host.free()
		return
	var center := Vector3(4096, 0, 0)
	var edge := center + Vector3.RIGHT * 64.0
	var broken := ids.duplicate()
	broken[-1] = 0
	var output := [null, null, null]
	var bird_id := bird.swan_id
	var writer := bird.swan_motion.query
	var resolved: int = store.stats().get("lake_lookups", -1)
	var invalid := lake._members.duplicate()
	invalid[-1] = bird_id
	var before := store.project(broad)
	_check(store.lake_in_range(denied, region, ids, lake.actors, center, 4096.0) < 0
			and store.lake_in_range(query, 1, ids, lake.actors, center, 4096.0) < 0
			and not store.step_swan(writer, region, fish.koi_id, center, 1.0, DT, output)
			and not store.step_swan(lake._query, region, fish.koi_id, center, 1.0, DT, output)
			and store.count(broad) == 5 and not store.step_swan(broad, region, fish.koi_id, center, 1.0, DT, output)
			and not store.step_swan(speed, region, bird_id, center, 1.0, DT, output)
			and not store.step_swan(writer, 1, bird_id, center, 1.0, DT, output)
			and not store.step_swan(writer, region, bird_id, Vector3.INF, 1.0, DT, output)
			and not store.step_swan(writer, region, bird_id, center, 1.0, DT, [])
			and School.new().step(store, lake._query, region, invalid, DT, [], []).is_empty()
			and output == [null, null, null] and store.project(broad) == before and store.read(fish.koi_id, &"KoiBehavior.clock") == 0.0,
			"foreign, stale and incomplete writers fail before commit")
	for id in [fish.koi_id, bird_id]:
		var old: Vector3 = store.read(id, &"LakeMotion.position", query)
		_check(not lake._in_range(center) and store.write(id, &"LakeMotion.position", edge)
				and lake._in_range(center) and store.lake_in_range(query, region, broken, lake.actors, center, 4096.0) == 1
				and store.write(id, &"LakeMotion.position", edge + Vector3.RIGHT * 0.01)
				and not lake._in_range(center) and store.lake_in_range(query, region, broken, lake.actors, center, 4096.0) < 0
				and store.write(id, &"LakeMotion.position", old), "inclusive mixed position and first-hit order")
	var old_turtle := turtle.pos
	turtle.pos = center
	_check(lake._in_range(center) and store.project(broad) == before and not bird.clock and not fish.clock,
			"unbound positions still wake the region, observation advances nothing")
	turtle.pos = old_turtle
	var serial := Actor.new(bird.site, bird.index)
	lake.advance(DT, [], [], Callable())
	serial.step(DT, [], Callable())
	_check(bird.pos == serial.pos and store.read(bird_id, &"LakeMotion.speed") == serial._speed
			and store.change(bird_id, {"spent": 1}, []), "advance before layout change")
	# Neither a stale presentation value nor an absent rig can become the writer.
	bird.pos = center
	bird.yaw = -9
	bird.phase = -7
	lake.rigs[3].hide()
	_check(not lake._in_range(center), "pose is not a live motion input")
	lake.advance(DT, [], [], Callable())
	serial.step(DT, [], Callable())
	_check(bird.pos == serial.pos and is_equal_approx(bird.yaw, serial.yaw)
			and is_equal_approx(bird.phase, serial.phase) and store.read(bird_id, &"LakeMotion.speed") == serial._speed,
			"hidden swan uses the relocated motion row")
	if resolved >= 0 and OS.get_environment("SLIME_ECS_LAKE_RESOLVE") != "runtime":
		_check(resolved > 0 and store.stats().lake_lookups == resolved, "no lookups on mixed update or relocation")
	lake.interrupt(bird)
	serial.interrupt()
	_check(store.read(bird_id, &"LakeMotion.speed") == 0.0, "interrupt stops the current speed")
	var saved := bird.pos
	host.remove_child(lake)
	host.add_child(lake)
	_check(not store.alive(bird_id) and bird.swan_id != bird_id and not bird.enabled
			and store.read(bird.swan_id, &"LakeMotion.position") == saved
			and store.read(bird.swan_id, &"LakeMotion.phase") == bird.phase, "reattach keeps paused motion")
	bird.resume()
	serial.resume()
	lake.advance(DT, [], [], Callable())
	serial.step(DT, [], Callable())
	_check(bird.pos == serial.pos and bird.clock == serial.clock, "swan resumes once")
	var transferred := bird.swan_id
	_check(store.write(transferred, &"region", host.get_instance_id()), "transfer for late release")
	var prior: float = store.read(transferred, &"LakeMotion.speed")
	lake.clear()
	_check(prior > 0 and store.alive(transferred) and store.read(transferred, &"LakeMotion.speed") == prior
			and not bird.swan_motion and not bird.swan_id and store.destroy(transferred) and store.stats().entities == 0,
			"release never stops a replacement owner")
	host.free()


func _interrupted_school(result: Dictionary) -> void:
	var records := {"records": [_site(result, "koi"), _site(result, "swan")]}
	var host := Node3D.new()
	root.add_child(host)
	var runtime := Lake.Activity.new()
	runtime.attach(host)
	var lake := Lake.new()
	var reference := Lake.new()
	for region: Lake in [lake, reference]:
		host.add_child(region)
		region.koi_filter = 3
		region.build(records, lake if region == lake else null)
		region.set_physics_process(false)
	var store := runtime.entities
	var key := runtime.lake_fields.key
	var survivor := lake.actors[2]
	var original := survivor.koi_id
	var lost := lake.actors[1].koi_id
	var bird := lake.actors[3]
	var threat := _target(81, bird.site.landing.move_toward(bird.origin, 3.6))
	threat.pos.y = bird.origin.y + 0.35
	var meal := survivor.origin
	meal.y = survivor.site.surface
	var splash := _target(23, meal)
	var hits := 0
	var seen := {}
	for tick in 980:
		if tick == 20:
			threat.pos = bird.site.landing + Vector3.UP * 0.35
		if tick == 35:
			lake.interrupt(survivor)
			reference.interrupt(reference.actors[2])
		if tick == 38:
			_check(store.destroy(lost), "remove middle member while another is paused")
			reference.rigs[1].free()
			reference.rigs.remove_at(1)
			reference.actors.remove_at(1)
		if tick == 60:
			survivor.resume()
			reference.actors[1].resume()
		splash.splash = tick in [7, 180]
		var targets := [threat, splash] if tick < 125 else [splash]
		var food := [meal] if tick < 170 else []
		var expected := reference.advance(DT, targets, food, Callable())
		var events := lake.advance(DT, targets, food, Callable())
		if events != expected or lake.actors.size() != reference.actors.size():
			_check(false, "ordered lake events or membership at %d" % tick)
			break
		for event in events:
			hits += int(event.kind == "repel")
			seen[event.kind] = true
		for i in lake.actors.size():
			var actual := lake.actors[i]
			var model := reference.actors[i]
			seen[actual.action] = true
			if runtime.lake_fields.swans:
				var id := lake._animals.members[i]
				_check(store.read(id, key.position) == model.pos and is_equal_approx(store.read(id, key.speed), model._speed)
						and is_equal_approx(store.read(id, key.yaw), model.yaw) and is_equal_approx(store.read(id, key.phase), model.phase),
						"native motion and serial controller disagree at %d member %d" % [tick, i])
			if actual.index != model.index or actual.pos != model.pos or actual.action != model.action \
					or actual.elapsed != model.elapsed or actual.clock != model.clock or actual.events != model.events \
					or not is_equal_approx(actual.phase, model.phase) or not is_equal_approx(actual.yaw, model.yaw):
				_check(false, "repaired school or swan differs at tick %d actor %d" % [tick, i])
				host.free()
				return
		if tick == 38 or tick == 60:
			_check(survivor.koi_id == original and lake._members[1] == original
					and store.read(original, key.order) == 1 and store.read(original, key.member) == 2
					and store.read(original, key.clock) == survivor.clock and store.read(original, key.elapsed) == survivor.elapsed
					and not store.alive(lost), "repair changes event order without shifting formation or time")
	_check(hits == 1 and seen.has_all(["scatter", "feed", "recover", "breach", "warn", "peck", "flight"]),
			"full mixed lake traces")
	host.free()


func _target(id: int, pos: Vector3) -> Dictionary:
	return {"id": id, "pos": pos, "splash": false, "speed": 0.0, "form": "water",
			"bottom": pos.y - 0.5, "rising": false, "mass": 0.9}


func _encounters(result: Dictionary) -> void:
	var clear := func(_a, _b): return true
	var swan := Actor.new(_site(result, "swan"))
	var t := _target(1, swan.site.landing.move_toward(swan.origin, 3.6))
	t.pos.y = swan.origin.y + 0.35
	var hits := 0
	for i in 125:
		if i == 20:
			t.pos = swan.site.landing + Vector3.UP * 0.35
		swan.step(DT, [t], clear)
		if i == 10:
			_check(swan.action == "warn" and swan.events.is_empty(), "wings first")
		hits += swan.events.size()
	_check(hits == 1, "one peck")
	t.pos = swan.origin + Vector3.UP * 10
	swan.step(DT, [t], clear)
	_check(swan.action == "glide", "retreat stops defense")
	for i in 100:
		swan.step(DT, [t], clear)
	t.pos = swan.site.landing + Vector3.UP * 0.35
	swan.step(DT, [t], clear)
	_check(swan.action == "warn", "defense restarted")
	swan.interrupt()
	swan.step(DT, [t], clear)
	_check(swan.events.is_empty(), "interrupted swan")
	var fish := Actor.new(_site(result, "koi"))
	var food := fish.origin + Vector3.UP * 0.48
	t = _target(1, food)
	t.splash = true
	fish.step(DT, [t], clear, food)
	_check(fish.action == "dart" and fish.events.size() == 1, "splash scatters")
	t.splash = false
	hits = 0
	for i in 190:
		fish.step(DT, [t], clear, food)
		hits += fish.events.size()
		_check(fish.pos.y < food.y and fish.pos.y > fish.site.bed + 0.12, "fish clearance")
	_check(hits == 1 and fish.action == "feed" and fish.pos.distance_to(food) < 0.55, "quiet approach")
	fish.interrupt()
	fish.step(DT, [t], clear, food)
	_check(fish.events.is_empty(), "interrupted koi")
	var turtle := Actor.new(_site(result, "pond_turtle"))
	t = _target(1, turtle.pos + Vector3.UP * 0.68)
	t.on_shell = true
	turtle.step(DT, [t], clear)
	_check(turtle.rider == 1 and turtle.events.size() == 1, "light boarding")
	t.mass = Actor.CAPACITY_KG + 0.1
	turtle.step(DT, [t], clear)
	_check(turtle.rider == 0 and turtle.events.size() == 1 and not turtle.supporting(), "release before descent")
	for i in 48:
		turtle.step(DT, [], clear)
	_check(turtle.pos.y < turtle.origin.y - 0.3 and turtle.pos.y > turtle.site.bed, "safe dive")
	for i in 135:
		turtle.step(DT, [], clear)
	_check(turtle.supporting(), "surface")
	t.mass = 0.3
	turtle.step(DT, [t], clear)
	turtle.interrupt()
	_check(turtle.rider == 0 and not turtle.supporting(), "interrupted ride")
	print("LAKE_CONTACTS seed=2485 swan=1 koi=1 turtle=board,release ", turtle.origin)


func _pulse(result: Dictionary) -> void:
	var lake := Lake.new()
	root.add_child(lake)
	var site := _site(result, "crystal_jellyfish")
	lake.build({"records": [site]})
	var jelly := lake.actors[0]
	var rock := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	rock.add_child(shape)
	rock.position = jelly.pos + Vector3.RIGHT * 1.1
	root.add_child(rock)
	await physics_frame
	await physics_frame
	var left := _target(1, jelly.pos + Vector3.LEFT * 2)
	var exposed := _target(2, jelly.pos + Vector3.BACK * 2)
	var behind := _target(3, jelly.pos + Vector3.RIGHT * 2)
	var dry := _target(4, jelly.pos + Vector3.UP * 1.5)
	var targets := [left, exposed, exposed, behind, dry]
	var count := 0
	for i in 85:
		if i == 25:
			_check(jelly.action == "charge" and lake.rigs[0].get_node("Warning").light_energy > 1.5
					and lake.locks.is_empty(), "visible warning before discharge")
			left.pos.x -= 2
		var events := lake.advance(DT, targets, [], lake.visible_path)
		for event in events:
			_check(event.target == 2 and i >= 51, "only exposed target after warning")
			count += 1
		if i == 56:
			_check(lake.locks.keys() == [2], "bounded interruption")
	_check(count == 1 and lake.locks.is_empty(), "one pulse and full recovery")
	for i in 260:
		lake.advance(DT, targets, [], lake.visible_path)
		if jelly.action == "charge":
			break
	_check(jelly.action == "charge", "new charge")
	lake.interrupt(jelly)
	jelly.resume()
	for i in 67:
		_check(lake.advance(DT, targets, [], lake.visible_path).is_empty(), "no delayed pulse")
	for i in 130:
		lake.advance(DT, targets, [], lake.visible_path)
		if not lake.locks.is_empty():
			break
	_check(not lake.locks.is_empty(), "fresh contact after resuming")
	lake.interrupt(jelly)
	_check(lake.locks.is_empty(), "interruption clears active hold immediately")
	rock.free()
	lake.free()
	print("LAKE_PULSE seed=2485 ", site.transform.origin, " contacts=", count, " restored=true")


func _survey_contract(survey: Survey, rows: Array, result: Dictionary, plan: RefCounted) -> void:
	var homes := {}
	var keys := {}
	var f: RefCounted = plan.valley.field
	var accepted := []
	for r in result.records:
		_check(not homes.has(r.home) and not keys.has(r.candidate), "unique home " + r.home)
		homes[r.home] = true
		keys[r.candidate] = true
		_check(not plan.masked(r.at) and not Survey._mouth(f, r.at), "outside channels and protected space")
		if not r.tree:
			_check(Survey._inside(f, r.at) and r.landing.y > f.water_level, "lake to dry perch")
			_check(r.transform.origin.y <= f.water_level and r.transform.origin.y > f.height(r.at), "waterline")
		_check(not Survey._conflict(r, accepted), "final clearances")
		accepted.append(r)
	for key in result.rejected:
		_check(not keys.has(key) and result.rejected[key] != "", "documented omission")
	_check(result.rejected.size() + keys.size() == rows.size() * 7, "one decision per candidate")
	# Cap only an isolated copy of the measured bed, never the generated field.
	var shoal := Rules.new()
	shoal.valley = Rules.Valley.new(plan.valley.terrain_seed)
	var field: Survey.Field = f.for_survey()
	shoal.valley.field = field
	for center in field.lakes:
		for z in range(-98, 99):
			for x in range(-98, 99):
				var slot := Survey.Field.nearest(center + Vector2(x, z) * Survey.Field.PITCH)
				field.heights[slot] = maxf(field.heights[slot], field.water_level - 1.6)
				field.beds[slot].x = field.heights[slot]
	var shallow := survey.resolve(survey.sample(shoal))
	_check(_site(shallow, "crystal_jellyfish").is_empty() and not _site(shallow, "swan").is_empty()
			and "no_clear_deep" in shallow.rejected.values(), "omit only the deep encounter")
	for source in ["sea", "river", "tidal"]:
		var row: Dictionary = rows.front().duplicate(true)
		row.source = source
		var refused := survey.resolve([row])
		_check(refused.records.is_empty() and refused.rejected.values().count(source) == 7, "reject " + source)
	var turtle := _site(result, "pond_turtle")
	if not turtle.is_empty():
		var claimed := survey.resolve(survey.sample(plan, {}, [turtle]))
		_check(claimed.rejected.has(turtle.candidate), "prior occupation wins")
		for r in claimed.records:
			_check(r.at.distance_to(turtle.at) >= r.radius + turtle.radius, "neighbor clearance")
	var replay := survey.sample(plan)
	var rng := RandomNumberGenerator.new()
	rng.seed = plan.valley.terrain_seed
	for i in replay.size():
		var j := rng.randi_range(i, replay.size() - 1)
		var tmp := replay[i]
		replay[i] = replay[j]
		replay[j] = tmp
	_check(survey.resolve(replay) == result, "shuffled worker replay")


func _actions(result: Dictionary) -> void:
	var clear := func(_a, _b): return true
	var turtle := Actor.new(_site(result, "pond_turtle"))
	var swan := Actor.new(_site(result, "swan"))
	var fish := Actor.new(_site(result, "koi"))
	var actions := {}
	var low := INF
	for i in 1500:
		for actor in [turtle, swan, fish]:
			actor.step(DT, [], clear)
			actions[actor.action] = true
		low = minf(low, turtle.pos.y - turtle.origin.y + turtle._water_depth())
	_check(actions.has_all(["glide", "preen", "dabble", "flight", "breach", "school",
			"paddle", "crawl", "slide", "bask"]), "round trip and natural actions " + str(actions))
	_check(low > 0.12, "turtle clears actual bed")


func _live() -> void:
	seed(2485)
	var entry := _start_play(true)
	var island := entry.get_node("Islet")
	var region: Node = island.valley_region
	var player: Node = island.course.player_state
	var lake: Lake = region.biomes.lake
	_check(not lake.shells.is_empty(), "shared lake has turtle support")
	var turtle: Actor = lake.shells.keys()[0]
	await region.sync(island.pcg_plan, true)
	_check(lake.shells.has(turtle), "unchanged survey preserves identity")
	player.water_learned = true
	player.spawn("water", turtle.pos + Vector3.UP * 0.73)
	var boards := 0
	var releases := 0
	for i in 150:
		await physics_frame
		if i == 110:
			_check(player.form_id == "water" and turtle.rider == player.body.get_instance_id()
					and turtle.pos.distance_to(turtle.origin) > 1.35, "soft rider travels with support")
			player.apply_load(0.7)
		for event in turtle.events:
			if event.kind == "board":
				boards += 1
			elif event.kind == "release":
				releases += 1
				_check(turtle.pos.y == turtle.origin.y and lake.shells[turtle].collision_layer == 0,
						"release before dive")
	_check(boards == 1 and releases == 1 and turtle.action == "dive" and turtle.rider == 0,
			"live ride counts %d/%d" % [boards, releases])
	player.apply_load(0.0)
	print("LAKE_RIDE ", turtle.origin, " -> ", turtle.pos, " board=", boards, " release=", releases)
	var pulses := 0
	for jelly in lake.actors:
		if jelly.species != "crystal_jellyfish":
			continue
		player.spawn("rock", jelly.pos - jelly.site.transform.basis.z * 2.1)
		for i in 95:
			await physics_frame
			pulses += jelly.events.size()
			if i == 58:
				_check(lake.locks.has(player.body.get_instance_id()), "live pulse")
			if i == 58 or i == 74:
				player.body.apply_central_impulse(Vector3.RIGHT * player.body.mass)
			if i == 62:
				_check(absf(player.body.linear_velocity.x) < 0.15, "horizontal impulse interrupted")
			if i == 78:
				_check(player.body.linear_velocity.x > 0.25, "same impulse works after release")
		_check(lake.locks.is_empty(), "live recovery")
		break
	_check(pulses == 1, "single live discharge")
	region.biomes.remove_child(lake)
	_check(not turtle.enabled and not turtle.rider and lake.locks.is_empty(), "owner unload")
	lake.free()
	entry.free()
