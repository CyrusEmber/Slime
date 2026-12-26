extends RefCounted

const Plan := preload("res://scripts/pcg/valley_plan.gd")
const Field := Plan.Field
const Flora := preload("res://scripts/pcg/valley_flora.gd")
const Batch := preload("res://scripts/environment/mesh_batch.gd")

var counts := {}
var habitats := {}
var harvest := {}
var _recipes := {}
var _keys := {}
var _material: ShaderMaterial
var _grass: ShaderMaterial
var _library: RefCounted
var _prepared := {}


func prepare(plan: RefCounted) -> void:
	harvest = forage(plan)
	for z in Plan.COUNT:
		for x in Plan.COUNT:
			var key := Vector2i(x, z)
			var bounds := Plan.cell_bounds(key)
			if not bounds.intersects(Field.RECT):
				continue
			var masks := _masks(plan, bounds)
			var kinds := {}
			var groups := placements(plan.valley, key, bounds.position, masks, kinds, ["canopy", "understory"])
			_prepared[key] = [groups, kinds]


func sync(plan: RefCounted, cells: Dictionary, library: RefCounted, physics: bool, dirty: Dictionary,
		scheduler: Node = null) -> void:
	_library = library
	if _recipes.is_empty():
		_recipes = Flora.recipes()
	_material = library.get_material("valley_cover")
	_grass = library.get_material("beach_sedge")
	counts.clear()
	habitats.clear()
	var world: Plan = plan.valley
	if _prepared.is_empty():
		harvest = forage(plan)
	var keys := cells.keys()
	if scheduler:
		keys.sort_custom(func(a, b):
			return scheduler.nearer(Plan.cell_bounds(a).get_center(), Plan.cell_bounds(b).get_center()))
	var batch_start := Time.get_ticks_usec()
	for key: Vector2i in keys:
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
			_cell(world, host, key, bounds.position, masks, physics, scheduler)
			if scheduler and scheduler.batch_due(batch_start):
				await scheduler.phase()
				batch_start = Time.get_ticks_usec()
		for species: String in host.get_meta("counts"):
			counts[species] = counts.get(species, 0) + host.get_meta("counts")[species]
		for id: int in host.get_meta("habitats"):
			habitats[id] = habitats.get(id, 0) + host.get_meta("habitats")[id]


## Mask only overlapping cells. PCG patches replace natural cover of the
## requested class. They do not shift RNG draws anywhere else in the cell.
func _masks(plan: RefCounted, bounds: Rect2) -> Array[Dictionary]:
	var masks: Array[Dictionary] = []
	for at: Vector2 in harvest:
		if bounds.grow(2.5).has_point(at):
			masks.append({"plot": at})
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


func placements(world: Plan, key: Vector2i, corner: Vector2, masks: Array[Dictionary], kinds: Dictionary,
		layers := ["canopy", "understory", "verge"]) -> Dictionary:
	var field := world.field
	var trees := Batch.tree_recipes(_library) if world.mainland else null
	var groups := {}
	for species in ["oak", "pine"]:
		groups[species] = [] as Array[Transform3D]
	var patches := FastNoiseLite.new()
	patches.seed = world.stream("meadow").randi()
	patches.frequency = 0.25
	for id: String in _recipes:
		groups[id] = [] as Array[Transform3D]
	for layer in layers:
		var rng := world.stream(layer, key)
		var canopy: bool = layer == "canopy"
		var verge: bool = layer == "verge"
		var steps := 16 if canopy else 32
		if verge:
			steps = 80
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
				if verge and (field.track[Field.nearest(at)] > 0.01 or not _near_lane(field, at, 2.8)):
					continue
				var height := field.height(at)
				var y := height - field.water_level
				if y < -0.33 or world.reserved(at, not canopy):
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
				elif not verge and habitat in [Field.Habitat.MARSH, Field.Habitat.REEDBED] and chance < 0.79:
					species = "reed"
					scale = 1.29 + 1.27 * variety
				elif y >= 0.14 and grade < 0.65:
					var patch := patches.get_noise_2dv(at)
					if not verge and chance < 0.065 and y > 0.57:
						species = "hedge"
						scale = 0.89 + 0.74 * variety
					elif chance < (0.78 if verge else 0.48 + 0.24 * density) + patch * 0.58:
						var flowers := patch + 0.28 * variety > (0.30 if verge else 0.51)
						species = "bloom" if flowers and y > 0.52 else "grass"
						scale = (0.78 + 0.82 * variety) * (1.0 + 0.32 * patch)
						if not verge and habitat == Field.Habitat.WOODS and species == "grass":
							if patch > -0.08 and variety > 0.49:
								species = "fern"
							else:
								scale *= 0.73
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
				if stone or species in ["hedge", "grass", "bloom", "fern"]:
					var normal := Vector3(-gradient.x, 1, -gradient.y).normalized()
					basis = Basis(Quaternion(Vector3.UP, normal)) * basis
					place -= normal * scale * (0.11 if stone else 0.023)
				basis = basis.scaled_local(Vector3.ONE * scale)
				if trees and species in ["oak", "pine"]:
					# Match the variant seed and world pose used by the batch below.
					var parts := trees.get_parts(species, hash(at))
					var crown: Mesh = parts.back().mesh
					var pose := Transform3D(basis, Vector3(at.x, height, at.y))
					var placement: AABB = crown.get_meta(&"placement_bounds", crown.get_aabb())
					if world.mainland.obscures_capital(pose, placement):
						continue
				groups[species].append(Transform3D(basis, place))
				kinds[habitat] = kinds.get(habitat, 0) + 1
	return groups


