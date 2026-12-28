extends "res://scripts/pcg/valley_kit.gd"

## Local north is the exit. The ridge uses the valley's rock batches.
## Every interior module is an evaluated Blender mesh in the shared kit.
const LabStone := preload("res://scripts/render/lab_stone.gd")
const KIT: MeshLibrary = preload("res://assets/models/ember_lab.res")
const SLUICE_WALL := 6.3
const GATE_ANGLE := PI / 12
const GATE_X := SLUICE_WALL - 0.60
const DRAIN_Z := Field.NEST_DRAIN_Z
const FLOOR := 0.035
const BENCH := Vector3(-3.7, FLOOR, 0.92)
const VESSEL := Vector3(0, FLOOR, 7)
const HALF_WIDTH := 5.6
const PORTAL := 1.88
const INLET_RADIUS := 0.66
const SPRING := 1.46
const GLASS := ["phial", "flask", "jar", "culture_bell", "rolled_lip", "retort_glass"]

## Proxy boxes in Blender part coordinates: centre, size, optional roll.
## Leave the passages between bars and under the bench open.
const CONTACTS := {
	"stone": [[Vector3.ZERO, Vector3(0.82, 0.4, 0.42)]],
	"bar": [[Vector3.ZERO, Vector3(0.09, 2.64, 0.11)]],
	"strap": [[Vector3.ZERO, Vector3(2.48, 0.18, 0.15)]],
	"oak_plank": [[Vector3.ZERO, Vector3(3.18, 0.086, 0.232)]],
	"box": [[Vector3(0, 0.24, 0), Vector3(0.72, 0.48, 0.51)]],
	"trestle": [
		[Vector3(-0.08, 0.437, 0), Vector3(0.137, 0.875, 0.147), -0.155],
		[Vector3(0.08, 0.437, 0), Vector3(0.137, 0.875, 0.147), 0.155],
		[Vector3(0, 0.234, 0), Vector3(0.51, 0.084, 0.168)],
		[Vector3(0, 0.85, 0), Vector3(0.78, 0.123, 0.154)],
	],
	"socket": [
		[Vector3(0, 0.05, 0), Vector3(0.42, 0.13, 0.42)],
		[Vector3(0, 0.23, 0), Vector3(0.30, 0.24, 0.30)],
	],
	"assay_head": [
		[Vector3(0, 0.59, 0), Vector3(0.16, 0.54, 0.16)],
		[Vector3(0, 1.07, 0.04), Vector3(0.51, 0.51, 0.28)],
		[Vector3(0.19, 0.77, 0), Vector3(0.44, 0.11, 0.20), 0.54],
		[Vector3(0.48, 0.84, 0), Vector3(0.32, 0.14, 0.20)],
	],
	"retort_cage": [[Vector3(0, 0.34, 0), Vector3(0.28, 0.68, 0.28)]],
}

var modules := {}
var surface_maps: LabStone
var _surface: ArrayMesh
var _room := Transform3D.IDENTITY
var _flight_faces := PackedVector3Array()
var _flight_camera := PackedVector3Array()


func carve(site: Dictionary, field: Field, physics: bool) -> void:
	playable = physics
	_random.seed = site.seed
	var base := field.water_level + 0.26
	var center: Vector3 = site.frame.origin
	frame = Transform3D(site.frame.basis, Vector3.UP * (base - center.y))
	_room = frame
	weather_cover.append(frame * AABB(Vector3(-11, -1, -13), Vector3(22, 6, 27)))
	if site.get("buried", false):
		_excavate(field, center)
	else:
		_ridge()
	_chamber()
	_portal()
	_ruined_flight(site.get("buried", false))
	_sluice()
	_workbench()
	_waterline(field, center)
	_culture_apparatus()
	_store("berry", Vector3(8.3, 0.35, DRAIN_Z))
	for z in [2, 5]:
		_store("berry", Vector3(-1.1, 0.35, z))
		_store("gel", Vector3(-1.7, 0.32, z))


func _culture_apparatus() -> void:
	# The split collar leaves the axis between the vessel and stairs open.
	# The floor supports the flush tray. Glass blocks the body but not the camera.
	# Clear the 46 mm flagstone crown while keeping the tray skirt embedded.
	_piece("culture_tray", VESSEL + Vector3.UP * 0.02)
	_piece("rear_seal", VESSEL)
	_piece("culture_bell", VESSEL)
	_piece("rolled_lip", VESSEL)
	if playable:
		_glass_contacts()
	for side: int in [-1, 1]:
		var turn := 0.0 if side > 0 else PI
		_piece("rim", VESSEL, Vector3.ONE, Basis(Vector3.UP, turn))
		var foot := VESSEL + Vector3(side * 1.42, 0, 0.22)
		_piece("socket", foot, Vector3.ONE, Basis.IDENTITY, true)
		if side < 0:
			_piece("assay_head", foot, Vector3.ONE, Basis(Vector3.UP, 0.28), true)
		else:
			var joint := foot + Vector3.UP * 0.35
			var tilt := Basis(Vector3.BACK, -0.46)
			_piece("retort_cage", joint, Vector3.ONE, tilt, true)
			_piece("retort_glass", joint, Vector3.ONE, tilt)
			_piece("vent", foot)


