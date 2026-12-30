extends SceneTree

const Meadow := preload("res://scripts/biomes/meadow/runtime.gd")
const Survey := Meadow.Survey
const Cap := Meadow.Encounter.Mushroom
const Rules := preload("res://scripts/gen/poi_regions.gd")
const Cover := preload("res://scripts/pcg/valley_cover.gd")
const Provider := preload("res://tests/mainland_provider.gd")
const DT := 1.0 / 60.0
var _ok := true


func _check(value: bool, message: String) -> void:
	if not value:
		push_error("Meadow: " + message)
		_ok = false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_check(Meadow.tree_filter(6) == 0 and Meadow.tree_filter(63) == 0
			and Meadow.tree_filter(64) == SlimeECS.FILTER_FRAGMENT
			and Meadow.tree_filter(255) == SlimeECS.FILTER_FRAGMENT
			and Meadow.tree_filter(256) == (SlimeECS.FILTER_FRAGMENT | SlimeECS.FILTER_ROW_MASK),
			"independent tree policy follows the measured ranges")
	_roster()
	_spring()
	for value in [2485, 76]:
		_field(value)
	await _world()
	print("PASS_BIOME_MEADOW=", _ok)
	quit(0 if _ok else 1)


func _roster() -> void:
	var data := Survey.new().roster
	_check(data.trees.has_all(["apple", "white_oak", "silver_birch"]), "trees")
	_check(data.animals.has_all(["rabbit", "red_fox", "sika_deer"])
			and data.animals.sika_deer == ["fawn", "adult"], "one slot per species")
	_check(data.monsters.has("bounce_mushroom"), "meadow monster")
	var catalog := preload("res://data/world/catalog.tres")
	var deer := catalog.get_species(&"sika_deer")
	_check(catalog.get_species(&"fawn") == null, "age is not a species")
	var recipes := catalog.meadow_recipes()
	var young: Dictionary = deer.resolve_recipe(&"fawn")
	var adult: Dictionary = deer.resolve_recipe(&"adult")
	_check(young.model == adult.model and young.model.meshes.has("neck"), "shared deer model")
	_check(young.animation == deer and young.quadruped.lift == deer.lift, "blueprint motion")
	_check(young.shape.height == 1.32 and young.radius == 0.57, "young inherits recipe")
	_check(adult.shape.height == 1.82 and adult.radius == 0.75, "adult overrides")
	_check(young.model_id == "fawn" and adult.model_id == young.model_id, "stable model seed")
	adult.shape.height = 0.0
	_check(young.shape.height == recipes.sika_deer.shape.height and young.shape.height == 1.32,
			"independent shapes")
	_check(deer.resolve_recipe(&"missing").is_empty(), "reject unknown age")
	for species in data.trees:
		var silhouettes := []
		_check(data.trees[species].size() == 3, "variant count")
		for variant in 3:
			var model := Meadow.Trees.new().build(species, variant)
			var bounds: AABB = model.leaves.get_aabb()
			_check(not silhouettes.has(bounds) and bounds.position.y > 0.5, "distinct raised crown")
			silhouettes.append(bounds)
			_check(model.supports.size() > 8 and model.wood.get_aabb().position.y < 0, "root contact")
			for segment in model.supports:
				var points: PackedVector3Array = segment.shape.points
				_check(points.size() == 20 and segment.a.distance_to(segment.b) > 0.1, "wood contact rings")
			print("MODEL ", species, " ", variant, " wood=", model.wood.get_meta("triangles"),
					" leaves=", model.leaves.get_meta("triangles"), " contacts=", model.supports.size())


