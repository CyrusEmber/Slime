extends RefCounted

## Metres in the post's local frame. Three indexed surfaces for the whole post.
## The solid timber also supplies the walking collision, down to the carved tips.
const Palette := preload("res://scripts/gen/kingdom_parts.gd")
const LocalizedText := preload("res://scripts/ui/localized_text.gd")
const TITLES := {
	"kingdom": "王城", "mill": "Mill", "timber": "Sawmill", "pottery": "Kilns",
	"mine": "Mine", "harbour": "Harbour", "ruins": "Old Lock", "spring": "Spring",
	"chapel": "礼拜堂", "cathedral": "大教堂", "gate": "城门", "bridge": "南桥",
}
const BADGES := {
	"kingdom": Palette.WINE, "mill": Palette.GOLD, "timber": Palette.PINE, "pottery": Palette.WINE,
	"mine": Palette.LEAD, "harbour": Palette.COOL, "ruins": Palette.MOSS, "spring": Palette.WATER,
	"chapel": Palette.PINE, "cathedral": Palette.COOL, "gate": Palette.WINE, "bridge": Palette.COOL,
}
const BRASS := Palette.GOLD
const COPPER := Palette.BRONZE
const IRON := Palette.IRON
const OAK := Palette.EDGE
const PITCH := 0.59
const LINK := 0.435
## A roadside board straddles the shaft. Its recessed faces must clear the
## 0.13 m shaft radius on both sides, including the mounting hardware.
const CHEEK := 0.08
## The weather shader projects grain down the longest stock dimension.
## Store blades in units of their reserved span and restore it at instancing.
const STOCK := Vector3(2.4, 1, 1)

var wood := SurfaceTool.new()
var metal := SurfaceTool.new()
var glass := SurfaceTool.new()
var labels: Array[Dictionary] = []
var light: Vector3
var _rng := RandomNumberGenerator.new()
var _pose := Transform3D.IDENTITY


func build(rows: Array, seed_value: int) -> void:
	var top := 0.69
	for row in rows:
		top += PITCH + LINK * (row.names.size() - 1)
	_begin(top, seed_value)
	for row in rows:
		_blade(row.names, row.arrow, top - 0.28, BADGES[row.names[0]])
		top -= PITCH + LINK * (row.names.size() - 1)


func build_milepost(post: Dictionary, seed_value: int) -> void:
	_begin(2.38, seed_value)
	_distance_arm(post.from, post.back_m, BADGES[post.from], -1, 2.03 - PITCH)
	_distance_arm(post.to, post.ahead_m, BADGES[post.to], 1, 2.03)


static func attach_labels(host: Node3D, records: Array[Dictionary]) -> void:
	for record in records:
		var label := Label3D.new()
		label.transform = record.pose
		var title := StringName(TITLES[record.kind])
		if record.has("metres"):
			LocalizedText.bind_text(label, "%s  %d m", [title, record.metres])
			label.font_size = 48
			label.pixel_size = 0.0038
		else:
			LocalizedText.bind_text(label, title)
			label.font_size = 64
			label.pixel_size = 0.0036
		label.modulate = Palette.PARCHMENT.lightened(0.35)
		label.outline_modulate = Palette.BEAM
		label.outline_size = 4
		label.double_sided = false
		label.visibility_range_end = 18.0
		host.add_child(label)


func _begin(top: float, seed_value: int) -> void:
	_rng.seed = seed_value
	for surface: SurfaceTool in [wood, metal, glass]:
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_standard(top)
	_lantern(top)


## Work counterclockwise in section space. Godot uses clockwise front faces.
func _triangle(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, tint: Color) -> void:
	var scale := STOCK if surface == wood else Vector3.ONE
	var normal := _pose.basis * (b - a).cross(c - a)
	surface.set_normal((normal * scale).normalized())
	surface.set_color(tint.srgb_to_linear())
	for p: Vector3 in [a, c, b]:
		surface.set_uv(Vector2(p.x, p.y + p.z))
		surface.add_vertex((_pose * p) / scale)