## Two-sided contact surface for the bell. Keep the opening toward -Z,
## close only the rolled lip, and leave the mouth open from above.
func _glass_contacts() -> void:
	const PANELS := 20
	# Height, radius and angular extent beyond each end of the rear semicircle.
	const PROFILE := [Vector3(-FLOOR, 1.25, 0.84), Vector3(0.62, 1.25, 0.36),
			Vector3(0.91, 1.25, 0.49), Vector3(1.21, 1.17, 1.23), Vector3(1.41, 1.09, 1.23)]
	var faces := PackedVector3Array()
	var previous := PackedVector3Array()
	for course: Vector3 in PROFILE:
		var row := PackedVector3Array()
		for i in PANELS + 1:
			var angle := lerpf(-course.z, PI + course.z, float(i) / PANELS)
			row.append(frame * (VESSEL + Vector3(course.y * cos(angle), course.x, course.y * sin(angle))))
		if course.x >= 1.21 - 0.001:
			row.append(frame * (VESSEL + Vector3(0, course.x, -course.y)))
			row.append(row[0])
		for i in range(1, previous.size()):
			faces.append_array(PackedVector3Array([previous[i-1], row[i-1], row[i],
					previous[i-1], row[i], previous[i]]))
		previous = row
	_camera_pass[&"culture_bell"] = faces


## The height field carries the stair and the water channel. Restore the
## original hillside as a second walkable surface over the excavated cells.
func _excavate(field: Field, center: Vector3) -> void:
	var skin := SurfaceTool.new()
	skin.begin(Mesh.PRIMITIVE_TRIANGLES)
	const ROW := 29
	for z in range(-10, 17):
		for x in range(-14, 15):
			var offset := frame.basis * Vector3(x, 0, z)
			var point := center + offset
			var at := Vector2(point.x, point.z)
			var y := field.height(at, true)
			var sample := Field.nearest(at)
			skin.set_color(Color(0, field.vegetation[sample], field.beds[sample].w, 0))
			var margin := maxf(absf(x) - 12, z - 14)
			# Bury the edge in untouched ground. Leave clearance for the
			# collapsed arch where the stairs break through the slope.
			var top := maxf(y, field.water_level + 5.65)
			offset.y = lerpf(top, y - 0.4, smoothstep(0, 2, margin)) - center.y
			if z == -9:
				offset.y = lerpf(field.water_level + 5.12, y, smoothstep(2, 4, absf(x))) - center.y
			elif z == -10:
				# Fold the outer strip down into the bank. Keep the lintel
				# above the stairs and behind the broken stone face.
				offset.y = lerpf(field.water_level + 4.95, field.height(at) - 0.55,
						smoothstep(2, 4, absf(x))) - center.y
				offset += frame.basis.z * (1.24 * (1 - smoothstep(2, 4, absf(x))))
			skin.add_vertex(offset)
			if x < 14 and z < 16:
				var k := (z + 10) * ROW + x + 14
				for index: int in [k, k + 1, k + ROW, k + 1, k + ROW + 1, k + ROW]:
					skin.add_index(index)
	skin.generate_normals()
	_surface = skin.commit()
	# Inner retaining walls end behind the natural banks of the stair.
	_box(Vector3(0, 4.94, 2.5), Vector3(21, 0.35, 20.8), STONE)
	_box(Vector3(0, 2, 12.6), Vector3(21, 6, 1.2), COOL)
	for side: int in [-1, 1]:
		_box(Vector3(side * 10.1, 2, 3), Vector3(1, 6, 20), COOL)
		_box(Vector3(side * 6.3, 2, -6.1), Vector3(8, 6, 3.8), STONE)
		for i in 4:
			_rock(Vector3(side * 2.65, 3.65, -5 - i), Vector3(1.6, 3, 2), COOL)
	# Overlapping broken stone and exposed roots at the vault spring.
	for i in range(-4, 5):
		var x := i * 0.64
		var crown := 5.16 - 0.084 * x * x
		var turn := Basis(Vector3.UP, i * 1.7)
		_piece("crag%d" % ((i + 4) % 4), Vector3(x, crown, -8.62), Vector3(1.55, 1.14, 1.74), turn)
		if absi(i) >= 2:
			_piece("ivy%d" % (absi(i) % 3), Vector3(x, crown - 0.15, -9.18), Vector3.ONE * 1.25, turn)
	for side: int in [-1, 1]:
		for i in 5:
			var turn := Basis(Vector3.UP, side * i * 1.2)
			_piece("crag%d" % (i % 4), Vector3(side * (2.36 + 0.21 * i), 3.42, -8.4 - i * 0.6),
					Vector3(1.8, 2.85 - 0.36 * i, 1.8), turn)
			_piece("fern%d" % (i % 3), Vector3(side * 2.14, 2.81, -8.8 - i * 0.59), Vector3.ONE, turn)


