extends Node3D

## Local units are slime radii. The arm folds against the right-hand wall.
const Gel := preload("res://scripts/slime_forms/chamber_gel.gd")
const UI := preload("res://scripts/ui/gm_theme.gd")
const Organ := preload("res://scripts/slime_forms/slime_organ_preview.gd")
const BASE := Vector3(1.66, -0.98, 0.54)
const PARK := Vector3(1.39, 0.18, 0.72)
const DARK := UI.TILE
const BRASS := UI.GOLD
const CERAMIC := UI.TEXT

const Paddles := preload("res://scripts/slime_forms/chamber_paddles.gd")
const Experiment := preload("res://scripts/slime_forms/chamber_tentacle.gd")
var legacy: Gel
var gel: Gel
var pulse_left := 0.0
var _tip: MeshInstance3D
var _elbow: MeshInstance3D
var _upper: MeshInstance3D
var _lower: MeshInstance3D
var _sleeve: MeshInstance3D
var _wrist: MeshInstance3D
var _pin: MeshInstance3D
var _bubbles: Array[MeshInstance3D] = []
var _organs: Array[Organ] = []
var _walls: Array[Node3D] = []
var _elapsed := 0.0


func setup(body: Node3D, center: Vector3, radius: float) -> void:
	var skin := body.get_node_or_null("GelSkin")
	var surface: Array = skin.rest_surface() if skin else body.get_node("Slime").initial_surface()
	gel = Gel.new(surface, center, radius)
	legacy = gel
	global_position = center
	scale = Vector3.ONE * radius
	_add_organs()
	if DisplayServer.get_name() == "headless":
		return
	# A thin tinted wall and a deeper rear face keep the world visible.
	var tank := CylinderMesh.new()
	tank.top_radius = 1.86
	tank.bottom_radius = 1.86
	tank.height = 2.93
	tank.radial_segments = 96
	var wall := _part(tank, UI.BLUE, 0.12)
	var back := _part(tank, UI.TILE, 0.62)
	_walls.append_array([wall, back])
	back.material_override.cull_mode = BaseMaterial3D.CULL_FRONT
	back.material_override.render_priority = -4
	wall.material_override.render_priority = 3
	for side in [-1.0, 1.0]:
		_rim(side * 1.48, 0.105, DARK)
		_rim(side * 1.42, 0.045, BRASS)
		_rim(side * 1.36, 0.018, UI.MINT)
	for i in 32:
		var bubble := _ball(0.018 + 0.027 * fmod(i * 0.618, 1.0), UI.MINT, 0.48)
		_bubbles.append(bubble)
	_ball(0.19, BRASS).position = BASE
	_upper = _rod(0.10, CERAMIC)
	_lower = _rod(0.065, DARK)
	_sleeve = _rod(0.09, CERAMIC)
	_elbow = _ball(0.145, BRASS)
	_wrist = _ball(0.098, BRASS)
	_pin = _rod(0.055, DARK)
	_tip = _ball(Gel.TIP_RADIUS, UI.MINT)
	_pose_arm()


func replace(design: Dictionary, side: int, compare := false, paired := false) -> bool:
	var next := legacy
	if not compare:
		var solver := Paddles if paired else Experiment
		var candidate: Experiment = solver.new(legacy.origin, legacy.radius, design, side)
		if not candidate.build(self):
			return false
		next = candidate
	if gel is Experiment:
		gel.space.free()
	pulse_left = 0
	legacy.reset()
	gel = next
	for part in _walls:
		part.position.y = 0.0 if design.is_empty() else 0.11
		part.scale.y = 1.0 if design.is_empty() else 1.075
	for organ in _organs:
		organ.visible = compare or (paired and organ.kind == "fin")
	return true


