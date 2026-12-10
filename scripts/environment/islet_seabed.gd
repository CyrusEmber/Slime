extends RefCounted

const PropsGen = preload("res://scripts/gen/props.gd")
const Assets = preload("res://scripts/environment/islet_assets.gd")

# Locations of exposed rock beds, with ellipse radii in metres and bedding direction.
# The strip between the two large reef groups keeps a channel of open sand.
const OUTCROPS := [
	[Vector2(3.49, -1.86), Vector2(0.55, 0.25), -0.59],
	[Vector2(4.38, -2.83), Vector2(0.96, 0.46), -0.72],
	[Vector2(2.06, -3.89), Vector2(0.75, 0.33), -0.54],
	[Vector2(-0.25, -3.24), Vector2(0.72, 0.34), -0.38],
	[Vector2(-2.12, -3.51), Vector2(0.84, 0.50), -0.17],
	[Vector2(-1.58, -4.45), Vector2(1.08, 0.42), -0.21],
	[Vector2(5.60, -0.83), Vector2(0.73, 0.33), -0.82]
]

static func build(field) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = 30319
	var stone := SurfaceTool.new()
	var plants := SurfaceTool.new()
	stone.begin(Mesh.PRIMITIVE_TRIANGLES)
	plants.begin(Mesh.PRIMITIVE_TRIANGLES)
	var chips: Array[ArrayMesh] = []
	for i in 4:
		chips.append(PropsGen.make_shore_stone(rng))

	for bed in OUTCROPS:
		var center: Vector2 = bed[0]
		var radii: Vector2 = bed[1]
		var direction: float = bed[2]
		_add_shelf(stone, field, center, radii, direction, rng)
		# Loose fragments collect at one end of each bed; eelgrass roots in adjacent sand.
		var debris_end := Vector2.from_angle(rng.randf() * TAU)
		for i in rng.randi_range(9, 19):
			var offset := debris_end + Vector2.from_angle(rng.randf()*TAU) * rng.randf_range(0.15, 0.94)
			var point := center + (offset * radii).rotated(direction)
			var floor_y: float = field.height_at(point.x, point.y)
			if floor_y > -0.15:
				continue
			var size := rng.randf_range(0.075, 0.26)
			var axes := Basis(Vector3.UP, direction + rng.randf_range(-0.8, 0.8))
			axes = axes.scaled_local(Vector3(size, size*0.72, size*rng.randf_range(0.6, 1.1)))
			var transform := Transform3D(axes, Vector3(point.x, floor_y + 0.008, point.y))
			stone.append_from(chips[i % chips.size()], 0, transform)
		for i in rng.randi_range(2, 4):
			var edge := Vector2.from_angle(rng.randf()*TAU) * radii * rng.randf_range(1.12, 1.50)
			var root := center + edge.rotated(direction)
			for shoot in rng.randi_range(2, 4):
				var point := root + Vector2.from_angle(rng.randf()*TAU) * rng.randf_range(0.02, 0.19)
				var floor_y: float = field.height_at(point.x, point.y)
				if floor_y < -0.22:
					Assets.add_eelgrass(plants, Vector3(point.x, floor_y-0.012, point.y), minf(0.32, -floor_y-0.08), rng)

	var root := Node3D.new()
	root.name = "SeabedDetail"
	for surface in [stone, plants]:
		var material := StandardMaterial3D.new()
		material.vertex_color_use_as_albedo = true
		if surface == plants:
			material.cull_mode = BaseMaterial3D.CULL_DISABLED
		var node := MeshInstance3D.new()
		node.mesh = surface.commit()
		node.material_override = material
		root.add_child(node)
	return root

static func _add_shelf(st: SurfaceTool, field, center: Vector2, radii: Vector2,
		direction: float, rng: RandomNumberGenerator) -> void:
	var plates := rng.randi_range(2, 4)
	var left := -1.0
	var tilt := rng.randf_range(-0.25, 0.25)
	var joint_phase := rng.randf() * TAU
	var top_color := Color("697b71").lerp(Color("908d70"), rng.randf()).srgb_to_linear()
	var edge_color := Color("596667").srgb_to_linear()
	for plate in plates:
		var right := 1.0
		if plate < plates - 1:
			right = -1.0 + (plate + 1.0 + rng.randf_range(-0.23, 0.23)) * 2.0 / plates
		var exposure := rng.randf_range(0.048, 0.14)
		var previous := PackedVector3Array()
		var crown := top_color.lerp(edge_color, rng.randf_range(0.0, 0.26))
		var algae := Color("657655").srgb_to_linear()
		var tones := [algae, crown.lerp(algae, 0.45), crown, edge_color, edge_color]
		for section in 4:
			var u := lerpf(left, right, section / 3.0)
			var width := sqrt(maxf(0.10, 1.0 - u*u)) * rng.randf_range(0.84, 1.08)
			var row := PackedVector3Array()
			# The upper bedding plane dips into sand on one side and breaks off on the other.
			var profile := [Vector2(-width, -0.035), Vector2(-0.37*width, exposure*0.30),
				Vector2(width*0.72, exposure), Vector2(width, exposure*0.34), Vector2(width*0.98, -0.045)]
			for sample: Vector2 in profile:
				var fracture := 0.085 * sin(4.7*sample.x + joint_phase + 2.0*u)
				var offset := Vector2(u + tilt*sample.x + fracture, sample.x) * radii
				var point := center + offset.rotated(direction)
				var burial := 0.045 * smoothstep(0.35, 0.94, absf(u))
				row.append(Vector3(point.x, field.height_at(point.x, point.y) + sample.y - burial, point.y))
			if not previous.is_empty():
				for k in range(row.size() - 1):
					Assets._face(st, previous[k], row[k], row[k+1], tones[k], tones[k], tones[k+1])
					Assets._face(st, previous[k], row[k+1], previous[k+1], tones[k], tones[k+1], tones[k+1])
			if section == 0 or section == 3:
				for k in range(1, row.size() - 1):
					if section == 0:
						Assets._face(st, row[0], row[k], row[k+1], edge_color, edge_color, edge_color)
					else:
						Assets._face(st, row[0], row[k+1], row[k], edge_color, edge_color, edge_color)
			previous = row
		left = right + rng.randf_range(0.018, 0.048)