func _spring() -> void:
	var peaks := []
	for mass in [0.3, 2.6, 90.0]:
		var cap := Cap.new()
		for tick in 40:
			cap.sample(1, 0.84, 1.1, -4, mass, DT)
		_check(cap.releases == 0, "side contact")
		cap.sample(1, 1.25, 0, -0.2, mass, DT)
		cap.sample(1, Cap.HEIGHT, 0, 0, mass, DT)
		for tick in 24:
			cap.sample(1, Cap.HEIGHT - 0.03, 0, -1, mass, DT)
		_check(cap.releases == 0, "shifting weight without separation")
		cap.sample(1, 1.41, 0, -4, mass, DT)
		var peak := 0.0
		var first := 0.0
		for tick in 36:
			first += cap.sample(1, Cap.HEIGHT - cap.depth, 0, -4 if tick == 0 else 0, mass, DT)
			peak = maxf(peak, cap.depth)
		_check(first > 0 and cap.releases == 1 and peak <= Cap.LIMIT, "one release at rest")
		peaks.append(peak)
		cap.sample(1, 1.4, 0, -4, mass, DT)
		var warned := false
		var second := 0.0
		for tick in 36:
			second += cap.sample(1, Cap.HEIGHT - cap.depth, 0, -4 if tick == 0 else 0, mass, DT)
			warned = warned or cap.warning
		_check(warned and second > first and cap.releases == 2, "separation, warning, stronger launch")
		cap.sample(1, 1.6, 0, -5, mass, DT)
		cap.sample(1, 0.94, 0, -5, mass, DT)
		cap.interrupt()
		for tick in 40:
			cap.sample(1, 0.94, 0, 0, mass, DT)
		_check(cap.releases == 2 and cap.depth == 0, "no replay after unload")
		cap.sample(1, 1.55, 0, -5, mass, DT)
		cap.sample(1, 0.93, 0, -5, mass, DT)
		for tick in 24:
			cap.sample(2, 0.93, 0, 0, mass, DT)
		_check(cap.releases == 2, "a replacement body cannot inherit a pending release")
		cap.free()
	_check(peaks[0] < peaks[1] and peaks[1] < peaks[2], "mass response")
	print("MEADOW cap peaks=", peaks)


func _field(value: int) -> void:
	var plan := Rules.new()
	_check(plan.read_file(Rules.WORLD), "world input")
	var data := plan.draft()
	data.valley.terrain_seed = value
	data.valley.mode = "mainland"
	_check(plan.parse(data), "mainland plan")
	plan.valley.mainland.provider = Provider
	_check(plan.generate(func(_x, _z): return 1.0, 0.0), "generate")
	var wild := Survey.Wildlife.new()
	wild.build(plan, {}, Cover.forage(plan))
	var before := wild.groups.duplicate(true)
	var preview := Survey.new()
	var play := Survey.new()
	preview.build(plan.valley, wild, {})
	play.build(plan.valley, wild, {}, true)
	_check(preview.sites == play.sites and preview.omitted == play.omitted, "order independent records")
	_check(before == wild.groups and wild.recipes.size() == 8, "original pairs and recipes untouched")
	_check(preview.reject(preview._start) == "arrival" and preview.reject(plan.valley.field.lakes[0]) != "",
			"protect arrival and reject lake")
	var owners := {}
	for z in range(20, Survey.Field.WIDTH - 20, 8):
		for x in range(20, Survey.Field.WIDTH - 20, 8):
			var point := Survey.Field.ORIGIN + Vector2(x, z)
			var habitat := plan.valley.field.habitat(point)
			owners[habitat] = true
			if habitat != Survey.Field.Habitat.MEADOW:
				_check(not preview.reject(point).is_empty(), "no foreign home on bank, coast, upland or forest")
	_check(owners.has(Survey.Field.Habitat.WOODS) and owners.has(Survey.Field.Habitat.MEADOW), "cross a real forest edge")
	_check(not preview.sites.is_empty() and not preview.omitted.is_empty(), "positive and negative sites")
	if value == 2485:
		_blueprints(plan.valley, wild, preview)
	var occupied := {}
	for site in preview.sites:
		_check(site.cap.radius > 2 and site.cap.clearance >= 6, "landing and headroom")
		for home in site.homes.values():
			var at := Survey._xz(home)
			_check(not occupied.has(at) and not plan.masked(at) and plan.valley.field.grade(at) <= 0.13, "dry unique home")
			occupied[at] = true
		for tree in site.trees:
			_check(site.at.distance_to(Survey._xz(tree)) > tree.radius + site.cap.radius, "open approach")
			var facing: Vector2 = site.at.direction_to(Survey._xz(tree))
			_check(facing.dot(site.at.direction_to(preview._mill)) <= 0.78, "mill sightline")
	print("MEADOW seed=", value, " sites=", preview.sites.size(), " homes=", occupied.size(),
			" rejected=", preview.omitted.size())
	if not preview.sites.is_empty():
		var at: Vector2 = preview.sites.front().at
		var blocked := Survey.new()
		var fixture := Node3D.new()
		var canopy := Node3D.new()
		canopy.name = "Cover"
		canopy.set_meta("crowns", [Rect2(at - Vector2.ONE, Vector2.ONE * 2)])
		canopy.set_meta("shrub_roots", PackedVector3Array())
		fixture.add_child(canopy)
		blocked.build(plan.valley, wild, {Survey.Plan.cell_at(at): fixture})
		_check(blocked.omitted.get(preview.sites.front().id) == "overhead", "crown over landing")
		fixture.free()
		wild._block(at + Vector2.RIGHT, 1.0)
		_check(preview.reject(at) == "landing", "rock blocks landing")


