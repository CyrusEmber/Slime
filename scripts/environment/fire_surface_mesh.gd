extends ArrayMesh

## One local surface per tuft or palm variant. UV2 stores reach and ignition zone.
var copies := 0
var joint_height: float
var strips := 0
var _surface := SurfaceTool.new()
var _count := 0


func _init() -> void:
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)


func finish() -> void:
	_surface.commit(self)
	_surface = null


func add_strip(joint: Vector3, sites: Array) -> void:
	# Fold each ribbon over the vein. Two sloping faces remain visible when
	# the camera looks down the length of a leaf. UV.x traverses the fold.
	const STEPS := 8
	strips += 1
	var zone: int = sites[0].zone
	var taper := 0.065 if zone == 0 else 0.16
	var side := Vector3.UP.cross(sites.back().point - joint).normalized()
	if side.is_zero_approx():
		side = Vector3.RIGHT
	for i in range(-1, sites.size()):
		var foot: Vector3 = joint if i < 0 else sites[i].point
		var reach: float = 0.0 if i < 0 else sites[i].reach
		var width := smoothstep(0.0, taper, sites.back().reach - reach)
		if zone == 0:
			# A blade has an exposed base, unlike fronds joined at the crown.
			width *= smoothstep(0.0, 0.085, reach)
		for j in STEPS + 1:
			_point(foot, side, Vector2(2.0 * j / STEPS - 1.0, width),
					Vector2(reach, zone), STEPS + 1 if i >= 0 and j > 0 else 0)


func add_stem(joint: Vector3, lower: Vector3, radius: float) -> void:
	const SIDES := 16
	const RINGS := 32
	joint_height = joint.y
	# Recover the generator's quadratic centre line from its first third.
	var bow := (lower - joint / 3.0) * 1.125
	for row in RINGS + 1:
		var t := float(row) / RINGS
		var axis := t * joint + bow * (4.0 * t * (1.0 - t))
		var zone := 1 + mini(2, int(t * 3.0))
		for j in SIDES + 1:
			var radial := Vector3.RIGHT.rotated(Vector3.UP, TAU * j / SIDES)
			_point(axis + radial * radius, radial, Vector2(t, radius),
					Vector2(-1.0, zone), SIDES + 1 if row > 0 and j > 0 else 0)


func _point(foot: Vector3, direction: Vector3, uv: Vector2, section: Vector2, stride: int) -> void:
	_surface.set_normal(direction)
	_surface.set_uv(uv)
	_surface.set_uv2(section)
	_surface.add_vertex(foot)
	if stride:
		for offset in [stride + 1, stride, 0, stride + 1, 0, 1]:
			_surface.add_index(_count - offset)
	_count += 1