func _join(surface: SurfaceTool, a: PackedVector3Array, b: PackedVector3Array, tint: Color) -> void:
	for i in a.size():
		var j := (i + 1) % a.size()
		_triangle(surface, a[i], a[j], b[j], tint)
		_triangle(surface, a[i], b[j], b[i], tint)


## Ring stations are (height, radius), from foot to crown. The same lathe
## cuts the flared socket, the lantern roof and the button-headed fasteners.
func _turn(surface: SurfaceTool, origin: Vector3, profile: Array, colors: Array,
		sides := 10, axis := Basis.IDENTITY) -> void:
	var last := PackedVector3Array()
	for j in profile.size():
		var station: Vector2 = profile[j]
		var ring := PackedVector3Array()
		var center := origin + axis.y * station.x
		for i in sides:
			var phase := (i + 0.5) * TAU / sides
			ring.append(center + (axis.x * cos(phase) - axis.z * sin(phase)) * station.y)
		if j > 0:
			_join(surface, last, ring, colors[(j - 1) % colors.size()])
		if j == 0 or j == profile.size() - 1:
			for i in sides:
				if j == 0:
					_triangle(surface, center, ring[i], ring[i - 1], colors[0])
				else:
					_triangle(surface, center, ring[i - 1], ring[i], colors[-1])
		last = ring


## Inset the actual corners along their bisectors. Scaling the bounding box
## would make the end grain five times wider than the long bevel.
func _rim(profile: PackedVector2Array, depth: float, inset: float) -> PackedVector3Array:
	var ring := PackedVector3Array()
	for i in profile.size():
		var p := profile[i]
		var a := profile[i - 1].direction_to(p)
		var b := p.direction_to(profile[(i + 1) % profile.size()])
		var v := p - (a + b).orthogonal() * (inset / (1.0 + a.dot(b)))
		ring.append(Vector3(v.x, v.y, depth))
	return ring


func _lid(surface: SurfaceTool, ring: PackedVector3Array, tint: Color, back := false) -> void:
	var profile := PackedVector2Array()
	for p in ring:
		profile.append(Vector2(p.x, p.y))
	var indices := Geometry2D.triangulate_polygon(profile)
	assert(indices.size() == (profile.size() - 2) * 3, "Invalid sign outline")
	if back:
		indices.reverse()
	for i in range(0, indices.size(), 3):
		_triangle(surface, ring[indices[i]], ring[indices[i + 1]], ring[indices[i + 2]], tint)


func _carve(outline: PackedVector2Array, stain: Color, pendant: bool, two_sided := false) -> void:
	if Geometry2D.is_polygon_clockwise(outline):
		outline.reverse()
	var offset := CHEEK if two_sided else 0.0
	var back := _rim(outline, -0.05 - offset, 0)
	var front := _rim(outline, 0.05 + offset, 0)
	_join(wood, back, front, Palette.BEAM)
	if two_sided:
		_bevel(outline, back, stain, false, -1, offset)
	else:
		var flat := _rim(outline, -0.072, 0.021)
		_lid(wood, flat, OAK, true)
		_join(wood, flat, back, OAK)
	_bevel(outline, front, stain, pendant, 1, offset)


func _bevel(outline: PackedVector2Array, last: PackedVector3Array, stain: Color,
		pendant: bool, face: int, offset: float) -> void:
	# Raised lip, brass fillet and recessed face.
	var shades := [COPPER, BRASS.lightened(0.25), OAK, Palette.BEAM]
	var sections := [Vector2(0.073, 0.019),
			Vector2(0.077, 0.029), Vector2(0.077, 0.036), Vector2(0.064, 0.048)]
	for i in sections.size():
		var ring := _rim(outline, face * (offset + sections[i].x), sections[i].y * (0.75 if pendant else 1.0))
		if face > 0:
			_join(wood, last, ring, shades[i])
		else:
			_join(wood, ring, last, shades[i])
		last = ring
	_lid(wood, last, stain, face < 0)


