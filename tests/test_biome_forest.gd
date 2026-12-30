extends "res://tests/batch_case.gd"

const Rules := preload("res://scripts/gen/poi_regions.gd")
const Cover := preload("res://scripts/pcg/valley_cover.gd")
const Provider := preload("res://tests/mainland_provider.gd")
const Forest := preload("res://scripts/biomes/forest/survey.gd")
const Region := preload("res://scripts/biomes/forest/region.gd")
const Schedule := preload("res://scripts/activity/schedule.gd")
var _forest := Forest.new()
var _passed := true


class Observer extends Node3D:
	var body: Node3D = self
	var visited := []

	func body_center() -> Vector3:
		return global_position

	func sense(actor: Node3D) -> Dictionary:
		visited.append(actor)
		return {"dormant": actor.global_position.distance_squared_to(body_center()) > Schedule.FAR_SQ}


func _check(ok: bool, label: String) -> void:
	if not ok:
		push_error(label)
		_passed = false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_survey()
	await _trees()
	await _encounters()
	print("PASS_biome_forest=", _passed)
	_case_done(0 if _passed else 1)


func _survey() -> void:
	var roster := _forest.roster
	_check(roster.animals.keys() == ["red_squirrel", "wild_boar", "brown_bear"], "animals")
	_check(roster.monsters.keys() == ["root_sprite"], "single monster")
	_check(roster.trees.keys() == ["ancient_oak", "beech", "chestnut"], "trees")
	var seen := {}
	for value in [2485, 76]:
		var plan := Rules.new()
		_check(plan.read_file(Rules.WORLD), "world")
		var data := plan.draft()
		data.valley.mode = "mainland"
		data.valley.terrain_seed = value
		_check(plan.parse(data), "mainland")
		plan.valley.mainland.provider = Provider
		_check(plan.generate(func(_x, _z): return 1.0, 0.0), "generate")
		var wildlife := Forest.Wildlife.new()
		wildlife.build(plan, {}, Cover.forage(plan))
		var sites := _forest.samples(plan.valley, wildlife)
		var result := _forest.survey(sites)
		sites.reverse()
		_check(_forest.survey(sites) == result, "reversed workers")
		var homes := {}
		var counts := {}
		var preview := Region.new()
		var play := Region.new()
		var observer := Observer.new()
		play.add_child(observer)
		root.add_child(preview)
		root.add_child(play)
		preview.mount(result.accepted, _cache, Callable())
		play.mount(_forest.survey(sites).accepted, _cache, Callable(), observer.sense, observer)
		_check(not preview.is_physics_processing() and play.is_physics_processing(), "only play advances")
		_check(not result.accepted.is_empty() and not result.omitted.is_empty(), "real sites")
		for row in result.accepted:
			_check(preview.instances[row.key].global_transform == play.instances[row.key].global_transform,
					"matching generated transform")
			var p: Vector3 = row.transform.origin
			var at := Vector2(p.x, p.z)
			_check(not homes.has(row.home) and not plan.masked(at), "unique and outside reservations")
			_check(plan.valley.field.habitat(at) == Forest.Field.Habitat.WOODS, "woodland")
			homes[row.home] = true
			seen[row.species] = true
			counts[row.species] = counts.get(row.species, 0) + 1
		for row in result.omitted:
			_check(not row.reason.is_empty(), "omission")
		print("forest ", value, " ", counts)
		_check_ranges(play, observer)
		preview.free()
		play.free()
	_check(seen.size() == 7, "generated positive coverage")
	var ridge := {"seed": 76, "at": Vector2.ZERO, "y": 2.0, "water": 0.0, "grade": 0.08,
			"woods": 0.9, "links": 4, "gaps": 1, "relief": 0.45, "axis": Vector2.UP,
			"density": 0.9, "owner": "forest", "excluded": false, "headroom": 13.0}
	_check(_forest.survey([ridge]).omitted[0].reason == "only_path", "reject blocking arch")
	ridge.gaps = 3
	_check(_forest.survey([ridge]).accepted[0].species == "ancient_oak", "drained ridge")
	ridge.y = 0.5
	_check(_forest.survey([ridge]).accepted.is_empty(), "open shore")