func _ridge() -> void:
	_box(Vector3(0, 5.6, 0), Vector3(22, 1.6, 28), STONE)
	_box(Vector3(0, 2, 13), Vector3(22, 6, 2), COOL)
	for side: int in [-1, 1]:
		_box(Vector3(side * 10.6, 2, 0), Vector3(2, 6, 28), COOL)
		_box(Vector3(side * 6.6, 2, -11), Vector3(8.6, 6, 6), STONE)
		for i in 12:
			var z := i * 2.2 - 12.0
			_rock(Vector3(side * 10.4, 2.2, z), Vector3(3.1, 6.4, 3.2), COOL)
			_rock(Vector3(side * 7.0, 5.9, z), Vector3(7, 3.3, 5), MOSS)
			if z < -8:
				_rock(Vector3(side * 4.9, 2.2, z), Vector3(4.3, 6.0, 4.1), STONE)
	for i in 8:
		_rock(Vector3(0, 6.8, i * 3.1 - 11), Vector3(12, 4, 6), MOSS)


func _piece(id: String, at: Vector3, scale_by := Vector3.ONE, turn := Basis.IDENTITY,
		solid := false, tint := Color.WHITE) -> void:
	if not modules.has(id):
		var mesh := KIT.get_item_mesh(KIT.find_item_by_name(id))
		modules[id] = {"mesh": mesh, "poses": [] as Array[Transform3D], "tints": PackedColorArray()}
	var batch: Dictionary = modules[id]
	var pose := frame * Transform3D(turn.scaled_local(scale_by), at)
	batch.poses.append(pose)
	batch.tints.append(tint.srgb_to_linear())
	if solid and playable:
		var bin := Vector3i((pose.origin / CELL).floor())
		if not _fixed.has(bin):
			_fixed[bin] = PackedVector3Array()
		if not batch.has("contacts"):
			batch.contacts = _contact_faces(id, batch.mesh)
		_fixed[bin].append_array(pose * batch.contacts)


func _contact_faces(id: String, mesh: Mesh) -> PackedVector3Array:
	var key := "stone" if id.begins_with("stone") else id
	if not CONTACTS.has(key):
		# Backing is already a box. Keep arch wedges and overhead rocks fitted.
		return mesh.get_faces()
	var unit := KIT.get_item_mesh(KIT.find_item_by_name("backing")).get_faces()
	var faces := PackedVector3Array()
	for box: Array in CONTACTS[key]:
		var turn := Basis(Vector3.BACK, box[2]) if box.size() == 3 else Basis.IDENTITY
		faces.append_array(Transform3D(turn.scaled_local(box[1]), box[0]) * unit)
	return faces


func _variant(prefix: String, count: int) -> String:
	return prefix + str(_random.randi_range(0, count - 1))


func _patina() -> Color:
	var value := _random.randf_range(0.72, 1.0)
	return Color(value, value, value)


func _stone(at: Vector3, size: Vector3, turn := Basis.IDENTITY, solid := false) -> void:
	_piece(_variant("stone", 5), at, size / Vector3(0.82, 0.4, 0.42), turn, solid, _patina())


## A recessed mortar core supports shallow stretcher courses. End stones
## are cut to the span, so the joint pattern cannot narrow an opening.
func _bond(x: float, z: float, width: float, bottom: float, height: float, depth: float,
		brick := false) -> void:
	_piece("backing", Vector3(x, bottom + height / 2, z - 0.045), Vector3(width, height, depth),
			Basis.IDENTITY, true)
	var unit := Vector3(0.34, 0.115, 0.15) if brick else Vector3(0.82, 0.4, 0.42)
	var rows := maxi(1, roundi(height / unit.y))
	var cols := maxi(1, roundi(width / unit.x))
	var dy := height / rows
	for row in rows:
		var start := x - width / 2
		for col in cols + row % 2:
			var w := width / cols
			if row % 2 and col in [0, cols]:
				w *= 0.5
			var at := Vector3(start + w / 2, bottom + (row + 0.5) * dy, z + depth / 2 - 0.068)
			var key := _variant("brick", 3) if brick else _variant("stone", 5)
			var size := Vector3(w, dy, _random.randf_range(0.127, 0.162))
			_piece(key, at, size / unit, Basis.IDENTITY, false, _patina())
			start += w


