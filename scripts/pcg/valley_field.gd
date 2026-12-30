extends RefCounted

## The lowland is a tidal basin. Lake beds, banks and the open mouth share
## one sea datum. The old island retains its own finer near-shore sampling.
const ORIGIN := Vector2(-448, 0)
const WIDTH := 416
const PITCH := 0.5
const SIDE := 833
const RECT := Rect2(ORIGIN, Vector2.ONE * WIDTH)
const DEEP := -32.0
const SOURCE_Z := 126.0
const MARSH_X := -174.0
const WEST_HEAD := -371.0
const EAST_HEAD := -116.0
const PIER_LENGTH := 23.82
const PIER_SECTIONS := 6
const PIER_STEP := (PIER_LENGTH - 1.52 - 6.54) / PIER_SECTIONS
const HABITATS := [&"shore", &"reedbed", &"marsh", &"meadow", &"woods", &"upland"]
enum Habitat { SHORE, REEDBED, MARSH, MEADOW, WOODS, UPLAND }

## Published after terrain generation, only for independently surveyed highlands.
## No fallback from ordinary upland height, current weather or viewer fixtures.
var alpine: RefCounted
var volcanic: Dictionary
var water_level := 0.0
var heights := PackedFloat32Array()
var natural := PackedFloat32Array()
var track := PackedFloat32Array()
var wear := PackedFloat32Array()
var paving := PackedFloat32Array()
var beds := PackedVector4Array()
var _coastal_ridge := false
var _coast_uplift := FastNoiseLite.new()
var _coast_detail := FastNoiseLite.new()
var _prevailing := Vector2.RIGHT
var lakes: Array[Vector2] = []
var vegetation := PackedFloat32Array()
var main := PackedFloat32Array()
var west := PackedFloat32Array()
var east := PackedFloat32Array()
var _west_join: float
var _east_join: float
var _graded := PackedInt32Array()
var cache_hit := false


class Strip:
	var margins := PackedFloat32Array()
	var heights := PackedFloat32Array()
	var beds := PackedVector4Array()
	var vegetation := PackedFloat32Array()


func build(plan: RefCounted, level: float, cache_folder := "") -> void:
	alpine = null
	volcanic = {}
	water_level = level
	_coastal_ridge = plan.mainland != null and plan.mainland.uses_hinterland()
	var rock: RandomNumberGenerator = plan.stream("relief")
	var seeds := Vector3i(rock.randi(), rock.randi(), rock.randi())
	# Keep the procedural coastline available even on a relief cache hit.
	_coast_uplift.seed = seeds.x
	var config := preload("res://data/world/mainland.tres")
	_coast_uplift.frequency = config.coast_frequency
	_coast_uplift.fractal_octaves = 4
	_coast_detail.seed = seeds.z
	_coast_detail.frequency = config.detail_frequency
	_coast_detail.fractal_octaves = 3
	_channels(plan.stream("drainage"))
	# All weather routes inherit the base direction. Ignore temporary gusts and GM overrides.
	var climate: Dictionary = preload("res://data/environment/render.tres").to_row()
	_prevailing = Vector2.from_angle(deg_to_rad(climate.conditions.sunset.heading))
	track.resize(SIDE * SIDE)
	wear.resize(SIDE * SIDE)
	paving.resize(SIDE * SIDE)
	# Bump the relief revision whenever the strip algorithm changes. Grades,
	# tracks and settlements are applied later and are never persisted here.
	var cache := preload("res://scripts/gen/world_cache.gd").new(cache_folder, "relief",
			[3 if _coastal_ridge else 2, plan.VERSION, plan.terrain_seed, level, ORIGIN, SIDE, PITCH, seeds, main, west, east, lakes,
			_prevailing])
	const PLANE := SIDE * SIDE * 4
	var payload := cache.read(PLANE * 6)
	cache_hit = not payload.is_empty()
	if cache_hit:
		heights = payload.slice(0, PLANE).to_float32_array()
		vegetation = payload.slice(PLANE, PLANE * 2).to_float32_array()
		beds = payload.slice(PLANE * 2).to_vector4_array()
		natural = heights.duplicate()
		return
	# Each strip reads the same seeds and channels, samples into private
	# arrays, then joins the grid in row order regardless of scheduling.
	var strips: Array[Strip] = []
	for i in 16:
		strips.append(Strip.new())
	var survey := WorkerThreadPool.add_group_task(_sample_margins.bind(strips),
			strips.size(), 8, false, "Mainland waterline")
	WorkerThreadPool.wait_for_group_task_completion(survey)
	var shore := _shore_distances(strips)
	var job := WorkerThreadPool.add_group_task(_sample_strip.bind(strips, seeds, shore),
			strips.size(), 8, false, "Valley relief")
	WorkerThreadPool.wait_for_group_task_completion(job)
	heights.clear()
	beds.clear()
	vegetation.clear()
	for strip in strips:
		heights.append_array(strip.heights)
		beds.append_array(strip.beds)
		vegetation.append_array(strip.vegetation)
	natural = heights.duplicate()
	if not cache_folder.is_empty():
		payload = heights.to_byte_array()
		payload.append_array(vegetation.to_byte_array())
		payload.append_array(beds.to_byte_array())
		cache.store(payload)


