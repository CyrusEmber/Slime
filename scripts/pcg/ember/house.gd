extends "res://scripts/pcg/ember/house_mesh.gd"

## Local origin at ground level. A wall frame sits on its outside face.
const Plan = preload("res://scripts/pcg/ember/commoners_plan.gd")
const BEAM := Color("49302a")
const OAK := Color("805036")
const ASH := Color("a69987")
const STONE_TINT := Color("80726b")
const PINE := Color("38462e")
const WINE := Color("8c3031")
const LIGHT := Vector2(0.72, 0.96)
const PORCH := Vector2(2.9, 1.46)

var accent: Color
var render: Color
var roof: Color
var style: String
var trade: String
var passage_soffit := Vector3.ZERO
var _rng := RandomNumberGenerator.new()
var _interior: Array[AABB] = []
var _room_size := Vector3.ZERO
var _passages: Array[AABB] = []


func _opening(center: Vector2, size: Vector2) -> void:
	var start := center - size * 0.5
	_passages.append(frame * AABB(Vector3(start.x, start.y, -0.2), Vector3(size.x, size.y, 0.2)))


func attach(parent: Node3D, materials: RefCounted, glass: Material) -> void:
	super(parent, materials, glass)
	# Shells, open sheds and circular structures have no proven closed volume.
	if _room_size != Vector3.ZERO:
		var room_view := preload("res://scripts/render/room_openings.gd").new()
		room_view.passages = _passages.duplicate()
		var origin := Vector3(-_room_size.x / 2, 0, -_room_size.z / 2)
		room_view.attach(parent, pose, AABB(origin, _room_size))


func build(plan: Plan, lot: String, tint: Color, covering: Color) -> void:
	id = lot
	pose = plan.pose
	render = tint
	roof = covering
	_rng.seed = hash([lot, plan.role, plan.width, plan.height])
	accent = PINE if _rng.randi() % 2 else WINE
	trade = plan.role
	style = trade
	if plan.stair_x:
		style = "loft"
	elif lot == "corner":
		style = "corner"
	elif trade == "modest" and plan.depth == Plan.ROW_DEPTH:
		style = "stone"
		render = STONE_TINT.lightened(0.27)
	elif trade != "baker" and plan.depth == Plan.ROW_DEPTH and (absf(pose.origin.x) > 9) != (pose.origin.z < 0):
		style = "balcony"
	var w := plan.width
	var d := plan.depth
	var h := plan.height
	_room_size = Vector3(w, h, d)
	for item in plan.furniture:
		_interior.append(item.box)
	if plan.partition.has_volume():
		_interior.append(plan.partition)
	add("plank", Vector3.UP * (plan.FLOOR - 0.07), Vector3(w, 0.14, d), OAK)
	var boards := ceili(w / 0.268)
	for i in boards:
		var x := w * ((i + 0.5) / boards - 0.5)
		add("plank", Vector3(x, plan.FLOOR - 0.009, 0), Vector3(w / boards - 0.009, 0.022, d),
				OAK.lightened(_rng.randf_range(0.02, 0.14)), Basis.IDENTITY, false, true)
	for face in 4:
		var turn := Basis(Vector3.UP, face * PI / 2)
		var span := w if face % 2 == 0 else d
		frame = Transform3D(turn, turn.z * (d if face % 2 == 0 else w) / 2)
		_wall(span, h, face)
	frame = Transform3D.IDENTITY
	if plan.partition.has_volume():
		add("panel", plan.partition.get_center(), plan.partition.size, render)
		_rail(plan.partition.get_center() + Vector3.UP * 1.14, plan.partition.size.x, 0.14, 0.2)
	for side: int in [-1, 1]:
		_rail(Vector3(0, h - 0.21, side * d * 0.24), w, 0.19, 0.15)
	# Closed soffit below the roof. Leave the loft's original headroom.
	add("plank", Vector3(0, h - 0.074, 0), Vector3(w, 0.108, d), OAK)
	_roof(w, d, h - 0.02)


