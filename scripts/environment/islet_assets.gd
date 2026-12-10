extends RefCounted

# Emit the folded halves separately so light catches the midrib.
static func _face(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color) -> void:
	var normal := (c - a).cross(b - a).normalized()
	st.set_normal(normal)
	st.set_color(ca)
	st.add_vertex(a)
	st.set_color(cb)
	st.add_vertex(b)
	st.set_color(cc)
	st.add_vertex(c)

static func _leaf(st: SurfaceTool, spine: PackedVector3Array, side: Vector3, widths: PackedFloat32Array,
		base: Color, tip: Color) -> void:
	for i in range(spine.size() - 1):
		var w := widths[i]
		var next_w := widths[i + 1]
		var p := spine[i]
		var q := spine[i + 1]
		var middle := p + Vector3.UP * w * 0.27
		var next_middle := q + Vector3.UP * next_w * 0.27
		var c0 := base.lerp(tip, float(i) / (spine.size() - 1))
		var c1 := base.lerp(tip, float(i + 1) / (spine.size() - 1))
		_face(st, p - side*w, middle, next_middle, c0, c0, c1)
		_face(st, middle, p + side*w, next_middle, c0, c0, c1)
		if next_w > 0:
			_face(st, p - side*w, next_middle, q - side*next_w, c0, c1, c1)
			_face(st, p + side*w, q + side*next_w, next_middle, c0, c1, c1)

static func grass_tuft(blades := 12, seed_value := 9182) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for blade in blades:
		var angle := (blade + rng.randf_range(-0.4, 0.4)) * TAU / blades
		var axis := Vector3(cos(angle), 0, sin(angle))
		var side := Vector3(-axis.z, 0, axis.x)
		var foot := axis * rng.randf_range(0.005, 0.065)
		var h := rng.randf_range(0.16, 0.31)
		var lean := axis * rng.randf_range(0.05, 0.20) + Vector3(0.055, 0, -0.015)
		var w := rng.randf_range(0.010, 0.021)
		var spine := PackedVector3Array([foot, foot + Vector3.UP*h*0.54 + lean*0.17,
			foot + Vector3.UP*h*0.87 + lean*0.56, foot + Vector3.UP*h + lean])
		var tip := Color("688747").lerp(Color("a9a06a"), pow(rng.randf(), 6)).srgb_to_linear()
		_leaf(st, spine, side, PackedFloat32Array([w*0.65, w, w*0.52, 0]), Color("2b4526").srgb_to_linear(), tip)
	return st.commit()

static func dune_plumes(st: SurfaceTool, foot: Vector3, rng: RandomNumberGenerator) -> void:
	var green := Color("4f6b43").srgb_to_linear()
	var straw := Color("a9a47d").srgb_to_linear()
	var blush := Color("eaa9b8").lerp(Color("fbe3cd"), rng.randf()).srgb_to_linear()
	for sprig in rng.randi_range(2, 4):
		var dir := Vector3.RIGHT.rotated(Vector3.UP, rng.randf()*TAU)
		var side := Vector3(-dir.z, 0, dir.x)
		var end := foot + dir*rng.randf_range(0.06, 0.14) + Vector3.UP*rng.randf_range(0.25, 0.41)
		var stem := end - foot
		_leaf(st, PackedVector3Array([foot, foot + stem*0.57, end]), side,
			PackedFloat32Array([0.009, 0.006, 0]), green, straw)
		for spike in 7:
			var p := foot + stem * (0.68 + spike*0.045)
			var axis := dir.rotated(Vector3.UP, spike*2.4)
			var tip := p + Vector3.UP*0.043 + axis*0.023
			_leaf(st, PackedVector3Array([p, p.lerp(tip, 0.48), tip]), Vector3(-axis.z, 0, axis.x),
				PackedFloat32Array([0.004, 0.014, 0]), blush.darkened(0.16), blush)

static func add_eelgrass(st: SurfaceTool, foot: Vector3, max_height: float, rng: RandomNumberGenerator) -> void:
	var base := Color("4a5844").srgb_to_linear()
	var tip := Color("6e8e62").lerp(Color("a08558"), rng.randf() * 0.45).srgb_to_linear()
	for blade in rng.randi_range(3, 6):
		var direction := Vector3.RIGHT.rotated(Vector3.UP, rng.randf()*TAU)
		var flow := Vector3(-0.09, 0, 0.035) + direction * rng.randf_range(0.035, 0.13)
		var across := Vector3(-direction.z, 0, direction.x)
		var h := max_height * rng.randf_range(0.42, 1.0)
		var p := foot + direction * rng.randf_range(0.0, 0.035)
		var spine := PackedVector3Array([p, p + Vector3.UP*h*0.52 + flow*0.14,
			p + Vector3.UP*h*0.83 + flow*0.59, p + Vector3.UP*h + flow])
		var w := rng.randf_range(0.009, 0.021)
		_leaf(st, spine, across, PackedFloat32Array([w*0.55, w, w*0.74, 0]), base, tip)