const ForestTree := preload("res://assets/models/biomes/forest/tree.gd")
var _cache := {}


func _check_ranges(region: Region, observer: Observer) -> void:
	if region.actors.is_empty():
		return
	var roster := region._roster
	_check(roster != null and roster.use_ranges == (OS.get_environment("SLIME_ECS_ANIMAL_RANGES") == "1"),
			"forest uses selected range path")
	if not roster:
		return
	for actor in region.actors:
		observer.position = Vector3.ONE * 4000
		observer.visited.clear()
		region._physics_process(DT)
		_check(region._idle and observer.visited == region.actors and not actor.visible,
				"first far step hides the whole group")
		observer.visited.clear()
		region._physics_process(DT)
		_check(observer.visited == ([] if roster.use_ranges else region.actors), "only sleeping groups skip sensing")
		observer.visited.clear()
		observer.position = actor.position + Vector3.UP * (Schedule.FAR_M - 0.01)
		region._physics_process(DT)
		_check(not region._idle and actor.visible and observer.visited == region.actors,
				actor.species + " wakes in original order")
	observer.position = Vector3.ONE * 4000
	region._physics_process(DT)
	region.position = Vector3.RIGHT * 1000.0
	region.rotation.y = 0.4
	observer.global_position = region.actors[0].global_position
	observer.visited.clear()
	region._physics_process(DT)
	_check(observer.visited == region.actors and region.actors[0].visible and not region._idle,
			"moving a sleeping forest wakes the near actor in world space")


func _trees() -> void:
	var host := Node3D.new()
	root.add_child(host)
	for id: String in _forest.roster.trees:
		var silhouettes := []
		for variant in 3:
			var tree := ForestTree.new()
			tree.build(id, variant, true, _cache)
			host.add_child(tree)
			var shape := []
			for part in tree.get_children():
				if part is MeshInstance3D:
					shape.append(part.mesh.get_aabb())
					_check(part.mesh.get_meta("triangles") < 12000, "tree draft mesh budget")
			_check(shape.size() == 2 and shape not in silhouettes, "distinct tree variants")
			silhouettes.append(shape)
			await root.get_tree().physics_frame
			for support in tree.supports:
				_check(_hit(tree, support + Vector3.UP * 0.24, support - Vector3.UP * 0.42), "fork support")
			if id == "ancient_oak":
				for side in [-0.39, 0.0, 0.39]:
					var from := Vector3(side, 0.52, -2.4)
					_check(not _hit(tree, from, from + Vector3.BACK * 4.8), "oak passage")
				_check(_hit(tree, Vector3(0, 0.6, 0), Vector3(2, 0.6, 0)), "solid buttress")
			tree.free()
	host.free()


