extends RefCounted

## Lot-local metres, front at +Z. Keep the centre open all the way to the back.
const FLOOR := 0.05
const ROW_DEPTH := 4.4
const RISE := 2.1
const FLIGHT := 1.55
const ROLES := {
	"family": ["bed", "table", "cupboard"],
	"baker": ["oven", "table", "chest"],
	"joiner": ["bench", "cupboard", "chest"],
	"merchant": ["counter", "cupboard", "bed"],
	"modest": ["bed", "chest", "table"],
}
const Furniture = preload("res://scripts/environment/furniture.gd")
const TOPS := {"bench": "mallet", "counter": "ledger", "table": "bowl", "deck_desk": "ledger"}

var role: String
var width: float
var depth: float
var height: float
var pose := Transform3D.IDENTITY
var stair_x := 0.0
var partition := AABB()
var furniture: Array[Dictionary] = []
var reserved: Array[AABB] = []
var retries := 0


func build(pool: Furniture, block: int, id: String, w: float, h: float, obstruct := false,
		d := ROW_DEPTH) -> bool:
	# Keep snapshots held by prior callers intact when reusing this planner.
	stair_x = 0.0
	partition = AABB()
	furniture = []
	reserved = []
	retries = 0
	var layout := RandomNumberGenerator.new()
	layout.seed = hash([block, id, "rooms"])
	var decor := RandomNumberGenerator.new()
	decor.seed = hash([block, id, "furniture"])
	width = w
	depth = d
	height = h
	var half := w * 0.5 - 0.2
	var side := -1 if layout.randi_range(0, 1) else 1
	if d < ROW_DEPTH:
		return _cottage(pool, block, id, half, side)
	role = ROLES.keys()[layout.randi_range(0, ROLES.size() - 1)]
	reserved.append(AABB(Vector3(-0.69, FLOOR, -2), Vector3(1.38, 1.6, 5.7)))
	# The inner south shop always has enough eave height for a sleeping loft.
	if id == "-1_1_0" and h > RISE + 2.0:
		role = "merchant"
		stair_x = side * (half - FLIGHT * 0.5)
		reserved.append(AABB(Vector3(minf(0, side * half), FLOOR, -2),
				Vector3(half, RISE + 1.65, 4)))
		reserved.append(AABB(Vector3(-0.69, FLOOR + RISE, -2), Vector3(1.38, 1.6, 4)))
		side = -side
	elif w > 4.72:
		var length := half - 0.86
		partition = AABB(Vector3(side * (half - length * 0.5) - length * 0.5,
				FLOOR, layout.randf_range(-0.12, 0.12)), Vector3(length, 2.28, 0.15))
		reserved.append(partition)
	for i in ROLES[role].size():
		var kind: String = ROLES[role][i]
		var choice := hash([block, id, kind, i])
		var size := pool.mesh(kind, choice).get_aabb().size
		var level := FLOOR + (RISE if stair_x and i == 2 else 0.0)
		var wall := side if i != 1 or stair_x else -side
		var rear := decor.randi_range(0, 1)
		var placed := false
		for attempt in 4:
			var z := (1 if (attempt + rear) % 2 else -1) * (1.95 - size.z / 2)
			var x := wall * (half - size.x * 0.5 - 0.035)
			var center := Vector3(x, level + size.y * 0.5, z)
			if obstruct and i == 0 and attempt == 0:
				center.x = 0
				center.z = 1.98 - size.z / 2
			var item := pool.place(kind, choice, center, Basis(Vector3.UP, PI if wall < 0 else 0.0))
			if _fits(item.box, half, wall):
				item.side = wall
				furniture.append(item)
				placed = true
				break
			retries += 1
			if attempt == 1 and not stair_x:
				wall = -wall
		if not placed and (i == 0 or level > FLOOR):
			furniture.clear()
			return false
	# Optional combinations cannot displace primary furniture or advance its RNG.
	for parent in furniture.duplicate():
		if TOPS.has(parent.asset):
			_accessories(pool, parent, half)
	return true