# Low-tide strandline detail. Each rib runs from the hinge to a scalloped outer lip.
static func add_shell(st: SurfaceTool, foot: Vector3, size: float, yaw: float, rng: RandomNumberGenerator) -> void:
	var basis := Basis(Vector3.UP, yaw)
	var shell := Color("d6b4a1").lerp(Color("ede2c8"), rng.randf()).srgb_to_linear()
	var hinge := foot + Vector3.UP*size*0.08
	var prior_rim := hinge
	var prior_crown := hinge
	for i in 15:
		var angle := lerpf(-1.10, 1.10, i/14.0)
		var raised := i % 2 == 0
		var length := (0.8 + 0.2*cos(angle)) * (1.0 if raised else 0.93)
		var rim := foot + basis * (Vector3(sin(angle)*0.85, 0.07, cos(angle))*size*length)
		var crown := foot + basis * (Vector3(sin(angle)*0.56, 0.28 if raised else 0.20, cos(angle)*0.64)*size)
		if i > 0:
			_face(st, hinge, prior_crown, crown, shell, shell, shell)
			_face(st, prior_crown, prior_rim, rim, shell, shell, shell)
			_face(st, prior_crown, rim, crown, shell, shell, shell)
		prior_rim = rim
		prior_crown = crown

static func add_stack(st: SurfaceTool, foot: Vector3, radii: Vector2, height: float, rng: RandomNumberGenerator) -> void:
	var count := rng.randi_range(6, 9)
	var outline := PackedVector2Array()
	for i in count:
		var angle := (i + rng.randf_range(-0.17, 0.17))*TAU/count
		outline.append(Vector2.from_angle(angle)*radii*rng.randf_range(0.85, 1.15))
	var previous := PackedVector3Array()
	var dip := rng.randf_range(-0.18, 0.18)
	var lean := Vector2(rng.randf_range(-0.14, 0.14), rng.randf_range(-0.10, 0.10))
	var base := Color("625d60").lerp(Color("80716d"), rng.randf()).srgb_to_linear()
	var bands := [Vector2(-0.08, 1.03), Vector2(0.42, 1.0), Vector2(0.48, 0.91),
		Vector2(0.79, 0.88), Vector2(0.92, 0.82), Vector2(1.0, 0.63)]
	for band: Vector2 in bands:
		var ring := PackedVector3Array()
		for v in outline:
			var xz := v * band.y + lean*band.x
			ring.append(foot + Vector3(xz.x, height*band.x + v.x*dip, xz.y))
		if not previous.is_empty():
			var tone := base.darkened(0.23) if band.x == bands[2].x else base
			for i in count:
				var j := (i+1) % count
				_face(st, previous[i], previous[j], ring[j], tone, tone, tone)
				_face(st, previous[i], ring[j], ring[i], tone, tone, tone)
		previous = ring
	var crown := foot + Vector3(lean.x, height+0.018, lean.y)
	var cap := base.lerp(Color("ae997a").srgb_to_linear(), 0.55)
	for i in count:
		_face(st, previous[i], previous[(i+1)%count], crown, cap, cap, cap)

static func palm_frond(length: float, droop: float, rng: RandomNumberGenerator) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var dark := Color("294c37").srgb_to_linear()
	var pale := Color("63854e").srgb_to_linear()
	var spine := PackedVector3Array()
	var widths := PackedFloat32Array()
	for i in 21:
		var t := i / 20.0
		spine.append(Vector3(0, length * 0.24 * sin(PI*t) - droop * t*t, length*t))
		widths.append(0.032 * (1.0 - t))
	_leaf(st, spine, Vector3.RIGHT, widths, dark, pale)
	for i in range(1, 20):
		var t := i / 20.0
		var spread := length * (0.06 + 0.22 * pow(sin(PI*t), 0.7)) * (1.0 - 0.39*t)
		for sign_x: float in [-1.0, 1.0]:
			var stem := spine[i] + Vector3.FORWARD * rng.randf_range(-0.045, 0.045)
			var reach := spread * rng.randf_range(0.86, 1.12)
			var delta := Vector3(sign_x*reach, -reach*rng.randf_range(0.35, 0.68), reach*(0.35 + 0.38*t))
			var side := Vector3(-delta.z, 0, delta.x).normalized()
			var mid := stem + delta*0.40 + Vector3.UP*reach*0.09
			var shoulder := stem + delta*0.78 + Vector3.UP*reach*0.045
			var tone := pale.lerp(dark, rng.randf() * 0.55)
			_leaf(st, PackedVector3Array([stem, mid, shoulder, stem + delta]), side,
				PackedFloat32Array([0.023, 0.044, 0.021, 0]), dark, tone)
	return st.commit()

