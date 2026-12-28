extends "res://tests/batch_case.gd"

const Animal := preload("res://scripts/ai/meadow_animal.gd")
const FEET := ["front_l", "back_r", "front_r", "back_l"]
var _recipes: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/meadow_animals.json"))
var _ok := true


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, passed: bool) -> void:
	print("PASS_", label, "=", passed)
	_ok = _ok and passed


func _run() -> void:
	if Animal.Queries.gait:
		_compare_gait()
	else:
		_check("native_gait_available", OS.get_environment("SLIME_REQUIRE_ACTIVITY_STEPS") != "1")
	if Animal.Queries.simulation:
		_compare_leg_solvers()
	for species in ["fawn", "red_fox"]:
		for hz in [30, 60, 120]:
			_trace(species, hz, Vector3.LEFT)
			_trace(species, hz, Vector3.RIGHT)
		_slope(species)
	_pounce()
	for species in ["hedgehog", "red_squirrel", "raccoon", "tortoise", "hen", "rabbit"]:
		for hz in [30, 60, 120]:
			_family(species, hz)
			_pivot(species, hz, Vector3.LEFT)
			_pivot(species, hz, Vector3.RIGHT)
	_case_done(0 if _ok else 1)


func _compare_gait() -> void:
	var backend := Animal.Queries.gait
	var terrain := func(point: Vector2, _radius: float): return 0.05 * sin(point.x + point.y)
	for species in _recipes:
		var first := Animal.new()
		var second := Animal.new()
		for actor in [first, second]:
			root.add_child(actor)
			actor.settle(species, _recipes, Vector3.ZERO, 5.0, terrain)
		var a := first.pose.locomotion
		var b := second.pose.locomotion
		var at := Vector3.ZERO
		var equal := true
		for i in 180:
			var previous := at
			var turn := 0.02 if i % 70 < 35 else 0.0
			if i % 60 < 40:
				at += Vector3(0.001, 0, 0.007)
			var phase := i * 0.12
			var bound := maxf(sin(phase), 0.0) if i > 100 else 0.0
			var curl := 0.3 if i == 81 else 0.0
			var dt: float = 1.0 / [30, 60, 120][i % 3]
			Animal.Queries.gait = null
			var x := a.advance(dt, previous, at, phase, turn, Transform3D.IDENTITY, terrain, bound, curl, 0.1, phase)
			Animal.Queries.gait = backend
			var y := b.advance(dt, previous, at, phase, turn, Transform3D.IDENTITY, terrain, bound, curl, 0.1, phase)
			equal = x == y and a.head_drive == b.head_drive and a.tail_drive == b.tail_drive
			for j in a.legs.size():
				var leg := a.legs[j]
				var peer := b.legs[j]
				equal = equal and leg.anchor == peer.anchor and leg.support == peer.support and leg.yaw == peer.yaw
				for bone in 3:
					equal = equal and leg.rig.get_bone_pose(bone) == peer.rig.get_bone_pose(bone)
			if not equal:
				print("Gait differs ", species, " step ", i, " body ", x == y, " drive ", a.head_drive == b.head_drive)
				break
		_check("native_gait_" + species, equal)
		first.free()
		second.free()


func _compare_leg_solvers() -> void:
	var backend := Animal.Queries.simulation
	var equal := true
	for species in _recipes:
		var actor := Animal.new()
		root.add_child(actor)
		actor.settle(species, _recipes, Vector3.ZERO, 5.0, func(_at, _radius): return 0.0)
		for leg in actor.pose.locomotion.legs:
			for release in [0.0, 0.35, 1.0]:
				var hip := Vector3(0.005, -0.01, 0.01)
				var foot: Vector3 = leg.sole + Vector3(0.01, 0.012, -0.015)
				Animal.Queries.simulation = null
				leg.solve(hip, foot, -0.26, release)
				var reference := []
				for i in 3:
					reference.append(leg.rig.get_bone_pose(i))
				Animal.Queries.simulation = backend
				leg.solve(hip, foot, -0.26, release)
				for i in 3:
					equal = equal and leg.rig.get_bone_pose(i) == reference[i]
		actor.free()
	_check("native_leg_transforms", equal)