func _cell(world: Plan, host: Node3D, key: Vector2i, corner: Vector2, masks: Array[Dictionary],
		physics: bool, scheduler: Node = null) -> void:
	var kinds := {}
	# Verge has an independent cell stream and only yields decorative plants.
	# Skip the 80 x 80 lane search entirely until the cell approaches.
	if scheduler and scheduler.near_landing(Plan.cell_bounds(key).get_center()):
		scheduler = null
	var groups: Dictionary
	if _prepared.has(key):
		groups = _prepared[key][0]
		kinds = _prepared[key][1]
		_prepared.erase(key)
		if not scheduler:
			var verge := placements(world, key, corner, masks, kinds, ["verge"])
			for id in verge:
				groups[id].append_array(verge[id])
	else:
		groups = placements(world, key, corner, masks, kinds,
				["canopy", "understory"] if scheduler else ["canopy", "understory", "verge"])
	var totals := {}
	var obstacles := PackedVector3Array()
	var trees: Array[Dictionary] = []
	var crowns: Array[Rect2] = []
	var recipes := Batch.tree_recipes(_library)
	var detail := {}
	for id: String in groups:
		var poses: Array[Transform3D] = groups[id]
		if poses.is_empty():
			continue
		totals[id] = poses.size()
		if id in ["oak", "pine", "hedge"] or id in Flora.STONES:
			for pose in poses:
				var at := corner + Vector2(pose.origin.x, pose.origin.z)
				var radius := (1.25 if id in Flora.STONES else 0.65) * pose.basis.get_scale().x
				obstacles.append(Vector3(at.x, at.y, radius))
		if id in ["oak", "pine"]:
			for pose in poses:
				var at := corner + Vector2(pose.origin.x, pose.origin.z)
				trees.append({"asset": id, "seed": hash(at), "transform": pose})
				var mesh: Mesh = recipes.get_parts(id, hash(at)).back().mesh
				# Fungi follow the final pose and the seeded source footprint, never card size.
				var footprint: AABB = mesh.get_meta(&"placement_bounds")
				var box := pose * footprint
				crowns.append(Rect2(corner + Vector2(box.position.x, box.position.z),
						Vector2(box.size.x, box.size.z)))
			continue
		var recipe: Dictionary = _recipes[id]
		if scheduler and recipe.grass and not recipe.solid:
			detail[id] = poses
			continue
		_attach_mesh(host, id, poses, physics)
		if physics and recipe.solid:
			for pose in poses:
				var body := StaticBody3D.new()
				body.collision_layer = PhysicsLayers.SOLID_WORLD
				body.set_meta(&"surface_material", &"rock" if id in Flora.STONES else &"wood")
				body.transform = Transform3D(pose.basis.orthonormalized(), pose.origin)
				var shape := CollisionShape3D.new()
				shape.shape = recipe.solid
				shape.scale = pose.basis.get_scale()
				body.add_child(shape)
				host.add_child(body)
	if Batch.attach_trees(host, trees, _library, physics, preload("res://scripts/environment/island_props.gd").SHORE_MASK) \
			and physics and not trees.is_empty() and RenderingServer.get_rendering_device():
		var forest := preload("res://scripts/pcg/forest_hlod.gd").new()
		forest.name = "ForestHLOD"
		forest.setup(host.get_node("Trees"), trees, _library)
		host.add_child(forest)
	host.set_meta("counts", totals)
	host.set_meta("wildlife_obstacles", obstacles)
	host.set_meta("crowns", crowns)
	host.set_meta("habitats", kinds)
	if scheduler:
		scheduler.queue_detail(Plan.cell_bounds(key).get_center(),
				_attach_detail.bind(host, detail, world, key, corner, masks))