func _stud(x: float, y: float, radius: float) -> void:
	_turn(metal, Vector3(x, y, 0.061), [Vector2(0, radius), Vector2(0.012, radius),
			Vector2(0.024, radius * 0.66), Vector2(0.029, radius * 0.32)],
			[IRON, COPPER, BRASS.lightened(0.48)], 8, Basis(Vector3.RIGHT, PI / 2))


func _cut_arm(side: int, tail: float, extension := 0.0, two_sided := false) -> Color:
	var bow := _rng.randf_range(-0.008, 0.008)
	var outline := PackedVector2Array([
		Vector2(-tail, -0.115), Vector2(-tail + 0.075, -0.202), Vector2(-tail + 0.18, -0.23),
		Vector2(0.03, -0.214 + bow), Vector2(0.52, -0.225), Vector2(0.75, -0.265),
		Vector2(0.90, -0.205), Vector2(1.19, 0.005),
		Vector2(1.08, 0.096), Vector2(0.86, 0.239), Vector2(0.74, 0.267),
		Vector2(0.5, 0.221), Vector2(-0.05, 0.218 + bow), Vector2(-tail + 0.165, 0.235),
		Vector2(-tail + 0.06, 0.196), Vector2(-tail, 0.12), Vector2(-tail + 0.033, 0)])
	for i in outline.size():
		if outline[i].x >= 0.5:
			outline[i].x += extension
		outline[i].x *= side
	var stain := Palette.OAK.lerp(OAK, _rng.randf_range(0.1, 0.32))
	_carve(outline, stain, false, two_sided)
	return stain


func _distance_arm(kind: String, metres: int, badge: Color, side: int, y: float) -> void:
	# Leave room for a three-digit distance while staying inside the 1.42 m
	# verge reservation. Cut one solid and read the same tip from both sides.
	const TAIL := 0.99
	const EXTRA := 0.17
	_pose = Transform3D(Basis.IDENTITY, Vector3.UP * y)
	_cut_arm(side, TAIL, EXTRA, true)
	for face: int in [-1, 1]:
		var turn := Basis(Vector3.UP, PI) if face < 0 else Basis.IDENTITY
		_pose = Transform3D(turn, Vector3(0, y, face * CHEEK))
		var reading := side * face
		_stud(reading * (0.125 - TAIL), 0, 0.054)
		_compass(reading * (0.78 + EXTRA), Vector2.RIGHT * reading, badge)
		var center := reading * (0.75 + EXTRA - TAIL) * 0.5
		labels.append({"pose": _pose.translated_local(Vector3(center, 0, 0.073)),
				"kind": kind, "metres": metres})


func _blade(names: Array, direction: Vector2, y: float, badge: Color) -> void:
	var side := -1 if direction.x < 0 else 1
	var tilt := side * direction.y * 0.082
	_pose = Transform3D(Basis(Vector3.BACK, tilt), Vector3(0, y, 0.19))
	var tail := 0.82 if names[0] in ["cathedral", "harbour", "ruins", "timber"] else 0.64
	var stain := _cut_arm(side, tail)
	# Forged collar behind each blade, with its pin through the post.
	_turn(metal, Vector3(0, 0, -0.19), [Vector2(-0.055, 0.134), Vector2(-0.037, 0.149),
			Vector2(0.037, 0.149), Vector2(0.055, 0.134)], [COPPER, IRON, BRASS], 8)
	_turn(metal, Vector3(0, 0, -0.32), [Vector2(0, 0.05), Vector2(0.022, 0.05),
			Vector2(0.038, 0.025)], [COPPER, BRASS], 6, Basis(Vector3.RIGHT, -PI / 2))
	_stud(side * (0.125 - tail), 0, 0.054)
	_compass(side * 0.78, direction.rotated(-tilt), badge)
	labels.append({"pose": _pose.translated_local(Vector3(side * (0.75 - tail) * 0.5, 0, 0.073)),
			"kind": names[0]})
	# Measured from the centre of the tenon so the pendant and its two
	# through-rings follow the same inclination as the parent arm.
	_pose = _pose.translated_local(Vector3(side * 0.066, 0, 0))
	for i in range(1, names.size()):
		_pose = _pose.translated_local(Vector3.DOWN * LINK)
		_pendant(names[i], stain, side if i == 1 else 0)


