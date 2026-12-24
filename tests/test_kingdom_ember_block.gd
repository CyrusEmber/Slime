extends "res://tests/slime_physics_fixture.gd"

const City = preload("res://scripts/gen/kingdom.gd")
const Library = preload("res://scripts/materials/material_library.gd")
const SEED := 2485


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() == 3:
		await _capture(args)
	else:
		if "--jumps" in args or "--all" in args:
			await _trials()
		if "--jumps" not in args:
			await _routes("--routes" in args or "--all" in args)
	quit(1 if _failed else 0)


func _capture(args: PackedStringArray) -> void:
	var library := Library.new()
	_check(library.load_config(Library.CONFIG_PATH, ["outpost_masonry", "outpost_wood"]), "library")
	var ground := MeshInstance3D.new()
	ground.mesh = BoxMesh.new()
	ground.scale = Vector3(36, 1, 30)
	ground.position.y = -0.5
	var grass := StandardMaterial3D.new()
	grass.albedo_color = City.Surface.MOSS
	ground.material_override = grass
	root.add_child(ground)
	if args[0] != "v1":
		ground.visible = false
		var kit := _parcel()
		var host := Node3D.new()
		root.add_child(host)
		kit.attach(host)
		City.Surface.bind(host, library)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("aec4d4")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = 0.48
	root.world_3d.environment = env
	var sun := DirectionalLight3D.new()
	root.add_child(sun)
	sun.shadow_enabled = true
	sun.rotation_degrees = Vector3(-42, -35, 0)
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.fov = 50
	var views := ["court", "balcony", "lane", "porch"]
	for i in 100:
		camera.position = Vector3(0, 25, 34).rotated(Vector3.UP, PI * i / 95.0)
		var target := Vector3.ZERO
		if i >= 96:
			camera.position = [Vector3(1, 3.3, 6), Vector3(-2, 4, 0),
					Vector3(-14, 1.2, 0), Vector3(2, 1.7, 1)][i - 96]
			target = [Vector3(0, 2.2, -9), Vector3(-9, 2.3, -8),
					Vector3(1, 2.4, 0), Vector3(-5, 2.2, 9)][i - 96]
		camera.look_at(target)
		await RenderingServer.frame_post_draw
		var file := args[1] + "/%03d.png" % i
		if i >= 96:
			file = args[2] + "/" + views[i - 96] + ".png"
		if root.get_texture().get_image().save_png(file) != OK:
			_failed = true
			return


func _trials() -> void:
	_check(Engine.physics_ticks_per_second == 60, "trial_clock")
	for held in [3, 21, 40]:
		await _jump(held, 0.6, 0, 0, 5, 1, 0)
	for held in [21, 40]:
		for distance in [0.5, 0.6, 0.7]:
			for rise in ([0.2, 0.25, 0.3, 0.35] if held == 21 else [0.25]):
				await _jump(held, distance, rise, 0, 4, 1, 0)
	for specimen in [[0.4, 1.1, 1.0, 0.0], [0.4, 4, 1.0, 0.0], [0.8, 4, 0.8, 0.0],
			[0.8, 4, 1.2, 0.0], [0.8, 4, 1.0, 0.35]]:
		await _jump(21, 0.6, 0.2, specimen[0], specimen[1], specimen[2], specimen[3])
	print("PASS_EMBER_TRIALS=", not _failed)


