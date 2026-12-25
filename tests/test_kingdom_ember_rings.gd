extends SceneTree

const Church = preload("res://scripts/pcg/ember/church.gd")
const Rings = preload("res://scripts/pcg/ember/capital_rings.gd")
const Plan = Rings.Plan
const Library = preload("res://scripts/materials/material_library.gd")
const SEED := 173
const FRAMES := 96
const VIEWS := {
	"plan": [Vector3(0, 1450, 0.1), Vector3.ZERO],
	"approach": [Vector3(0, 67, 830), Vector3(0, 163, 0)],
	"city": [Vector3(580, 815, 1000), Vector3(0, 30, 0)],
	"cathedral": [Vector3(320, 242, 340), Vector3(0, 171, 0)],
	"portal": [Vector3(0, 170, 465), Vector3(0, 171, 0)],
}

var passed := true


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		_verify()
		return
	if args.size() != 3 and args[0] != "--inspect":
		quit(1)
		return
	var library := Library.new()
	if not library.load_config(Library.CONFIG_PATH, ["outpost_masonry", "outpost_wood"]):
		quit(1)
		return
	var host := Node3D.new()
	root.add_child(host)
	var kit: Church
	if args[0] == "v1":
		kit = Church.new()
		kit.build(SEED)
		kit.capital(Vector3.ZERO, SEED)
	else:
		var plan := Plan.new()
		if not plan.layout(SEED):
			quit(1)
			return
		var rings := Rings.new()
		rings.generate(plan, SEED)
		kit = rings
	kit.attach(host)
	Church.bind(host, library)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("b3cbd9")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("d8e7ff")
	env.ambient_light_energy = 0.66
	root.world_3d.environment = env
	var sun := DirectionalLight3D.new()
	root.add_child(sun)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 2350
	sun.light_color = Color("ffead0")
	sun.light_energy = 1.22
	sun.rotation_degrees = Vector3(-39, -42, 0)
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.fov = 48
	camera.near = 0.5
	camera.far = 4000
	if args[0] == "--inspect":
		await _inspect(camera)
		return
	for i in FRAMES + VIEWS.size():
		var file := args[1].path_join("%03d.png" % i)
		if i < FRAMES:
			var angle := lerpf(-0.65, 1.15, float(i) / (FRAMES - 1))
			camera.position = Vector3(0, 690, 1160).rotated(Vector3.UP, angle)
			camera.look_at(Vector3(0, 35, 0))
		else:
			var key: String = VIEWS.keys()[i - FRAMES]
			camera.position = VIEWS[key][0]
			camera.look_at(VIEWS[key][1])
			file = args[2].path_join(key + ".png")
		await RenderingServer.frame_post_draw
		if root.get_texture().get_image().save_png(file) != OK:
			quit(1)
			return
	quit(0)


func _inspect(camera: Camera3D) -> void:
	# Use the exact survey cameras as bookmarks, with orbit and dolly in between.
	var view := "city"
	var target: Vector3 = VIEWS[view][1]
	camera.position = VIEWS[view][0]
	while not Input.is_key_pressed(KEY_ESCAPE):
		for i in VIEWS.size():
			if Input.is_key_pressed(KEY_1 + i):
				view = VIEWS.keys()[i]
				target = VIEWS[view][1]
				camera.position = VIEWS[view][0]
		var dt := root.get_process_delta_time()
		var yaw := int(Input.is_key_pressed(KEY_RIGHT)) - int(Input.is_key_pressed(KEY_LEFT))
		var zoom := int(Input.is_key_pressed(KEY_DOWN)) - int(Input.is_key_pressed(KEY_UP))
		var offset := camera.position - target
		var distance := clampf(offset.length() * exp(zoom * dt), 160, 2100)
		camera.position = target + offset.normalized().rotated(Vector3.UP, yaw * dt) * distance
		camera.look_at(target)
		await process_frame
	quit(0)


func _check(ok: bool, label: String) -> void:
	if not ok:
		passed = false
		push_error(label)