func _flagstones() -> void:
	# The transverse course stays open, including its collision surface.
	for row in 24:
		var z := 11.66 - row * 0.68
		if z < 0:
			_pave_course(-6, -1.98, z, row)
			_pave_course(1.98, 6, z, row)
			continue
		var left := z >= Field.INLET_Z - 0.01 and z <= Field.CROSSING_Z + 0.01
		var right := z >= DRAIN_Z and z <= Field.CROSSING_Z + 0.01
		var crossing := absf(z - Field.CROSSING_Z) < 0.1
		if left and z > Field.INLET_Z + 0.1:
			_pave_course(-6, Field.INLET_X - 0.52, z, row)
		if right and z > DRAIN_Z + 0.34:
			_pave_course(Field.OUTLET_X + 0.36, 6, z, row)
		var start := Field.INLET_X + 0.52 if left else -6.0
		var end := Field.OUTLET_X - 0.36 if right else 6.0
		if not crossing:
			_pave_course(start, end, z, row)


func _pave_course(start: float, end: float, z: float, row: int) -> void:
	var count := maxi(1, roundi((end - start) / 1.06))
	var unit := (end - start) / count
	var grade := Field.NEST_RISE / Field.NEST_RUN if z < 0 else 0.0
	var tilt := Basis(Vector3.RIGHT, atan(grade))
	var center := Vector3((start + end) * 0.5, -z * grade, z)
	# One mortar bed per span. Its top clears the terrain, below the stone crowns.
	var depth := 0.68 / tilt.y.y
	_piece("backing", center - tilt.y * 0.18, Vector3(end - start, 0.40, depth), tilt)
	for col in count + row % 2:
		var w := unit * (0.5 if row % 2 and col in [0, count] else 1.0)
		var at := Vector3(start + w * 0.5, center.y, z)
		_piece(_variant("floor", 4), at, Vector3((w - 0.014) / 1.06, 1.32, (depth - 0.014) / 0.70),
				tilt * Basis(Vector3.UP, PI * (col % 2)), false, _patina())
		start += w


func _waterline(field: Field, center: Vector3) -> void:
	# Small loose stones follow the channel contour rather than a fixed bank height.
	for i in 180:
		var at := Vector3(_random.randf_range(1.2, 5.57), 0, _random.randf_range(0.4, 6.7))
		var shore := Field.drain_distance(Vector2(at.x, at.z))
		if shore < 0.58 or shore > 0.98 or at.x < 2.45:
			continue
		var point := center + frame * at
		at.y = field.height(Vector2(point.x, point.z)) - point.y
		var size := _random.randf_range(0.11, 0.47)
		_debris(at + Vector3.UP * 0.03, size)
		if i % 6 == 0:
			_piece(_variant("fern", 3), at, Vector3.ONE * size * 1.45)


func _chamber() -> void:
	_flagstones()
	frame = _room * Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0, 11.98))
	_bond(0, 0, 12, -0.5, 5.4, 0.4)
	frame = _room * Transform3D(Basis(Vector3.UP, PI / 2), Vector3(-6, 0, Field.INLET_Z))
	_inlet()
	frame = _room
	# Elliptical vault soffit and its three transverse ribs.
	for i in 22:
		var a := PI * (i + 0.5) / 22
		var at := Vector3(HALF_WIDTH * cos(a), 2.38 + 1.68 * sin(a), 4)
		var tangent := Vector2(-HALF_WIDTH * sin(a), 1.68 * cos(a))
		var width := tangent.length() * PI / 22
		var turn := Basis(Vector3.BACK, tangent.angle())
		_piece("backing", at - turn.y * 0.22, Vector3(width + 0.24, 0.35, 16), turn, true)
		for z in [-1.35, 5.0, 10.8]:
			_stone(at + Vector3.BACK * (z - 4), Vector3(width + 0.03, 0.34, 0.52), turn)
	for z in [-1.35, 5.0, 10.8]:
		for side: int in [-1, 1]:
			var x := side * HALF_WIDTH
			for i in 6:
				_stone(Vector3(x, 0.19 + 0.38 * i, z), Vector3(0.49, 0.38, 0.54), Basis.IDENTITY, true)
			_piece("impost", Vector3(x, 2.28, z))


func _inlet() -> void:
	# A recessed, barred intake cut through the west wall.
	const R := INLET_RADIUS
	for side: int in [-1, 1]:
		var extent := 12.0 - Field.INLET_Z if side < 0 else Field.INLET_Z + 4.0
		_bond(side * (extent + R) / 2, 0, extent - R, -0.5, 5.4, 0.5)
		_stone(Vector3(side * (R + 0.12), 0.01, 0.32), Vector3(0.3, 0.82, 0.46), Basis.IDENTITY, true)
		_piece("backing", Vector3(side * 0.8, 0.15, -0.98), Vector3(0.3, 1.5, 2))
	_bond(0, 0, 2 * R, 1.0, 3.9, 0.5)
	_piece("backing", Vector3(0, 0.4, -1.92), Vector3(1.65, 1.7, 0.3))
	_piece("backing", Vector3(0, 1.1, -0.95), Vector3(1.65, 0.2, 2))
	for i in 9:
		var a := PI * (i + 0.5) / 9
		_stone(Vector3(0.72*cos(a), 0.38 + 0.72*sin(a), 0.32),
				Vector3(0.30, 0.36, 0.46), Basis(Vector3.BACK, a + PI / 2), true)
	for i in range(-2, 3):
		_piece("bar", Vector3(0.22 * i, 0.32, 0.08), Vector3(0.86, 0.56, 0.86), Basis.IDENTITY, true)


