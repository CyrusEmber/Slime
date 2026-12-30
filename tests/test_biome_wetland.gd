extends "res://tests/batch_case.gd"

const Rules := preload("res://scripts/gen/poi_regions.gd")
const Provider := preload("res://tests/mainland_provider.gd")
const Survey := preload("res://scripts/biomes/wetland/survey.gd")
const Encounter := preload("res://scripts/biomes/wetland/encounter.gd")
const Trees := preload("res://assets/models/biomes/wetland/trees.gd")
const Region := preload("res://scripts/biomes/wetland/region.gd")
const DT := 1.0 / 60.0
var _blocked := false
var _cargo := 3.75
var _load := 3.75
var _passed := true


class TestVisitor extends Node:
	var body := TestBody.new()
	var load_kg := 2.5

	func inventory_summary() -> Dictionary:
		return {"mass_kg": 2.5}

	func apply_load(kg: float) -> void:
		load_kg = kg


class TestBody extends RigidBody3D:
	func body_center() -> Vector3:
		return position

	func body_extent(_direction: Vector3) -> float:
		return 0.25

	func body_velocity() -> Vector3:
		return linear_velocity


func _check(ok: bool, label: String) -> void:
	if not ok:
		push_error(label)
		_passed = false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var survey := Survey.new()
	_models(survey.roster)
	var roster := survey.roster
	_check(roster.trees.size() == 3 and roster.animals.size() == 3
			and roster.monsters.keys() == ["mud_creature"], "wetland roster")
	for value in [2485, 76]:
		var plan := Rules.new()
		_check(plan.read_file(Rules.WORLD), "read geography")
		var data := plan.draft()
		data.valley.terrain_seed = value
		data.valley.mode = "mainland"
		_check(plan.parse(data), "parse geography")
		plan.valley.mainland.provider = Provider
		_check(plan.generate(func(_x, _z): return 1.0, 0.0), "generate mainland")
		var samples := Survey.Banks.new().collect(plan)
		var preview := survey.rank(value, samples)
		samples.reverse()
		_check(preview == survey.rank(value, samples), "worker order")
		var counts := {}
		var reasons := {}
		for record in preview.omitted:
			reasons[record.reason] = reasons.get(record.reason, 0) + 1
		for entry in preview.homes + preview.trees:
			counts[entry.species] = counts.get(entry.species, 0) + 1
			var p: Vector3 = entry.transform.origin
			_check(not plan.masked(Vector2(p.x, p.z)), "reserved site")
		print("wetland ", value, " ", counts, " ", reasons, " cover ", preview.cover.size())
		for id in roster.trees.keys() + Survey.SPECIES:
			_check(counts.has(id), "%d missing %s" % [value, id])
		_samples(survey, samples, value)
		_exercise(preview, plan, value)
	_case_done(0 if _passed else 1)


func _samples(survey: Survey, samples: Array, value: int) -> void:
	var sample: Dictionary = samples.filter(func(s): return not s.home_reason)[0].duplicate(true)
	for key in ["lake", "tidal", "reserved"]:
		sample.exclusion = key
		var rejected := survey.rank(value, [sample])
		_check(rejected.trees.is_empty() and rejected.homes.is_empty() and rejected.omitted[0].reason == key, key)
	sample.exclusion = ""
	sample.headroom = 0.1
	_check(survey.rank(value, [sample]).homes.is_empty(), "clearance")
	sample.headroom = INF
	sample.home_reason = "steep_lip"
	_check(survey.rank(value, [sample]).homes.is_empty(), "lip blocks exit")
	sample.home_reason = ""
	sample.tree_reason = "reserved"
	var duplicated := survey.rank(value, [sample, sample])
	_check(duplicated.homes.size() == 1, "unique home")