func _compass(x: float, direction: Vector2, badge: Color) -> void:
	_turn(metal, Vector3(x, 0, 0.063), [Vector2(0, 0.19), Vector2(0.023, 0.18),
			Vector2(0.03, 0.162), Vector2(0.025, 0.15)],
			[COPPER, BRASS, badge.darkened(0.47)], 16, Basis(Vector3.RIGHT, PI / 2))
	var base := _pose
	_pose *= Transform3D(Basis(Vector3.BACK, direction.angle()), Vector3(x, 0, 0.091))
	var arrow := PackedVector2Array([Vector2(-0.119, -0.021), Vector2(0, -0.03),
			Vector2(-0.017, -0.087), Vector2(0.139, 0), Vector2(-0.017, 0.087),
			Vector2(0, 0.03), Vector2(-0.119, 0.021)])
	var top := _rim(arrow, 0.024, 0)
	var bottom := _rim(arrow, 0, 0)
	_lid(metal, bottom, BRASS, true)
	_join(metal, bottom, top, BRASS)
	_lid(metal, top, Palette.PARCHMENT.lightened(0.85))
	_pose = base


## Sweep a round bar along a planar centreline. Shared rings keep a bent
## bracket continuous through the curl, including its silhouette from behind.
func _bar(path: PackedVector2Array, z: float, radius: float, color: Color) -> void:
	var last := PackedVector3Array()
	for i in path.size():
		var normal := path[maxi(0, i - 1)].direction_to(path[mini(i + 1, path.size() - 1)]).orthogonal()
		var offset := Vector3(-normal.x, -normal.y, 0)
		var ring := PackedVector3Array()
		for k in 6:
			var t := k * TAU / 6
			ring.append(Vector3(path[i].x, path[i].y, z) + (offset * cos(t) + Vector3.BACK * sin(t)) * radius)
		if i > 0:
			_join(metal, last, ring, color)
		if i == 0 or i == path.size() - 1:
			for k in 6:
				var center := Vector3(path[i].x, path[i].y, z)
				if i == 0:
					_triangle(metal, center, ring[k], ring[k - 1], color)
				else:
					_triangle(metal, center, ring[k - 1], ring[k], color)
		last = ring


func _pendant(kind: String, stain: Color, side: int) -> void:
	_carve(PackedVector2Array([Vector2(-0.77, 0), Vector2(-0.685, -0.14), Vector2(-0.54, -0.165),
			Vector2(0, -0.183), Vector2(0.54, -0.165), Vector2(0.685, -0.14), Vector2(0.77, 0),
			Vector2(0.672, 0.145), Vector2(0, 0.17), Vector2(-0.672, 0.145)]), stain, true)
	for x: float in [-0.60, 0.60]:
		var upper := x * 0.82 - side * 0.066
		_stud(x, 0.076, 0.038)
		_stud(upper, LINK - 0.113, 0.038)
		_bar(PackedVector2Array([Vector2(x, 0.076), Vector2(upper, LINK - 0.113)]), 0.094, 0.018, BRASS)
	labels.append({"pose": _pose.translated_local(Vector3.BACK * 0.073), "kind": kind})