func _portal() -> void:
	# The skin is broken back from the opening, revealing a brick core.
	_bond(-4.04, -0.12, 4.1, -0.5, 4.65, 0.54, true)
	_piece("render", Vector3(-4.03, 1.84, 0.215), Vector3(1.02, 1.36, 1))
	_bond(0, -4.2, 3.8, 3.68, 1.25, 0.58)
	for side: int in [-1, 1]:
		_bond(side * 4.35, -4.2, 4.9, 0.1, 4.8, 0.66)
		var foot := Vector3(side * PORTAL, 0, 0.21)
		for i in (4 if side < 0 else 3):
			_stone(foot + Vector3.UP * (0.19 + 0.37 * i), Vector3(0.48, 0.37, 0.62),
					Basis.IDENTITY, true)
		if side < 0:
			_piece("impost", foot + Vector3.UP * SPRING)
	# Missing voussoirs and dislodged capitals all follow one damaged side.
	for i in range(4, 15):
		var a := PI * (i + 0.5) / 15
		var radial := Vector3(cos(a), sin(a), 0)
		var at := Vector3(0, SPRING, 0.14) + radial * PORTAL
		var variant := 2 if i == 7 else (1 if i < 6 else 0)
		_piece("voussoir%d" % variant, at, Vector3(0.91, 1, 1), Basis(Vector3.BACK, a + PI / 2), true)
		_stone(at + radial * 0.52 - Vector3.BACK * 0.11, Vector3(0.85, 0.59, 0.65),
				Basis(Vector3.BACK, a))
	for row in 9:
		for i in 3 - floori(row / 3.0):
			var turn := Basis(Vector3.UP, _random.randf_range(-0.1, 0.1))
			_stone(Vector3(2.34 + 0.61 * i, 0.18 + row * 0.35, -0.27), Vector3(0.61, 0.35, 0.78), turn, true)
	for i in 8:
		var x := _random.randf_range(1.26, 2.28)
		var at := Vector3(x, 3.94 - x * 0.09, 0.54)
		_piece(_variant("roots", 3), at, Vector3.ONE * _random.randf_range(0.57, 0.91),
				Basis(Vector3.UP, _random.randf_range(-1, 1)))
		_piece(_variant("ivy", 3), at, Vector3.ONE * _random.randf_range(0.41, 1.1))
	for i in 12:
		var x := _random.randf_range(1.58, 3.95)
		_piece(_variant("crag", 4), Vector3(x, 3.55 - x * 0.14, -0.1),
				Vector3(1.28, 1.77, 1.17), Basis(Vector3.UP, i))
	for i in 9:
		var x := _random.randf_range(2.27, 3.42)
		_piece(_variant("crag", 4), Vector3(x, 2.03, -0.58), Vector3(1.18, 2.16, 1.28),
				Basis(Vector3.UP, i))
	for i in 43:
		var size := _random.randf_range(0.23, 1.38)
		var at := Vector3(_random.randf_range(1.89, 3.91), size * 0.09, _random.randf_range(0.07, 0.89))
		_debris(at, size)


func _debris(at: Vector3, size: float) -> void:
	var turn := Basis.from_euler(Vector3(0.23, _random.randf_range(-PI, PI), 0.34))
	if size > 0.8:
		_piece(_variant("crag", 4), at, Vector3.ONE * size * 0.52, turn, false, _patina())
	else:
		_piece(_variant("rubble", 5), at, Vector3.ONE * size, turn, false, _patina())


