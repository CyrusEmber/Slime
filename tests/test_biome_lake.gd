extends "res://tests/batch_case.gd"

const Lake := preload("res://scripts/biomes/lake/region.gd")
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
	var env: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/environment.json"))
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
		if value == 2485:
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


func _models(result: Dictionary, survey: Survey) -> void:
	var lake := Lake.new()
	root.add_child(lake)
	lake.build(result)
	_check(not lake.is_physics_processing() and lake.shells.is_empty(), "preview stays still")
	var before := []
	for actor in lake.actors:
		before.append(actor.pos)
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
	_check(deck.rider == 11 and boarded.filter(func(e): return e.kind == "board").size() == 1,
			"only one competing rider")
	lake.interrupt(deck)
	_check(not deck.rider and lake.shells[deck].collision_layer == 0, "support disappears on interruption")
	var fish := []
	for i in lake.actors.size():
		if lake.actors[i].species == "koi" and lake.actors[i].index == 0:
			fish.append(lake.rigs[i])
	if fish.size() >= 2:
		_check(fish[0].get_node("Tail").mesh == fish[1].get_node("Tail").mesh, "shared meshes")
		fish[0].get_node("Tail").rotation.y = 0.8
		_check(fish[1].get_node("Tail").rotation.y != 0.8, "independent poses")
	lake.free()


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
