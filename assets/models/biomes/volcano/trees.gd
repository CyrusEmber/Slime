@tool
extends RefCounted

const Brush := preload("brush.gd")

var _base := StaticBody3D.new()
var _wood := Brush.new()
var _leaves := Brush.new()
var _bark := Color("392f2e")


func build(id: String, variant: int) -> StaticBody3D:
	_base.name = id
	_base.collision_layer = PhysicsLayers.SOLID_WORLD
	var pine := id == "volcanic_black_pine"
	var snag := id == "charred_snag"
	var fork := Vector3([-0.23, 0.06, 0.35][variant], 1.55 + variant * 0.18, 0.12)
	if snag:
		_bark = Color("251f23")
	elif not pine:
		_bark = Color("85533c")
	for i in 6:
		var root := Vector3.RIGHT.rotated(Vector3.UP, i * 2.4) * (0.49 + i * 0.044)
		_branch(Vector3.UP * 0.32, root + Vector3.DOWN * 0.06, 0.145, 0.046)
	_branch(Vector3.DOWN * 0.15, fork, 0.27, 0.18)
	if pine:
		_pine(fork, variant)
	elif snag:
		_snag(fork, variant)
	else:
		_dragon(fork, variant)
	_wood.finish(_base, "Bark")
	if not snag:
		_leaves.finish(_base, "Foliage", fork)
	return _base


func _branch(a: Vector3, b: Vector3, r: float, tip: float, detachable := false) -> void:
	var brush := Brush.new() if detachable else _wood
	var hull := ConvexPolygonShape3D.new()
	hull.points = brush.stem(a, b, r, tip, _bark, 8)
	var solid := CollisionShape3D.new()
	solid.shape = hull
	if detachable:
		solid.name = "BranchSupport"
		brush.finish(_base, "Branch")
	_base.add_child(solid)
	if r >= 0.18:
		for i in 8:
			var mid := a.lerp(b, 0.47) + (hull.points[i] - a) * 0.84
			_wood.stem(mid, mid + (b - a) * (0.14 + (i % 3) * 0.042),
					0.021, 0.004, _bark.darkened(0.54), 4)


func _pine(fork: Vector3, v: int) -> void:
	var crown := Vector3([-0.88, 0.16, 0.78][v], [4.34, 5.15, 4.0][v], -0.12)
	var bend := fork.lerp(crown, 0.49) + Vector3.RIGHT * (0.32 if v == 2 else -0.13)
	_branch(fork, bend, 0.19, 0.138)
	_branch(bend, crown, 0.14, 0.036)
	for i in 13:
		var t := i / 13.0
		var p := fork.lerp(bend, t * 2) if t < 0.5 else bend.lerp(crown, t * 2 - 1)
		var dir := Vector3.RIGHT.rotated(Vector3.UP, i * 2.4 + v)
		var end := p + dir * (0.94 - t * 0.68) + Vector3.UP * (0.08 + 0.23 * t)
		_branch(p, end, 0.062, 0.022)
		var wind := Vector3(0.21, 0, -0.06) * (v - 1)
		for j in 14:
			var spread := Vector3.RIGHT.rotated(Vector3.UP, j * 2.4 + i)
			var length := (0.28 + 0.19 * sin(i + j * 3.31)) * (1.15 - 0.39 * t)
			var fan := (spread * length + wind * 0.78) * (1.0 - (j % 3) * 0.19)
			var outward := Vector2(end.x, end.z).normalized()
			var reach := outward.dot(Vector2(fan.x, fan.z))
			if reach > 0.0:
				fan *= clampf((1.83 - Vector2(end.x, end.z).length()) / (1.39 * reach), 0.25, 1.0)
			var start := end - fork + fan * 0.39 + Vector3.UP * (j % 3) * 0.045
			var tip := start + fan + Vector3.UP * (0.11 + 0.18 * t + 0.09 * cos(i + j * 1.73))
			_leaves.stem(start, tip, 0.148, 0.005, Color("214837").lightened((j % 4) * 0.046), 5)


func _dragon(fork: Vector3, v: int) -> void:
	for i in 5 + v:
		var dir := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / (5 + v))
		var joint := fork + dir * (0.48 + 0.1 * v) + Vector3.UP * 0.46
		_branch(fork, joint, 0.155, 0.09)
		for sign_x in [-1.0, 1.0]:
			var tip := joint + dir.rotated(Vector3.UP, sign_x * 0.52) * 0.53
			tip.y += 0.52 + (i % 2) * 0.14 * v
			_branch(joint, tip, 0.094, 0.042)
			_leaves.oval(tip - fork, Vector3(0.56, 0.19, 0.54), Color("476142"))
			for j in 13:
				var d := Vector3.RIGHT.rotated(Vector3.UP, j * 2.4)
				_leaves.stem(tip - fork + d * 0.24, tip - fork + d * 0.56 + Vector3.UP * (0.22 + j % 3 * 0.08),
						0.103, 0.004, Color("668044"), 4)
	var resin := Brush.new()
	resin.oval(Vector3.ZERO, Vector3(0.091, 0.16, 0.085), Color("e99238"))
	resin.finish(_base, "Resin", fork + Vector3(0, -0.08, 0.18), true)


func _snag(fork: Vector3, v: int) -> void:
	var elbow := fork + Vector3(-0.24, 0.84, -0.12)
	_branch(fork, elbow, 0.18, 0.14)
	_branch(elbow, elbow + Vector3([0.24, -0.52, 0.64][v], 1.16 - v * 0.23, 0.12), 0.14, 0.047)
	for i in 3 + v:
		var d := Vector3.RIGHT.rotated(Vector3.UP, i * 2.4 + v)
		var p := fork.lerp(elbow, i * 0.21)
		var tip := p + d * 0.7 + Vector3.UP * (0.16 + i * 0.065)
		_branch(p, tip, 0.087, 0.048)
		_branch(tip, tip + d * 0.29 + Vector3.UP * (0.46 + v * 0.17), 0.052, 0.014, i == 0)
	if v != 1:
		var seam := Brush.new()
		seam.stem(fork + Vector3.FORWARD * 0.17, elbow + Vector3.FORWARD * 0.14,
				0.016, 0.008, Color("dd6020"), 4)
		seam.finish(_base, "Seam", Vector3.ZERO, false, true)