func _ruined_flight(buried: bool) -> void:
	var first := {}
	for id: String in modules:
		first[id] = modules[id].poses.size()
	# Irregular step nosings sit over the existing continuous support grade.
	const COUNT := 14
	var depth := Field.NEST_RUN / COUNT
	const TOP_OFFSET := 0.016
	if playable:
		# Project low orbits onto the line joining the stair nosings. Using
		# individual risers as walls would retract the eye on every step.
		var lip := Vector3.UP * (Field.NEST_RISE / COUNT + TOP_OFFSET)
		var left := lip + Vector3.LEFT * 1.74
		var right := lip + Vector3.RIGHT * 1.74
		var climb := Vector3(0, Field.NEST_RISE, -Field.NEST_RUN)
		_flight_camera = frame * PackedVector3Array([
			left, right, left + climb, right, right + climb, left + climb,
		])
	# A low transverse arch overlaps the crest in the view from the vessel.
	var spring := Field.NEST_RISE * 0.34 + 1.45
	for i in range(-3, 4):
		var low := spring - 0.025 * i * i
		var arch := Vector3(i * 0.56, low, -Field.NEST_RUN * 0.34)
		_stone(arch + Vector3.UP * 0.18, Vector3(0.57, 0.36, 0.62), Basis.IDENTITY, true)
		_stone(arch + Vector3(0, 1.32, -0.18), Vector3(0.57, 1.94, 0.48), Basis.IDENTITY, true)
		# The transverse arch retains rubble and roots from the collapsed roof.
		_piece("crag%d" % ((i + 3) % 4), arch + Vector3(0, 0.69, 0.4),
				Vector3(0.93, 1.15, 0.78), Basis(Vector3.UP, i * 1.7))
		if abs(i) > 1:
			_piece("roots%d" % (absi(i) % 3), arch + Vector3(0, 0.54, 0.78),
					Vector3.ONE * 0.75, Basis(Vector3.UP, i))
		_piece("ivy%d" % (absi(i) % 3), arch + Vector3(0, 0.45, 0.36),
				Vector3.ONE * (0.55 + 0.17 * absf(i)))
	for i in COUNT:
		var run := (i + 0.5) * depth
		var top := Field.NEST_RISE * (run + 0.5 * depth) / Field.NEST_RUN + TOP_OFFSET
		if i > 6:
			for side: int in [-1, 1]:
				var turn := Basis(Vector3.UP, _random.randf_range(-1, 1))
				_piece(_variant("crag", 4), Vector3(side * 2.26, top + 1, -run), Vector3(1.61, 3.5, 1.89), turn)
				_piece(_variant("ivy", 3), Vector3(side * 1.42, top + 2.23, -run), Vector3.ONE, turn)
			if i in [8, 12]:
				for j in range(-2, 3):
					_piece(_variant("crag", 4), Vector3(j * 0.78, maxf(4.48, top + 2.32), -run), Vector3(1.54, 1.15, 1.31),
							Basis(Vector3.UP, i+j), true)
		var broken := i in [2, 3, 4, 7, 8]
		var edge := _random.randf_range(0.48, 1.06) if broken else 1.74
		var joint := _random.randf_range(-0.68, 0.12)
		for span: Vector2 in [Vector2(-1.74, joint), Vector2(joint, edge)]:
			var pos := Vector3((span.x + span.y) / 2, top - 0.13, -run)
			_piece(_variant("step", 4), pos, Vector3((span.y - span.x) / 1.64, 1, depth / 0.6),
					Basis.IDENTITY, false, _patina())
		if broken:
			_piece("step3", Vector3(edge + 0.26, top, -run), Vector3(0.52, 0.83, 0.83),
					Basis.from_euler(Vector3(0.24, 0.25, -0.34)))
		for j in 6:
			var side := -1 if j < 2 else 1
			var x := _random.randf_range(1.38, 1.91) * side
			var at := Vector3(x, top, -run + _random.randf_range(-0.26, 0.26))
			if j % 3 == 0:
				_piece(_variant("fern", 3), at, Vector3.ONE * _random.randf_range(0.48, 1.15))
			else:
				_debris(at, _random.randf_range(0.25, 1.24))

	if buried:
		# Carry the broken vault beyond the crest. Its underside masks the
		# solar disc during the climb, then frames the skyline on the way out.
		for i in range(-3, 4):
			var x := i * 0.65
			var crown := Field.NEST_RISE + 1.42 - 0.045 * x * x
			var at := Vector3(x, crown, -Field.NEST_RUN - 1.38)
			_piece("stone%d" % ((i + 4) % 5), at, Vector3(0.83, 1.96, 4.58), Basis.IDENTITY, true)
			_piece("crag%d" % ((i + 3) % 4), at + Vector3(0, 0.43, 0.21),
					Vector3(1.5, 1.08, 1.8), Basis(Vector3.UP, i * 1.7))
			if absi(i) >= 2:
				_piece("ivy%d" % (absi(i) % 3), at + Vector3(0, 0.14, -0.92))

	# Use the actual chipped nosings and arch, never their collision ramp.
	# The walking passage underneath the transverse arch must stay open.
	if playable:
		for id: String in modules:
			if not (id.begins_with("step") or id.begins_with("stone") or id.begins_with("crag")):
				continue
			var group: Dictionary = modules[id]
			var mesh_faces: PackedVector3Array = group.mesh.get_faces()
			for i in range(first.get(id, 0), group.poses.size()):
				var faces: PackedVector3Array = group.poses[i] * mesh_faces
				_flight_faces.append_array(faces)
				if id.begins_with("crag"):
					_flight_camera.append_array(faces)


