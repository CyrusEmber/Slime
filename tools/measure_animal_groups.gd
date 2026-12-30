extends SceneTree

## One delivery per physics tick. Alternate full callbacks, never just the math.
const Animal := preload("res://scripts/ai/meadow_animal.gd")
const STEP := 1.0 / 60.0
const BLOCK := 8
const ROUNDS := 12


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var backend := Animal.Queries.landing
	if not backend or Engine.physics_ticks_per_second != 60:
		push_error("Requires SLIME_NATIVE_ANIMAL_LANDING=1, native clearance queries and 60 Hz")
		quit(1)
		return
	seed(2485)
	if "--replay" in OS.get_cmdline_user_args():
		await _replay(backend)
		return
	var entry := preload("res://scenes/play_test.tscn").instantiate()
	root.add_child(entry)
	current_scene = entry
	var island := entry.get_node("Islet")
	for i in 60:
		await physics_frame
	var colony: Node3D = island.course.colony
	var wildlife: Node3D = island.valley_region.wildlife
	if not colony.is_physics_processing() or not wildlife.is_physics_processing():
		push_error("Missing active animal owners")
		quit(1)
		return
	colony.set_physics_process(false)
	wildlife.set_physics_process(false)
	var sizes := {}
	var reverse := int("--reverse" in OS.get_cmdline_user_args())
	for i in ROUNDS * 2:
		var order := "ABBA" if (i + reverse) % 2 == 0 else "BAAB"
		var sums := [0, 0, 0, 0]
		for mode in order:
			Animal.Queries.landing = backend if mode == "B" else null
			var offset := 0 if mode == "A" else 2
			for j in BLOCK:
				await physics_frame
				var begin := Time.get_ticks_usec()
				colony._physics_process(STEP)
				var middle := Time.get_ticks_usec()
				wildlife._physics_process(STEP)
				var end := Time.get_ticks_usec()
				sums[offset] += middle - begin
				sums[offset + 1] += end - middle
				var size: int = colony.foraging.animals.size()
				sizes[size] = sizes.get(size, 0) + 1
				for group in wildlife._nearby:
					if group.host.visible:
						size = group.animals.size()
						sizes[size] = sizes.get(size, 0) + 1
		print("ANIMALS ", order, " ", sums)
	Animal.Queries.landing = backend
	print("SIZES ", sizes, " STORE ", island.activity.entities.stats())
	quit(0 if sizes.size() > 1 else 1)


class Pack:
	var animals := {}
	var locations: Dictionary[String, Vector3] = {}
	var blocked := false

	func ground(_point: Vector2, _radius: float) -> float:
		return INF if blocked else 0.0

	func matches(other: Pack) -> bool:
		if locations != other.locations:
			return false
		for id in animals:
			var a: Animal = animals[id]
			var b: Animal = other.animals[id]
			if a.transform != b.transform or a.ai.current != b.ai.current or a._rng.state != b._rng.state \
					or a._target != b._target or a.lod.level != b.lod.level or a.visible != b.visible:
				return false
		return true


func _packs(host: Node3D, count: int) -> Array[Pack]:
	var recipes := preload("res://data/world/catalog.tres").meadow_recipes()
	var packs: Array[Pack] = []
	for i in count:
		var group := Node3D.new()
		host.add_child(group)
		var pack := Pack.new()
		for id: String in recipes:
			if not recipes[id].has("habitat"):
				continue
			var animal := Animal.new()
			group.add_child(animal)
			var at := Vector3.RIGHT.rotated(Vector3.UP, pack.animals.size() * TAU / 7 + i) * 1.1
			animal.settle(id, recipes, at, 5.0, pack.ground)
			pack.animals[id] = animal
			pack.locations[id] = at
		packs.append(pack)
	return packs


## Two independent groups receive the same player, terrain and physics tick.
## Compare only after both updates. No shadow simulation in the game.
func _replay(backend: RefCounted) -> void:
	for mode in ["single", "dense", "blocked"]:
		var host := Node3D.new()
		root.add_child(host)
		var count := 1 if mode == "single" else 8
		var owners := [_packs(host, count), _packs(host, count)]
		var size: int = owners[0][0].animals.size()
		if size != 7:
			push_error("Unexpected habitat size %d" % size)
			quit(1)
			return
		var tick := 0
		for pair in ROUNDS + 2:
			var order := "ABBA" if pair % 2 == 0 else "BAAB"
			var sums := [0, 0]
			for first in order:
				for step in BLOCK:
					await physics_frame
					var near := tick % 96 < 48
					var player := Vector3.ZERO if near else Vector3.RIGHT * 14.0
					for index in ([0, 1] if first == "A" else [1, 0]):
						Animal.Queries.landing = backend if index else null
						var start := Time.get_ticks_usec()
						for pack: Pack in owners[index]:
							pack.blocked = mode == "blocked" and tick % 4 != 3
							Animal.step_group(pack.animals, pack.locations, player, RID(), STEP)
						sums[index] += Time.get_ticks_usec() - start
					for i in count:
						if not owners[0][i].matches(owners[1][i]):
							push_error("Divergence in %s group %d at tick %d" % [mode, i, tick])
							quit(1)
							return
					tick += 1
			if pair >= 2:
				print("REPLAY ", mode, " ", order, " ", sums)
		host.free()
	Animal.Queries.landing = backend
	quit(0)