func _soles(actor: Animal) -> Array[Vector3]:
	var points: Array[Vector3] = []
	for id in FEET:
		var part := actor.pose.parts[id]
		var contact := Vector3(0, part.mesh.get_aabb().position.y, 0.025 if actor.name == &"fawn" else 0.028)
		var rig: Skeleton3D = part.get_node("Rig")
		contact = rig.get_bone_pose(2) * contact
		points.append(part.to_global(contact))
	return points


func _trace(species: String, hz: int, side: Vector3) -> void:
	var actor := Animal.new()
	root.add_child(actor)
	actor.settle(species, _recipes, Vector3.ZERO, 5.0, func(_at, _radius): return 0.0)
	actor.rotation.y = 0.0
	actor._target = side * 1.3
	var locations: Dictionary[String, Vector3] = {}
	var before := _soles(actor)
	var slip := [0.0, 0.0]
	var count := [0, 0]
	var peak := [0.0, 0.0, 0.0, 0.0]
	var landed := true
	var supported := true
	var stride := 0.0
	var low := INF
	var high := -INF
	var chest_left := 0.0
	var chest_right := 0.0
	var turn_roll := 0.0
	var parts := actor.pose.parts
	var center := (parts.front_l.position + parts.back_r.position) * 0.5
	var shoulder := parts.neck if parts.has("neck") else parts.head
	var collar := shoulder.position
	var tail_root := parts.tail.position
	var attached := true
	for frame in hz * 3:
		var turning := frame < hz * 0.65
		var visitor := side * (3.6 if species == "fawn" else 3.0)
		actor.sense(visitor if turning else Vector3.INF, locations)
		actor.step(1.0 / hz, RID(), locations)
		var after := _soles(actor)
		var body := parts.body.transform
		var height := (body * center).y
		attached = attached and shoulder.position.distance_to(body * collar) < 0.002 \
				and parts.tail.position.distance_to(body * tail_root) < 0.002
		if turning:
			turn_roll = maxf(turn_roll, absf(body.basis.x.y))
		elif actor.locomotion.speed > 0.7:
			low = minf(low, height)
			high = maxf(high, height)
			chest_left = minf(chest_left, body.basis.z.x)
			chest_right = maxf(chest_right, body.basis.z.x)
		var stage := 0 if turning else 1
		var support := 0
		for i in 4:
			if turning:
				peak[i] = maxf(peak[i], after[i].y)
			else:
				stride = maxf(stride, after[i].y)
			if after[i].y < 0.006:
				support += 1
			if maxf(before[i].y, after[i].y) < 0.006:
				slip[stage] += ((after[i] - before[i]) * Animal.FLAT).length()
				count[stage] += 1
			landed = landed and after[i].is_finite() and after[i].y > -0.002
		supported = supported and support >= 2
		before = after
	for point in before:
		landed = landed and absf(point.y) < 0.001
	var label := "%s_%d_%s" % [species, hz, "left" if side.x < 0.0 else "right"]
	print("SLIP ", label, " meters during turn and travel ", slip, " samples ", count, " peak ", peak)
	_check("support_" + label, supported and peak.min() > 0.03 and stride > 0.03)
	_check("drift_" + label, slip[0] < 0.05 and slip[1] < 0.05)
	print("WEIGHT ", label, " rise ", high - low, " chest ", chest_left, " ", chest_right, " roll ", turn_roll)
	_check("weight_" + label, high - low > 0.016 and high - low < 0.07
			and chest_left < -0.025 and chest_right > 0.025 and turn_roll > 0.01)
	_check("connected_" + label, attached and parts.body.rotation.length() < 0.005)
	_check("contact_" + label, landed and actor.position.dot(side) > 1.15)
	actor.free()