## Survey edits share only immutable relief. Restore the original bed on a
## private copy before grading, so rejection cannot touch the live world.
func for_survey() -> RefCounted:
	var copy: RefCounted = get_script().new()
	copy.water_level = water_level
	copy._coastal_ridge = _coastal_ridge
	copy.cache_hit = cache_hit
	copy.natural = natural
	copy.vegetation = vegetation
	copy.main = main
	copy.west = west
	copy.east = east
	copy.lakes = lakes
	copy._west_join = _west_join
	copy._east_join = _east_join
	copy._coast_detail = _coast_detail
	copy._coast_uplift = _coast_uplift
	copy._prevailing = _prevailing
	copy.beds = beds.duplicate()
	for i in _graded:
		copy.beds[i].x = natural[i]
	copy.track.resize(SIDE * SIDE)
	copy.wear.resize(SIDE * SIDE)
	copy.paving.resize(SIDE * SIDE)
	# ValleyPlan resets grades before laying out sites. Foundations only read natural.
	copy.heights = natural.duplicate()
	return copy


func _sample_margins(index: int, strips: Array[Strip]) -> void:
	var first := index * SIDE / strips.size()
	var end := (index + 1) * SIDE / strips.size()
	var margins := PackedFloat32Array()
	margins.resize((end - first) * SIDE)
	for row in range(first, end):
		for col in SIDE:
			margins[(row - first) * SIDE + col] = ocean_margin(ORIGIN + Vector2(col, row) * PITCH)
	strips[index].margins = margins


## The warped ellipse field locates the waterline, but its magnitude is not a
## distance. Seed sub-cell crossings, then sweep the whole grid across strip seams.
func _shore_distances(strips: Array[Strip]) -> PackedFloat32Array:
	var margins := PackedFloat32Array()
	for strip in strips:
		margins.append_array(strip.margins)
	var distance := PackedFloat32Array()
	distance.resize(SIDE * SIDE)
	distance.fill(64.0)
	for row in SIDE:
		var left := 0.0
		for col in SIDE:
			var i := row * SIDE + col
			var value := margins[i]
			if col > 0 and (value < 0.0) != (left < 0.0):
				var dx := PITCH * value / (value - left)
				distance[i] = minf(distance[i], dx)
				distance[i - 1] = minf(distance[i - 1], PITCH - dx)
			var above := margins[i - SIDE] if row > 0 else value
			if row > 0 and (value < 0.0) != (above < 0.0):
				var dz := PITCH * value / (value - above)
				distance[i] = minf(distance[i], dz)
				distance[i - SIDE] = minf(distance[i - SIDE], PITCH - dz)
			left = value
	const DIAGONAL := PITCH * 1.41421356237
	for step: int in [1, -1]:
		for row in range(1, SIDE - 1):
			var z := row if step > 0 else SIDE - 1 - row
			var start := z * SIDE + (1 if step > 0 else SIDE - 2)
			for i in range(start, start + step * (SIDE - 2), step):
				var prev := i - step * SIDE
				var axis := minf(distance[prev], distance[i - step]) + PITCH
				var diagonal := minf(distance[prev - 1], distance[prev + 1]) + DIAGONAL
				distance[i] = minf(distance[i], minf(axis, diagonal))
	return distance


## Survey a broad face along the wind axis. Upwind land shelters coves.
func _rock_exposure(at: Vector2, high: float) -> float:
	var upwind := ocean_margin(at - _prevailing * 12.0)
	var downwind := ocean_margin(at + _prevailing * 12.0)
	var facing := smoothstep(-0.45, 0.85, (downwind - upwind) / 24.0)
	var open := 1.0 - smoothstep(-20.0, 6.0, ocean_margin(at - _prevailing * 36.0))
	return smoothstep(0.29, 0.91, 0.58 * high + 0.42 * facing * open)


