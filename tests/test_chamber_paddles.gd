extends "res://tests/test_chamber_tentacle.gd"

const Paddles := preload("res://scripts/slime_forms/chamber_paddles.gd")


func _free_trial(active: bool) -> void:
	var g := Paddles.new(Vector3.ZERO, 1, {}, 1)
	if not g.build(root):
		check(false, "build free paddles")
		return
	g.free_body = true
	g.water_level = -2
	if not active:
		g.strength = 0
	g.stroke("left")
	var linear := 0.0
	var angular := 0.0
	var travel := 0.0
	for i in 113:
		await physics_frame
		g.step(STEP)
		var m: Dictionary = g.cage.get_metrics()
		linear = maxf(linear, m.com_velocity.length() * m.mass)
		angular = maxf(angular, m.angular_momentum.length())
		var id := g.tips[0]
		travel = maxf(travel, g.points[id].distance_to(g._rest[id]))
		check(g.water_force.is_zero_approx() and m.min_volume > 0, "dry free cage")
	print("dry active=", active, " peak momentum=", linear, " angular=", angular, " tip=", travel)
	check(linear < 0.001 and angular < 0.003, "free momentum residual")
	check(travel > 0.1 if active else travel < 0.0001, "shortening control")
	g.space.free()


func run() -> void:
	var g := Paddles.new(Vector3.ZERO, 1, {}, 1)
	if not g.build(root):
		quit(1)
		return
	var source := Gel.PlayerVolume.new(1.0)
	check(g.rest.slice(0, g.body_count) == source.points and g.cells.slice(0, source.cells.size()) == source.cells, "shared mesh")
	check(g.roots.size() == 2 and g.cells.size() - source.cells.size() <= 480, "paddle budget")
	var counts := [0, 0]
	for i in range(source.cells.size(), g.cells.size(), 4):
		counts[int(g.rest[g.cells[i]].x > 0)] += 1
	for count in counts:
		check(count > 0 and count <= 60, "per-side budget")
	var initial := volume(g)
	check(closed_skin(g), "closed pair")
	for command in ["both", "left", "right", "alternate", "down"]:
		g.stroke(command)
		var impulse := Vector3.ZERO
		var yaw := 0.0
		var travel := Vector2.ZERO
		var lead := Vector2.ZERO
		for tick in 113:
			await physics_frame
			g.step(STEP)
			impulse += g.water_force * STEP
			yaw += g.moment.y * STEP
			for k in 2:
				var id := g.tips[k]
				travel[k] = maxf(travel[k], g._rest[id].distance_to(g.points[id]))
			lead.x = maxf(lead.x, g.points[g.tips[0]].z - g._rest[g.tips[0]].z - g.points[g.tips[1]].z + g._rest[g.tips[1]].z)
			lead.y = maxf(lead.y, g.points[g.tips[1]].z - g._rest[g.tips[1]].z - g.points[g.tips[0]].z + g._rest[g.tips[0]].z)
		match command:
			"both":
				check(impulse.z > 0.01 and absf(yaw) < 0.002 and travel.x > 0.1 and travel.y > 0.1, "paired thrust")
			"left":
				check(yaw > 0.005 and travel.y < 0.01, "left yaw")
			"right":
				check(yaw < -0.005 and travel.x < 0.01, "right yaw")
			"down":
				check(impulse.y > 0.001, "lift")
			"alternate":
				check(minf(lead.x, lead.y) > 0.05 and impulse.z > 0.01, "alternation")
		g.stroke("")
		for tick in 90:
			await physics_frame
			g.step(STEP)
		print(command, " travel ", travel, " impulse ", impulse, " yaw ", yaw, " min ", g.cage.get_metrics().min_volume)
		var m: Dictionary = g.cage.get_metrics()
		check(m.fem_cells == g.cells.size() / 4 and m.min_volume > 0, "positive FEM")
		check(absf(volume(g) / initial - 1) < 0.005, "settled volume")
		for id in g.tips:
			check(g.points[id].distance_to(g._rest[id]) < 0.001, "settled tip")
	g.water_level = -2
	g.stroke("both")
	for i in 30:
		await physics_frame
		g.step(STEP)
		check(g.water_force.is_zero_approx(), "dry")
	g.space.free()
	await _free_trial(false)
	await _free_trial(true)
	print("PASS_chamber_paddles=", passed)
	quit(0 if passed else 1)