func _add_organs() -> void:
	var tentacle_left := Organ.new()
	tentacle_left.setup("tentacle", Vector3(-0.42, 0.48, 0.72),
			Vector3(-0.72, 0.68, 0.08), 0.92, 0.105, UI.MINT)
	tentacle_left.phase = 0.0
	add_child(tentacle_left)
	_organs.append(tentacle_left)
	var tentacle_right := Organ.new()
	tentacle_right.setup("tentacle", Vector3(0.42, 0.48, 0.72),
			Vector3(0.72, 0.68, 0.08), 0.92, 0.105, UI.MINT)
	tentacle_right.phase = PI
	add_child(tentacle_right)
	_organs.append(tentacle_right)
	var fin_left := Organ.new()
	fin_left.setup("fin", Vector3(-0.52, -0.12, 0.18),
			Vector3(-0.94, 0.12, 0.10), 0.54, 0.13, UI.MINT)
	fin_left.phase = 1.4
	add_child(fin_left)
	_organs.append(fin_left)
	var fin_right := Organ.new()
	fin_right.setup("fin", Vector3(0.52, -0.12, 0.18),
			Vector3(0.94, 0.12, 0.10), 0.54, 0.13, UI.MINT)
	fin_right.phase = 4.5
	add_child(fin_right)
	_organs.append(fin_right)
	var tail := Organ.new()
	tail.setup("tail", Vector3(0.0, -0.12, -0.52),
			Vector3(0.0, -0.08, -0.99), 0.82, 0.14, UI.GOLD)
	tail.phase = 0.8
	add_child(tail)
	_organs.append(tail)


func _part(mesh: PrimitiveMesh, color: Color, opacity := 1.0) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	var surface := StandardMaterial3D.new()
	surface.albedo_color = Color(color, opacity)
	surface.roughness = 0.24
	surface.metallic = 0.48 if color == BRASS else 0.05
	if opacity < 1.0:
		surface.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if color == UI.MINT:
		surface.emission_enabled = true
		surface.emission = color
		surface.emission_energy_multiplier = 0.42
	part.mesh = mesh
	part.material_override = surface
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(part)
	return part


func _ball(radius: float, color: Color, opacity := 1.0) -> MeshInstance3D:
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	sphere.radial_segments = 24
	sphere.rings = 12
	return _part(sphere, color, opacity)


func _rim(y: float, width: float, color: Color) -> void:
	var hoop := TorusMesh.new()
	hoop.inner_radius = 1.86 - width
	hoop.outer_radius = 1.86 + width
	var rim := _part(hoop, color)
	rim.position.y = y
	if y > 0:
		var anchor := Node3D.new()
		add_child(anchor)
		rim.reparent(anchor, false)
		_walls.append(anchor)


func _rod(radius: float, color: Color) -> MeshInstance3D:
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = radius
	cylinder.bottom_radius = radius
	cylinder.height = 1.0
	return _part(cylinder, color)


func _link(rod: MeshInstance3D, start: Vector3, end: Vector3) -> void:
	var span := end - start
	rod.position = (start + end) * 0.5
	rod.basis = Basis(Quaternion(Vector3.UP, span.normalized())) * Basis.from_scale(Vector3(1, span.length(), 1))


func _pose_arm() -> void:
	var t := smoothstep(0.0, 1.0, gel.reach)
	# Lift the retracted tip clear of the surface on its way to the hit.
	var target := gel.tip()
	var finger := PARK.lerp(target, t) + Vector3.BACK * (3.0 * t * (1.0 - t))
	var joint := Vector3(1.66, 0.56, 0.66).lerp(Vector3(1.16, target.y + 0.42, 1.20), t)
	var wrist := finger + Vector3(0.17, 0.12, 0.0).lerp(gel.normal * 0.25, t)
	_elbow.position = joint
	_wrist.position = wrist
	_tip.position = finger
	_link(_upper, BASE, joint)
	_link(_pin, wrist, finger)
	_link(_lower, joint, wrist)
	_link(_sleeve, joint, joint.lerp(wrist, 0.52))


func _physics_process(delta: float) -> void:
	if gel is Experiment:
		gel.activation = 1.0 if pulse_left > 0.0 else 0.0
		pulse_left = maxf(0, pulse_left - delta)
	gel.step(delta)
	for organ in _organs:
		if organ.visible:
			organ.step(delta, gel.offset, gel.orientation, _elapsed)
	if not _tip:
		return
	_pose_arm()
	_elapsed += delta
	for i in _bubbles.size():
		var phase := i * 2.4
		var height := fposmod(i * 0.781 + _elapsed * (0.23 + 0.052 * (i % 6)), 2.7) - 1.35
		var r := 1.54 + 0.16 * sin(phase + height * 3.0)
		_bubbles[i].position = Vector3(cos(phase) * r, height, sin(phase) * r)
