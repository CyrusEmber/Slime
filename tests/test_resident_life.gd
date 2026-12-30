extends "res://tests/batch_case.gd"

const Family := preload("res://scripts/slime_forms/ember_family.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# The title nursery has no player, meal delivery or heat receiver. Use its
	# real group to compare off-screen life and random progress every step.
	var camera := Camera3D.new()
	root.add_child(camera)
	var visible := _family()
	var hidden := _family()
	hidden.hide()
	var passed := visible.residents.size() == 3 and hidden.residents.size() == 3
	var rested := false
	var worked := false
	for tick in 960:
		await physics_frame
		if tick == 0:
			continue
		if tick == 480:
			hidden.show()
		for i in visible.residents.size():
			var a := visible.residents[i]
			var b := hidden.residents[i]
			var x := visible.nursery.minds[a]
			var y := hidden.nursery.minds[b]
			if a.satiety != b.satiety or a.chewing != b.chewing or a.volume != b.volume or a.adult != b.adult \
					or x.energy != y.energy or x.time != y.time or x.affection != y.affection or x.activity != y.activity \
					or x.rng.state != y.rng.state or x.choices != y.choices or a.position != b.position:
				print("Resident divergence at ", tick, " member ", i)
				passed = false
				break
			rested = rested or (x.settled > 0.0 and x.energy == 1.0)
			worked = worked or x.energy < 0.8
		if not passed:
			break
	var child := hidden.residents[0]
	var mind := hidden.nursery.minds[child]
	var energy := mind.energy
	var dt := 1.0 / Engine.physics_ticks_per_second
	hidden.diner = child
	hidden._meal_target = child.position
	child.satiety = 10.0
	child.chewing = dt * 2.0
	hidden.hide()
	await physics_frame
	passed = passed and rested and worked and hidden.diner == child and child not in hidden.nursery.group \
			and child.chewing == dt and child.satiety == 10.0 - dt and mind.energy == energy
	await physics_frame
	passed = passed and hidden.diner == null and child in hidden.nursery.group and child.chewing == 0.0 \
			and is_equal_approx(child.satiety, 10.0 - dt * 2.0) and mind.energy < energy
	camera.free()
	visible.free()
	hidden.free()
	print("PASS_resident_life=", passed)
	_case_done(0 if passed else 1)


func _family() -> Family:
	var family := Family.new()
	root.add_child(family)
	family.build(Vector3.ZERO, {"temperature": 20.0})
	return family