func _jump(held: int, approach: float, rise: float, gap: float, depth: float, volume: float, load_kg: float) -> void:
	var start := _add_floor(Vector3(0, -0.5, 3), Vector3(4, 1, 6))
	var end := _add_floor(Vector3(0, rise - 0.5, -gap - depth / 2), Vector3(4, 1, depth))
	var yard := _add_floor(Vector3(0, -1.5, 0), Vector3(5, 1, 16))
	var body := WaterForm.new()
	body.setup(Profiles.load_form("primitive"), Vector3(0, 0.65, approach), Vector3.ZERO, volume, {})
	root.add_child(body)
	body.set_cargo_load(load_kg)
	await _ticks(60)
	Input.action_press("jump")
	await _ticks(held)
	Input.action_press("move_forward")
	Input.action_release("jump")
	var peak := -INF
	var drive := true
	for tick in 135:
		await physics_frame
		var belly := INF
		for p in body.body_surface_points():
			belly = minf(belly, p.y)
		peak = maxf(peak, belly)
		if drive and (body.body_center().z < -gap - minf(depth * 0.5, 1.15) or tick == 68):
			drive = false
			Input.action_release("move_forward")
	# Wait through the soft body oscillation for a settled contact sample.
	for tick in 60:
		if body._slime.is_grounded() and absf(body.body_velocity().y) < 0.1:
			break
		await physics_frame
	var settled := body.body_center()
	var stable: bool = body._slime.is_grounded() and absf(body.body_velocity().y) < 0.1
	Input.action_press("move_forward")
	await _ticks(36)
	Input.action_release("move_forward")
	for tick in 12:
		if body._slime.is_grounded():
			break
		await physics_frame
	var exit := body.body_center()
	var success: bool = stable and settled.z < -gap and exit.z > -gap - depth and exit.z < settled.z - 0.1 \
			and exit.y > rise + 0.25 and body._slime.is_grounded()
	print("JUMP ", [held, approach, rise, gap, depth, volume, load_kg], " peak=%.3f" % peak,
			" stable=", stable, " rest=", settled, " exit=", exit, " supported=", success)
	if rise == 0.0:
		_check(success, "flat_exit_%d" % held)
	if not is_finite(peak) or not exit.is_finite() or exit.y < -1:
		_failed = true
	body.free()
	start.free()
	end.free()
	yard.free()
	await _ticks(2)


