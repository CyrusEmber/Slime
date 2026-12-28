extends "res://tests/test_phase_three.gd"

const Animal := preload("res://scripts/ai/meadow_animal.gd")
const Encounter := preload("res://scripts/ai/encounter.gd")
const STEP := 1.0 / 60.0


func _run() -> void:
	var recipes: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/meadow_animals.json"))
	for species: String in recipes:
		_check_species(species, recipes)
	await _check_sight()
	await _check_island()
	_case_done(0 if _passed else 1)


func _visitor(host: Node3D, role: Encounter.Kind, at: Vector3) -> Encounter:
	var actor := Node3D.new()
	host.add_child(actor)
	actor.position = at
	var encounter := Encounter.new()
	encounter.attach(actor, role, 1.22 if role == Encounter.Kind.HUMAN else 0.0)
	return encounter


func _check_species(species: String, recipes: Dictionary) -> void:
	var host := Node3D.new()
	root.add_child(host)
	host.position = Vector3(15, 1, -30)
	host.rotation.y = 0.9
	var animal := Animal.new()
	host.add_child(animal)
	animal.settle(species, recipes, Vector3.ZERO, 4.5, func(_at, _radius): return 0.0)
	var friend := _visitor(host, Encounter.Kind.SLIME, Vector3(1.5, 0.4, 0.0))
	var group := {species: animal}
	var positions: Dictionary[String, Vector3] = {}
	for i in 40:
		Animal.step_group(group, positions, Vector3.INF, RID(), STEP)
		friend.sense(STEP)
	_check(species + "_greet", animal.ai.current == &"notice" and friend.target == animal.encounter
			and animal.encounter.target == friend and animal.basis.z.dot(Vector3.RIGHT) > 0.98)
	_check(species + "_once", friend.answer() and not friend.answer())
	for i in 45:
		Animal.step_group(group, positions, Vector3.INF, RID(), STEP)
		friend.sense(STEP)
	_check(species + "_resume", animal.ai.current != &"notice" and not friend.interested())
	friend.get_parent().hide()
	var person := _visitor(host, Encounter.Kind.HUMAN, animal.position + Vector3.LEFT * 5.0)
	animal.encounter.sense(4.1)
	person.sense(STEP)
	Animal.step_group(group, positions, Vector3.INF, RID(), STEP)
	_check(species + "_watch", person.target == animal.encounter and animal.encounter.target == person
			and animal.ai.current == &"notice")
	# A closer friendly slime cannot mask the human on the opposite side.
	friend.get_parent().show()
	friend.get_parent().position = animal.position + Vector3(0.45, 0.4, 0.0)
	person.get_parent().position = animal.position + Vector3.LEFT
	Animal.step_group(group, positions, Vector3.INF, RID(), 0.15)
	_check(species + "_defense", animal.ai.current == recipes[species].reaction
			and animal.encounter.threat.is_equal_approx(person.get_parent().global_position))
	person.get_parent().hide()
	friend.dangerous = true
	Animal.step_group(group, positions, Vector3.INF, RID(), 0.15)
	_check(species + "_burning", animal.ai.current == recipes[species].reaction
			and animal.encounter.threat.is_equal_approx(friend.get_parent().global_position))
	host.free()


func _check_sight() -> void:
	var host := Node3D.new()
	root.add_child(host)
	var person := _visitor(host, Encounter.Kind.HUMAN, Vector3.ZERO)
	var slime := _visitor(host, Encounter.Kind.SLIME, Vector3(2, 0.4, 0))
	var wall := StaticBody3D.new()
	wall.collision_layer = PhysicsLayers.SOLID_WORLD
	host.add_child(wall)
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(0.2, 3.0, 2.0)
	wall.add_child(shape)
	wall.position = Vector3.RIGHT
	await _ticks(2)
	person.sense(STEP)
	slime.sense(STEP)
	_check("wall", not person.interested() and not slime.interested())
	wall.queue_free()
	await _ticks(2)
	person.sense(0.2)
	slime.sense(0.2)
	_check("person_and_slime", person.target == slime and slime.target == person and slime.interested())
	slime.get_parent().hide()
	person.sense(0.2)
	_check("dormant_excluded", not person.target and not slime.is_in_group(Encounter.CANDIDATES[Encounter.Kind.HUMAN]))
	slime.get_parent().show()
	person.sense(4.1)
	_check("visible_again", person.target == slime and person.interested())
	slime.get_parent().position.y += 4.0
	person.sense(0.2)
	_check("floor", not person.interested())
	slime.get_parent().position.y -= 4.0
	person.sense(4.1)
	_check("reentry", person.interested())
	slime.get_parent().free()
	person.sense(0.2)
	_check("gone", not person.interested())
	host.free()


func _check_island() -> void:
	seed(732)
	var route: Node3D = _start_at_den().get_node("Islet").course
	var family: Node3D = route.colony
	var camp := route.get_node("Outpost")
	await _ticks(12)
	var adult: Node3D = family.add_resident(family._den)
	adult.grow(family.settings.initial_limit - adult.volume)
	family.outing.cycle()
	var reply := false
	var watch := false
	for i in 165:
		await physics_frame
		if adult.encounter.interested() and adult.mood == adult.Mood.HAPPY:
			var animal: Node3D = adult.encounter.target.get_parent()
			reply = reply or (animal.ai.current == &"notice" and animal.encounter.target == adult.encounter
					and adult.ai.current == &"Travel")
		var guard: Node3D = camp.people[0].body
		if guard.ai.current == &"Watch" and guard.encounter.interested():
			watch = watch or (guard.encounter.target.kind == Encounter.Kind.ANIMAL
					and camp.people[0].state == "patrol" and camp._caster.is_empty())
	_check("outing_reply", reply and family.outing.cargo.is_empty())
	_check("patrol_glance", watch)