func _sluice() -> void:
	frame = _room * Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(SLUICE_WALL, 0, DRAIN_Z))
	for side: int in [-1, 1]:
		_bond(side * 5.6, 0, 8.6, -0.8, 5.8, 1.32)
		_piece("backing", Vector3(side * 2.7, 2, -2), Vector3(1.1, 6, 4), Basis.IDENTITY, true)
	_bond(0, 0, 2.6, 3, 1.6, 1.3)
	# Splay the grille within the existing jambs, clear of the passage around the pier.
	var turn := Basis(Vector3.UP, GATE_ANGLE - PI / 2)
	frame = _room * Transform3D(turn, Vector3(GATE_X, 0, DRAIN_Z) - turn.z * 0.48)
	for side: int in [-1, 1]:
		for i in 3:
			_piece(_variant("ivy", 3), Vector3(side * (1.27 + i * 0.14), 3.28, 0.74),
					Vector3.ONE * _random.randf_range(0.57, 1.12))
		_stone(Vector3(side * 1.19, -0.35, 0), Vector3(0.22, 1.16, 1.4), Basis.IDENTITY, true)
		_piece("bar", Vector3(side * 1.26, 1.69, 0.5), Vector3(2.22, 1.174, 1.82), Basis.IDENTITY, true)
	for i in range(-4, 5):
		_piece("bar", Vector3(i * 0.26, 1.73, 0.48), Vector3.ONE, Basis.IDENTITY, true)
	for y in [0.30, 1.53, 2.96]:
		_piece("strap", Vector3(0, y, 0.56), Vector3.ONE, Basis.IDENTITY, true)
		_piece("hinge", Vector3(-1.24, y, 0.68))
	var bolt := Vector3(0.86, 1.62, 0.72)
	_piece("bolt", bolt)
	_piece("padlock", bolt + Vector3(0, -0.08, 0.076), Vector3.ONE, Basis(Vector3.BACK, -0.08))
	frame = _room


func _workbench() -> void:
	frame = _room.translated_local(BENCH)
	_piece("backing", Vector3(0, -0.34, 0), Vector3(3.48, 0.68, 1.29), Basis.IDENTITY, true)
	for side: int in [-1, 1]:
		var cross := Basis(Vector3.UP, side * PI / 2)
		_piece("trestle", Vector3(side * 1.27, 0, 0), Vector3.ONE, cross, true)
		_piece("oak_plank", Vector3(0, 0.765, side * 0.255), Vector3(0.93, 1.9, 0.29), Basis.IDENTITY, true)
	for j in 4:
		_piece("oak_plank", Vector3(0, 0.956, (j - 1.5) * 0.232), Vector3.ONE, Basis.IDENTITY, true)
	_piece("box", Vector3(-0.37, 0, 0.035), Vector3.ONE, Basis.IDENTITY, true)
	_piece("crest", Vector3(0, 2.46, -0.61), Vector3.ONE * 0.92)
	var top := Vector3.UP
	_piece("balance", top + Vector3(0.12, 0, -0.012))
	_piece("mortar", top + Vector3(0.79, 0, 0.08))
	_piece("clamp", top + Vector3(1.24, 0, -0.08))
	_piece("cloth", top + Vector3(-0.59, 0, 0.116))
	for i in 3:
		_piece("folio", top + Vector3(-1.28, i * 0.104, 0.21), Vector3.ONE,
				Basis(Vector3.UP, _random.randf_range(-0.21, 0.21)))
	var vessels := ["jar", "phial", "flask", "phial"]
	for i in vessels.size():
		var variant: String = vessels[i]
		var at := top + Vector3(-1.41 + 0.295 * i, 0, -0.224)
		var scale_by := Vector3(1, _random.randf_range(0.94, 1.46), 1)
		_piece(variant, at, scale_by)
		_piece(variant + "_stopper", at, scale_by)
	frame = _room


## Closed structural boxes share their edges. Inset wall panels left slits
## between vault courses and omitted the horizontal courses altogether.
func _occlusion_faces() -> PackedVector3Array:
	var faces := _flight_faces.duplicate()
	for group: Dictionary in [_groups[MASONRY + "_box"], modules.backing]:
		var box: PackedVector3Array = group.mesh.get_faces()
		for pose: Transform3D in group.poses:
			faces.append_array(pose * box)
	return faces