class Parcel extends City.Surface:
	const ENTRIES := {"east": Vector2(17, 0), "west": Vector2(-17, 0),
			"north": Vector2(0, -14), "south": Vector2(0, 14)}
	const CELLAR := Rect2(5.25, -9, 3, 6)
	var lanes := {}
	var error := ""

	func generate(detail: int, obstruct := false) -> bool:
		_random.seed = detail
		playable = true
		# Reserve the central court and four uninterrupted three-metre streets.
		lanes.court = Rect2(-5, -4, 10, 8)
		for key in ENTRIES:
			var tip: Vector2 = ENTRIES[key]
			lanes[key] = Rect2(Vector2.ZERO, tip).abs().grow(1.5)
		_slab(Vector3(0, -0.8, 0), Vector3(36, 1.6, 30), MOSS, CELLAR)
		_path(Vector3(0, -0.01, 0), 10, 8, 0.77, COBBLE, CELLAR)
		for side: int in [-1, 1]:
			_path(Vector3(side * 11.5, -0.01, 0), 13, 3, 0.74)
			_path(Vector3(0, -0.01, side * 9.5), 3, 11, 0.74)
		_overlook()
		_cellar()
		for side: int in [-1, 1]:
			for row in 2:
				for col in 2:
					var x := side * (5.5 + col * 7.0)
					var z := (-12.45 if row == 0 else 10.9) + _random.randf_range(-0.13, 0.13)
					_lot(x, z, 0, 180 if row else 0)
					_row_house(_random.randf_range(4.55, 5.3), _random.randf_range(3.3, 4.85))
		_lot(0, 0)
		# Drain built around the same 40 cm horizontal squeeze as the cave.
		for side: int in [-1, 1]:
			_box(Vector3(7, 0.78, 4.5 + side * 1.2), Vector3(1.4, 1.56, 2), STONE)
		_box(Vector3(7, 1.63, 4.5), Vector3(1.6, 0.16, 4.5), ASH)
		_court()
		if obstruct:
			_box(Vector3(15, 1, 0), Vector3(1, 2, 5), STONE)
		# solid_chunks batches separate objects in four-metre cells. Check each
		# triangle so a high brace cannot extend a low wall across an open road.
		for faces in solid_chunks():
			for i in range(0, faces.size(), 3):
				var bounds := AABB(faces[i], Vector3.ZERO).expand(faces[i + 1]).expand(faces[i + 2])
				if bounds.end.y <= 0.08 or bounds.position.y > 1.25:
					continue
				var area := Rect2(bounds.position.x, bounds.position.z, bounds.size.x, bounds.size.z)
				for key in lanes:
					if lanes[key].intersects(area, true):
						error = "seed=%d court -> %s blocked by %s" % [detail, key, area]
						return false
		return true

	func _row_house(width: float, height: float) -> void:
		var home := frame
		var corner := absf(frame.origin.x) > 9
		var upper := frame.origin.z < 0
		var shop := corner == upper
		var roof := WINE.lerp(EDGE, 0.37) if shop else COOL
		var plaster := PARCHMENT if corner else LIME
		var h := height + (1.25 if shop else 0.55)
		_home(width, 4.4, h, _tone(plaster, 0.09), _tone(roof))
		# Timber trusses and shutters wrap both gables, including the street back.
		for front: int in [-1, 1]:
			frame = home * Transform3D(Basis(Vector3.UP, PI if front < 0 else 0.0),
					Vector3(0, 0, front * 2.2))
			_wood(Vector3(0, h, 0.09), Vector3(width, 0.21, 0.22))
			for side: int in [-1, 1]:
				_beam(Vector3(side * width * 0.42, h, 0.11),
						Vector3(side * 0.07, h + width * 0.45, 0.11), 0.14, 0.15)
				_wood(Vector3(side * width * 0.22, h + 0.145 * width, 0.09),
						Vector3(0.13, width * 0.29, 0.18))
				if front > 0:
					_window(Vector3(side * 1.56, 1.25, 0.055), shop, true)
				for hinge: int in [-1, 1]:
					_wood(Vector3(side * width * 0.262 + hinge * 0.44, (h + 2.03) / 2, 0.13),
							Vector3(0.3, 1.04, 0.09), PINE if shop else WINE,
							Basis(Vector3.UP, -hinge * 0.4))
				_planter(Vector3(side * width * 0.262, h * 0.5 + 0.37, 0.2), 1.1,
						GOLD if upper else WINE.lightened(0.18))
			_planter(Vector3(0, h + width * 0.16 - 0.47, 0.29), 1.08)
		frame = home
		_wood(Vector3(0, -0.04, 2.93), Vector3(2.9, 0.18, 1.46))
		for side: int in [-1, 1]:
			_wood(Vector3(side * 1.32, 1.08, 3.45), Vector3(0.14, 2.16, 0.14))
			_rod(Vector3(side * 1.32, 1.55, 3.45), Vector3(side * 1.32, 2.2, 2.85), 0.12)
		if shop:
			for i in 11:
				var tint := PARCHMENT if i % 2 else roof
				var x := (i - 5) * 0.3
				_wood(Vector3(x, 2.24, 2.95), Vector3(0.301, 0.07, 1.61), tint, Basis(Vector3.RIGHT, 0.25))
				_put("gable", Vector3(x, 1.94, 3.72), Vector3(0.3, 0.24, 0.05), tint,
						MASONRY, Basis(Vector3.BACK, PI))
		else:
			_wood(Vector3(0, 2.19, 2.92), Vector3(3.14, 0.17, 1.54), EDGE)
			for i in 11:
				_wood(Vector3((i - 5) * 0.29, 2.59, 3.62), Vector3(0.083, 0.76, 0.083))
			_wood(Vector3(0, 2.98, 3.62), Vector3(3.16, 0.11, 0.17), EDGE)
			_planter(Vector3(0, 2.49, 3.78), 1.8)
		_stack(Vector3(-1.93, 0, 2.63))
		_tub(Vector3(1.93, 0, 2.63), 0.54, true)
		frame = home

	func _court() -> void:
		# Flush radial paving leaves the crossing free for a loaded body.
		for ring in 3:
			var radius := 1.47 + 0.21 * ring
			for i in 40:
				var spin := Basis(Vector3.UP, TAU * (i + ring * 0.5) / 40)
				var stone := ASH if ring != 1 else COOL
				_put("block", spin.z * radius, Vector3(radius * 0.15, 0.048, 0.19), _tone(stone), MASONRY, spin)
		for i in 8:
			var spin := Basis(Vector3.UP, TAU * i / 8)
			_put("block", spin.z * 0.79, Vector3(0.15, 0.044, 1.01), ASH, MASONRY, spin)
		for side: int in [-1, 1]:
			for end: int in [-1, 1]:
				var post := Vector3(side * 3.32, 0, end * 4.62)
				_round(post + Vector3.UP * 0.33, 0.52, 0.66, STONE)
				_wood(post + Vector3.UP * 2.6, Vector3(0.17, 5.2, 0.17))
				_round(post + Vector3.UP * 5.25, 0.33, 0.29, BRONZE, "cap")
				_lantern(post + Vector3(0, 2.34, 0.25))
				_planter(post + Vector3(side * 0.78, 0.14, 0), 1.32, GOLD if side > 0 else WINE)
			_swag(Vector3(-3.32, 5.1, side * 4.62), Vector3(3.32, 5.1, side * 4.62))
			for edge: int in [-1, 1]:
				_fence(Vector2(side * 16.42, edge * 2.25), Vector2(side * 16.42, edge * 12.9))
				for j in 12:
					_tuft(Vector3(side * _random.randf_range(15.75, 16.25), 0, edge * (2.5 + j * 0.92)))
		# The south side serves the laundry and bread stall. Leave the drain clear.
		_lot(-11.4, 4.58, 0, 180)
		_stall(WINE, Goods.BREAD)
		_figure(Vector3(0.46, 0, -1.1), 23, COOL, Pose.SELL)
		_lot(12.1, 4.55, 0, 175)
		_stall(PINE, Goods.PRODUCE)
		_barrel(Vector3(1.77, 0, 0))
		_lot(11.4, -4.56, 0, -27)
		_cart(true)
		_lot(0, 0)
		_wash_tub(Vector3(-3.95, 0, 5.29))
		_swag(Vector3(-3.32, 4.8, 4.62), Vector3(-10.26, 4.32, 8.86), true)
		_tabby(_barrel(Vector3(-8.9, 0, 5.5)))
		# Yard trees frame the four street approaches without occupying the paths.
		for side: int in [-1, 1]:
			_shade_tree(side * 14.8, 5.96, 1.23, 0)
			_shade_tree(side * 14.91, -3.9, 1.07, 0)
		_shade_tree(9.7, -7.34, 1.31, 0)
		_shade_tree(-8.8, 6.67, 0.98, 0)
		_lot(0, 0)
		for side: int in [-1, 1]:
			for row in 2:
				var x := side * (2.35 + row * 6.5)
				_cypress(x, 11.4, _random.randf_range(3.8, 5.5))
				if row:
					_cypress(x, -11.4, _random.randf_range(4.2, 6.3))
		_passage()
		# The cellar and the open drainage channel have separate stone surrounds.
		_lot(6.75, -7.5, 1.53)
		_gable(3.33, 3, 0, 1.07, COOL, ASH)
		_arch(Vector3(0, -1.01, 1.55), 1.47, 0.19, 0.29, ASH)
		for side: int in [-1, 1]:
			_barrel(Vector3(side * 1.94, -1.53, 1.89), 0.53)
			_lantern(Vector3(side * 1.55, -0.41, 1.82))
		_lot(7, 4.5, 1.71, 90)
		_gable(4.42, 1.4, 0, 0.9, LEAD, ASH)
		_lot(0, 0)

	func _passage() -> void:
		# A suspended timber loft connects the upper storeys over the north road.
		_lot(0, -12.37)
		_wood(Vector3(0, 3.81, 0), Vector3(6.48, 0.29, 2.54))
		_box(Vector3(0, 4.86, 0), Vector3(6.3, 1.95, 2.1), PARCHMENT)
		for face: int in [-1, 1]:
			_lot(0, -12.37 + face * 1.06, 0, 180 if face < 0 else 0)
			for side: int in [-1, 1]:
				_wood(Vector3(2.59 * side, 1.94, 0), Vector3(0.32, 3.88, 0.44))
				_wall(Vector3(2.59 * side, 0.59, 0), 0.65, 1.18, 0.75, 5)
				_beam(Vector3(2.59 * side, 2.36, 0), Vector3(1.18 * side, 3.76, 0), 0.24, 0.31)
				_lantern(Vector3(2.59 * side, 2.59, 0.44))
			for j in 5:
				_window(Vector3((j - 2) * 1.04, 4.8, 0.05), j % 2 == 0, true)
				_wood(Vector3((j - 2.5) * 1.04, 4.87, 0.07), Vector3(0.16, 1.96, 0.18))
			_wood(Vector3(0, 5.68, 0.07), Vector3(6.19, 0.21, 0.18))
			_planter(Vector3(0, 4.15, 0.22), 3.8, WINE.lightened(0.12))
		_lot(0, -12.37, 0, 90)
		_gable(2.18, 5.96, 5.8, 1.21, COOL, LIME)
		_lot(0, 0)

	func _overlook() -> void:
		for x in [-10, -6.5]:
			_stairs(Vector3(x, 0, -6.8), 2.1, 1.6, 9, 0.39)
			for side: int in [-1, 1]:
				var foot := Vector3(x + 1.05 * side, 0.22, -3.48)
				var top := Vector3(foot.x, 1.6, -6.65)
				for i in 5:
					var post := foot.lerp(top, 0.25 * i)
					_wood(post + Vector3.UP * 0.44, Vector3(0.11, 0.96, 0.11), EDGE)
					if i == 0:
						_round(post + Vector3.UP * 1.04, 0.24, 0.22, BRONZE, "cap")
				_rod(foot + Vector3.UP * 0.89, top + Vector3.UP * 0.89, 0.15)
		# The flat shed roof and balcony span the alley between both landings.
		_wood(Vector3(-8.25, 1.49, -7.9), Vector3(5.8, 0.22, 2.2))
		_box(Vector3(-10, 0.69, -7.9), Vector3(2, 1.38, 2), STONE)
		for x in [-8, -6]:
			_wood(Vector3(x, 0.7, -8.68), Vector3(0.18, 1.4, 0.18))
		_wood(Vector3(-8.25, 2.15, -8.89), Vector3(5.8, 0.12, 0.12))
		for i in 17:
			_wood(Vector3(-10.97 + i * 0.34, 1.93, -8.89), Vector3(0.07, 0.73, 0.07))
		_lot(-8.25, -7.87, 1.6)
		for side: int in [-1, 1]:
			_wood(Vector3(0, 1.18, 0.96 * side), Vector3(0.18, 2.36, 0.19))
			_rod(Vector3(0, 1.53, 0.96), Vector3(0.78 * side, 2.25, 0.96), 0.13)
		_lantern(Vector3(0, 1.31, 1.23))
		_planter(Vector3(0, 0.09, 1.22), 1.27)
		_gable(1.85, 1.97, 2.28, 0.91, WINE, EDGE)
		_wood(Vector3(0, 2.25, 0), Vector3(2.06, 0.14, 2.27))
		_lot(0, 0)
		# Jump west to the low loading platform. The open yard leads to the street.
		_box(Vector3(-14.2, 0.69, -7.9), Vector3(3, 1.38, 2.2), ASH)
		_wall(Vector3(-14.2, 0.65, -6.81), 3, 1.3, 0.18, 5)
		_crate(Vector3(-15, 1.38, -8.11))
		_barrel(Vector3(-14.16, 1.38, -8.19), 0.61)

	func _cellar() -> void:
		_box(Vector3(6.75, -1.3, -6), Vector3(3, 0.2, 6), STONE)
		_ramp(Vector3(6.75, -1.2, -5.95), Vector3(6.75, 0, -3), 3)
		_box(Vector3(6.75, 1.4, -7.5), Vector3(3.4, 0.25, 3), LEAD)
		for side: int in [-1, 1]:
			_box(Vector3(6.75 + side * 1.61, 0.68, -7.5), Vector3(0.22, 1.36, 3), STONE)
		_lantern(Vector3(6.75, 0.35, -8.7))