func _models(roster: Dictionary) -> void:
	for id in roster.trees:
		var signatures := []
		for v in 3:
			var tree := Trees.new()
			tree.grow(id, v)
			var count := 0
			var signature := []
			for node in tree.get_children():
				if node is CollisionShape3D:
					count += 1
					signature.append(node.transform)
					var mesh: MeshInstance3D = tree.get_child(node.get_index() - 1)
					_check(mesh.position == node.position and mesh.quaternion.is_equal_approx(node.quaternion)
							and is_equal_approx(mesh.scale.y, node.shape.height)
							and is_equal_approx(mesh.scale.x, node.shape.radius * 2), "wood fit")
			_check(not tree.sprays.is_empty() and count > 1 and not signatures.has(signature), id)
			signatures.append(signature)
			tree.free()
	for id in Survey.SPECIES:
		var recipe: Dictionary = roster.animals.get(id, roster.monsters.get(id))
		var model := Encounter.Model.new()
		var twin := Encounter.Model.new()
		model.build(id, recipe.stride)
		twin.build(id, recipe.stride)
		_check(model.torso.get_child(0) != twin.torso.get_child(0), "independent joints")
		for action in recipe.actions:
			for frame in 12:
				model.pose(action, frame / 11.0, 0.01, DT, Vector3.FORWARD)
				_check(model.torso.transform.is_finite() and twin.phase == 0.0, "finite independent poses")
		twin.free()
		model.free()


func _exercise(records: Dictionary, plan: RefCounted, value: int) -> void:
	var field: RefCounted = plan.valley.field
	var preview := Region.new()
	root.add_child(preview)
	preview.mount(records, field.height, func(_a, _b): return true, false)
	var transforms := []
	for node in preview.get_children():
		if node is Encounter:
			transforms.append(node.actor.transform)
		else:
			transforms.append(node.transform)
	_check(preview.encounters.is_empty(), "preview is static")
	preview.free()
	var region := Region.new()
	root.add_child(region)
	region.bind_load(func(): return _cargo, func(kg): _load = kg)
	var before: PackedVector4Array = field.beds.duplicate()
	region.mount(records, field.height, func(_a, _b): return not _blocked, true)
	for node in region.get_children():
		var pose: Transform3D = node.actor.transform if node is Encounter else node.transform
		_check(transforms[node.get_index()] == pose, "preview and play transforms")
	var actors := {}
	for encounter: Encounter in region.encounters.values():
		var id: String = encounter.home.species
		if id != "beaver" or not encounter.home.pile_reason:
			actors[id] = encounter
	_check(actors.size() == 4, "playable ranges")
	if actors.size() < 4:
		region.free()
		return
	var visitor := {"mass": 1.0, "center": Vector3.ZERO, "retreat": false,
			"hot": false, "ice": false, "coat": region.coat}
	visitor.pull = func(speed, dt): visitor.center += speed * dt
	_frog(actors.frog, visitor)
	_duck(actors.mallard, visitor)
	_beaver(actors.beaver, visitor, region)
	for support in actors.beaver.pile.get_children():
		if support is CollisionShape3D:
			for x: float in [-0.42, 0.0, 0.42]:
				for z: float in [-0.16, 0.0, 0.16]:
					var point: Vector3 = support.global_transform * Vector3(x, 0.0, z)
					_check(not plan.masked(Vector2(point.x, point.z)), "pile leaves bridge access")
	_mud(actors.mud_creature, visitor, region)
	for id in actors:
		var encounter: Encounter = actors[id]
		print(value, " ", id, " ", encounter.home.transform.origin,
				" contacts=", encounter.contacts, " end=", encounter.action)
	_check(field.beds == before, "water samples unchanged")
	visitor.erase("pull")
	_step_region(region, actors.mud_creature)
	region.bind_load(func(): return _cargo, func(kg): _load = kg)
	_check(region.coat(), "unload with coating")
	region.free()
	_check(_load == _cargo, "owner release")