func _blueprints(valley: Survey.Plan, wild: Survey.Wildlife, original: Survey) -> void:
	var generated := Survey.new()
	generated.definitions = Survey.BIOME.duplicate()
	generated.definitions.animals = Survey.BIOME.animals.duplicate()
	generated.definitions.trees = Survey.BIOME.trees.duplicate()
	var deer := generated.definitions.member(&"sika_deer").duplicate()
	deer.body_id = deer.id
	deer.id = &"test_deer"
	deer.stride = 0.92
	generated.definitions.animals.append(deer)
	var oak := generated.definitions.member(&"white_oak").duplicate()
	oak.body_id = oak.id
	oak.id = &"test_oak"
	generated.definitions.trees.append(oak)
	generated.build(valley, wild, {})
	_check(generated.sites.size() == original.sites.size(), "same site count")
	var found := {}
	for i in generated.sites.size():
		var site := generated.sites[i]
		var encounter := Meadow.Encounter.new()
		encounter.setup(site, wild, {"mushroom": Meadow.Models.mushroom()}, null, generated.definitions)
		for key in site.homes:
			var home: Dictionary = site.homes[key]
			if home.has("definition_id"):
				var actor: Node = encounter.actors[key]
				var binding: Meadow.WorldObject = Meadow.WorldObject.lookup(actor)
				_check(binding.query(encounter).definition == deer.id and actor.recipe.stride == 0.92,
						"generated deer consumes copied blueprint")
				found[deer.id] = true
				home.erase("definition_id")
		for tree in site.trees:
			if tree.has("definition_id"):
				_check(Meadow.WorldObject.describe(tree).definition == oak.id, "generated oak")
				found[oak.id] = true
				tree.erase("definition_id")
		_check(site == original.sites[i], "blueprints retain every original placement")
		encounter.free()
	_check(found.size() == 2, "new IDs generated: " + str(found.keys()))
	_check(not Survey.BIOME.member(deer.id), "isolated roster")


func _world() -> void:
	seed(2485)
	var entry := preload("res://scenes/play_test.tscn").instantiate()
	if "--shoal" in OS.get_cmdline_user_args():
		var plan := Rules.new()
		_check(plan.read_file(Rules.WORLD), "alternate coast")
		var data := plan.draft()
		data.valley.terrain_seed = 76
		data.valley.mode = "mainland"
		_check(plan.parse(data), "alternate mainland")
		entry.get_node("Islet").pcg_plan = plan
		entry.get_node("Islet").playable = true
	root.add_child(entry)
	current_scene = entry
	var island := entry.get_node("Islet")
	var region: Node = island.valley_region
	var meadow: Meadow = region.biomes.meadow
	_check(meadow.is_physics_processing(), "shared meadow is active")
	var preview := meadow.survey.sites
	print("MEADOW final cover seed=", region.world.terrain_seed, " sites=", preview.size())
	var group: Meadow.Encounter
	for site in meadow.survey.sites:
		if site.homes.size() == 4 and site.trees.size() == 3:
			group = meadow.groups[site.id]
			break
	_check(group != null, "all species on final generated cover")
	if group:
		meadow.sync(island, region, true, meadow.survey)
		_check(meadow.groups[group.name] == group, "same actors on resync")
		print("MEADOW active=", group.name, " cap=", group.cap.position)
		var bag: Node = island.course.resources
		_tree_contacts(meadow, bag)
		_animals(group, bag)
		var state: Node = island.course.player_state
		state.spawn("primitive", group.cap.position + Vector3.UP * 2.4)
		var rise := 0.0
		var peak := 0.0
		var clearance := 0.0
		for frame in 76:
			await physics_frame
			rise = maxf(rise, state.body.body_velocity().y)
			peak = maxf(peak, group.cap.depth)
			if group.cap.releases:
				clearance = maxf(clearance, state.surface_contact().y - group.cap.position.y - Cap.HEIGHT)
		print("MEADOW physical releases=", group.cap.releases, " up=", rise, " travel=", peak, " clearance=", clearance)
		_check(group.cap.releases == 1 and rise > 2.0 and peak > 0.0 and clearance > 1.0, "physical player launched once")
		var second_peak := 0.0
		var warned := false
		for tick in 75:
			await physics_frame
			warned = warned or group.cap.warning
			second_peak = maxf(second_peak, state.body.body_velocity().y)
			if group.cap.releases == 2 and second_peak > rise:
				break
		print("MEADOW relanding count=", group.cap.releases, " warning=", warned, " up=", second_peak)
		_check(warned and group.cap.releases == 2 and second_peak > rise, "actual separated second landing")
		await _ride(group, state)
	unload_current_scene()
	for frame in 6:
		await process_frame