func _slope(species: String) -> void:
	var actor := Animal.new()
	var peer := Animal.new()
	root.add_child(actor)
	root.add_child(peer)
	var slope := func(at: Vector2, _radius): return 0.12 * at.x
	actor.settle(species, _recipes, Vector3.ZERO, 5.0, slope)
	peer.settle(species, _recipes, Vector3(4, 0.48, 1), 5.0, slope)
	var rest := _soles(peer)
	var shared := true
	for id in FEET:
		var part := actor.pose.parts[id]
		var other := peer.pose.parts[id]
		shared = shared and part.mesh == other.mesh and part.skin != other.skin
		var arrays := part.mesh.surface_get_arrays(0)
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bottom := part.mesh.get_aabb().position.y
		for i in vertices.size():
			if vertices[i].y < bottom + 0.004:
				shared = shared and bones[i * 4 + 2] == 2 and is_equal_approx(weights[i * 4 + 2], 1.0)
	actor._target = Vector3.RIGHT * 1.2
	var locations: Dictionary[String, Vector3] = {}
	var resting := 0
	for frame in 240:
		actor.sense(Vector3.INF, locations)
		actor.step(1.0 / 60, RID(), locations)
		if actor.ai.current == actor._recipe.rest:
			resting += 1
			if resting == 36:
				break
	_check("independent_" + species, shared and _soles(peer) == rest)
	var settled := resting == 36 and actor.position.x > 1.1
	for point in _soles(actor):
		settled = settled and absf(point.y - 0.12 * point.x) < 0.002
	_check("slope_" + species, settled)
	actor.free()
	peer.free()


func _pounce() -> void:
	var fox := Animal.new()
	root.add_child(fox)
	fox.settle("red_fox", _recipes, Vector3.ZERO, 5.0, func(_at, _radius): return 0.0)
	var motion := fox.locomotion
	motion.begin(&"hunt", 0.0, fox.rotation.y)
	motion.speed = 2.0
	motion.advance(0.215)
	var airborne := true
	var down := true
	for frame in 27:
		var dt := 1.0 / 60
		if frame == 12:
			motion.cancel()
		fox.pose.advance(dt, 0.0, &"hunt")
		fox.pose.fox_focus(motion, Vector3.BACK, fox.rotation.y, dt)
		fox.pose.finish_step(dt, fox.position, fox.position, 0.0, Vector3.ZERO, fox.rotation.y, 0.0, fox._ground)
		for foot in _soles(fox):
			if frame == 11:
				airborne = airborne and foot.y > 0.08
			if frame == 26:
				down = down and absf(foot.y) < 0.001
	_check("release_and_land", airborne and down)
	fox.free()


func _contacts(actor: Animal) -> Array[Vector3]:
	var result: Array[Vector3] = []
	for leg in actor.pose.locomotion.legs:
		result.append(leg.rig.to_global(leg.rig.get_bone_pose(2) * leg.sole))
	return result


func _pivot(species: String, hz: int, side: Vector3) -> void:
	var actor := Animal.new()
	root.add_child(actor)
	actor.settle(species, _recipes, Vector3.ZERO, 8.0, func(_at, _radius): return 0.0)
	actor.rotation.y = 0.0
	var locations: Dictionary[String, Vector3] = {}
	var visitor := side * lerpf(actor._recipe.alert_m, actor._recipe.safe_m, 0.5)
	var before := _contacts(actor)
	var slide := 0.0
	var stepped := false
	for frame in int(0.6 * hz):
		actor.sense(visitor, locations)
		actor.step(1.0 / hz, RID(), locations)
		var feet := _contacts(actor)
		for i in feet.size():
			stepped = stepped or feet[i].y > 0.01
			if maxf(feet[i].y, before[i].y) < 0.006:
				slide += ((feet[i] - before[i]) * Animal.FLAT).length()
		before = feet
	var label := "%s_%d_%s" % [species, hz, "left" if side.x < 0.0 else "right"]
	var facing := actor.pose.global_basis.z.normalized()
	print("PIVOT ", label, " drift ", slide)
	_check("pivot_" + label, stepped and slide < 0.05 and actor.position == Vector3.ZERO and facing.dot(side) > 0.98)
	actor.free()


