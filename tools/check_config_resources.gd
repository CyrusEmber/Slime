extends SceneTree

const Catalog := preload("res://scripts/slime_forms/survival_catalog.gd")
const Den := preload("res://data/gameplay/den.tres")
const Course := preload("res://data/world/training_course.tres")


func _initialize() -> void:
	quit(1)
	var path := OS.get_cmdline_user_args()[0]
	var copy := Den.duplicate_deep(Resource.DEEP_DUPLICATE_ALL)
	var original := Den.to_row()
	copy.kiln__firing_seconds += 0.5
	if ResourceSaver.save(copy, path) != OK:
		return
	var loaded := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
	if not loaded or loaded.to_row().kiln.firing_seconds != original.kiln.firing_seconds + 0.5:
		return
	var training := Course.to_row()
	training.spawn[0] += 1.0
	if training.spawn == Course.to_row().spawn or Den.to_row() != original:
		return
	var tables := Catalog.read_tables()
	var other := Catalog.read_tables()
	tables.settings.form_station.recipes.water.volume += 1
	if other.settings.form_station == tables.settings.form_station:
		return
	if not Catalog.new().build(other):
		return
	print("PASS resource save, reload and snapshot isolation")
	quit(0)