func _frog(frog: Encounter, visitor: Dictionary) -> void:
	for kg: float in [0.3, 4.8]:
		frog.actor.transform = frog.home.transform
		frog.cooldown = 0.0
		frog.elapsed = 1.0
		var start := frog.actor.position
		var target := start + frog.actor.basis.z * 2.0
		visitor.center = target
		visitor.mass = kg
		for i in 20:
			frog.advance(DT, visitor, [])
		var a := (frog.actor.position - start).slide(Vector3.UP).length()
		var b := target.distance_to(visitor.center)
		_check(a > 0 and b > 0 and (a > b) == (kg > Encounter.FROG_KG), "mass reversal")
		_check(frog.actor.tongue.visible, "visible latch")
		_blocked = kg < 1.0
		visitor.retreat = not _blocked
		frog.advance(DT, visitor, [])
		_check(not frog.actor.tongue.visible and frog.action == "recover", "tongue break")
		_blocked = false
		visitor.retreat = false
	_check(frog.contacts == 2, "one latch per trial")


func _duck(duck: Encounter, visitor: Dictionary) -> void:
	visitor.center = duck.actor.position
	for i in 200:
		duck.advance(DT, visitor, [])
	_check(duck.contacts == 1 and duck.action == "lead", "startle once")
	for chick in duck.young:
		_check(chick.position.distance_to(duck.actor.position) < 1.25 and chick.phase > 0
				and chick.position.y < duck.home.water, "young follow into water")
	duck.interrupt()
	_check(duck.action == "recover", "interrupt family")


func _stick(parent: Node, at: Vector3) -> Node3D:
	var item := Node3D.new()
	parent.add_child(item)
	item.set_meta("kind", "stick")
	item.position = at
	Trees.Parts.branch(item, Vector3.LEFT * 0.42, Vector3.RIGHT * 0.42, 0.12)
	return item


func _beaver(beaver: Encounter, visitor: Dictionary, region: Region) -> void:
	var stick := _stick(region, beaver.actor.position)
	for i in 46:
		beaver.advance(DT, visitor, [stick])
	_check(beaver.action == "gnaw", "target real stick")
	stick.free()
	beaver.advance(DT, visitor, [])
	_check(beaver.deposits == 0, "removed stick")
	var abandoned := _stick(region, beaver.actor.position)
	for i in 37:
		beaver.advance(DT, visitor, [abandoned])
		if beaver.held:
			break
	_check(beaver.held == abandoned and abandoned.has_meta("wetland_carrier"), "claim")
	var rival := Encounter.new()
	region.add_child(rival)
	rival.setup(beaver.home, Survey.new().roster.animals.beaver, beaver._height, beaver._clear)
	for i in 75:
		rival.advance(DT, visitor, [abandoned])
	_check(not rival.held and rival.deposits == 0, "one carrier")
	rival.free()
	beaver.interrupt()
	_check(not abandoned.has_meta("wetland_carrier") and beaver.deposits == 0, "release on interruption")
	abandoned.free()
	var protected := _stick(region, beaver.actor.position)
	protected.set_meta("protected", true)
	for n in Encounter.PILE_COUNT:
		stick = _stick(region, beaver.actor.position)
		for i in 220:
			beaver.advance(DT, visitor, [protected, stick])
			if beaver.deposits > n:
				break
		_check(beaver.deposits == n + 1 and stick.get_parent() == beaver.pile, "one real deposit")
	_check(protected.get_parent() == region and beaver.pile.get_child_count() == 8, "protected stock")
	beaver.interrupt()


