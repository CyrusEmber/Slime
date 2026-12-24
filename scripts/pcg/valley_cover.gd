extends RefCounted

const Plan := preload("res://scripts/pcg/valley_plan.gd")
const Field := Plan.Field
const Flora := preload("res://scripts/pcg/valley_flora.gd")
const Batch := preload("res://scripts/environment/mesh_batch.gd")

var counts := {}
var habitats := {}
var _recipes := {}
var _keys := {}
var _material: ShaderMaterial
var _grass: ShaderMaterial


func sync(plan: RefCounted, cells: Dictionary, library: RefCounted, physics: bool, dirty: Dictionary) -> void:
	if _recipes.is_empty():
		_recipes = Flora.recipes()
	_material = library.get_material("valley_cover")
	_grass = library.get_material("beach_sedge")
	counts.clear()
	habitats.clear()
	var world: Plan = plan.valley
	for key: Vector2i in cells:
		var bounds := Plan.cell_bounds(key)
		if not bounds.intersects(Field.RECT):
			continue
		var masks := _masks(plan, bounds)
		var cell: Node3D = cells[key]
		var host := cell.get_node_or_null("Cover") as Node3D
		if not host or dirty.has(key) or _keys.get(key) != masks:
			if host:
				host.free()
			_keys[key] = masks
			host = Node3D.new()
			host.name = "Cover"
			cell.add_child(host)
			_cell(world, host, key, bounds.position, masks, physics)
		for species: String in host.get_meta("counts"):
			counts[species] = counts.get(species, 0) + host.get_meta("counts")[species]
		for id: int in host.get_meta("habitats"):
			habitats[id] = habitats.get(id, 0) + host.get_meta("habitats")[id]


## Mask only overlapping cells. PCG patches replace natural cover of the
## requested class. They do not shift RNG draws anywhere else in the cell.
static func _masks(plan: RefCounted, bounds: Rect2) -> Array[Dictionary]:
	var masks: Array[Dictionary] = []
	for reserve: Rect2 in plan.valley.routes.reservations:
		if reserve.intersects(bounds):
			masks.append({"lot": reserve})
	for site: Dictionary in plan.buildings:
		var lot: Rect2 = site.bounds.grow(1.1)
		if lot.intersects(bounds):
			masks.append({"lot": lot})
	for zone: Dictionary in plan.regions:
		var result: Dictionary = plan.results[zone.id]
		var kind: String = result.kind
		if kind not in ["all", "grove", "flowers", "rocks"]:
			continue
		var at := Vector2(zone.x, zone.z)
		var r := Vector2(zone.rx, zone.rz)
		if Rect2(at - r, 2 * r).intersects(bounds):
			masks.append({"at": at, "r": r, "kind": kind})
	return masks