func _sample_strip(index: int, strips: Array[Strip], seeds: Vector3i, shore: PackedFloat32Array) -> void:
	var margins := strips[index].margins
	var uplift := _coast_uplift
	var ridge := FastNoiseLite.new()
	ridge.seed = seeds.y
	ridge.frequency = preload("res://data/world/mainland.tres").ridge_frequency
	ridge.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	ridge.fractal_octaves = 4
	var detail := _coast_detail
	var first := index * SIDE / strips.size()
	var end := (index + 1) * SIDE / strips.size()
	var elevation := PackedFloat32Array()
	var bed := PackedVector4Array()
	var canopy := PackedFloat32Array()
	var size := (end - first) * SIDE
	elevation.resize(size)
	bed.resize(size)
	canopy.resize(size)
	for row in range(first, end):
		var z := row * PITCH
		var mid := main[row]
		var course := Vector2(main[mini(SIDE - 1, row + 1)] - main[maxi(0, row - 1)], 1).normalized()
		var width := 3.5 + 1.15 * sin(z * 0.068) + 1.1 * smoothstep(150, 260, z) + 9.0 * smoothstep(310, 378, z)
		for col in SIDE:
			var x := ORIGIN.x + col * PITCH
			var at := Vector2(x, z)
			var i := (row - first) * SIDE + col
			var wave := uplift.get_noise_2d(x, z)
			var grain := detail.get_noise_2d(x, z)
			var coast := margins[i]
			var metres := shore[row * SIDE + col]
			if coast < 0.0 and metres >= 52.0:
				elevation[i] = water_level + DEEP
				bed[i] = Vector4(water_level + DEEP, 0, 0, 0)
				continue

			# Distance from the nearest channel bank. Tributaries end inside
			# the trunk, even when a new watershed seed shifts the confluence.
			var bank := Vector2(x - mid, minf(0, z - SOURCE_Z)).length() - width
			var flow := course * 0.46
			if x >= WEST_HEAD - 24 and x <= _west_join + 24:
				var creek := Vector2(x - clampf(x, WEST_HEAD, _west_join), z - west[col]).length() - 2.65
				if creek < bank:
					bank = creek
					flow = Vector2(1, west[col + 1] - west[col - 1]).normalized() * 0.35
			if x <= EAST_HEAD + 24 and x >= _east_join - 24:
				var creek := Vector2(x - clampf(x, _east_join, EAST_HEAD), z - east[col]).length() - 3.2
				if creek < bank:
					bank = creek
					flow = Vector2(-1, east[col - 1] - east[col + 1]).normalized() * 0.32
			var basin := _lake_banks(at, wave, grain)
			var water := minf(basin, bank) + grain * 0.74
			var edge := minf(water, coast)
			var woods := clampf(0.52 + 0.62 * wave + 0.24 * grain + 0.3 * smoothstep(269, 359, -x), 0, 1)
			canopy[i] = woods
			var high := _highland(at)
			var rock := _rock_exposure(at, high) if metres < 24.0 else 0.0
			# Retain the tidal basin and navigable port in the southern outlet.
			var profile := (1.0 - smoothstep(310.0, 350.0, z)) * smoothstep(0.0, 6.0, water)
			var h: float
			if edge < 0:
				var channel := maxf(-2.1, bank * 0.54)
				var pool := maxf(-4.2, basin * 0.34)
				# Continue the shelf past the last shallow soundings. A flat
				# bottom at 10 m left visible square edges in deep water.
				var slope := coast * (0.21 + 0.19 * smoothstep(2, 23, -coast))
				var sea := maxf(DEEP, slope - 16.0 * smoothstep(25, 42, -coast))
				h = minf(sea, minf(channel, pool))
				h = lerpf(edge * 0.31, h, smoothstep(0, 2.0, -edge))
			else:
				# Long rock folds with wooded saddles and lower foothills.
				var crags := ridge.get_noise_2d(x + z * 0.29 + 7.0 * wave, z * 0.64)
				var hills := high * (17.0 + high * 8.0 + crags * 10.5 + 11.0 * wave + 1.5 * grain)
				var plain := 1.65 + 0.93 * wave + 0.23 * grain + (1.1 + wave) * smoothstep(264, 342, -x)
				plain *= lerpf(0.41, 1.0, smoothstep(18, 51, at.distance_to(lakes[1])))
				h = plain * smoothstep(-0.9, 9.0, edge) + hills * smoothstep(2.0, 29.0, edge)
				h = lerpf(edge * 0.30, h, smoothstep(0.0, 3.4, edge))
			if coast < 0.0:
				# A sandy apron or a rock foot joins the same offshore shelf.
				var sand := 0.075 * metres + 0.012 * metres * metres
				var foot := 3.4 * (1.0 - exp(-metres * 0.33)) + 0.14 * metres
				var depth := lerpf(sand, foot, rock * (1.0 - smoothstep(12.0, 24.0, metres)))
				depth = lerpf(depth, -DEEP, smoothstep(24.0, 52.0, metres))
				h = lerpf(h, maxf(DEEP, -depth), profile)
			elif metres < 20.0:
				var beach := metres * 0.075
				# Vary the width of the erosion bench at the foot of the cliff.
				var bench := 2.4 * smoothstep(-0.38, 0.42, grain)
				var rise := metres - 0.70 * minf(bench, metres)
				var cliff := (1.0 - exp(-rise * 0.24)) * (6.8 + 3.8 * high + 2.4 * grain)
				var apron := lerpf(beach, cliff, rock)
				h = lerpf(h, apron, profile * (1.0 - smoothstep(5.0, 20.0, metres)))
			# A weathered ridge follows the northern sound between the two
			# uplands. Keep the beach, lake beds and inland drainage intact.
			if _coastal_ridge and coast > 0 and z < SOURCE_Z:
				var belt := smoothstep(5, 17, metres) * (1 - smoothstep(32, 50, metres))
				var span := smoothstep(-300, -264, x) * (1 - smoothstep(-108, -78, x))
				var fold := (9.0 + 2.6 * wave + 0.7 * grain) * (1 - smoothstep(94, SOURCE_Z, z))
				h = maxf(h, fold * belt * span * smoothstep(0, 8, water))
			var border := minf(minf(x - ORIGIN.x, RECT.end.x - x), minf(z, WIDTH - z))
			# Preserve the inner shelf even where the coast approaches the map edge.
			# Taper by offshore distance so deep contours follow the shore.
			if coast < 0.0:
				var outer := maxf(0.0, metres - 5.0)
				var t := outer / maxf(PITCH, outer + border)
				var drop := smoothstep(0.0, 1.0, t * t) * (1.0 - smoothstep(10.0, 32.0, border))
				h = lerpf(h, DEEP, maxf(drop, 1.0 - smoothstep(0.0, PITCH, border)))
			elevation[i] = water_level + h
			flow *= smoothstep(0.0, 1.5, -bank) * smoothstep(0.0, 4.5, basin) * smoothstep(-9.0, 9.0, coast)
			var sheltered := smoothstep(-5.0, 12.0, coast) * (1.0 - smoothstep(4.0, 12.0, water))
			bed[i] = Vector4(elevation[i], flow.x, flow.y, sheltered)
	strips[index].heights = elevation
	strips[index].beds = bed
	strips[index].vegetation = canopy