func _attach_detail(host: Node3D, groups: Dictionary, world: Plan, key: Vector2i,
		corner: Vector2, masks: Array[Dictionary]) -> void:
	if not is_instance_valid(host) or not host.is_inside_tree():
		return
	var kinds := {}
	var verge := placements(world, key, corner, masks, kinds, ["verge"])
	var totals: Dictionary = host.get_meta("counts")
	var local: Dictionary = host.get_meta("habitats")
	for id: String in verge:
		if verge[id].is_empty():
			continue
		if not groups.has(id):
			groups[id] = [] as Array[Transform3D]
		groups[id].append_array(verge[id])
		totals[id] = groups[id].size()
		counts[id] = counts.get(id, 0) + verge[id].size()
	for id: int in kinds:
		local[id] = local.get(id, 0) + kinds[id]
		habitats[id] = habitats.get(id, 0) + kinds[id]
	for id: String in groups:
		_attach_mesh(host, id, groups[id], true)


func _attach_mesh(host: Node3D, id: String, poses: Array[Transform3D], physics: bool) -> void:
	var recipe: Dictionary = _recipes[id]
	var data := PackedColorArray()
	if recipe.grass:
		data.resize(poses.size())
		data.fill(Color(0, 0, 1, 0))
	var material := _grass if recipe.grass else _material
	if id == "hedge" and RenderingServer.get_rendering_device() and _library.has_material("valley_shrub"):
		# The shoreline pass only registers this variant on a rendering device.
		material = _library.get_material("valley_shrub")
	var mesh := Batch.build(recipe.mesh, material, poses, PackedColorArray(), data)
	mesh.name = id.capitalize()
	mesh.layers |= preload("res://scripts/environment/island_props.gd").SHORE_MASK
	mesh.extra_cull_margin = 0.25
	if recipe.grass and physics:
		mesh.visibility_range_end = 56.0 + mesh.multimesh.get_aabb().size.length() * 0.5
		mesh.visibility_range_end_margin = 5.0
	host.add_child(mesh)


static func _excluded(at: Vector2, species: String, masks: Array[Dictionary]) -> bool:
	var kind := "grove" if species in ["oak", "pine"] else ("rocks" if species in Flora.STONES else "flowers")
	for mask in masks:
		if mask.has("plot"):
			if at.distance_squared_to(mask.plot) < (0.64 if kind == "flowers" else 6.25):
				return true
			continue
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


## Search from the first accessible junction, then follow the survey lines.
## Only accept dry, gentle verges with an unobstructed walk from the lane.
static func forage(plan: RefCounted) -> Dictionary:
	var world: Plan = plan.valley
	var rng := world.stream("forage")
	var plots := {}
	var start := world.routes.landing
	if world.mainland:
		start = world.routes.access[world.mainland.cave.id]
	if start.is_finite():
		for source in ["near", "chia"]:
			var found := false
			for ring in range(3, 11):
				var offset := rng.randf() * TAU
				for step in 24:
					var at := start + Vector2.from_angle(offset + TAU * step / 24) * ring
					if _can_grow(plan, plots, start, at, 3.0):
						plots[at] = source
						found = true
						break
				if found:
					break
	for line in world.routes.roads:
		var next := rng.randi_range(4, 12)
		while next < line.size() - 1:
			var road := line[next]
			var side := line[next - 1].direction_to(line[next + 1]).orthogonal()
			var at := road + side * rng.randf_range(2.45, 3.1) * (1 if rng.randf() < 0.5 else -1)
			next += 3
			if not _can_grow(plan, plots, road, at, 19.0):
				continue
			var habitat := world.field.habitat(at)
			var source := "wheat"
			if habitat == Field.Habitat.WOODS:
				source = "fungi"
			elif world.field.height(at) < world.field.water_level + 1.1:
				source = "chia"
			if not plots.values().has("near"):
				plots[at] = "near"
			elif not plots.values().has("chia"):
				plots[at] = "chia"
			else:
				plots[at] = "near" if rng.randf() < 0.48 else source
			next += rng.randi_range(14, 24)
	return plots


static func _can_grow(plan: RefCounted, plots: Dictionary, road: Vector2, at: Vector2, spacing: float) -> bool:
	var field: Field = plan.valley.field
	if field.height(at) < field.water_level + 0.36 or field.grade(at) > 0.19 or plan.masked(at, "flowers"):
		return false
	for other: Vector2 in plots:
		if other.distance_squared_to(at) < spacing * spacing:
			return false
	for i in range(1, ceili(road.distance_to(at) / Field.PITCH)):
		var p := road.move_toward(at, i * Field.PITCH)
		if field.height(p) < field.water_level + 0.25 or field.grade(p) > 0.35 or plan.valley.routes.reserved(p):
			return false
	return true