func _rail(at: Vector3, length: float, height: float, depth: float) -> void:
	add("beam", at, Vector3(depth, height, length), BEAM, Basis(Vector3.UP, PI/2))


func _post(at: Vector3, width: float, height: float, depth: float) -> void:
	add("beam", at, Vector3(width, depth, height), BEAM, Basis(Vector3.RIGHT, -PI/2))


func _brace(a: Vector3, b: Vector3, thickness: float) -> void:
	var along := (b - a).normalized()
	add("beam", (a + b) / 2, Vector3(thickness, thickness, a.distance_to(b)), BEAM,
			Basis(Vector3.BACK, along.cross(Vector3.BACK), along))


func _panel(left: float, right: float, bottom: float, top: float) -> void:
	if right - left < 0.001 or top - bottom < 0.001:
		return
	var width := right - left
	var x := (right + left) / 2
	if bottom == 0:
		var blocks := ceili(width / 0.76)
		add("block", Vector3(x, 0.26, -0.06), Vector3(width, 0.52, 0.28), STONE_TINT)
		for i in blocks:
			var dx := width / blocks
			add("block", Vector3(left + dx * (i+0.5), 0.258, 0.08),
					Vector3(dx - 0.009, 0.495, 0.025), STONE_TINT.lightened(_rng.randf_range(0.02, 0.18)),
					Basis.IDENTITY, false, true)
		bottom = 0.52
	add("panel", Vector3(x, (bottom + top)/2, -0.1), Vector3(width, top - bottom, 0.2), render)


## Project shelves, stoves and partitions into this facade. Try the original
## position and the clear edges of each obstruction. Prefer a full-height
## light, then the shortest shift. The entrance must keep its folded doors.
func _fit_light(x: float, sill: float, limits: Vector2, top: float) -> Vector3:
	var edges: Array[float] = [x]
	var screen: Array[AABB] = []
	for box in _interior:
		var local := frame.inverse() * box
		if local.end.z < -0.68 or local.position.y >= sill + LIGHT.y or local.end.y <= sill + 0.18:
			continue
		screen.append(local)
		for edge: float in [local.position.x - 0.41, local.end.x + 0.41]:
			if edge >= limits.x and edge <= limits.y:
				edges.append(edge)
	var best := Vector3.ZERO
	var distance := INF
	for candidate in edges:
		var base := sill
		for item in screen:
			if candidate > item.position.x - 0.4 and candidate < item.end.x + 0.4:
				base = maxf(base, item.end.y + 0.066)
		var height := minf(LIGHT.y, top - base)
		if height < 0.28:
			continue
		if base < best.y or best.z == 0 or (is_equal_approx(base, best.y) and absf(candidate - x) < distance):
			best = Vector3(candidate, base, height)
			distance = absf(candidate - x)
	return best


func _band(left: float, right: float, low: float, high: float, centers: Array, sill: float,
		shutters := false, fixed := false) -> void:
	var start := left
	var gap := 1.51 if shutters else 1.01
	var top := high - 0.26 if low > 0 else (2.18 if fixed else 1.957)
	for i in centers.size():
		var preferred: float = centers[i]
		var lo := left + 0.55 if i == 0 else start - LIGHT.x/2 + gap
		var hi := right - 0.55 if i + 1 == centers.size() else float(centers[i + 1]) - gap
		var limits := Vector2(preferred, preferred) if fixed else Vector2(lo, hi)
		var opening := _fit_light(preferred, sill, limits, top)
		if opening.z == 0:
			continue
		var x := opening.x
		var a := x - LIGHT.x/2
		var b := x + LIGHT.x/2
		_panel(start, a, low, high)
		_panel(a, b, low, opening.y)
		_panel(a, b, opening.y + opening.z, high)
		var arched := style in ["merchant", "corner", "loft", "stone", "baker"] and high - opening.y > 1.32
		var y := opening.y + opening.z/2
		_opening(Vector2(x, y), Vector2(LIGHT.x, opening.z))
		var size := Vector3(1, opening.z / LIGHT.y, 1)
		add("arched_light" if arched else "cross_light", Vector3(x, y, 0), size)
		if shutters and minf(x - left, right - x) >= 0.76:
			for side: int in [-1, 1]:
				add("shutter", Vector3(x + side*0.56, y, 0.067), size, accent,
						Basis(Vector3.UP, -side*0.16))
		start = b
	_panel(start, right, low, high)