## Recess the mainland shore around the island quay. The survey then finds
## the first dry approach, keeping the original island beach and gate ramp.
func open_bay(quay: Vector2) -> void:
	const RADIUS := 90.0
	var area := Rect2(quay, Vector2.ZERO).grow(RADIUS + 16.0).intersection(RECT)
	var first := Vector2i(((area.position - ORIGIN) / PITCH).ceil())
	var last := Vector2i(((area.end - ORIGIN) / PITCH).floor())
	for row in range(first.y, last.y + 1):
		for col in range(first.x, last.x + 1):
			var i := row * SIDE + col
			var at := ORIGIN + Vector2(col, row) * PITCH
			var shore := at.distance_to(quay) - RADIUS + _coast_detail.get_noise_2dv(at) * 4.0
			var shelf := water_level + maxf(-9.0, shore * 0.24)
			var y := lerpf(minf(heights[i], shelf), heights[i], smoothstep(4.0, 12.0, shore))
			if y < heights[i]:
				heights[i] = y
				beds[i].x = y
				_graded.append(i)


func join_inland(land: RefCounted) -> void:
	for row in range(SIDE - 145, SIDE):
		var z := row * PITCH
		for col in SIDE:
			var x := ORIGIN.x + col * PITCH
			var i := row * SIDE + col
			var edge: float = land.height(Vector2(x, WIDTH))
			var blend := smoothstep(WIDTH - 72, WIDTH - 44, z)
			var bank := maxf(heights[i], edge)
			heights[i] = lerpf(heights[i], bank, blend)
			heights[i] = lerpf(heights[i], edge, smoothstep(WIDTH - 12, WIDTH, z))
			beds[i].x = heights[i]
			_graded.append(i)


func reset_grades() -> void:
	for i in _graded:
		beds[i].x = natural[i]
	_graded.clear()
	heights = natural.duplicate()
	track.fill(0.0)
	wear.fill(0.0)
	paving.fill(0.0)


## One long cove near the spring, then a shallow inlet in the floodplain.
## Warp the shore but keep both outlets tied to the channel centre lines.
func _lake_banks(at: Vector2, wave: float, grain: float) -> float:
	if at.y < 182.0:
		var head := at - lakes[0]
		head.x += 0.37 * head.y
		var d := _ellipse(head, Vector2.ZERO, Vector2(25.5, 20.0))
		d = minf(d, _ellipse(head, Vector2(-20, -7), Vector2(13.0, 8.5)))
		d = minf(d, _ellipse(head, Vector2(9, 14), Vector2(12, 10)))
		return d - wave * 8.0 - grain * 2.2
	var lower := at - lakes[1]
	var d := _ellipse(lower, Vector2.ZERO, Vector2(23, 16))
	d = minf(d, _ellipse(lower, Vector2(-14, 9), Vector2(14, 8)))
	return d - wave * 5.2 - grain * 1.45