func placements(world: Plan, key: Vector2i, corner: Vector2, masks: Array[Dictionary], kinds: Dictionary) -> Dictionary:
	var field := world.field
	var groups := {}
	for id: String in _recipes:
		groups[id] = [] as Array[Transform3D]
	for layer in ["canopy", "understory"]:
		var rng := world.stream(layer, key)
		var canopy: bool = layer == "canopy"
		var steps := 16 if canopy else 32
		var step := float(Plan.CELL) / steps
		for row in steps:
			for col in steps:
				var pos := Vector2(col + rng.randf_range(0.12, 0.88), row + rng.randf_range(0.12, 0.88)) * step
				var chance := rng.randf()
				var variety := rng.randf()
				var yaw := rng.randf() * TAU
				var at := corner + pos
				if not Field.RECT.has_point(at):
					continue
				var height := field.height(at)
				var y := height - field.water_level
				if y < -0.33 or world.reserved(at):
					continue
				var habitat := field.habitat(at)
				var density := field.vegetation[Field.nearest(at)]
				var gradient := field.gradient(at)
				var grade := gradient.length()
				var species := ""
				var scale := 1.0
				if canopy:
					if habitat == Field.Habitat.UPLAND:
						var bare := smoothstep(0.36, 1.28, grade) + smoothstep(13, 25, y)
						var seam := 0.5 + 0.5 * sin(at.x * 0.39 + at.y * 0.12 + y * 0.81)
						if chance < (0.19 + 0.45 * seam) * clampf(bare, 0.14, 1.0):
							species = Flora.STONES[clampi(int(variety * 3.0), 0, 2)]
							scale = 0.92 + 1.35 * seam + 0.28 * sin(yaw)
						elif grade < 0.82 and y < 22 and chance < 0.31 + 0.59 * density:
							species = "pine"
							scale = lerpf(0.69, 1.34, variety) * (1.0 - smoothstep(16, 30, y) * 0.6)
					elif y > 0.52 and grade < 0.39 and chance < smoothstep(0.32, 0.96, density) * 0.92:
						species = "pine" if variety < 0.18 + 0.41 * smoothstep(2, 9, y) else "oak"
						scale = 0.76 + 0.52 * density + 0.29 * sin(yaw)
					elif chance > 0.92 and y < 9.0:
						species = "rock"
						scale = 0.39 + variety * 0.97
				elif habitat in [Field.Habitat.MARSH, Field.Habitat.REEDBED] and chance < 0.79:
					species = "reed"
					scale = 1.29 + 1.27 * variety
				elif y >= 0.14 and grade < 0.65:
					if chance < 0.078 and y > 0.57:
						species = "hedge"
						scale = 0.89 + 0.74 * variety
					elif chance < 0.48 + 0.24 * density:
						species = "grass"
						scale = 0.82 + 1.29 * variety
				if species.is_empty() or _excluded(at, species, masks):
					continue
				if canopy and _near_lane(field, at, scale * 1.2):
					continue
				var stone := species in Flora.STONES
				if stone and grade > 0.18:
					# Local X follows the contour and Z descends the slope.
					yaw = atan2(-gradient.x, -gradient.y) + sin(yaw) * 0.41
				var basis := Basis(Vector3.UP, yaw)
				var place := Vector3(pos.x, height, pos.y)
				if stone or species in ["hedge", "grass"]:
					var normal := Vector3(-gradient.x, 1, -gradient.y).normalized()
					basis = Basis(Quaternion(Vector3.UP, normal)) * basis
					place -= normal * scale * (0.11 if stone else 0.023)
				basis = basis.scaled_local(Vector3.ONE * scale)
				groups[species].append(Transform3D(basis, place))
				kinds[habitat] = kinds.get(habitat, 0) + 1
	return groups


func _cell(world: Plan, host: Node3D, key: Vector2i, corner: Vector2, masks: Array[Dictionary], physics: bool) -> void:
	var kinds := {}
	var groups := placements(world, key, corner, masks, kinds)
	var totals := {}
	for id: String in groups:
		var poses: Array[Transform3D] = groups[id]
		if poses.is_empty():
			continue
		totals[id] = poses.size()
		var recipe: Dictionary = _recipes[id]
		var data := PackedColorArray()
		if recipe.grass:
			data.resize(poses.size())
			data.fill(Color(0, 0, 1, 0))
		var mesh := Batch.build(recipe.mesh, _grass if recipe.grass else _material, poses, PackedColorArray(), data)
		mesh.name = id.capitalize()
		mesh.layers |= preload("res://scripts/environment/island_props.gd").SHORE_MASK
		mesh.extra_cull_margin = 0.25
		host.add_child(mesh)
		if physics and recipe.solid:
			for pose in poses:
				var body := StaticBody3D.new()
				body.set_meta(&"surface_material", &"rock" if id in Flora.STONES else &"wood")
				body.transform = Transform3D(pose.basis.orthonormalized(), pose.origin)
				var shape := CollisionShape3D.new()
				shape.shape = recipe.solid
				shape.scale = pose.basis.get_scale()
				body.add_child(shape)
				host.add_child(body)
	host.set_meta("counts", totals)
	host.set_meta("habitats", kinds)


static func _excluded(at: Vector2, species: String, masks: Array[Dictionary]) -> bool:
	var kind := "grove" if species in ["oak", "pine"] else ("rocks" if species in Flora.STONES else "flowers")
	for mask in masks:
		if mask.has("lot"):
			if mask.lot.has_point(at):
				return true
			continue
		if mask.kind in ["all", kind] and ((at - mask.at) / mask.r).length_squared() <= 1:
			return true
	return false


static func _near_lane(field: Field, at: Vector2, radius: float) -> bool:
	for dir: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		if field.track[Field.nearest(at + dir * radius)] > 0.01:
			return true
	return false
