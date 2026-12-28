extends "res://scripts/pcg/ember/house.gd"

## Build in lot metres. Walls run from -0.20 to 0 in each facade frame.
## The owner supplies the roof silhouette, machinery and workplace anchors.
const Room := preload("res://scripts/pcg/settlement_room.gd")
# The gate pair backs onto a second skin of masonry. Its jambs span the gap.
const GATE_LIGHT := Rect2(-0.36, 1.65, 0.72, 0.55)
const GATE_TRIM := 0.07
const WINDOWS := {
	"lodge": "lodge", "longhouse": "lodge", "pottery": "clay", "studio": "clay",
	"wharf": "iron", "winder": "iron", "warehouse": "iron", "armoury": "iron",
	"manor": "arched", "hall": "arched", "wing": "arched", "bell": "arched",
	"tavern": "arched", "beacon": "iron",
}

var room: Room
var door := Vector2(1.68, 2.12)
var entry := 0.0
var party := -1
var light: String
var porch_cover := AABB()


# Keep roofs, glazing, doors and structural timbers. Leave the physical
# contacts untouched even when small fittings are no longer resolved.
func _distant_face(part: String, finish: String) -> bool:
	if part.ends_with("_light"):
		return finish not in ["wood", "oak"]
	return part not in ["pipe", "gutter", "flower_box", "pew", "baluster", "shutter"]


func assemble(plan: Room, lot: String, seed_value: int, tint: Color, side: int) -> void:
	id = lot
	pose = plan.pose
	room = plan
	style = room.role
	render = tint
	_rng.seed = seed_value
	light = WINDOWS.get(style, "cross") + "_light"
	accent = PINE if _rng.randi() % 2 else WINE
	entry = room.depth / 2
	party = side
	match style:
		"smithy", "saw_hall", "forge", "sail_loft", "drying_house":
			door = Vector2.ZERO
			bay_posts(room.width, room.depth, room.height)
			if style == "smithy":
				light = "iron_light"
				frame = Transform3D(Basis(Vector3.UP, PI), Vector3.FORWARD * (entry + 0.146))
				_strip(-2.575, 2.575, 0, room.height, [0.675, 1.76], 2.41, Vector2(0.71, 0.718))
				frame = Transform3D.IDENTITY
			return
		"mill", "granary", "beacon":
			_round_room()
			return
		"studio":
			door = Vector2.ZERO
		"deck", "bell":
			door = Vector2(1.4, 1.97)
			if style == "deck":
				match room.furniture[0].asset:
					"deck_desk":
						light = "arched_light"
					"deck_chest":
						light = "iron_light"
		"kitchen":
			door = Vector2(1.72, 2.02)
		"wharf", "warehouse", "winder":
			door = Vector2(1.99, 2.11)
		"hall":
			door = Vector2(2.0, 2.67)
	_room_size = Vector3(room.width, room.height, room.depth)
	_floor()
	for face in 4:
		var turn := Basis(Vector3.UP, face * PI / 2)
		var span := room.width if face % 2 == 0 else room.depth
		frame = Transform3D(turn, turn.z * (entry if face % 2 == 0 else room.width / 2))
		_elevation(face, span, room.height)
	frame = Transform3D.IDENTITY
	if style not in ["lodge", "longhouse", "croft", "kitchen", "deck", "bell", "hall", "wing", "warehouse"]:
		add("plank", Vector3.UP * (room.height - 0.049), Vector3(room.width, 0.098, room.depth), OAK)
	if room.width > 3.0:
		for end: int in [-1, 1]:
			_rail(Vector3(0, room.height - 0.133, end * room.depth * 0.28), room.width - 0.25, 0.14, 0.16)


func bay_posts(w: float, d: float, h: float) -> void:
	for side: int in [-1, 1]:
		for end: int in [-1, 1]:
			var foot := Vector3(side*w/2, 0, end*d/2)
			_post(foot + Vector3.UP * h/2, 0.24, h, 0.24)
			add("block", foot + Vector3.UP * 0.18, Vector3(0.391, 0.45, 0.391), STONE_TINT)
			_brace(foot + Vector3.UP * (h - 0.96), foot + Vector3(-side*0.82, h, 0), 0.16)
		add("beam", Vector3(side*w/2, h, 0), Vector3(0.24, 0.27, d + 0.48), OAK)
		_rail(Vector3(0, h, side*d/2), w + 0.37, 0.25, 0.23)