func grade_site(center: Vector2, half: Vector2, y: float, shoulder := 6.0, dry := 0.5) -> void:
	# Only dry shoulders are graded. Preserve the original bed at the waterline.
	var bounds := Rect2(center - half, half * 2).grow(shoulder).intersection(RECT)
	var first := Vector2i(((bounds.position - ORIGIN) / PITCH).ceil())
	var last := Vector2i(((bounds.end - ORIGIN) / PITCH).floor())
	for row in range(first.y, last.y + 1):
		for col in range(first.x, last.x + 1):
			var i := row * SIDE + col
			var at := ORIGIN + Vector2(col, row) * PITCH
			var d := ((at - center).abs() - half).max(Vector2.ZERO).length()
			var blend := (1.0 - smoothstep(0, shoulder, d)) * smoothstep(0.12, dry, heights[i] - water_level)
			if blend > 0.0:
				heights[i] = lerpf(heights[i], y, blend)
				beds[i].x = heights[i]
				_graded.append(i)


## Form the abutment and its approach together. The deck and the lane must
## meet even where the natural shore climbs steeply just past the last post.
func grade_approach(center: Vector2, axis: Vector2) -> float:
	const RUN := 4.0
	const GRADE := 0.135
	var start := height(center)
	var finish := height(center + axis * RUN)
	if finish <= start or grade(center) < 0.15 and finish - start < RUN * GRADE:
		return start
	var slope := minf((finish - start) / RUN, GRADE)
	var foot := finish - slope * RUN
	var pivot := Vector2i(((center - ORIGIN) / PITCH).round())
	var span := ceili(7.0 / PITCH)
	for row in range(maxi(0, pivot.y - span), mini(SIDE, pivot.y + span + 1)):
		for col in range(maxi(0, pivot.x - span), mini(SIDE, pivot.x + span + 1)):
			var i := row * SIDE + col
			var delta := ORIGIN + Vector2(col, row) * PITCH - center
			var run := delta.dot(axis)
			var side := absf(delta.cross(axis))
			var blend := smoothstep(-1.7, -0.2, run) * (1.0 - smoothstep(3.25, 6.0, run))
			blend *= (1.0 - smoothstep(1.25, 3.25, side)) * smoothstep(0.08, 0.38, heights[i] - water_level)
			if blend > 0.0:
				heights[i] = lerpf(heights[i], foot + run * slope, blend)
				beds[i].x = heights[i]
				_graded.append(i)
	return height(center)


## A descending floor with shoulders against the timbered mine entrance.
## Fade the crown back into the natural hillside behind the ore face.
static func adit_floor(run: float) -> float:
	return -clampf((run - 1.5) * 0.22, 0, 1.10)


func cut_adit(center: Vector2, y: float) -> void:
	var corner := Vector2i(((center - ORIGIN) / PITCH).floor())
	for row in range(corner.y - 15, corner.y + 16):
		for col in range(corner.x - 32, corner.x + 1):
			var i := row * SIDE + col
			var delta := ORIGIN + Vector2(col, row) * PITCH - center
			var run := -delta.x
			var edge := absf(delta.y)
			var bank := 2.35 * smoothstep(1.5, 2.8, edge) * (1.0 - smoothstep(3.4, 6.7, edge))
			var cap := 3.6 * smoothstep(9.1, 10.8, run) * (1.0 - smoothstep(3.4, 7.2, edge))
			var rise := smoothstep(2.6, 6.4, run) * maxf(bank, cap)
			var cut := adit_floor(run) * (1.0 - smoothstep(1.4, 2.4, edge)) * (1.0 - smoothstep(9.3, 11.0, run))
			var blend := 1.0 - smoothstep(10.8, 15.8, run)
			if heights[i] <= water_level + 0.12 or blend <= 0.0:
				continue
			heights[i] = lerpf(heights[i], y + rise + cut, blend)
			beds[i].x = heights[i]
			_graded.append(i)


const NEST_DRAIN_Z := 2.0
const NEST_RISE := 2.86
const NEST_RUN := 8.55
const INLET_Z := 2.82
const CROSSING_Z := 5.54
const INLET_X := -3.8
const OUTLET_X := 3.2