func _bounds(kit: Church) -> AABB:
	var bounds := AABB()
	for group in kit._groups.values():
		var unit: AABB = group.mesh.get_aabb()
		for pose: Transform3D in group.poses:
			var piece := pose * unit
			bounds = bounds.merge(piece) if bounds.has_volume() else piece
	return bounds


func _check_plan(plan: Plan) -> void:
	var palace_count := 0
	var last := plan.grade
	var districts := []
	var sample := Rings.new()
	for ring in plan.rings:
		districts.append(ring.district)
		_check(is_equal_approx(last - ring.y, plan.rise), "terrace rise")
		last = ring.y
		_check(ring.stairs.size() == plan.avenues, "missing flight")
		_check(ring.inner + Plan.RUN < ring.outer - Plan.STREET, "no landing")
		for i in plan.avenues:
			var stair: Transform3D = ring.stairs[i]
			var ray := Basis(Vector3.UP, i * TAU / plan.avenues).z
			_check(stair.basis.z.is_equal_approx(ray) and stair.origin.is_equal_approx(
					ray * ring.inner + Vector3.UP * ring.y), "stair off axis")
		for lot in ring.lots:
			var pose: Transform3D = lot.frame
			var size: Vector2 = lot.size
			# Verify the roof overhangs and towers too, in parcel coordinates.
			sample._groups.clear()
			sample._random.seed = lot.seed
			sample._compound(lot.kind, size)
			var built := _bounds(sample)
			var occupied := Rect2(built.position.x, built.position.z, built.size.x, built.size.z)
			_check(Rect2(-size / 2, size).grow(0.001).encloses(occupied),
					"%s seed=%d overhang %s beyond %s" % [lot.kind, lot.seed, occupied, size])
			if lot.kind == "palace":
				palace_count += 1
				_check(ring.district == "crown" and ring.y < plan.rings[0].y, "palace grade")
			for side: int in [-1, 1]:
				for end: int in [-1, 1]:
					var corner := pose * Vector3(side * size.x / 2, 0, end * size.y / 2)
					var r := Vector2(corner.x, corner.z).length()
					_check(r > ring.inner and r < ring.outer - Plan.STREET, "lot in ring street")
					for edge in [lot.sector, (lot.sector + 1) % plan.avenues]:
						var axis: Transform3D = ring.stairs[edge]
						_check(absf(axis.basis.x.dot(corner)) >= Plan.HALF_AVENUE, "lot in avenue")
	_check(palace_count == 1 and is_zero_approx(last), "single palace and gate at grade")
	_check(districts == ["clergy", "crown", "commerce", "commoners", "industry"], "ring order")


func _verify() -> void:
	var plan := Plan.new()
	_check(not plan.layout(SEED, 8, [34, 70, 80, 90, 80]), "reject truncated stair")
	_check(plan.layout(2485, 4, [76, 84, 82, 92, 80], 16.0), "four gates")
	_check_plan(plan)
	_check(plan.layout(SEED), "eight gates")
	_check_plan(plan)
	var repeat := Plan.new()
	_check(repeat.layout(SEED) and repeat.rings == plan.rings, "seed replay")
	_check(repeat.layout(2485) and repeat.rings[0].lots[0].frame != plan.rings[0].lots[0].frame,
			"setbacks respond to seed")
	var sacred := Rings.new()
	sacred.cathedral(plan.grade)
	var church := _bounds(sacred)
	_check(is_equal_approx(church.position.z, -125) and is_equal_approx(church.end.z, 125),
			"portal to apse: %s" % church)
	_check(is_equal_approx(church.end.y - plan.grade, 250), "spire height: %s" % church)
	var kit := Rings.new()
	kit.generate(plan, SEED)
	_check(is_equal_approx(_bounds(kit).end.y, church.end.y), "skyline above cathedral")
	var counts := []
	for ring in plan.rings:
		counts.append(ring.lots.size())
	print("capital_lots=", counts, " length=", church.size.z, " spire=", church.end.y - plan.grade,
			" batches=", kit._groups.size())
	quit(0 if passed else 1)