func _mud(mud: Encounter, visitor: Dictionary, region: Region) -> void:
	visitor.center = mud.actor.position + Vector3.UP * 0.4 + mud.actor.basis.z * 2.3
	for i in 132:
		mud.advance(DT, visitor, [])
	_check(mud.contacts == 1 and _load == _cargo + Region.COAT_KG and region.coating != null, "mud hit")
	_check(not region.coat(), "no stacking")
	_cargo += 0.25
	region.wash()
	region.wash()
	_check(_load == _cargo and region.coating == null, "wash twice preserves cargo")
	visitor.ice = true
	var frozen := mud.actor.transform
	mud.advance(DT, visitor, [])
	_check(mud.action == "freeze" and frozen == mud.actor.transform, "ice")
	visitor.ice = false
	visitor.hot = true
	mud.advance(DT, visitor, [])
	_check(mud.actor.crust.visible, "heat")
	visitor.hot = false
	for i in 210:
		mud.advance(DT, visitor, [])
		if mud._flight.visible:
			break
	_check(mud._flight.visible, "pending hit")
	mud.interrupt()
	for i in 45:
		mud.advance(DT, visitor, [])
	_check(not mud._flight.visible and mud.contacts == 1 and _load == _cargo, "cancel pending hit")


func _thermal_order(region: Region, center: Vector3) -> Array[Vector3]:
	var expected: Array[Vector3] = []
	for member: Encounter in region.encounters.values():
		var at := member.actor.position
		if member.home.species in ["frog", "mud_creature"] and at.distance_squared_to(center) <= Region.Schedule.FAR_SQ:
			expected.append(at)
	return expected


func _step_region(region: Region, mud: Encounter) -> void:
	var player := TestVisitor.new()
	player.add_child(player.body)
	root.add_child(player)
	player.body.position = mud.actor.position + Vector3.UP * 0.3
	region.attach_player(player, player)
	var neutral := func(_p): return {"hot": false, "ice": false}
	for i in 185:
		region.step(DT, false, false, [], neutral)
		if region.coating:
			break
	_check(region.coating != null and player.load_kg == 2.5 + Region.COAT_KG, "smother through play step")
	for i in 2:
		region.step(DT, true, false, [], neutral)
	_check(region.coating == null and player.load_kg == 2.5, "flowing water through play step")
	region.step(DT, false, false, [], neutral)
	var queried: Array[Vector3] = []
	var expected := _thermal_order(region, player.body.position)
	var cold := func(at: Vector3):
		queried.append(at)
		return {"hot": false, "ice": true}
	region.step(DT, false, false, [], cold)
	_check(not expected.is_empty() and queried == expected and mud.action == "freeze",
			"only active thermal consumers query in encounter order")
	player.body.position += Vector3.UP * 200.0
	queried.clear()
	region.step(DT, false, false, [], cold)
	_check(queried.is_empty() and not mud.visible, "remote interruption skips temperature")
	region._roster.use_ranges = true
	_check(region._idle and region._roster.all_asleep(region._members, player.body.position),
			"second remote step can skip the whole group")
	var asleep_elapsed := mud.elapsed
	region.step(DT, true, false, [], cold)
	_check(queried.is_empty() and mud.elapsed == asleep_elapsed and region._washed, "sleep preserves washing")
	var parent_origin := region.position
	region.position = player.body.position - mud.actor.position
	_check(region._roster.all_asleep(region._members, player.body.position),
			"wetland probes use the child position read by encounters")
	region.position = parent_origin
	player.body.position = mud.actor.position + Vector3.UP * (Region.Schedule.FAR_M - 0.01)
	region.step(DT, false, false, [], cold)
	_check(not region._idle and mud.visible and not queried.is_empty(), "wake inside the range boundary")
	expected = _thermal_order(region, player.body.position)
	queried.clear()
	region._roster.use_ranges = false
	region.step(DT, false, false, [], cold)
	_check(queried == expected and region._members == region.encounters.values(),
			"both paths keep the registered thermal query order")
	var store := region._roster.store
	var old := region._roster.members[0]
	root.remove_child(region)
	_check(not store.alive(old), "wetland releases its world rows")
	root.add_child(region)
	_check(region._roster.members[0] != old and region._members.size() == region.encounters.size(),
			"wetland reentry restores the same encounters with fresh handles")
	player.free()