static func drain_distance(p: Vector2) -> float:
	var left := Vector2(clampf(p.x, -7.5, INLET_X), INLET_Z)
	var right := Vector2(clampf(p.x, OUTLET_X, 7.5), NEST_DRAIN_Z)
	var feed := Vector2(INLET_X, clampf(p.y, INLET_Z, CROSSING_Z))
	var tail := Vector2(OUTLET_X, clampf(p.y, NEST_DRAIN_Z, CROSSING_Z))
	var cross := Vector2(clampf(p.x, INLET_X, OUTLET_X), CROSSING_Z)
	return minf(p.distance_to(cross), minf(minf(p.distance_to(left), p.distance_to(right)),
			minf(p.distance_to(feed), p.distance_to(tail))))


## A continuous stair grade rises to the crest. Rejoin
## the original terrain at the lip, including low sites near the shore.
func cut_nest(frame: Transform3D, buried := false) -> void:
	var center := ORIGIN + ((Vector2(frame.origin.x, frame.origin.z) - ORIGIN) / PITCH).round() * PITCH
	var inverse := frame.affine_inverse()
	for row in range(-44, 45):
		for col in range(-44, 45):
			var at := center + Vector2(col, row) * PITCH
			var i := nearest(at)
			var p := inverse * Vector3(at.x, frame.origin.y, at.y)
			if absf(p.x) > 12 or absf(p.z) > 15:
				continue
			var graded := heights[i]
			var floor_y := water_level + 0.26 + NEST_RISE * clampf(-p.z / NEST_RUN, 0, 1)
			floor_y = lerpf(floor_y, frame.origin.y, clampf((-p.z - NEST_RUN) / (15 - NEST_RUN), 0, 1))
			var drain := drain_distance(Vector2(p.x, p.z))
			var t := smoothstep(INLET_X, OUTLET_X, p.x)
			var bed := lerpf(-0.24, -0.10, t)
			# Stone coping controls the visible width. Keep a gradual bank
			# below it so the soft body can climb out along either side.
			var bank := lerpf(1.25, 1.05, t)
			var channel := lerpf(water_level + bed, floor_y, smoothstep(0.27, bank, drain))
			# A shallow ford keeps the route out of the vessel below the road grade limit.
			var ford := minf(floor_y, water_level - 0.12 + 0.34 * maxf(0, drain - 0.25))
			heights[i] = lerpf(ford, channel, smoothstep(1.0, 2.6, absf(p.x)))
			if buried:
				# Cut only the stair throat beyond the vault. Blend its banks
				# into the undisturbed slope, leaving the headland intact.
				var width := lerpf(2.15, 11.0, smoothstep(-7.5, -4.5, p.z))
				var shoulder := smoothstep(width, width + 1.0, absf(p.x))
				var slope := lerpf(natural[i], graded, smoothstep(9, 14, -p.z))
				slope = lerpf(slope, graded, smoothstep(10.5, 12, absf(p.x)))
				heights[i] = lerpf(heights[i], slope, maxf(shoulder, smoothstep(13, 14, p.z)))
			beds[i].x = heights[i]
			_graded.append(i)


const MILL_DRAIN := Vector2(8.2, -9.48)


func _mill_drain(center: Vector2) -> void:
	var first := Vector2i(((center - Vector2(3, 1.6) - ORIGIN) / PITCH).floor())
	for row in range(first.y, first.y + 9):
		for col in range(first.x, first.x + 14):
			var offset := (ORIGIN + Vector2(col, row) * PITCH - center).abs()
			var cut := (1.0 - smoothstep(0.84, 3.0, offset.x)) * (1.0 - smoothstep(0.85, 1.6, offset.y))
			var i := row * SIDE + col
			if cut > 0:
				heights[i] -= minf(0.56, maxf(0.0, heights[i] - water_level - 0.16)) * cut
				beds[i].x = heights[i]
				_graded.append(i)


## Worn aprons connect actual work fronts to the public lanes. They are
## painted into the same vertices as the terrain, including at tile edges.
func yard(site: Dictionary) -> void:
	var hub: Vector2 = site.at
	var half: Vector2 = site.bounds.size / 2
	if site.kind == "mill":
		_mill_drain(hub + MILL_DRAIN)
	match site.kind:
		"mill", "timber", "pottery":
			var doors := half.y - 6.49
			for side: int in [-1, 1]:
				var row := hub + Vector2(0, side * doors)
				mark_road(row, row + Vector2.RIGHT * (half.x - 2.8), 0.91, true)
				mark_road(hub + Vector2(6.75, 0), row + Vector2(6.95, 0), 0.87, true)
			mark_road(hub + Vector2(-1, 0), hub + Vector2(9.38, 0), 2.16, true)
			var yard_end := Vector2(-10.12, -4.19) if site.kind == "pottery" else Vector2(-8.9, -4.45)
			mark_road(hub + Vector2(0, -3.82), hub + yard_end, 1.27, true)
			mark_road(hub + Vector2(-7.6, -3.84), hub + Vector2(-7.6, 0), 0.89, true)
			if site.kind != "mill":
				mark_road(hub + Vector2(-0.85, 2.01), hub + Vector2(-8.28, 5.06), 1.04, true)
		"harbour":
			mark_road(hub + Vector2.LEFT * 7.24, hub + Vector2.RIGHT * 6.73, 2.35, true)
			mark_road(hub, hub + Vector2.DOWN * 8.46, 1.72, true)
			mark_road(hub + Vector2(-4.9, 1.28), hub + Vector2(5.3, 3.57), 1.07, true)
		"mine":
			mark_road(hub + Vector2(-9.6, 0), hub + Vector2(7.3, 0), 1.52, true)
			mark_road(hub + Vector2(6.45, -3.83), hub + Vector2(6.16, 5.04), 1.12, true)