func _wall(span: float, h: float, face: int) -> void:
	var half := span / 2
	var upper := h >= 3.78
	var belt := 2.32 if upper else h
	# Align both storeys with the space between the passage piers.
	var bay := frame.inverse() * passage_soffit
	var covered := bay.y > 0 and bay.z > 0 and absf(bay.x) < half
	if face == 0:
		_opening(Vector2(0, 1.15), Vector2(1.88, 2.3))
		for side: int in [-1, 1]:
			var x := (half - 0.555) * side
			var lights := [x] if half >= 2.43 else []
			_band(minf(0.94*side, half*side), maxf(0.94*side, half*side), 0, belt, lights, 0.74, false, true)
			_post(Vector3(side*0.89, 1.13, -0.04), 0.14, 2.26, 0.34)
			add("folded_door", Vector3(side*1.203, 1.1, 0.135), Vector3.ONE, accent)
		_panel(-0.94, 0.94, 2.3, belt)
		_rail(Vector3(0, 2.36, 0), span, 0.2, 0.32)
		add("plank", Vector3(0, 2.508, 0.045), Vector3(2.04, 0.1, 0.365), OAK)
		if trade in ["joiner", "baker", "merchant"]:
			add(trade + "_sign", Vector3(half - 0.22, 2.15, 0.47), Vector3.ONE, accent, Basis(Vector3.UP, PI/2))
	else:
		var lights := [-span*0.235, span*0.235] if span >= 2.75 else [0.0]
		_band(-half, half, 0, belt, [bay.x] if covered else lights, 0.715, span > 3.6 and not covered, covered)
		_rail(Vector3(0, 2.08, 0), span + 0.12, 0.2, 0.29)
	if upper:
		var lights := [-span*0.262, span*0.262] if span >= 3.5 else [0.0]
		if covered:
			lights = [bay.x]
			_band(-half, half, belt, bay.y, lights, belt + 0.16, false, true)
			_panel(-half, half, bay.y, h)
		else:
			_band(-half, half, belt, h, lights, maxf(2.46, (h + 2.03)/2 - 0.48), span > 3.55)
		if face != 0:
			_rail(Vector3(0, belt, 0.005), span, 0.165, 0.23)
		if lights.size() == 2:
			_post(Vector3(0, (h + belt)/2, 0.04), 0.116, h - belt, 0.145)
			if face % 2 == 0:
				for side: int in [-1, 1]:
					_brace(Vector3(0, h - 0.72, 0.047), Vector3(side*0.486, h - 0.1, 0.047), 0.095)
	for side: int in [-1, 1]:
		_post(Vector3(side * (half - 0.03), h/2, 0), 0.18, h, 0.185)
		if style in ["stone", "corner"]:
			var rows := floori((h - 0.52) / 0.32)
			for course in rows:
				var length := 0.325 if course % 2 else 0.22
				var p := Vector3(side * (half + 0.064 - length/2), 0.68 + course*0.32, 0.073)
				add("block", p, Vector3(length, 0.304, 0.104), ASH if course % 2 else STONE_TINT,
						Basis.IDENTITY, true, true)
		_brace(Vector3(side*(half - 0.11), h - 0.55, 0.09),
				Vector3(side*(half - 0.52), h - 0.065, 0.09), 0.118)
	_rail(Vector3(0, h - 0.09, 0), span, 0.19, 0.24)
	if face % 2 == 0:
		add("gable_vent", Vector3(0, h + span * 0.211, 0.066))
		_rail(Vector3(0, h, 0.088), span, 0.19, 0.19)
		for side: int in [-1, 1]:
			_brace(Vector3(side*span*0.432, h, 0.112), Vector3(side*0.07, h+span*0.488, 0.112), 0.14)
			_post(Vector3(side*span*0.22, h+span*0.144, 0.09), 0.117, span*0.288, 0.17)