func _ride(group: Meadow.Encounter, state: Node) -> void:
	var deer: Meadow.Encounter.Actor = group.actors.adult
	state.spawn("primitive", group._back.position + Vector3.UP * 0.92)
	var frames := 0
	var start := Vector3.ZERO
	var travelled := 0.0
	for tick in 115:
		await physics_frame
		if group.rider:
			if frames == 0:
				start = state.body.body_center()
			frames += 1
			travelled = maxf(travelled, ((state.body.body_center() - start) * Vector3(1, 0, 1)).length())
			if travelled > 0.38:
				break
	print("MEADOW ride frames=", frames, " travel=", travelled, " deer=", deer.position)
	_check(frames > 8 and travelled > 0.22, "real light body travels on back")
	var solver: Node = state.body.get_node("Slime")
	solver.apply_central_impulse(Vector3.UP * 4.6 * solver.total_mass)
	for tick in 6:
		await physics_frame
	_check(not group.rider, "departed real body released")


func _tree_contacts(meadow: Meadow, bag: Node) -> void:
	var tree: Meadow.MeadowTree
	for candidate in meadow.trees.values():
		_check(candidate.get_child_count() > 10 and candidate.crown.mesh != null, "structural wood and foliage")
		if candidate.species == "apple":
			tree = candidate
		else:
			var expected: String = Meadow.MeadowTree.YIELD[candidate.species]
			var dropped := []
			var receiver := func(kind, at, mesh):
				dropped.append(kind)
				return at.is_finite() and mesh != null
			_check(candidate.strike(3.0, receiver) and not candidate.strike(3.0, receiver)
					and dropped == [expected], "one acorn or bark per recovery")
			candidate.advance(60, 6, true)
			_check(candidate.attached.visible and not is_zero_approx(candidate.crown.rotation.z), "regrow and flutter")
	var count: int = bag.loose.size()
	_check(not tree.strike(0.2, meadow.drop), "weak contact")
	_check(not tree.strike(3.0, func(_kind, _point, _mesh): return false)
			and tree.attached.visible, "rejected drop leaves fruit attached")
	_check(tree.strike(3.0, meadow.drop) and not tree.strike(3.0, meadow.drop), "one fruit")
	_check(not tree.attached.visible and bag.loose.size() == count + 1
			and bag.loose.back().get_meta("meadow_yield") == "apple", "one real pickup and gap")
	var saved := meadow.remaining()
	meadow.restore_growth({})
	_check(tree.attached.visible and meadow.remaining().is_empty(), "legacy tree defaults")
	meadow.restore_growth(saved)
	_check(not tree.attached.visible and meadow.remaining() == saved, "restore changed tree only")
	tree.advance(59, 0, true)
	_check(not tree.attached.visible, "gap stays until regrowth")
	tree.advance(1, 0, true)
	_check(tree.attached.visible, "regrowth")
	var nested := []
	var reenter := func(_kind, _point, _mesh):
		nested.append(tree.strike(3.0, func(_a, _b, _c): return true))
		return true
	_check(tree.strike(3.0, reenter) and nested == [false], "reentrant drop only once")
	var phase := tree._phase
	var center: Vector3 = meadow._island.course.player_state.body.body_center()
	var near := tree.position.distance_squared_to(center) <= Meadow.Schedule.FAR_SQ
	var wind: float = meadow._island.weather.state.air.wind_speed
	meadow._physics_process(0.25)
	_check(is_equal_approx(meadow.remaining()[String(tree.name)], 59.75), "one clock per physical step")
	_check(is_equal_approx(tree._growth.read(tree.entity, &"tree_shake"), 0.6),
			"shake advances once, including distant trees")
	_check(is_equal_approx(tree._phase, phase + (0.25 * (1.2 + wind * 0.24) if near else 0.0)),
			"only near tree phases advance")
	tree.advance_pose(0.25, 0.0, false)
	_check(is_equal_approx(meadow.remaining()[String(tree.name)], 59.75), "pose cannot advance regrowth")
	meadow.restore_growth({})