func _floor() -> void:
	var w := room.width
	var d := room.depth
	add("plank", Vector3.UP * (room.level - 0.067), Vector3(w, 0.134, d), OAK)
	var count := ceili((w - 0.4) / 0.26)
	var step := (w - 0.4) / count
	for i in count:
		var x := (i + 0.5 - count / 2.0) * step
		add("plank", Vector3(x, room.level - 0.008, 0), Vector3(step - 0.008, 0.022, d - 0.38),
				OAK.lightened(_rng.randf_range(0.018, 0.14)), Basis.IDENTITY, false, true)


func _elevation(face: int, span: float, h: float) -> void:
	var half := span / 2
	var upper := h >= 3.46
	var belt := 2.28 if upper else h
	if style in ["wing", "manor", "hall"]:
		belt = 3.09 if style != "hall" else 4.54
	var blank := face == party or (style == "hall" and face in [1, 3])
	if blank and style in ["wing", "hall"]:
		# Shared jambs line up at z = -12.83 in capital metres.
		var center := (0.48 if style == "hall" else -0.53) * (1 if face == 1 else -1)
		_opening(Vector2(center, 1.105), Vector2(1.6, 2.21))
		_panel(-half, center - 0.8, 0, belt)
		_panel(center + 0.8, half, 0, belt)
		_panel(center - 0.8, center + 0.8, 2.21, belt)
		_rail(Vector3(center, 2.29, -0.105), 2.0, 0.16, 0.242)
		for side: int in [-1, 1]:
			_post(Vector3(center + side*0.86, 1.105, -0.11), 0.12, 2.21, 0.232)
	elif face == 0 and door.x > 0:
		_entrance(span, belt)
	elif style == "kitchen" and face == 1:
		# Water crawls below the wall-mounted pantry. The site owns its shelves.
		var gap := Room.PANTRY_GAP
		_opening(Vector2(0, gap.y / 2), gap)
		for side: int in [-1, 1]:
			var edge := side * gap.x / 2
			_panel(minf(edge, half*side), maxf(edge, half*side), 0, h)
			_post(Vector3(edge + side * 0.06, h/2, -0.06), 0.12, h, 0.29)
		add("plank", Vector3(0, (h + gap.y)/2, -0.074), Vector3(gap.x, h - gap.y, 0.18), OAK)
	elif style == "warehouse" and face == 2:
		# The retaining wall is close behind the store. Leave the loft
		# open to its gable lights and look over the crates on the street.
		_panel(-half, half, 0, belt)
		for side: int in [-1, 1]:
			_brace(Vector3(side*(half - 0.2), 1.72, -0.203),
					Vector3(side*(half - 1.47), h - 0.13, -0.203), 0.128)
	elif style == "deck" and face == 2 and pose.basis.z.z < -0.99:
		_gate_light(half, belt)
	elif blank:
		_panel(-half, half, 0, belt)
	else:
		var centers := _side_centers(span, face)
		_strip(-half, half, 0, belt, centers, 1.22)
	if upper:
		var centers := _clerestory(span, face) if not blank else []
		var tall := style in ["manor", "hall", "wing"]
		var y := (belt + h) / 2
		var size := LIGHT
		if tall:
			size = Vector2(0.71, minf(2.37, h - belt - 0.64))
		if h < 3.7:
			size.y = 0.79
		if style == "tavern" and face == 0:
			y = 3.19
		_strip(-half, half, belt, h, centers, y, size)
		_rail(Vector3(0, belt, 0), span, 0.14, 0.265)
		if style in ["bell", "deck"] and h > 4.0:
			_rail(Vector3(0, belt + 0.18, 0.041), span, 0.07, 0.26)
	for side: int in [-1, 1]:
		if style in ["pottery", "studio", "armoury", "hall", "wing", "manor", "winder"]:
			var rows := floori(h / 0.41)
			for i in rows:
				var length := 0.22 if i % 2 else 0.15
				add("block", Vector3(side * (half + 0.034 - length/2), (i+0.5)*h/rows, 0.013),
						Vector3(length, h/rows - 0.018, 0.092), ASH, Basis.IDENTITY, false, true)
		elif style not in ["lodge", "longhouse"]:
			_post(Vector3(side * (half - 0.04), h/2, -0.021), 0.14, h, 0.205)
			if span > 3 and h > 2.82 and style != "wharf":
				_brace(Vector3(side*(half - 0.1), h - 0.53, 0.051),
						Vector3(side*(half - 0.53), h - 0.094, 0.051), 0.092)
	_rail(Vector3(0, h - 0.082, -0.028), span, 0.158, 0.25)
	if not blank and face != 0 and style not in ["kitchen", "lodge", "longhouse"]:
		# A chair rail sits just proud of the inner lining below the windows.
		_rail(Vector3(0, 0.546, -0.196), span - 0.4, 0.066, 0.034)
		if span > 3.0:
			for side: int in [-1, 1]:
				_post(Vector3(side * (half - 0.26), (h + 0.55)/2, -0.188), 0.12, h - 0.55, 0.052)