func finish(host: Node3D, library: RefCounted) -> void:
	super(host, library)
	if _surface:
		var slope := MeshInstance3D.new()
		slope.name = "Overburden"
		slope.mesh = _surface
		slope.material_override = library.get_material("valley_ground")
		slope.layers |= preload("res://scripts/environment/island_props.gd").SHORE_MASK
		host.add_child(slope)
		if playable:
			_attach_chunks(host, [_surface.get_faces()], PhysicsLayers.SOLID_WORLD)
			# Only the buried variant has continuous overburden. Stay behind
			# the cross drain, clear of both side openings and below the vault.
			var shelter := Node3D.new()
			shelter.name = "VaultSunShelter"
			shelter.transform = _room
			var rear := 11.7
			var half_span := minf(-Field.INLET_X, Field.OUTLET_X)
			# The follow camera settles below the opening shot after respawn.
			# Keep the same ceiling and wall margins down to the walkable floor.
			shelter.set_meta(&"bounds", AABB(Vector3(-half_span, FLOOR, Field.CROSSING_Z),
					Vector3(2.0 * half_span, 2.4 - FLOOR, rear - Field.CROSSING_Z)))
			shelter.add_to_group(&"sun_shelters")
			host.add_child(shelter)
	if playable:
		# The walking ramp runs below the chipped treads and side rubble.
		# Only the camera needs their visible silhouettes.
		_attach_chunks(host, [_flight_camera], PhysicsLayers.CAMERA_BLOCKER)
		# Conservative extents include the broken arch and the barred openings.
		var room_view := preload("res://scripts/render/room_openings.gd").new()
		# The wide vaulted chamber showed no net color-list gain at 4K.
		# Continue using these openings for shadow and probe decisions.
		room_view.cull_exterior = false
		room_view.passages.append(AABB(Vector3(-PORTAL - 0.5, -0.5, -0.5),
				Vector3(2 * PORTAL + 1.0, SPRING + PORTAL + 1.0, 1.1)))
		room_view.passages.append(AABB(Vector3(-6.5, -0.5, Field.INLET_Z - INLET_RADIUS),
				Vector3(1.5, 1.6, 2.0 * INLET_RADIUS)))
		room_view.passages.append(AABB(Vector3(GATE_X - 1.0, -0.5, DRAIN_Z - 1.5), Vector3(2, 4, 3)))
		room_view.attach(host, _room, AABB(Vector3(-HALF_WIDTH, -0.5, 0), Vector3(HALF_WIDTH * 2, 4.55, 12)))
		var proxy := preload("res://scripts/pcg/world_occlusion.gd").new()
		proxy.faces = _occlusion_faces()
		proxy.attach(host, "LaboratoryOcclusion")
	if not surface_maps:
		surface_maps = LabStone.new()
		surface_maps.prepare()
	surface_maps.attach(host, Vector2(Field.NEST_RUN, Field.NEST_RISE),
			(host.global_transform * _room).affine_inverse())
	var stone := surface_maps.stone
	var plaster := surface_maps.plaster
	var glass := House.glazing()
	glass.albedo_color = Color(0.75, 0.83, 0.82, 0.26)
	glass.vertex_color_use_as_albedo = true
	glass.roughness = 0.075
	glass.metallic_specular = 0.86
	var bell := ShaderMaterial.new()
	bell.shader = preload("res://assets/shaders/environment/culture_glass.gdshader")
	for id: String in modules:
		var part: Dictionary = modules[id]
		var finish_mat: Material = glass if id in GLASS else stone
		if id in ["culture_bell", "rolled_lip"]:
			finish_mat = bell
		if id == "render":
			finish_mat = plaster
		var node := Batch.build(part.mesh, finish_mat, part.poses, part.tints)
		node.name = "Lab_" + id
		node.visibility_range_end = 46.0
		node.visibility_range_end_margin = 5.0
		# The uninterrupted mortar spans already cast the floor shadow.
		if id in GLASS or id.begins_with("floor"):
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		host.add_child(node)
	_bounce(host, Vector3(0.38, 2.64, -Field.NEST_RUN * 0.45), 5.5, 8.0)
	_bounce(host, Vector3(0.1, Field.NEST_RISE + 1.12, -Field.NEST_RUN * 0.78), 5.1, 7.0)
	_bounce(host, BENCH + Vector3(1.45, 2.47, 1.23), 2.42, 5.6)
	_bounce(host, Vector3(3.4, 2.68, 2.8), 1.15, 5.0)


func _bounce(host: Node3D, point: Vector3, energy: float, reach: float) -> void:
	var light := OmniLight3D.new()
	light.position = _room * point
	light.light_color = EMBER
	light.light_energy = energy
	if energy > 2.0:
		# Playable views allocate shadows through the shared viewport budget.
		light.shadow_enabled = not playable
		if playable:
			light.add_to_group(&"room_shadow_candidates")
			light.set_meta(&"pending_depth_cache", true)
		else:
			light.shadow_caster_mask = (1 << 20) - 1
	# Use filtered point shadows for the bounce lights inside the vault.
	light.light_size = 0.0
	light.omni_range = reach
	light.distance_fade_enabled = true
	light.distance_fade_begin = 20.0
	host.add_child(light)
