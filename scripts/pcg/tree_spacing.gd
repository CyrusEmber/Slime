extends RefCounted

## Work in the settlement's local frame before collision and rendering split.
## Reserve space for the trunk and a single crown footprint per tree.
const Batch := preload("res://scripts/environment/mesh_batch.gd")

const RINGS := 28
const STEP := 0.4

var _walls: Array[AABB] = []
var _floors: Array[AABB] = []
var _roots := PackedVector3Array()


func place(kit: RefCounted, library: RefCounted, lanes: Array = [], pad := Rect2()) -> Array:
	var sites := []
	if kit.trees.is_empty():
		return sites
	var recipes := Batch.tree_recipes(library)
	for home in kit.buildings.models + kit.houses:
		for group in home.groups.values():
			if group.vertices.is_empty():
				continue
			var box := AABB(group.vertices[0], Vector3.ZERO)
			for p in group.vertices:
				box = box.expand(p)
			_walls.append(home.pose * box)
	for key: String in kit._groups:
		var group: Dictionary = kit._groups[key]
		var bounds: AABB = group.mesh.get_aabb()
		for pose: Transform3D in group.poses:
			var box := pose * bounds
			if key.ends_with("_box") and minf(box.size.x, box.size.z) > 2.0:
				_floors.append(box)
			if (box.size.length() >= 0.72 or (key.ends_with("wood_box") and box.size.y > 0.48)) \
					and not key.ends_with("_rock"):
				_walls.append(box)
	_walls.sort_custom(func(a: AABB, b: AABB): return a.get_volume() > b.get_volume())
	for tree in kit.trees:
		_roots.append(tree.transform.origin)
	for i in kit.trees.size():
		var tree: Dictionary = kit.trees[i]
		var old: Transform3D = tree.transform
		var canopy: AABB = recipes.get_parts(tree.asset, tree.seed).back().mesh.get_aabb()
		var support: Rect2 = tree.get("pad", pad)
		var site: Variant = _fit(old, canopy, lanes, support, tree.has("planter"))
		sites.append(site)
		if site != null:
			_roots[i] = site
	apply_sites(kit, sites)
	return sites


static func apply_sites(kit: RefCounted, sites: Array) -> void:
	# A skipped oak leaves its original grass planter in place.
	for i in range(sites.size() - 1, -1, -1):
		if sites[i] == null:
			kit.trees.remove_at(i)
			continue
		var tree: Dictionary = kit.trees[i]
		_move_tree(kit, tree, Transform3D(tree.transform.basis, sites[i]))


static func _move_tree(kit: RefCounted, tree: Dictionary, pose: Transform3D) -> void:
	var delta: Vector3 = pose.origin - tree.transform.origin
	tree.transform = pose
	for key in tree.get("planter", {}):
		var span: Vector2i = tree.planter[key]
		var poses: Array = kit._groups[key].poses
		for j in range(span.x, span.y):
			poses[j].origin += delta


func _fit(old: Transform3D, canopy: AABB, lanes: Array, pad: Rect2, planter: bool) -> Variant:
	var scale := old.basis.get_scale().y
	var radius := 0.72 * scale if planter else 0.28
	var span := maxf(canopy.size.x, canopy.size.z) * 0.5 * scale + 0.04
	var bottom := old.origin.y + canopy.position.y * scale - 0.04
	var top := old.origin.y + canopy.end.y * scale + 0.04
	var center := old.basis * canopy.get_center()
	var offset_xz := Vector2(center.x, center.z)
	var area := AABB(old.origin, Vector3.ZERO).grow(RINGS * STEP + span + offset_xz.length())
	# Project obstacles once. Offset the upper footprints so both checks
	# can use the root position even when the crown leans to one side.
	var lower: Array[Rect2] = []
	var upper: Array[Rect2] = []
	for wall in _walls:
		if wall.end.y <= old.origin.y + 0.34 or wall.position.y > top or not wall.intersects(area):
			continue
		var rect := Rect2(wall.position.x, wall.position.z, wall.size.x, wall.size.z)
		if wall.position.y < maxf(old.origin.y + 1.2, bottom):
			lower.append(rect.grow(radius))
		if wall.end.y > bottom:
			rect.position -= offset_xz
			upper.append(rect)
	for ring in RINGS:
		var steps := maxi(1, ring * 8)
		for step in steps:
			var offset := Vector2.from_angle(TAU * step / steps) * (ring * STEP)
			var root := old.origin + Vector3(offset.x, 0, offset.y)
			if not _clear(Vector2(root.x, root.z), lower, upper, span * span):
				continue
			if ring == 0 or _allowed(root, old.origin, radius, lanes, pad):
				return root
	return null


static func _clear(at: Vector2, lower: Array[Rect2], upper: Array[Rect2], span_squared: float) -> bool:
	for rect in lower:
		if rect.has_point(at):
			return false
	for rect in upper:
		if at.distance_squared_to(at.clamp(rect.position, rect.end)) < span_squared:
			return false
	return true


func _allowed(root: Vector3, old: Vector3, radius: float, lanes: Array, pad: Rect2) -> bool:
	var at := Vector2(root.x, root.z)
	for other in _roots:
		if other != old and root.distance_to(other) < radius + 0.9:
			return false
	for lane: Rect2 in lanes:
		if lane.grow(radius).has_point(at):
			return false
	if pad.has_area():
		return pad.grow(-radius).has_point(at)
	for floor_box in _floors:
		if absf(root.y - floor_box.end.y) > 0.05:
			continue
		var rect := Rect2(floor_box.position.x, floor_box.position.z, floor_box.size.x, floor_box.size.z)
		if rect.grow(-maxf(radius, 0.9)).has_point(at):
			return true
	return false