func _cottage(pool: Furniture, block: int, id: String, half: float, side: int) -> bool:
	# A shallow cottage has a through aisle. A deeper room can turn a bed
	# against the back wall while retaining space to turn in front of it.
	var back := depth * 0.5 - 0.2
	var crosswise := depth >= 2.62 and width < 3.7
	var start := -back + (1.0 if crosswise else 0.0)
	reserved.append(AABB(Vector3(-0.69, FLOOR, start), Vector3(1.38, 1.6, back - start + 1.0)))
	var kinds := ["cupboard", "chair"]
	role = "modest"
	if crosswise:
		role = "family"
		kinds = ["bed", "chair"]
	elif width >= 3.7 and depth < 2.4:
		role = "family"
		kinds = ["bed", "chest"]
	elif width >= 3.7:
		role = "joiner"
		kinds = ["bench", "table"]
	elif width >= 3.47:
		role = "merchant"
		kinds = ["counter", "chest"]
	for i in kinds.size():
		var kind: String = kinds[i]
		var choice := hash([block, id, kind, i])
		var size := pool.mesh(kind, choice).get_aabb().size
		var wall := side if i == 0 else -side
		var center := Vector3(wall * (half - size.x / 2 - 0.02), FLOOR + size.y / 2,
				back - size.z / 2 - 0.035)
		var angle := PI if wall < 0 else 0.0
		if crosswise and i == 0:
			center.x = 0
			center.z = -back + size.x / 2 + 0.035
			angle = PI / 2
		var item := pool.place(kind, choice, center, Basis(Vector3.UP, angle))
		if not _fits(item.box, half, wall):
			furniture.clear()
			return false
		item.side = wall
		furniture.append(item)
	for parent in furniture.duplicate():
		if TOPS.has(parent.asset):
			_accessories(pool, parent, half)
	return true


func _accessories(pool: Furniture, parent: Dictionary, half: float) -> void:
	var top: AABB = parent.box
	var source := pool.mesh(parent.asset, parent.seed)
	var support: Rect2 = source.get_meta("support")
	var asset: String = TOPS[parent.asset]
	var choice := hash([parent.seed, asset])
	var size := pool.mesh(asset, choice).get_aabb().size
	var offset := Vector2(0, support.size.y * (0.16 if choice % 2 else -0.16))
	var footprint := Vector2(size.x, size.z)
	if support.encloses(Rect2(offset - footprint / 2, footprint)):
		var pose: Transform3D = parent.transform
		var center := pose * Vector3(offset.x, source.get_aabb().end.y + size.y / 2, offset.y)
		var prop := pool.place(asset, choice, center, pose.basis)
		if _fits(prop.box, half, parent.side, parent):
			prop.side = parent.side
			prop.parent_asset = parent.asset
			furniture.append(prop)
	if parent.asset != "table":
		return
	var chair_size := pool.mesh("chair", choice).get_aabb().size
	var end := signf(top.get_center().z)
	var seat := Vector3(top.get_center().x, top.position.y + chair_size.y / 2,
			top.get_center().z - end * ((top.size.z + chair_size.x) / 2 + 0.055))
	var chair := pool.place("chair", choice, seat, Basis(Vector3.UP, end * PI / 2))
	if _fits(chair.box, half, parent.side):
		chair.side = parent.side
		furniture.append(chair)


func _fits(box: AABB, half: float, wall: int, support := {}) -> bool:
	var length := depth - 0.4
	var room := AABB(Vector3(-half, 0, -length / 2), Vector3(half * 2, height - 0.2, length))
	if not room.encloses(box):
		return false
	for volume in reserved:
		if volume.intersects(box):
			return false
	var access := box.expand(box.get_center() - Vector3.RIGHT * wall * (box.size.x / 2 + 0.67))
	for item in furniture:
		if item != support and access.intersects(item.box):
			return false
	return true
