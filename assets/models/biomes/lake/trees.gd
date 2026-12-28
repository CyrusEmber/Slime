@tool
extends RefCounted

## Use the same authored birch and wood rings as the meadow. Only the
## arrangement, inclination and relative height vary along the lake bank.
const Trees := preload("res://assets/models/biomes/meadow/trees.gd")
const Brush := preload("res://assets/models/biomes/meadow/brush.gd")
const WOOD := Color("875337")
const PINE := Color("41673a")
const CYPRESS := Color("80a34b")
var cache := {}


func _recipe(id: String, variant: int) -> Dictionary:
	var key := id + str(variant)
	if not cache.has(key):
		var source := Trees.new()
		if id == "lakeside_birch":
			cache[key] = source.build("silver_birch", variant)
		else:
			if id == "pond_cypress":
				_cypress(source, variant)
			else:
				_pine(source, variant)
			cache[key] = {"wood": source.wood.bake(), "leaves": source.leaves.bake(),
					"supports": source.supports, "socket": source.socket}
	return cache[key]


func build(item: Dictionary, variant: int, play: bool) -> Node3D:
	var root := Node3D.new()
	root.transform = item.transform
	var birch: bool = item.species == "lakeside_birch"
	var count := 2 if birch and variant != 1 else 1
	for i in count:
		var recipe := _recipe(item.species, (variant + i) % 3)
		var trunk := StaticBody3D.new()
		trunk.collision_layer = PhysicsLayers.SOLID_WORLD if play else 0
		trunk.collision_mask = 0
		trunk.set_meta("surface_material", "wood")
		root.add_child(trunk)
		if birch:
			trunk.position.x = (i - (count - 1) * 0.5) * 1.35
			trunk.rotation.z = 0.07 if i == 0 else -0.11
			if i == 1:
				trunk.scale = Vector3.ONE * 0.82
		Brush.mount(trunk, recipe.wood).name = "Wood"
		Brush.mount(trunk, recipe.leaves).name = "Crown"
		if play:
			for limb in recipe.supports:
				var hit := CollisionShape3D.new()
				hit.shape = limb.shape
				trunk.add_child(hit)
		if item.species == "lake_shore_pine":
			root.set_meta("launch", recipe.socket)
	return root


static func _frond(tree: Trees, center: Vector3, radius: float, tall: float, tint: Color) -> void:
	var size := Vector3(radius, tall, radius)
	tree.leaves.oval(center, size * 0.81, tint.darkened(0.1), Basis.IDENTITY, 10)
	for i in 13:
		var dir := Vector3.RIGHT.rotated(Vector3.UP, i * 2.4)
		var p := center + dir * radius * (0.37 + 0.14 * (i % 3))
		p.y += (0.25 - 0.11 * (i % 5)) * tall
		tree.leaves.oval(p, size * Vector3(0.52, 0.74, 0.46), tint.darkened(0.04 * (i % 4)),
				Basis(Vector3.UP, i * 2.4) * Basis(Vector3.BACK, -0.17), 7)
		for j in 3:
			var q := p + dir * (0.31 + 0.07 * j) * radius
			tree.leaves.limb(p + dir * 0.08, q + Vector3.DOWN * j * 0.12, 0.088, 0.008, tint.lightened(0.034 * j))


static func _cypress(tree: Trees, variant: int) -> void:
	var high: float = [6.0, 5.35, 4.8][variant]
	var base := Vector3.UP * 0.72
	tree._support(Vector3.DOWN * 0.24, base, 0.56, 0.205, WOOD)
	for i in 6:
		# The lake-facing sector is deliberately open between the knees.
		var angle := 0.94 + i * 0.88 + 0.07 * sin(i * 4.2 + variant)
		var radial := Vector3.BACK.rotated(Vector3.UP, angle)
		var foot := radial * (0.87 + ((i + variant) % 3) * 0.18) - Vector3.UP * 0.12
		var haunch := base * 0.25 + foot * 0.75
		tree._support(base, haunch, 0.18, 0.13, WOOD)
		tree._support(haunch, foot, 0.135, 0.105, WOOD)
		var knee := foot + radial * 0.135 + Vector3.UP * (0.32 + ((i + variant) % 3) * 0.14)
		var tip := knee + Vector3.UP * 0.18 - radial * 0.042
		tree._support(foot, knee, 0.164, 0.092, WOOD.lightened(0.035))
		tree._support(knee, tip, 0.092, 0.042, WOOD.lightened(0.065))
		tree.wood.oval(tip, Vector3(0.044, 0.046, 0.044), WOOD.lightened(0.065), Basis.IDENTITY, 7)
	var fork := Vector3.UP * 2.0
	tree._support(base, fork, 0.218, 0.16, WOOD)
	for stem in (2 if variant == 1 else 1):
		var tip := Vector3(0.36 * variant - stem * 1.13, high - stem * 0.78, 0.18)
		tree._support(fork, tip, 0.153, 0.036, WOOD)
		for j in 9:
			var f := 0.08 + j * 0.105
			var start := fork.lerp(tip, f)
			var reach := (1.05 - f * 0.76) * (1 + variant * 0.18)
			var end := start + Vector3.RIGHT.rotated(Vector3.UP, j * 2.4) * reach + Vector3.UP * 0.22
			tree._support(start, end, 0.061, 0.018, WOOD)
			_frond(tree, end, reach * 0.52 + 0.25, 0.62, CYPRESS.lightened(f * 0.16))
		_frond(tree, tip, 0.55, 0.81, CYPRESS.lightened(0.12))


static func _pine(tree: Trees, variant: int) -> void:
	tree._roots(Vector3.ZERO, 0.31, WOOD)
	var elbow := Vector3(-0.52 + 0.38 * variant, 1.38 + 0.15 * variant, 0.47)
	tree._support(Vector3.DOWN * 0.26, elbow, 0.32, 0.22, WOOD)
	var knuckle := elbow + Vector3(0.22 - 0.17 * variant, 0.14, 0.94)
	var launch := elbow + Vector3(0.33 - 0.15 * variant, 0.09, 1.89)
	tree._support(elbow, knuckle, 0.226, 0.189, WOOD)
	tree._support(knuckle, launch, 0.189, 0.154, WOOD)
	var spur := knuckle + Vector3(-1.16 if variant == 0 else 1.12, -0.09, 0.18)
	tree._support(knuckle, spur, 0.11, 0.036, WOOD)
	_frond(tree, spur + Vector3.UP * 0.12, 0.58, 0.20, PINE)
	tree.socket = launch + Vector3.UP * 0.154
	var tip := Vector3(1.18 - 1.03 * variant, 3.24 + variant * 0.48, 0.39)
	tree._support(elbow, tip, 0.197, 0.067, WOOD)
	for j in 5 + variant:
		var f := 0.26 + j * 0.102
		var start := elbow.lerp(tip, f)
		var offset := Vector3(1.54 - f * 0.47, 0.21, -0.34).rotated(Vector3.UP, 2.44 * j + variant * 1.19)
		# No foliage or twigs above the outward launch limb.
		offset.z = minf(offset.z, 0.32)
		var end := start + offset
		var shelf := start + offset * 0.56 - Vector3.UP * 0.14
		tree._support(start, shelf, 0.101, 0.073, WOOD)
		tree._support(shelf, end, 0.073, 0.038, WOOD)
		var spread := 0.97 - 0.11 * variant
		_frond(tree, end + Vector3.UP * 0.18, spread, 0.27, PINE.lightened(0.14 * f))
	_frond(tree, tip, 1.13, 0.46, PINE.lightened(0.12))