func _hit(node: Node3D, a: Vector3, b: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(a, b)
	return not node.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


const Actor := preload("res://scripts/biomes/forest/actor.gd")
const Nut := Actor.Nut
const DT := 1.0 / 60.0
var _contacts: Array[String] = []


class WeakBarrier extends StaticBody3D:
	var breaks := 0

	func break_on_boar_impact() -> void:
		breaks += 1
		set_collision_layer_value(1, false)


func _spawn(host: Node3D, species: String, at: Vector3) -> Actor:
	var actor := Actor.new()
	actor.build(species, _forest.recipe(species), 76, _cache, Callable())
	host.add_child(actor)
	actor.position = at
	actor.contact.connect(func(action, _node): _contacts.append(action))
	return actor


func _until(actor: Actor, action: String, sense: Dictionary, limit := 240) -> void:
	for tick in limit:
		if actor.action == action:
			return
		actor.step(DT, sense)
	_check(false, "%s expected %s got %s" % [actor.species, action, actor.action])


func _block(host: Node3D, at: Vector3, size: Vector3, weak := false) -> StaticBody3D:
	var body := WeakBarrier.new() if weak else StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	host.add_child(body)
	body.position = at
	return body


func _encounters() -> void:
	var host := Node3D.new()
	root.add_child(host)
	var player := CharacterBody3D.new()
	host.add_child(player)
	var sense := {"player": player}
	var floor_body := _block(host, Vector3(0, -0.1, 4), Vector3(20, 0.2, 20))
	player.position = Vector3(0, 0.5, 3)
	var tree := ForestTree.new()
	tree.build("chestnut", 0, false, _cache)
	host.add_child(tree)
	tree.position.z = 5.5
	var boar := _spawn(host, "wild_boar", Vector3.ZERO)
	await root.get_tree().physics_frame
	_until(boar, "charge", sense)
	player.position.x = 2
	_until(boar, "stagger", sense)
	_check(absf(boar.position.x) < 0.01 and boar.position.z > 4 and boar.position.z < 5.5, "committed charge")
	_check(_contacts == ["impact"] and tree.impact().is_empty(), "one impact")
	_check(tree.fruit.filter(func(n): return n.state == Nut.State.LOOSE).size() == 3, "only ripe nuts")
	var nut := tree.fruit[1]
	var identity := nut.get_instance_id()
	for tick in 120:
		await root.get_tree().physics_frame
		if nut.global_position.y < 0.1:
			break
	_check(nut.global_position.y < 0.1 and nut.global_position.y > 0.0, "natural landing")
	var outward := tree.global_position.direction_to(nut.global_position)
	outward.y = 0
	var landing := nut.global_position
	landing.y = 0
	var squirrel := _spawn(host, "red_squirrel", landing + outward * 1.5)
	var soil := squirrel.position + outward
	var find := {"nut": nut, "soil": soil}
	_until(squirrel, "carry", find)
	_check(not nut.take(boar), "no competing transfer")
	_until(squirrel, "cache", find)
	_check(nut.state == Nut.State.CACHED and nut.get_instance_id() == identity, "same nut cached")
	_check(not nut.uncover(Vector3.ZERO) and nut.uncover(soil) and not nut.uncover(soil), "discover once")
	nut.protected_item = true
	_check(not nut.take(squirrel), "reserved food")
	nut.protected_item = false
	_check(nut.take(squirrel), "loose food")
	squirrel.cargo = nut
	squirrel.interrupt()
	_check(nut.state == Nut.State.LOOSE and not nut.carrier, "release on interruption")
	_until(squirrel, "eat", {"nut": nut})
	_until(squirrel, "recover", {})
	_check(nut.state == Nut.State.EATEN and _contacts.count("eat") == 1, "eat once")
	squirrel.position = tree.position + Vector3.RIGHT * 1.4
	var start := squirrel.position
	for phase in ["climb", "look_down", "leap", "descend", "recover"]:
		_until(squirrel, phase, {"tree": tree}, 360)
	_check(squirrel.position.is_equal_approx(start), "supported leap and return")
	_until(squirrel, "look_down", {"tree": tree})
	tree.free()
	_until(squirrel, "fall", {})
	_until(squirrel, "recover", {})
	_check(squirrel.position.is_equal_approx(start), "support loss")
	squirrel.free()
	floor_body.free()
	boar.free()
	var stone := _block(host, Vector3(0, 0.7, 4), Vector3(1.6, 1.4, 1))
	player.position.x = 0
	boar = _spawn(host, "wild_boar", Vector3.ZERO)
	await root.get_tree().physics_frame
	_until(boar, "stagger", sense)
	_check(_contacts.count("impact") == 2 and stone.is_inside_tree(), "stone stops charge")
	boar.position = Vector3.ZERO
	_until(boar, "charge", sense)
	boar.interrupt()
	var stopped := boar.position
	for tick in 30:
		boar.step(DT, sense)
	_check(boar.position == stopped, "no resumed charge")
	boar.free()
	stone.free()
	var barrier := _block(host, Vector3(0, 0.7, 4), Vector3(1.6, 1.4, 1), true) as WeakBarrier
	boar = _spawn(host, "wild_boar", Vector3.ZERO)
	await root.get_tree().physics_frame
	_until(boar, "stagger", sense)
	_until(boar, "recover", sense)
	_check(barrier.breaks == 1 and barrier.collision_layer == 0, "one eligible break")
	boar.free()
	barrier.free()
	boar = _spawn(host, "wild_boar", Vector3.ZERO)
	var peer := _spawn(host, "wild_boar", Vector3.RIGHT * 6)
	_until(boar, "root", {})
	await root.get_tree().physics_frame
	_until(boar, "skid", sense)
	_check(boar.pose.parts.body.mesh == peer.pose.parts.body.mesh and peer.pose.phase == 0.0
			and boar.pose.phase > 0, "shared mesh, independent travel phase")
	boar.free()
	peer.free()
	await _bear_and_roots(host, player)
	host.free()


func _bear_and_roots(host: Node3D, player: CharacterBody3D) -> void:
	player.position = Vector3(0, 0.46, 1.6)
	var bear := _spawn(host, "brown_bear", Vector3.ZERO)
	var honey := Node3D.new()
	host.add_child(honey)
	honey.position = Vector3(2.3, 0.4, 0)
	var sense := {"player": player}
	for phase in ["walk", "sit", "sniff", "scratch", "idle", "sleep"]:
		_until(bear, phase, {"shelter": phase == "sleep"})
	bear.position = Vector3.ZERO
	_until(bear, "warn", sense)
	sense.sweet = honey
	_until(bear, "dash", sense)
	_until(bear, "recover", sense)
	_check(_contacts.count("feed") == 1 and player.velocity == Vector3.ZERO, "divert before swipe")
	bear.position = Vector3.ZERO
	var wall := _block(host, Vector3(1.15, 0.6, 0), Vector3(0.32, 1.2, 1))
	await root.get_tree().physics_frame
	_until(bear, "swipe", sense)
	_until(bear, "recover", sense)
	_check(_contacts.count("swipe") == 1 and player.velocity.z > 0, "blocked lure, one hit")
	bear.free()
	player.velocity = Vector3.ZERO
	wall.position = Vector3(0, 0.6, 0.84)
	var sprite := _spawn(host, "root_sprite", Vector3.ZERO)
	await root.get_tree().physics_frame
	for tick in 90:
		sprite.step(DT, sense)
	_check(sprite.action == "rooted" and not sprite.held, "solid blocks grab")
	wall.free()
	await root.get_tree().physics_frame
	for reason in ["water", "fire", "unload"]:
		_until(sprite, "bind", sense)
		sprite.step(DT, sense)
		_check(player.velocity.z < 0 and sprite.held == player, "pull while bound")
		if reason == "unload":
			host.remove_child(sprite)
			host.add_child(sprite)
		else:
			sprite.step(DT, {reason: true, "player": player})
			_check(sprite.action == ("settle" if reason == "water" else "flee"), reason)
		var after := player.velocity
		for tick in 20:
			sprite.step(DT, sense)
		_check(not sprite.held and not player.has_meta(Actor.HOLD) and player.velocity == after, "release " + reason)
		sprite.position = Vector3.ZERO
		player.velocity = Vector3.ZERO
	_check(_contacts.count("bind") == 3, "no stale hits")
	_until(sprite, "reach", sense)
	sprite.interrupt()
	for tick in 40:
		sprite.step(DT, sense)
	_check(_contacts.count("bind") == 3, "cancel pending grab")
	_until(sprite, "bind", sense)
	var rival := _spawn(host, "root_sprite", Vector3(1.5, 0, 1.6))
	_until(rival, "reach", sense)
	_until(rival, "recover", sense)
	_check(not rival.held and sprite.held == player and _contacts.count("bind") == 4, "exclusive grab")
	host.remove_child(player)
	_check(not sprite.held and not player.has_meta(Actor.HOLD), "target exit releases immediately")
	host.add_child(player)