func _standard(h: float) -> void:
	_turn(wood, Vector3.ZERO, [Vector2(-0.12, 0.272), Vector2(0.07, 0.268),
			Vector2(0.106, 0.24), Vector2(0.255, 0.204), Vector2(0.29, 0.182),
			Vector2(0.31, 0.137), Vector2(0.49, 0.115), Vector2(0.65, 0.13),
			Vector2(h - 0.11, 0.13), Vector2(h, 0.165)],
			[Palette.STONE, Palette.ASH, Palette.COBBLE, Palette.LIME, IRON, OAK, COPPER, OAK, COPPER], 8)
	for y: float in [0.3, 0.61, h - 0.06]:
		_turn(metal, Vector3.UP * y, [Vector2(-0.032, 0.161), Vector2(-0.018, 0.176),
				Vector2(0.026, 0.176), Vector2(0.04, 0.16)], [COPPER, IRON, BRASS], 8)
	# A pair of cast leaves hold the staff in its stone shoe.
	for i in 8:
		_pose = Transform3D(Basis(Vector3.UP, i * TAU / 8), Vector3(0, 0.32, 0))
		var tip := Vector3(0, 0.224 if i % 2 == 0 else 0.138, 0.118)
		var root := Vector3(0, 0, 0.153)
		var ridge := Vector3(0, 0.09, 0.168)
		var rear := Vector3(0, 0.09, 0.107)
		for side: int in [-1, 1]:
			var edge := Vector3(side * 0.045, 0.069, 0.13)
			var a := root if side == 1 else tip
			var b := tip if side == 1 else root
			_triangle(metal, a, edge, ridge, COPPER)
			_triangle(metal, ridge, edge, b, BRASS)
			_triangle(metal, a, rear, edge, IRON)
			_triangle(metal, rear, b, edge, IRON)
	_pose = Transform3D.IDENTITY


func _lantern(h: float) -> void:
	_pose.origin = Vector3.UP * h
	_turn(metal, Vector3.ZERO, [Vector2(-0.025, 0.16), Vector2(0.044, 0.226),
			Vector2(0.083, 0.23), Vector2(0.119, 0.173)], [IRON, BRASS, COPPER], 8)
	light = Vector3.UP * (h + 0.253)
	_turn(glass, Vector3.ZERO, [Vector2(0.101, 0.157), Vector2(0.28, 0.194),
			Vector2(0.405, 0.175)], [Color.WHITE], 8)
	for i in 8:
		_pose.basis = Basis(Vector3.UP, (i + 0.5) * TAU / 8)
		_bar(PackedVector2Array([Vector2(0.16, 0.102), Vector2(0.197, 0.28),
				Vector2(0.177, 0.413)]), 0, 0.016, IRON)
	_pose.basis = Basis.IDENTITY
	_turn(metal, Vector3.ZERO, [Vector2(0.39, 0.186), Vector2(0.427, 0.288),
			Vector2(0.449, 0.294), Vector2(0.49, 0.19), Vector2(0.572, 0.098),
			Vector2(0.631, 0.069), Vector2(0.65, 0.088), Vector2(0.671, 0.068),
			Vector2(0.768, 0.009)], [IRON, BRASS, Palette.SLATE, Palette.COOL, Palette.SLATE,
			COPPER, BRASS, BRASS], 8)
	for side: int in [-1, 1]:
		var scroll := PackedVector2Array()
		for i in 29:
			var t := i / 28.0
			var r := lerpf(0.227, 0.024, t)
			var angle := lerpf(-2.86, 3.56, t)
			scroll.append(Vector2(side * (0.333 + r * cos(angle)), 0.193 + r * sin(angle)))
		_bar(scroll, 0, 0.022, COPPER)
		var end := scroll[-1]
		_turn(metal, Vector3(end.x, end.y, 0), [Vector2(-0.038, 0.012), Vector2(0, 0.04),
				Vector2(0.038, 0.012)], [COPPER, BRASS], 8)
	_pose = Transform3D.IDENTITY