func _entrance(span: float, h: float) -> void:
	_opening(Vector2(0, door.y / 2), door)
	var available := (span - door.x) / 2
	var offset := (span + door.x) / 4
	match style:
		"tavern":
			offset = 1.92
		"longhouse":
			offset = 2.73
		"manor":
			offset = 1.57
		"lodge":
			offset = 1.34
	for side: int in [-1, 1]:
		var edge := side * door.x / 2
		var outer := side * span / 2
		var lit := available > 1.03 and style not in ["armoury", "wing", "hall"]
		var centers := [side * offset] if lit else []
		_strip(minf(edge, outer), maxf(edge, outer), 0, h, centers, 1.83 if style == "warehouse" else 1.24)
		_post(Vector3(edge + side * 0.06, door.y/2, -0.047), 0.12, door.y, 0.32)
		if style in ["wharf", "warehouse", "armoury"]:
			add("folded_door", Vector3(edge + side * 0.361, 1.075, 0.139), Vector3.ONE, accent)
	_panel(-door.x/2, door.x/2, door.y, h)
	_rail(Vector3(0, door.y + 0.074, -0.014), minf(span, door.x + 0.49), 0.15, 0.37)
	if style == "deck":
		_rain_hood(span)


## Seven boards follow the pitch to the drip rail. Both brackets stay on
## the jambs. Project the same low edge into the lot's rain mask.
func _rain_hood(span: float) -> void:
	var width := minf(span - 0.21, 1.86)
	var reach := 0.6
	var rise := 0.108
	var edge := door.y + 0.132
	var pitch := Basis(Vector3.RIGHT, atan2(rise, reach))
	var run := Vector2(reach, rise).length()
	var board := width / 7
	for i in 7:
		var p := Vector3((i - 3) * board, edge + rise/2, reach/2)
		var tint := accent.lightened(0.035 * (i % 3))
		add("plank", p, Vector3(board - 0.003, 0.066, run), tint, pitch)
	var lip := edge - 0.058
	var thickness := 0.079
	_rail(Vector3(0, lip, reach - 0.035), width + 0.05, thickness, 0.07)
	for side: int in [-1, 1]:
		var x := side * (door.x/2 + 0.068)
		var base := Vector3(x, door.y - 0.155, 0.122)
		var tip := Vector3(x, lip, reach - 0.055)
		var axis := tip - base
		add("beam", (base + tip)/2, Vector3(0.074, 0.074, axis.length()),
				OAK, Basis(Vector3.RIGHT, -atan2(axis.y, axis.z)))
		add("block", base, Vector3(0.13, 0.17, 0.057), STONE_TINT)
	porch_cover = frame * AABB(Vector3(-width/2, lip - thickness/2, 0), Vector3(width, 0, reach))