func _family(species: String, hz: int) -> void:
	var actor := Animal.new()
	root.add_child(actor)
	actor.settle(species, _recipes, Vector3.ZERO, 8.0, func(_at, _radius): return 0.0)
	actor.rotation.y = 0.0
	actor._target = Vector3.BACK * 5.0
	var locations: Dictionary[String, Vector3] = {}
	var pose := actor.pose
	var before := _contacts(actor)
	var stance := before
	var masks := {}
	var slide := 0.0
	var pitch := 0.0
	var roll := 0.0
	var drive := 0.0
	var wide := 0.0
	var contacts := 0
	var valid := true
	var dt := 1.0 / hz
	for frame in hz * 2:
		actor.sense(Vector3.INF, locations)
		actor.step(dt, RID(), locations)
		var feet := _contacts(actor)
		var mask := 0
		for i in feet.size():
			valid = valid and feet[i].is_finite() and feet[i].y > -0.002
			if feet[i].y > 0.006:
				mask |= 1 << i
				wide = maxf(wide, absf(feet[i].x) - absf(stance[i].x))
			elif before[i].y <= 0.006:
				slide += ((feet[i] - before[i]) * Animal.FLAT).length()
		if mask:
			masks[mask] = true
		elif frame * 2 > hz:
			contacts += 1
		before = feet
		pitch = maxf(pitch, absf(pose.parts.body.rotation.x))
		roll = maxf(roll, absf(pose.parts.body.rotation.z))
		drive = maxf(drive, maxf(absf(pose.locomotion.head_drive), absf(pose.locomotion.tail_drive)))
		if species == "hedgehog":
			valid = valid and pose.parts.mantle.position.y > 0.13
	var label := "%s_%d" % [species, hz]
	print("FAMILY ", label, " masks ", masks.keys(), " slip ", slide, " pitch ", pitch, " roll ", roll, " drive ", drive)
	_check("finite_" + label, valid and actor.position.z > actor._recipe.speed)
	_check("walking_drift_" + label, slide < 0.05)
	match species:
		"hen":
			_check("biped_" + label, masks.has_all([1, 2]) and not masks.has(3)
					and drive > 0.035 and not pose.parts.wing_l.has_node("Rig"))
		"hedgehog":
			_check("scurry_" + label, masks.has_all([3, 12]) and drive > 0.01 and pitch < 0.025)
		"red_squirrel":
			_check("bound_" + label, masks.has_all([5, 10]) and pitch > 0.06 and drive > 0.08)
		"raccoon":
			_check("amble_" + label, masks.keys() == [8, 1, 2, 4] and roll > 0.05)
		"tortoise":
			_check("crawl_" + label, masks.keys() == [1, 2, 4, 8]
					and wide > 0.01 and roll < 0.025)
		"rabbit":
			_check("hop_" + label, masks.has(15) and pitch > 0.09 and contacts >= 2)
	actor.locomotion.cancel()
	actor._pause = 2.0
	for frame in hz:
		actor.sense(Vector3.INF, locations)
		actor.step(dt, RID(), locations)
	var stable := true
	var feet := _contacts(actor)
	for i in feet.size():
		var raised := species in ["red_squirrel", "raccoon"] and pose.locomotion.legs[i].front
		if raised:
			stable = stable and feet[i].y > 0.1
		else:
			stable = stable and absf(feet[i].y) < 0.002
	_check("rest_" + label, stable)
	actor.free()