func _animals(group: Meadow.Encounter, bag: Node) -> void:
	var rabbit: Meadow.Encounter.Actor = group.actors.rabbit
	var fox: Meadow.Encounter.Actor = group.actors.red_fox
	var deer: Meadow.Encounter.Actor = group.actors.adult
	var young: Meadow.Encounter.Actor = group.actors.fawn
	_check(deer.pose != young.pose and deer.pose.parts.body.mesh == young.pose.parts.body.mesh
			and deer.pose.parts.head.mesh.get_blend_shape_count() == 2, "independent deer poses")
	var fruit: RigidBody3D = bag.add_item("berry", group.tunnel + Vector3.UP * 0.14)
	fruit.sleeping = true
	var quest: RigidBody3D = bag.add_item("berry", fruit.position)
	quest.delivery_pending = true
	quest.sleeping = true
	_check(group.edible(fruit) and not group.edible(quest), "protect cargo")
	for tick in 240:
		group._rabbit(DT, Vector3.INF, false)
		if group.bite > 0:
			break
	_check(group.bite > 0, "start bite")
	for tick in 160:
		group._rabbit(DT, rabbit.position, true)
	_check(group.bite == 0 and group.bites == 0 and not rabbit.visible
			and fruit in bag.loose and quest in bag.loose, "interrupted bite reaches cover")
	for tick in 280:
		group._rabbit(DT, Vector3.INF, false)
		if group.bites:
			break
	_check(group.bites == 1 and fruit not in bag.loose and quest in bag.loose, "one legal bite")
	rabbit.position = group.tunnel
	group._fox(DT, Vector3.INF, false, false)
	_check(fox.action == &"crouch", "fox stalk")
	group._fox(DT, fox.position + Vector3.RIGHT, false, false)
	for tick in 120:
		group._fox(DT, Vector3.INF, false, false)
	_check(group.hunt.phase == 0 and group.catches == 0, "player cancels pending pounce")
	group._rest = 0
	for tick in 190:
		group._fox(DT, Vector3.INF, false, false)
		if group.catches:
			break
	_check(group.catches == 1 and group.hunt.phase == 0 and quest in bag.loose, "one successful new pounce")
	var snack: RigidBody3D = bag.add_item("berry", fox.position + Vector3.UP * 0.16)
	snack.sleeping = true
	for tick in 20:
		group._fox(DT, Vector3.INF, false, false)
		if group.carried:
			break
	_check(group.carried == snack and snack not in bag.loose, "idle fox takes the original loose object")
	group._fox(DT, fox.position + Vector3.RIGHT * 3.0, true, false)
	_check(not group.carried and bag.loose.count(snack) == 1 and fox.action == &"flee", "fire interrupts carry")
	var seat := group._back.position
	var top := deer.position.y + group._top
	var push := Vector3.ZERO
	for tick in 60:
		seat = group._back.position
		top = deer.position.y + group._top
		push += group.deer_step(DT, 42, seat + Vector3.UP * 0.55, top, 0.4, Vector3.ZERO, false)
	_check(group.rider == 42 and push.length() > 0.1 and deer.position.distance_to(deer.home) > 0.1, "travel on deer")
	group.deer_step(DT, 42, seat, top, 0.4, Vector3.UP * 3, true)
	_check(group.rider == 0 and group.deer_step(DT, 42, seat, top, 0.4, Vector3.ZERO, false).is_zero_approx(),
			"jump releases before next stride")
	group.interrupt()
	group.deer_step(DT, 42, group._back.position, deer.position.y + group._top, 2.6, Vector3.ZERO, false)
	_check(group.rider == 0, "heavy visitor does not attach")
	var near_young := young.position.move_toward(deer.position, 0.8)
	for tick in 20:
		group.deer_step(DT, 42, near_young, near_young.y, 0.4, Vector3.ZERO, false)
	_check(deer.action == &"lower" and group.nudges == 0, "lower antlers before contact")
	group.interrupt()
	group.deer_step(DT, 42, deer.position + Vector3.UP * 10, 20, 0.4, Vector3.ZERO, false)
	_check(group.nudges == 0, "broken warning cannot nudge")
	for tick in 210:
		group.deer_step(DT, 42, near_young, near_young.y, 0.4, Vector3.ZERO, false)
	_check(group.nudges == 1, "one defensive nudge")
	group.interrupt()
	_check(group.rider == 0 and group.carried == null and group.hunt.phase == 0, "unload")
	print("MEADOW bites=", group.bites, " new_strikes=", group.catches, " rider=", group.rider)