func _roof(w: float, d: float, y: float) -> void:
	var half := w / 2 + 0.29
	var rise := w * 0.57
	var slope := Vector2(half, rise).length()
	var run := d + 0.64
	add("gable", Vector3(0, y + rise/2, 0), Vector3(2*half, rise, d), render)
	for side: int in [-1, 1]:
		var down := Vector3(side*half, -rise, 0).normalized()
		var across := Vector3.BACK * side
		var tilt := Basis(across, down, across.cross(down))
		var ridge := Vector3.UP * (y + rise)
		add("block", ridge + down*slope/2, Vector3(run, slope, 0.12), roof.darkened(0.22), tilt)
		var rows := ceili(slope / 0.405)
		var cols := ceili(run / 0.39)
		for row in rows:
			var count := cols + row % 2
			for col in count:
				var along := run * ((col + 0.5) / count - 0.5)
				var at := ridge + across*along + down*((row+0.5)*slope/rows) + tilt.z*0.093
				var hue := roof.lightened(_rng.randf_range(0.0, 0.11))
				add("tile", at, Vector3(run/count - 0.004, slope/rows + 0.082, 0.055), hue,
						tilt * Basis(Vector3.RIGHT, 0.105), false, true)
		for end: int in [-1, 1]:
			var z := end * run / 2
			_brace(Vector3(side*half,y,z), Vector3(0,y+rise,z), 0.184)
		add("gutter", Vector3(half*side, y-0.075, 0), Vector3(0.19,0.16,run))
		add("beam", Vector3(half*side, y-0.175, 0), Vector3(0.15,0.15,run), BEAM)
		if w >= 4.4:
			add("pipe", Vector3(side*(w/2 + 0.16), y/2, -d*0.395), Vector3(0.117,y,0.117))
	add("beam", Vector3(0, y+rise+0.087, 0), Vector3(0.26,0.24,run+0.33), OAK)
	add("chimney", Vector3(w*0.24, y + w*0.4, -d*0.28))


func planter(at: Vector3) -> void:
	add("flower_box", at)


func porch(shop: bool, posts: bool) -> void:
	var center := (Plan.ROW_DEPTH + PORCH.y) / 2
	add("plank", Vector3(0, -0.04, center), Vector3(PORCH.x, 0.18, PORCH.y), OAK)
	if posts:
		for side: int in [-1,1]:
			_post(Vector3(side*1.32,1.08,3.45),0.14,2.16,0.14)
	if shop:
		var tilt := Basis(Vector3.RIGHT, 0.25)
		for i in 11:
			var tint := Color("dec499") if i % 2 else roof
			var x := (i - 5)*0.3
			add("plank", Vector3(x,2.24,2.95), Vector3(0.301,0.07,1.61), tint, tilt)
			add("gable", Vector3(x,1.94,3.72), Vector3(0.3,0.24,0.05), tint, Basis(Vector3.BACK, PI))
	else:
		add("plank", Vector3(0,2.19,2.92), Vector3(3.14,0.17,1.54), OAK)
		for i in 11:
			add("baluster", Vector3((i-5)*0.29,2.59,3.62), Vector3.ONE, OAK)
		_rail(Vector3(0,2.98,3.62),3.16,0.11,0.17)
		for side: int in [-1,1]:
			add("flower_box", Vector3(side*0.45,2.49,3.78))