func mark_road(a: Vector2, b: Vector2, width: float, paved := false) -> void:
	var bounds := Rect2(a, Vector2.ZERO).expand(b).grow(width + 0.75).intersection(RECT)
	var first := Vector2i(((bounds.position - ORIGIN) / PITCH).ceil())
	var last := Vector2i(((bounds.end - ORIGIN) / PITCH).floor())
	for row in range(first.y, last.y + 1):
		for col in range(first.x, last.x + 1):
			var i := row * SIDE + col
			var at := ORIGIN + Vector2(col, row) * PITCH
			var d := at.distance_to(Geometry2D.get_closest_point_to_segment(at, a, b))
			var weight := 1.0 - smoothstep(width - 0.45, width + 0.75, d)
			track[i] = maxf(track[i], weight)
			if paved:
				paving[i] = maxf(paving[i], weight)
				continue
			# Keep the distance of the nearest segment. Individual circular
			# segment ends must not paint crosswise bands along a straight lane.
			wear[i] = maxf(wear[i], 1.0 - clampf(d / width, 0.0, 1.0))


func _channels(rng: RandomNumberGenerator) -> void:
	var bend := rng.randf_range(-0.5, 0.5)
	var sweep := rng.randf_range(-0.7, 0.7)
	var meander := rng.randf_range(-0.85, 0.85)
	main.resize(SIDE)
	west.resize(SIDE)
	east.resize(SIDE)
	for i in SIDE:
		var z := i * PITCH
		var x := ORIGIN.x + z
		main[i] = -238 + 16 * sin((z - 140) * 0.045 + bend) + 6 * sin(z * 0.093 + meander)
		west[i] = 159 + (x - WEST_HEAD) * 0.30 + 7 * sin(x * 0.071 + sweep) + 2 * cos(x * 0.16)
		east[i] = 218 + (EAST_HEAD - x) * 0.45 + 6 * sin(x * 0.086 + meander)
	for col in SIDE:
		var x := ORIGIN.x + col * PITCH
		if x <= channel_x(west[col]):
			_west_join = x
		if x <= channel_x(east[col]):
			_east_join = x
	lakes = [Vector2(channel_x(SOURCE_Z), SOURCE_Z), Vector2(MARSH_X, east[roundi((MARSH_X - ORIGIN.x) / PITCH)])]


func channel_x(z: float) -> float:
	return main[clampi(roundi(z / PITCH), 0, SIDE - 1)]


static func _ellipse(at: Vector2, center: Vector2, radii: Vector2) -> float:
	return (((at - center) / radii).length() - 1.0) * minf(radii.x, radii.y)


## Negative offshore. Inland channels and lakes do not contribute to this boundary.
func ocean_margin(at: Vector2) -> float:
	return _coastal_distance(at) + _coast_uplift.get_noise_2dv(at) * 17.0 + _coast_detail.get_noise_2dv(at) * 3.8


static func _coastal_distance(at: Vector2) -> float:
	# Headlands bound an open northern sound and the estuary in the south.
	var d := _ellipse(at, Vector2(-234, 221), Vector2(184, 164))
	d = minf(d, _ellipse(at, Vector2(-331, 123), Vector2(75, 95)))
	d = minf(d, _ellipse(at, Vector2(-109, 136), Vector2(55, 75)))
	d = minf(d, _ellipse(at, Vector2(-305, 328), Vector2(85, 54)))
	return -d


static func _highland(at: Vector2) -> float:
	var massif := _ellipse(at, Vector2(-328, 90), Vector2(86, 65))
	var west := _ellipse(at, Vector2(-378, 233), Vector2(62, 121))
	var head := _ellipse(at, Vector2(-171, 104), Vector2(53, 70))
	return 1.0 - smoothstep(-52.0, 18.0, minf(massif, minf(west, head)))


static func nearest(at: Vector2) -> int:
	var p := ((at - ORIGIN) / PITCH).round().clamp(Vector2.ZERO, Vector2.ONE * (SIDE - 1))
	return int(p.y) * SIDE + int(p.x)