func _gate_light(half: float, belt: float) -> void:
	var mid := GATE_LIGHT.get_center().y
	var size := GATE_LIGHT.size
	_strip(-half, half, 0, belt, [0.0], mid, size)
	var depth := -pose.origin.z - entry + 0.06
	for side: int in [-1, 1]:
		var x := side * (size.x + GATE_TRIM)/2
		add("block", Vector3(x, mid, depth/2), Vector3(GATE_TRIM, size.y, depth), ASH)
		var y := mid + side * (size.y + GATE_TRIM)/2
		add("block", Vector3(0, y, depth/2), Vector3(size.x + 2 * GATE_TRIM, GATE_TRIM, depth), ASH)


func _side_centers(span: float, face: int) -> Array:
	# The next Inn Lane gable reaches the front half of the west wall.
	if style == "tavern" and face == 3:
		return [-span * 0.25]
	if style == "manor" and face == 2:
		# Only the upper storey clears the north curtain wall.
		return []
	if style == "hall" and face == 2:
		return [-1.67, 1.67]
	if style == "wing" and face != 2:
		return [0.22]
	if span < 3.0 or style in ["manor", "armoury"] and face != 2:
		return [0.0]
	if span > 6.0:
		return [-span/3, 0.0, span/3]
	return [-span*0.224, span*0.224]


func _clerestory(span: float, face: int) -> Array:
	if style == "hall":
		return [-1.09, 0.0, 1.09] if face == 0 else []
	if style == "wing":
		return [-0.54, 0.54] if face == 0 else [0.0]
	if style == "tavern":
		if face == 0:
			return [-1.386, 0.0, 1.386]
		if face == 3:
			return [-span * 0.25]
	var count := maxi(1, floori((span - 0.36) / 1.11))
	var centers := []
	for i in count:
		centers.append((i + 0.5 - count/2.0) * (span - 0.36) / count)
	return centers


func _strip(left: float, right: float, low: float, high: float, centers: Array, y: float,
		size := LIGHT) -> void:
	var start := left
	for x: float in centers:
		var a := x - size.x / 2
		var b := x + size.x / 2
		_panel(start, a, low, high)
		_panel(a, b, low, y - size.y/2)
		_panel(a, b, y + size.y/2, high)
		var opening := Vector2.ONE if light == "rose_light" else LIGHT
		_opening(Vector2(x, y), size)
		var scale := size / opening
		add(light, Vector3(x, y, 0), Vector3(scale.x, scale.y, 1), render if light == "rose_light" else accent)
		start = b
	_panel(start, right, low, high)


func _panel(left: float, right: float, bottom: float, top: float) -> void:
	if top - bottom < 0.001 or right - left < 0.001:
		return
	if bottom == 0 and top <= 0.52:
		add("block", Vector3((left + right)/2, top/2, -0.1), Vector3(right - left, top, 0.2), render)
		return
	if style not in ["lodge", "longhouse"]:
		super(left, right, bottom, top)
		return
	var width := right - left
	var x := (right + left)/2
	if bottom == 0:
		add("block", Vector3(x, 0.208, -0.056), Vector3(width, 0.416, 0.288), STONE_TINT)
		bottom = 0.416
	# Cut each course at the opening. Extend the crossed logs only at corners.
	var half := room.width / 2 if absf(frame.basis.z.z) > 0.9 else room.depth / 2
	var a := left - (0.197 if is_equal_approx(left, -half) else 0.0)
	var b := right + (0.197 if is_equal_approx(right, half) else 0.0)
	var rows := maxi(1, roundi((top - bottom) / 0.238))
	var dy := (top - bottom) / rows
	var turn := Basis(Vector3.BACK, PI/2)
	for i in rows:
		var at := Vector3((a+b)/2, bottom + (i+0.5)*dy, -0.046)
		add("log", at, Vector3(dy*1.13, b-a, 0.275), render.lightened(_rng.randf_range(0, 0.13)), turn)
		for end in [a, b]:
			if absf(end) > half:
				add("log", Vector3(end, at.y, at.z), Vector3(dy*0.78, 0.016, 0.198),
						ASH, turn, false, true)


