extends SceneTree
## Priority changes must never duplicate a batch or reject an old slot purely for its age.
const Scheduler := preload("res://scripts/gen/world_load.gd")
const Parts := preload("res://scripts/gen/kingdom_parts.gd")
const Capital := preload("res://scripts/gen/kingdom_cache.gd")
const Recipe := preload("res://scripts/gen/capital_recipe.gd")


func _recipe_roundtrip(scratch: String) -> bool:
	var folder := scratch.path_join("recipe-roundtrip-%d" % Time.get_ticks_usec())
	if DirAccess.make_dir_absolute(folder) != OK:
		return false
	var generator := Recipe.Commoners.new()
	if not generator.furniture_pool():
		return false
	var first := Recipe.new()
	var next := Recipe.new()
	first.prepare(generator, folder, 54321, true, 4.0)
	next.prepare(generator, folder, 54321, true, 4.0)
	print("RECIPE cold=", first.elapsed_usec, " save=", first.save_usec, " warm=", next.elapsed_usec)
	if first.hit or not next.hit or first.kit.motion == next.kit.motion:
		return false
	for pair in [[first.kit, next.kit], [first.parcel, next.parcel]]:
		var a := Recipe._snapshot(pair[0])
		var b := Recipe._snapshot(pair[1])
		for key in a:
			if a[key] != b[key]:
				print("Recipe mismatch ", key)
				return false
		if pair[0].solid_chunks() != pair[1].solid_chunks():
			return false
		for key in pair[0]._groups:
			var original: Dictionary = pair[0]._groups[key]
			var restored: Dictionary = pair[1]._groups[key]
			if original.get("joints", {}).keys() != restored.get("joints", {}).keys():
				print("Joint order mismatch ", key)
				return false
			if original.mesh.get_aabb() != restored.mesh.get_aabb():
				print("Mesh mismatch ", key)
				return false
	var baseline := Recipe._snapshot(first.kit)
	first.kit.static_cache = Capital.new(folder, 54321)
	next.kit.static_cache = Capital.new(folder, 54321)
	first.kit._draw_groups()
	next.kit._draw_groups()
	if not next.kit.static_cache.batch_hit:
		print("Batch reuse failed")
		return false
	var file_name := ""
	for name in DirAccess.get_files_at(folder):
		if name.begins_with("capital-recipe-"):
			file_name = name
			break
	if file_name.is_empty():
		return false
	var file := FileAccess.open(folder.path_join(file_name), FileAccess.WRITE)
	if not file:
		return false
	file.store_string("truncated")
	file.close()
	var repaired := Recipe.new()
	repaired.prepare(generator, folder, 54321, true, 4.0)
	if repaired.hit or Recipe._snapshot(repaired.kit) != baseline:
		return false
	return true


func _fixtures(folder: String, shift: float) -> Dictionary:
	var kit := Parts.new()
	kit.playable = true
	kit.static_cache = Capital.new(folder, 54321)
	var joint := Parts.Motion.Joint.new()
	for i in 360:
		kit._moving = joint if i % 31 == 0 else null
		kit._box(Vector3(i * 0.2 + shift, 0, i % 6), Vector3.ONE, Color.TAN)
	var solids := kit.solid_chunks()
	var batches := kit._draw_groups()
	var draw := {}
	for key in batches:
		draw[key] = [batches[key].poses, batches[key].tints]
	var slots := []
	for piece in joint.pieces:
		slots.append([piece.group, piece.index])
	return {"solids": solids, "draw": draw, "slots": slots,
			"hit": [kit.static_cache.collision_hit, kit.static_cache.batch_hit]}


func _cache_roundtrip(folder: String) -> bool:
	var cold := _fixtures(folder, 0)
	var warm := _fixtures(folder, 0)
	var changed := _fixtures(folder, 1)
	return cold.hit == [false, false] and warm.hit == [true, true] and changed.hit == [false, false] \
			and cold.draw.size() > 1 and cold.draw == warm.draw and cold.slots == warm.slots \
			and cold.solids == warm.solids and cold.solids != changed.solids


func _initialize() -> void:
	var scheduler := Scheduler.new()
	var old := {"at": [0, 1, 0], "children": []}
	var passed := scheduler._summary(old) and not scheduler._summary({"at": [0, NAN, 0], "children": []})
	var limit := 123 + Scheduler.LOADING_BATCH_USEC
	passed = passed and not scheduler.batch_due(123, limit - 1) and scheduler.batch_due(123, limit)
	var east := Vector2(220, 0)
	var west := -east
	scheduler.origin(Vector3(-220, 0, 0))
	passed = passed and scheduler.nearer(west, east)
	scheduler.landing = Vector3(220, 0, 0)
	scheduler.origin(Vector3.ZERO)
	passed = passed and scheduler.nearer(east, west)
	scheduler.landing = Vector3.ZERO
	var delivered := []
	for center in [east, west, Vector2.ZERO, Vector2(600, 0)]:
		scheduler.queue_detail(center, delivered.append.bind(center))
	scheduler._commit_nearby(Vector2.ZERO, Vector2.ZERO)
	passed = passed and delivered == [Vector2.ZERO]
	scheduler._commit_nearby(Vector2.ZERO, Vector2(64, 0))
	passed = passed and delivered == [Vector2.ZERO, east]
	scheduler._commit_nearby(Vector2.ZERO, Vector2(-64, 0))
	scheduler._commit_nearby(Vector2(600, 0), Vector2(600, 0))
	passed = passed and delivered == [Vector2.ZERO, east, west, Vector2(600, 0)]
	passed = passed and scheduler._queued.is_empty() and scheduler.committed == 3
	scheduler.free()
	var args := OS.get_cmdline_user_args()
	if args.size() == 2 and args[0] == "cache":
		passed = passed and _cache_roundtrip(args[1])
		passed = passed and _recipe_roundtrip(args[1])
	print("PASS_world_load=", passed)
	quit(0 if passed else 1)
