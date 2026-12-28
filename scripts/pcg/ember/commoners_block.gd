extends RefCounted

## The capital and the isolated route checks share one courtyard recipe.
const Plan = preload("res://scripts/pcg/ember/commoners_plan.gd")
const Surface = preload("res://scripts/gen/kingdom_surface.gd")

var error := ""
var _pool: Plan.Furniture


func furniture_pool() -> Plan.Furniture:
	if _pool == null:
		var library := Plan.Furniture.new()
		if not library.load_config() or not Surface.House.load_parts():
			return null
		_pool = library
	return _pool


func generate(detail: int, obstruct := false) -> Parcel:
	error = ""
	if furniture_pool() == null:
		error = "seed=%d furniture recipes failed to load" % detail
		return null
	var parcel := Parcel.new(_pool)
	if not parcel._assemble(detail, obstruct):
		error = parcel.error
		return null
	return parcel


class Parcel extends Surface:
	const ENTRIES := {"east": Vector2(17, 0), "west": Vector2(-17, 0),
			"north": Vector2(0, -14), "south": Vector2(0, 14)}
	const CELLAR := Rect2(5.25, -9, 3, 6)
	const DRAIN_EXIT := Vector2(5, 4.5)
	const DRAIN_TURN := Vector2(9, 4.5)
	const PASSAGE_Z := -12.37
	const PASSAGE_FLOOR := Vector3(6.48, 0.29, 2.54)
	const PASSAGE_HEIGHT := 3.81
	var lots := {}
	var landings: Array[Rect2] = []
	var lanes := {}
	var error := ""

	func _init(library: Plan.Furniture) -> void:
		super()
		pool = library

	func _assemble(detail: int, obstruct: bool) -> bool:
		_random.seed = detail
		playable = true
		# Reserve the central court and four uninterrupted three-metre streets.
		lanes.court = Rect2(-5, -4, 10, 8)
		# Water expands again after its tail clears the 40 cm slot.
		var recovery := Vector2(0.85, 0.6)
		lanes.drain = Rect2(DRAIN_EXIT - recovery, recovery * 2)
		# The opposite end opens onto a stall. Leave an extra body length
		# there for the player and the eye to reverse under the awning.
		lanes.drain_turn = Rect2(DRAIN_TURN - recovery, recovery * 2).grow_side(SIDE_RIGHT, recovery.x)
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
					var id := "%d_%d_%d" % [side, row, col]
					lots[id] = frame
					var plan := Plan.new()
					var width := _random.randf_range(4.55, 5.3)
					var h := _random.randf_range(3.3, 4.85) + (1.25 if row != col else 0.55)
					if not plan.build(pool, detail, id, width, h):
						error = "seed=%d lot=%s door -> room blocked" % [detail, id]
						return false
					_record_home(id, plan)
					_row_house(plan)
					# Keep the porch and one turning diameter free when workers take a break.
					var porch := Surface.House.PORCH
					var landing := plan.pose * AABB(Vector3(-porch.x/2, 0, plan.depth/2),
							Vector3(porch.x, 1.6, porch.y + 1.1))
					landings.append(Rect2(landing.position.x, landing.position.z, landing.size.x, landing.size.z))
		_lot(0, 0)
		# Drain built around the same 40 cm horizontal squeeze as the cave.
		for side: int in [-1, 1]:
			_box(Vector3(7, 0.78, 4.5 + side * 1.2), Vector3(1.4, 1.56, 2), STONE)
		_box(Vector3(7, 1.63, 4.5), Vector3(1.6, 0.16, 4.5), ASH)
		_court()
		if obstruct:
			_box(Vector3(15, 1, 0), Vector3(1, 2, 5), STONE)
		_plan_housing()
		if not _clear_homes(detail):
			return false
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

	# The raised capital needs a retaining wall below the cellar and a
	# continuous street through the east exit. Keep the playable deck intact.
	func connect_to_city() -> void:
		_lot(0, 0)
		_box(Vector3(0, -5.1, 0), Vector3(36, 7, 30), STONE)
		var span := -COURT_CENTER.x - 18 - 19.25
		_box(Vector3(18 + span / 2, -0.32, 0), Vector3(span, 0.64, 3.1), COBBLE)
		for side: int in [-1, 1]:
			_box(Vector3(0, 0.22, side * 14.93), Vector3(36, 0.54, 0.2), STONE)
			_box(Vector3(17.94, 0.22, side * 8.25), Vector3(0.2, 0.54, 13.5), STONE)
		_box(Vector3(-17.94, 0.22, 0), Vector3(0.2, 0.54, 30), STONE)
		for course in 4:
			var y := -0.22 - course * 1.85
			for side: int in [-1, 1]:
				_box(Vector3(0, y, side * 15), Vector3(36.32, 0.25, 0.32), ASH)
				_box(Vector3(side * 18, y, 0), Vector3(0.32, 0.25, 30), ASH)

	func _clear_homes(detail: int) -> bool:
		# Check complete pieces, including boxes below the collision batching cutoff.
		var routes := {}
		for id in lots:
			var pose: Transform3D = lots[id]
			var plan: Plan = plans[id]
			routes[id] = [pose * AABB(Vector3(-0.65, 0.081, -1.72), Vector3(1.3, 1.55, 4.37)),
					pose * AABB(Vector3(-0.65, 0.081, 2.65), Vector3(1.3, 1.25, 0.39))]
			if plan.stair_x:
				var offset := -signf(plan.stair_x) * 0.34
				routes[id].append(pose * AABB(Vector3(offset - 0.65, 2.17, -1.87),
						Vector3(1.3, 1.58, 3.65)))
		for sample in samples:
			for area: AABB in routes[sample.lot]:
				if area.intersects(sample.box):
					error = "seed=%d lot=%s door -> room blocked by %s" % [detail, sample.lot, sample.asset]
					return false
		# A whole facade spans the doorway. Test its actual triangles, not
		# the enclosing batch or the legacy primitive groups alone.
		for home in houses:
			var faces := home.pose * home.contacts
			for i in range(0, faces.size(), 3):
				var bounds := AABB(faces[i], Vector3.ZERO).expand(faces[i+1]).expand(faces[i+2])
				for area: AABB in routes[home.id]:
					if area.intersects(bounds):
						error = "seed=%d lot=%s door -> room blocked by %s" % [detail, home.id, bounds]
						return false
		for key: String in _groups:
			if not key.ends_with("_box") and not key.ends_with("_shaft"):
				continue
			for pose: Transform3D in _groups[key].poses:
				var bounds := pose * AABB(-Vector3.ONE / 2, Vector3.ONE)
				for id in routes:
					for area: AABB in routes[id]:
						if area.intersects(bounds):
							error = "seed=%d lot=%s door -> room blocked by %s" % [detail, id, bounds]
							return false
		return true

	func _loft(plan: Plan) -> void:
		var x := plan.stair_x
		var top := Plan.FLOOR + Plan.RISE
		var edge := x - signf(x) * Plan.FLIGHT / 2
		var span := plan.width - 0.4 - Plan.FLIGHT
		var house := houses[-1]
		house.add("plank", Vector3(edge - signf(x) * span / 2, top - 0.09, 0), Vector3(span, 0.18, 4), OAK)
		house.add("plank", Vector3(x, top - 0.09, -1.49), Vector3(Plan.FLIGHT, 0.18, 1.02), OAK)
		# Continuous support follows the tread noses, like the outdoor stairs.
		var crest := Vector3(x, top, -0.98)
		var foot := Vector3(x, Plan.FLOOR + 0.14, 0.99)
		_collision_ramp(crest, foot, Plan.FLIGHT)
		_collision_ramp(foot, Vector3(x, 0.01, 1.6), Plan.FLIGHT)
		for i in 12:
			var p := crest.lerp(foot, i / 12.0)
			var rise := p.y - Plan.FLOOR
			house.add("tread", p + Vector3(0, -rise / 2, 0.082), Vector3(0.165, rise, Plan.FLIGHT),
					OAK if i % 2 else BEAM, Basis(Vector3.UP, -PI/2), false)
		house.add("tread", Vector3(x, Plan.FLOOR + 0.07, 1.1), Vector3(0.22, 0.14, Plan.FLIGHT),
				OAK, Basis(Vector3.UP, -PI/2), false)
		house.add("beam", Vector3(edge - signf(x) * 0.06, top + 0.38, 0.61),
				Vector3(0.12, 0.76, 2.77), BEAM)

	func _row_house(plan: Plan) -> void:
		var width := plan.width
		var home := frame
		var corner := absf(frame.origin.x) > 9
		var upper := frame.origin.z < 0
		var shop := corner == upper
		var roof := WINE.lerp(EDGE, 0.37) if shop else COOL
		var plaster := PARCHMENT if corner else LIME
		var h := plan.height
		if upper and not corner:
			var underside := Vector3(0, PASSAGE_HEIGHT - PASSAGE_FLOOR.y / 2, PASSAGE_Z)
			houses[-1].passage_soffit = home.inverse() * underside
		_shell(plan, _tone(plaster, 0.09), _tone(roof))
		if plan.stair_x:
			_loft(plan)
		var house := houses[-1]
		house.porch(shop, not (upper and not corner))
		for front: int in [-1, 1]:
			var face := Transform3D(Basis(Vector3.UP, PI if front < 0 else 0.0),
					Vector3(0, 0, front * 2.2))
			frame = home * face
			house.frame = face
			for side: int in [-1, 1]:
				var box := Vector3(side * width * 0.262, h * 0.5 + 0.37, 0.2)
				house.planter(box)
				_blooms(box + Vector3.UP * 0.095, 1.1, GOLD if upper else WINE.lightened(0.18))
			var peak := Vector3(0, h + width * 0.16 - 0.47, 0.29)
			house.planter(peak)
			_blooms(peak + Vector3.UP * 0.095, 1.08, GOLD)
		frame = home
		house.frame = Transform3D.IDENTITY
		if not shop:
			_blooms(Vector3(0, 2.585, 3.78), 1.8, GOLD)
		if upper and not corner:
			frame = home * Transform3D(Basis(Vector3.UP, signf(home.origin.x) * PI / 2), Vector3.ZERO)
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
				var width := 1.32
				var start := post.x + side * 0.12
				if side > 0 and absf(post.z - DRAIN_EXIT.y) < lanes.drain.size.y / 2 + 0.21:
					# Keep the rim and the outer leaves clear of the exit.
					width = minf(width, lanes.drain.position.x - start - 0.14)
				_planter(Vector3(start + side * width / 2, 0.14, post.z), width, GOLD if side > 0 else WINE)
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
		# Pick the free end of the stall, including the outer iron bands.
		var diameter := 0.71
		var reserve: Rect2 = lanes.drain_turn.grow(diameter * 1.06 / 2)
		for side: int in [1, -1]:
			var at := Vector3(1.77 * side, 0, 0)
			var center := frame * at
			if not reserve.has_point(Vector2(center.x, center.z)):
				_barrel(at, diameter)
				break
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
		_lot(0, PASSAGE_Z)
		_wood(Vector3.UP * PASSAGE_HEIGHT, PASSAGE_FLOOR)
		var loft := buildings.shell(frame, "passage")
		loft.render = PARCHMENT
		loft.light = "cross_light"
		for end: int in [-1, 1]:
			loft.add("panel", Vector3(3.05 * end, 4.86, 0), Vector3(0.2, 1.95, 1.72), PARCHMENT)
		for face: int in [-1, 1]:
			_lot(0, PASSAGE_Z + face * 1.06, 0, 180 if face < 0 else 0)
			for side: int in [-1, 1]:
				_wood(Vector3(2.59 * side, 1.94, 0), Vector3(0.32, 3.88, 0.44))
				_wall(Vector3(2.59 * side, 0.59, 0), 0.65, 1.18, 0.75, 5)
				_beam(Vector3(2.59 * side, 2.36, 0), Vector3(1.18 * side, 3.76, 0), 0.24, 0.31)
				_lantern(Vector3(2.59 * side, 2.59, 0.44))
			loft.frame = Transform3D(frame.basis, Vector3.BACK * (face * 1.06))
			loft._strip(-3.15, 3.15, 3.885, 5.835, [-2.08, -1.04, 0.0, 1.04, 2.08], 4.86)
			for j in 6:
				_wood(Vector3((j - 2.5) * 1.04, 4.87, 0.07), Vector3(0.16, 1.96, 0.18))
			_wood(Vector3(0, 5.68, 0.07), Vector3(6.19, 0.21, 0.18))
			_planter(Vector3(0, 4.15, 0.22), 3.8, WINE.lightened(0.12))
		_lot(0, PASSAGE_Z, 0, 90)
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
