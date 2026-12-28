@tool
extends StaticBody3D

const Parts := preload("res://assets/models/biomes/wetland/parts.gd")
var sprays: Array[Node3D] = []
var time := 0.0


func grow(species: String, variant: int) -> void:
	match species:
		"weeping_willow":
			_willow(variant)
		"dawn_redwood":
			_redwood(variant)
		"alder":
			_alder(variant)
	time = position.x + position.z


func _process(delta: float) -> void:
	time += delta
	for i in sprays.size():
		sprays[i].rotation.z = sin(time * 1.7 + i * 0.61) * 0.064


func _willow(v: int) -> void:
	var fork := Vector3([-0.32, 0.12, 0.43][v], 1.45 + v * 0.16, 0.38)
	Parts.branch(self, Vector3.DOWN * 0.24, fork, 0.6, true)
	var end := Vector3(fork.x * 1.8, fork.y + 0.25, 2.42)
	Parts.branch(self, fork, end, 0.36, true).name = "bough"
	var tip_branch := end + Vector3(-0.31, 0.46, 1.63)
	Parts.branch(self, end, tip_branch, 0.23, true)
	Parts.branch(self, end, end + Vector3(0.51, 0.83, 0.32), 0.14, true)
	var leaves := Parts.joint(self, "bough_leaves", tip_branch)
	sprays.append(leaves)
	for side: int in [-1, 1]:
		Parts.shape(leaves, Vector3(side * 0.18, -0.29, 0), Vector3(0.48, 1.16, 0.49),
				"88ab52", "spray").rotation.z = side * 0.29
	var crown := Vector3(-fork.x, 3.95 + v * 0.37, 0.18)
	Parts.branch(self, fork, crown, 0.4, true)
	if v == 1:
		Parts.branch(self, fork, crown + Vector3(-1.15, 0, -0.6), 0.27, true)
	for i in 8:
		var radial := Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 8 + v * 0.28)
		var tip := crown + radial * (1.32 + sin(i * 3.7) * 0.36)
		tip.y += sin(i * 1.43) * 0.46
		Parts.branch(self, crown - Vector3.UP * 0.55, tip, 0.16, true)
		Parts.shape(self, tip, Vector3(2.0, 1.65, 1.7), "799e48" if i % 2 else "8da953")
		for j in 6:
			var length := 2.34 + sin(i * 2.1 + j) * 0.71
			var anchor := tip + radial.rotated(Vector3.UP, (j - 2.5) * 0.47) * 0.72
			var spray := Parts.joint(self, "spray", anchor)
			sprays.append(spray)
			Parts.shape(spray, Vector3.DOWN * length * 0.46, Vector3(0.3, length, 0.28),
					"88ab52" if j % 2 else "709743", "spray")


func _redwood(v: int) -> void:
	var height := [8.9, 7.6, 10.0][v] as float
	Parts.branch(self, Vector3.DOWN * 0.26, Vector3.UP * height * 0.64, 0.48, true).name = "trunk"
	Parts.branch(self, Vector3.UP * height * 0.64, Vector3.UP * height * 0.94, 0.24, true)
	for tier in 7 + v:
		var t := float(tier) / (6 + v)
		var pivot := Parts.joint(self, "tier", Vector3.UP * lerpf(1.9, height - 0.9, t))
		sprays.append(pivot)
		var width := (1.38 - v * 0.07) * (1 - t * 0.78) * (0.94 + sin(tier * 3.8) * 0.08)
		Parts.shape(pivot, Vector3.UP * 0.39, Vector3(width * 1.65, 1.82, width * 1.65),
				"457450" if tier % 2 else "52885a", "needle")
		for i in 8:
			var axis := Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 8 + tier * 1.21)
			var frond := Parts.shape(pivot, axis * width * 0.76, Vector3(width * 0.56, width * 1.1, 0.42),
					"649552", "needle")
			frond.quaternion = Quaternion(Vector3.UP, (axis + Vector3.UP * (0.17 + sin(i) * 0.21)).normalized())


func _alder(v: int) -> void:
	for i in 3 + v:
		var axis := Vector3.FORWARD.rotated(Vector3.UP, i * TAU / (3 + v) + v)
		var start := axis * 0.27 + Vector3.UP * 0.53
		var tip := axis * (1.16 - v * 0.14) + Vector3.UP * (3.66 + sin(i * 2.4) * 0.64)
		Parts.branch(self, axis * 1.24 - Vector3.UP * 0.39, start, 0.24, true).name = "root"
		Parts.branch(self, start, tip, 0.29, true)
		var fork := start.lerp(tip, 0.52)
		var split := fork + axis.rotated(Vector3.UP, 1.1) * 0.81 + Vector3.UP * 0.79
		Parts.branch(self, fork, split, 0.16, true)
		Parts.shape(self, split, Vector3(1.28, 1.26, 1.43), "608849")
		var crown := Parts.joint(self, "crown", tip)
		sprays.append(crown)
		Parts.shape(crown, Vector3.ZERO, Vector3(1.94, 2.26, 1.94), "578047")
		Parts.shape(crown, axis * 0.47 + Vector3.UP * 0.23, Vector3(1.33, 1.43, 1.31), "78a04d")


static func cover(kind: String) -> Node3D:
	var root := Node3D.new()
	match kind:
		"reeds", "cattails":
			for i in 9:
				var p := Vector3.FORWARD.rotated(Vector3.UP, i * 2.4) * sqrt(i) * 0.12
				var end := p * 1.25 + Vector3.UP * (0.95 + sin(i * 2.3) * 0.21)
				Parts.branch(root, p, end, 0.028, false, "97a349")
				Parts.shape(root, p * 1.7 + Vector3.UP * 0.34, Vector3(0.08, 0.83, 0.12),
						Parts.LEAF, "needle").rotation.z = p.x
				if kind == "cattails":
					Parts.shape(root, end, Vector3(0.07, 0.26, 0.07), Parts.BARK)
		"lilies":
			for i in 4:
				var p := Vector3.FORWARD.rotated(Vector3.UP, i * 1.57) * 0.23
				Parts.shape(root, p, Vector3(0.32, 0.026, 0.28), Parts.LEAF)
			Parts.shape(root, Vector3(0, 0.055, -0.23), Vector3(0.12, 0.1, 0.11), Parts.CREAM)
		"bar":
			Parts.shape(root, Vector3.ZERO, Vector3(0.95, 0.35, 0.78), "ae915f")
		"log":
			Parts.branch(root, Vector3(-0.42, 0, 0), Vector3(0.42, 0.07, 0), 0.2)
	return root