## Same upper-right to lower-left diagonal as Godot's height map, including
## the second triangle. Bilinear sampling would float props off the ridges.
func ground_plane(at: Vector2) -> Plane:
	if not RECT.has_point(at):
		return Plane()
	var p := (at - ORIGIN) / PITCH
	var i := int(p.y) * SIDE + int(p.x)
	var f := p - p.floor()
	var dx := heights[i + 1] - heights[i]
	var dz := heights[i + SIDE] - heights[i]
	if f.x + f.y > 1.0:
		var corner := heights[i + SIDE + 1]
		dx = corner - heights[i + SIDE]
		dz = corner - heights[i + 1]
	return Plane(Vector3(-dx, PITCH, -dz).normalized(), Vector3(at.x, height(at), at.y))


func height(at: Vector2, ungraded := false) -> float:
	if not RECT.has_point(at):
		return water_level + DEEP
	return _triangle_sample(at, natural if ungraded else heights)


## Match the road colour interpolated across the same two terrain triangles.
func road_weight(at: Vector2) -> float:
	return _triangle_sample(at, track) if RECT.has_point(at) else 0.0


func _triangle_sample(at: Vector2, samples: PackedFloat32Array) -> float:
	var p := (at - ORIGIN) / PITCH
	var i := int(p.y) * SIDE + int(p.x)
	var f := p - p.floor()
	if f.x + f.y <= 1.0:
		return samples[i] + f.x * (samples[i + 1] - samples[i]) + f.y * (samples[i + SIDE] - samples[i])
	var corner := samples[i + SIDE + 1]
	return corner + (1.0 - f.x) * (samples[i + SIDE] - corner) + (1.0 - f.y) * (samples[i + 1] - corner)


## A channel narrower than the nine survey probes must not pass under a lot.
## Inspect only candidates that improve the score, at full terrain pitch.
func dry_lot(bounds: Rect2) -> bool:
	var low := Vector2i(((bounds.position - ORIGIN) / PITCH).floor())
	var high := Vector2i(((bounds.end - ORIGIN) / PITCH).ceil())
	for row in range(low.y, high.y + 1):
		var first := row * SIDE + low.x
		var last := row * SIDE + high.x
		for i in range(first, last + 1):
			if natural[i] < water_level + 0.47:
				return false
	return true


## The quay, barge, deck runs and F7 overlay use the same surveyed reach.
static func pier_length(extra: int) -> float:
	return PIER_LENGTH + PIER_STEP * extra


static func pier_bounds(at: Vector2, extra: int) -> Rect2:
	return Rect2(at - Vector2(6.8, 0), Vector2(13.6, 30.0 + PIER_STEP * extra))


## Check the whole barge and quay in addition to the inland foundations.
## Sample every vertex of the bed, including the outer interpolation cells.
func navigable_berth(at: Vector2, extra := 0) -> bool:
	var center := at + Vector2.DOWN * (extra * PIER_STEP)
	var pier := Rect2(center + Vector2(-6.3, 22.3), Vector2(12.6, 3.05))
	var hull := Rect2(center + Vector2(-4.96, 25.83), Vector2(7.68, 3.1))
	if not RECT.encloses(hull.grow(PITCH)) or height(center + Vector2.DOWN * 23) > water_level - 0.55:
		return false
	for bounds: Rect2 in [pier, hull]:
		var low := Vector2i(((bounds.position - ORIGIN) / PITCH).floor())
		var high := Vector2i(((bounds.end - ORIGIN) / PITCH).ceil())
		var clearance := 0.65 if bounds == hull else 0.08
		for row in range(low.y, high.y + 1):
			for i in range(row * SIDE + low.x, row * SIDE + high.x + 1):
				if natural[i] > water_level - clearance:
					return false
	return true


func grade(at: Vector2) -> float:
	return gradient(at).length()


func gradient(at: Vector2) -> Vector2:
	var i := clampi(nearest(at), SIDE + 1, heights.size() - SIDE - 2)
	return gradient_at_index(i)


## The caller supplies an interior vertex with four neighbours.
func gradient_at_index(i: int) -> Vector2:
	return Vector2(heights[i + 1] - heights[i - 1], heights[i + SIDE] - heights[i - SIDE]) / (2.0 * PITCH)


func habitat(at: Vector2) -> int:
	var i := nearest(at)
	var h := heights[i] - water_level
	if h < 0.7:
		if at.distance_to(lakes[1]) < 46:
			return Habitat.MARSH
		return Habitat.REEDBED if beds[i].w > 0.35 else Habitat.SHORE
	if h > 9.0 or grade(at) > 0.42:
		return Habitat.UPLAND
	if vegetation[i] > 0.65:
		return Habitat.WOODS
	return Habitat.MEADOW