func _round_room() -> void:
	# Long flats at the cardinal points fit a door or a window. Short
	# diagonal returns close the corners without a solid drum in the middle.
	var d := room.width
	var h := room.height
	entry = d * cos(PI / 6) / 2
	door.x = minf(1.8, d/2 - 0.18)
	door.y = 2.18
	if style == "granary":
		# The field cuts a ramp under both doors. A solid drum would leave a
		# half-metre step across its mouth. Only the dry store has a plinth.
		var store: AABB = room.furniture[0].box
		var board := Vector3(store.size.x + 0.16, 0.14, store.size.z + 0.06)
		var footing := Vector3(0, room.level - board.y/2, store.get_center().z)
		add("plank", footing, board, OAK)
	else:
		add("drum", Vector3.UP * (room.level - 0.068), Vector3(d, 0.136, d), OAK)
	add("drum", Vector3.UP * (h - 0.069), Vector3(d, 0.138, d), BEAM)
	for i in 8:
		var wide := i % 2 == 0
		var turn := Basis(Vector3.UP, i * PI / 4)
		var radius := entry if wide else d * cos(PI / 12) / 2
		var width := d/2 if wide else d * sin(PI / 12)
		frame = Transform3D(turn, turn.z * radius)
		var half := width / 2
		var over_drain := style == "granary" and i == (2 if party == 1 else 6)
		if over_drain:
			# The terrain drops 56 cm here. Continue each stone jamb to
			# the channel bed, leaving the full width of the opening clear.
			var width_left := half - door.x/2
			for side: int in [-1, 1]:
				add("block", Vector3(side*(half - width_left/2), -0.285, -0.06),
						Vector3(width_left, 0.57, 0.28), STONE_TINT)
		if i == 0 or over_drain:
			_entrance(width, 2.54)
		elif wide:
			_strip(-half, half, 0, 2.54, [0.0], 1.25)
		else:
			_panel(-half, half, 0, 2.54)
		_strip(-half, half, 2.54, h, [0.0] if wide else [], minf(h - 0.92, 3.91))
		_post(Vector3(half, h/2, -0.035), 0.134, h, 0.185)
		for y: float in [2.46, h - 0.16]:
			_rail(Vector3(0, y, 0.007), width + 0.09, 0.164, 0.236)
	frame = Transform3D.IDENTITY


## Match the twelve-sided shaft. On attached turrets, only open bays
## facing away from the flanking curtain or an intersecting roof.
func turret(diameter: float, tint: Color, exposure: Vector3) -> void:
	render = tint
	accent = tint
	light = "lancet_light"
	var radius := diameter * cos(PI / 12) / 2
	var half := diameter * sin(PI / 12) / 2
	var size := Vector2(minf(diameter * 0.154, 0.48), 0.90)
	for i in 12:
		var turn := Basis(Vector3.UP, (i + 0.5) * PI / 6)
		frame = Transform3D(turn, turn.z * radius)
		var exposed := i % 2 == 0 if exposure == Vector3.ZERO else turn.z.dot(exposure) > 0.86
		_strip(-half, half, -0.45, 0.45, [0.0] if exposed else [], 0, size)
	frame = Transform3D.IDENTITY


## A rose can cross the eave. The wall below must stop at its lower edge.
func rose_head(half: float, y: float, rise: float, center: float, span: float, tint: Color,
		depth := 0.2) -> void:
	var cheek := half - span/2
	var spring := rise * cheek/half
	for side: int in [-1, 1]:
		add("rake_left" if side < 0 else "rake_right", Vector3(side*(half - cheek/2), y + spring/2, -depth/2),
				Vector3(cheek, spring, depth), tint)
	var cap := y + spring - center - span/2
	add("panel", Vector3(0, y + spring - cap/2, -depth/2), Vector3(span, cap, depth), tint)
	add("gable", Vector3(0, y + (rise + spring)/2, -depth/2), Vector3(span, rise - spring, depth), tint)
	add("rose_light", Vector3(0, center, 0), Vector3(span, span, 1), tint)