func _parcel(obstruct := false) -> Parcel:
	var kit := Parcel.new()
	var accepted := kit.generate(SEED, obstruct)
	if accepted == obstruct:
		_failed = true
		push_error("Unexpected parcel decision " + kit.error)
	return kit


var actor: WaterForm
var clearance := Vector2(4, 1.7).length()


func _routes(extended: bool) -> void:
	var kit := _parcel()
	if _failed:
		return
	var replay := _parcel()
	_check(kit._groups.keys() == replay._groups.keys(), "parcel_batch_keys")
	for key in kit._groups:
		if kit._groups[key].poses != replay._groups[key].poses or kit._groups[key].tints != replay._groups[key].tints:
			_failed = true
	for detail in [76, 173, 2026]:
		var alternative := Parcel.new()
		_check(alternative.generate(detail), "clear_streets_%d" % detail)
		_check(alternative._groups.outpost_masonry_box.poses != kit._groups.outpost_masonry_box.poses,
				"varied_houses_%d" % detail)
	var blocked := _parcel(true)
	print("Forced obstruction ", blocked.error)
	_check("court -> east" in blocked.error and str(SEED) in blocked.error, "blocked_entry")
	var host := City.new()
	root.add_child(host)
	host.add_child(host._ground)
	host._build_solids(host._ground, kit.solid_chunks())
	host._build_solids(host._ground, City.flight_chunks(kit.stairs)).add_to_group("stair_flights")
	host._build_solids(host._ground, City.flight_chunks(kit.ramps)).add_to_group("grip_ramps")
	actor = WaterForm.new()
	actor.setup(Profiles.load_form("primitive"), Vector3.UP * 0.6, Vector3.ZERO, 1, {})
	root.add_child(actor)
	await _ticks(60)
	for key in Parcel.ENTRIES:
		if not await _walk(Parcel.ENTRIES[key]):
			return
		actor.set_cargo_load(0.35)
		if not await _walk(Vector2.ZERO):
			return
		actor.set_cargo_load(0)
	print("Main lane camera clearance=", clearance)
	_check(clearance > 1, "street_camera")
	if not extended:
		actor.free()
		host.free()
		return
	for p in [Vector2(4, 2.5), Vector2(4, -2.5), Vector2(-4, -2.5), Vector2(-4, 2.5),
			Vector2(4, 2.5), Vector2.ZERO, Vector2(-6.5, 0), Vector2(-6.5, -7.6), Vector2(-10, -7.6), Vector2(-10, 0),
			Vector2(-10, -7.6), Vector2(-11.0, -7.6)]:
		if not await _walk(p):
			return
		if p.y < -7:
			_check(actor.body_center().y > 1.8, "balcony")
	Input.action_press("move_left")
	Input.action_press("jump")
	await _ticks(3)
	Input.action_release("jump")
	await _ticks(40)
	Input.action_release("move_left")
	await _ticks(150)
	print("Missed jump ", actor.body_center())
	_check(actor.body_center().y < 1, "yard_landing")
	if not await _walk(Vector2(-11.93, -2)) or not await _walk(Vector2.ZERO):
		return
	for p in [Vector2(6.75, 0), Vector2(6.75, -7.1), Vector2(6.75, 0), Vector2(0, 0),
			Vector2(-5.5, 0), Vector2(-5.5, 7.8), Vector2(-5.5, 0)]:
		if not await _walk(p):
			return
		if p.y < -7:
			_check(actor.body_center().y < -0.4, "cellar")
	actor.free()
	actor = WaterForm.new()
	actor.setup(Profiles.load_form("water"), Vector3(5, 0.6, 4.5), Vector3.ZERO, 1, {})
	root.add_child(actor)
	await _ticks(60)
	Input.action_press("crawl")
	var entered := await _walk(Vector2(9, 4.5))
	var left := entered and await _walk(Vector2(5, 4.5))
	Input.action_release("crawl")
	_check(left, "water_drain")
	actor.free()
	host.free()
	print("PASS_EMBER_BLOCK=", not _failed)


func _walk(goal: Vector2) -> bool:
	var ok := false
	var ticks := 0
	for tick in 1500:
		ticks = tick
		await physics_frame
		var p := actor.body_center()
		var diff := goal - Vector2(p.x, p.z)
		if diff.length() < 0.18:
			ok = true
			break
		var d := diff.normalized()
		var eye := p + Vector3(-d.x * 4, 1.7, -d.y * 4)
		var hit := root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(p, eye, 1))
		if not hit.is_empty():
			clearance = minf(clearance, p.distance_to(hit.position))
		for pair in [["move_right", d.x], ["move_left", -d.x], ["move_back", d.y], ["move_forward", -d.y]]:
			if pair[1] > 0.01:
				Input.action_press(pair[0], pair[1])
			else:
				Input.action_release(pair[0])
	for action in ["move_right", "move_left", "move_back", "move_forward"]:
		Input.action_release(action)
	print("route ", goal, " ticks=", ticks, " end=", actor.body_center())
	if not ok:
		_failed = true
		push_error("seed=%d failed to reach %s" % [SEED, goal])
	return ok