static func add_wall_stone(st: SurfaceTool, center: Vector3, yaw: float, size: Vector3,
		rng: RandomNumberGenerator) -> void:
	var footprint := [Vector2(-0.50,-0.29), Vector2(-0.34,-0.5), Vector2(0.35,-0.50), Vector2(0.50,-0.31),
		Vector2(0.50,0.33), Vector2(0.32,0.50), Vector2(-0.38,0.50), Vector2(-0.50,0.31)]
	var rings: Array[PackedVector3Array] = []
	var basis := Basis(Vector3.UP, yaw)
	var color := Color("827d70").lerp(Color("b8ab92"), rng.randf()).srgb_to_linear()
	for level in 3:
		var ring := PackedVector3Array()
		var inset: float = [0.88, 1.0, 0.84][level]
		for corner: Vector2 in footprint:
			var xz := corner * inset * rng.randf_range(0.94, 1.04)
			var y: float = [-0.5, 0.23, 0.5][level] + rng.randf_range(-0.06, 0.06)
			ring.append(center + basis * (Vector3(xz.x, y, xz.y) * size))
		rings.append(ring)
	for i in footprint.size():
		var j := (i + 1) % footprint.size()
		for level in 2:
			var low := rings[level]
			var high := rings[level+1]
			_face(st, low[i], low[j], high[j], color, color, color)
			_face(st, low[i], high[j], high[i], color, color, color)
		_face(st, rings[2][i], rings[2][j], center + Vector3.UP*size.y*0.52, color, color, color)
		_face(st, rings[0][j], rings[0][i], center - Vector3.UP*size.y*0.5, color, color, color)

# Low-poly cylindrical log. 0.7 m long, 0.09 m radius, 8 sides.
static func log_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SIDES := 8
	const LENGTH := 0.7
	const RADIUS := 0.09
	var wood := Color("6b4f36").srgb_to_linear()
	var end_col := Color("5c4229").srgb_to_linear()
	var half := LENGTH * 0.5
	for i in SIDES:
		var a0 := TAU * i / SIDES
		var a1 := TAU * (i + 1) / SIDES
		var p0 := Vector3(cos(a0) * RADIUS, sin(a0) * RADIUS, -half)
		var p1 := Vector3(cos(a1) * RADIUS, sin(a1) * RADIUS, -half)
		var p2 := Vector3(cos(a1) * RADIUS, sin(a1) * RADIUS,  half)
		var p3 := Vector3(cos(a0) * RADIUS, sin(a0) * RADIUS,  half)
		var n0 := Vector3(cos(a0), sin(a0), 0.0)
		var n1 := Vector3(cos(a1), sin(a1), 0.0)
		st.set_normal(n0); st.set_color(wood); st.add_vertex(p0)
		st.set_normal(n1); st.set_color(wood); st.add_vertex(p1)
		st.set_normal(n1); st.set_color(wood); st.add_vertex(p2)
		st.set_normal(n0); st.set_color(wood); st.add_vertex(p0)
		st.set_normal(n1); st.set_color(wood); st.add_vertex(p2)
		st.set_normal(n0); st.set_color(wood); st.add_vertex(p3)
		# end caps
		var cap_n_neg := Vector3(0.0, 0.0, -1.0)
		var cap_n_pos := Vector3(0.0, 0.0,  1.0)
		st.set_normal(cap_n_neg); st.set_color(end_col); st.add_vertex(Vector3(0.0, 0.0, -half))
		st.set_normal(cap_n_neg); st.set_color(end_col); st.add_vertex(p1)
		st.set_normal(cap_n_neg); st.set_color(end_col); st.add_vertex(p0)
		st.set_normal(cap_n_pos); st.set_color(end_col); st.add_vertex(Vector3(0.0, 0.0,  half))
		st.set_normal(cap_n_pos); st.set_color(end_col); st.add_vertex(p3)
		st.set_normal(cap_n_pos); st.set_color(end_col); st.add_vertex(p2)
	return st.commit()