## Pitch the two roof planes over a hollow gable. The side wedges taper
## down from the opening to the eaves, leaving the upper light open too.
func pitched(w: float, d: float, y: float, rise: float, tint: Color, covering: Color,
		turn := Basis.IDENTITY) -> void:
	var half := w/2 + 0.29
	var run := d + 0.64
	var slope := Vector2(half, rise).length()
	var head := style in ["hall", "wing"]
	var span := (1.57 if style == "hall" else 1.05) if head else LIGHT.x
	var hole := span if head else LIGHT.y
	var spring := rise * (1.0 - span / (2 * half))
	var sill := maxf(0.07, minf((spring - hole) * 0.35, 0.69))
	var glazed := spring >= hole + 0.09 and style not in ["armoury", "wharf"]
	for end: int in [-1, 1]:
		var facing := turn * Basis(Vector3.UP, PI if end < 0 else 0.0)
		frame = Transform3D(facing, facing.z * d/2)
		if glazed and not (head and end < 0):
			var cheek := half - span/2
			for side: int in [-1, 1]:
				add("rake_left" if side < 0 else "rake_right",
						Vector3(side*(half - cheek/2), y + spring/2, -0.1),
						Vector3(cheek, spring, 0.2), tint)
			add("panel", Vector3(0, y + sill/2, -0.1), Vector3(span, sill, 0.2), tint)
			var cap := spring - sill - hole
			add("panel", Vector3(0, y + spring - cap/2, -0.1), Vector3(span, cap, 0.2), tint)
			add("gable", Vector3(0, y + (rise + spring)/2, -0.1), Vector3(span, rise - spring, 0.2), tint)
			var size := Vector3(span, span, 1) if head else Vector3.ONE
			add("rose_light" if head else light, Vector3(0, y + sill + hole/2, 0), size, tint)
		else:
			add("gable", Vector3(0, y + rise/2, -0.1), Vector3(half*2, rise, 0.2), tint)
		if style == "warehouse":
			for side: int in [-1, 1]:
				var x := side * half * 0.42
				var height := rise * 0.58
				_post(Vector3(x, y + height/2, 0.04), 0.143, height, 0.14)
				_brace(Vector3(x, y + 0.15, 0.04), Vector3(side * 0.52, y + height, 0.04), 0.121)
		_rail(Vector3(0, y, 0.063), half*2, 0.13, 0.164)
		for side: int in [-1, 1]:
			_brace(Vector3(side*half, y, 0.31), Vector3(0, y + rise, 0.31), 0.176)
			if style in ["deck", "lodge", "longhouse", "kitchen", "croft"]:
				_brace(Vector3(side*half, y, 0.402), Vector3(-side*half*0.086, y + rise*1.086, 0.402), 0.091)
	frame = Transform3D(turn, Vector3.ZERO)
	for side: int in [-1, 1]:
		var down := Vector3(side*half, -rise, 0).normalized()
		var along := Vector3.BACK * side
		var tilt := Basis(along, down, along.cross(down))
		var ridge := Vector3.UP * (y + rise)
		add("block", ridge + down*slope/2, Vector3(run, slope, 0.124), covering.darkened(0.13), tilt)
		var straw := style in ["croft", "kitchen"]
		var rows := ceili(slope / (0.31 if straw else 0.41))
		var cols := ceili(run / (0.198 if straw else 0.49))
		for i in rows:
			var count := cols + i % 2
			for j in count:
				var z := run * ((j+0.5) / count - 0.5)
				var p := ridge + along*z + down*((i+0.5)*slope/rows) + tilt.z*0.092
				var color := covering.lightened(_rng.randf_range(0.0, 0.12))
				add("tile", p, Vector3(run/count - 0.004, slope/rows + 0.081, 0.055),
						color, tilt * Basis(Vector3.RIGHT, 0.105), false, true)
		add("beam", Vector3(half*side, y-0.071, 0), Vector3(0.14, 0.173, run), OAK)
		if style in ["tavern", "warehouse", "manor", "armoury"]:
			add("gutter", Vector3(half*side, y-0.096, 0), Vector3(0.19, 0.16, run))
	add("beam", Vector3(0, y + rise + 0.087, 0), Vector3(0.22, 0.22, run + 0.33), OAK)
	frame = Transform3D.IDENTITY
