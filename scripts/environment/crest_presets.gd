@tool
extends RefCounted
## Store local tuning separately from the imported Unity data. Never decode objects.
const VERSION := 1
const SLOTS := 5


static func path_for(host: RefCounted, slot: int) -> String:
	return slot_path(host.sample_name, slot)


static func slot_path(renderer: String, slot: int) -> String:
	return "user://crest510_%s_%d.bin" % [renderer, slot + 1]


static func snapshot(host: RefCounted) -> Dictionary:
	return {"version": VERSION, "source": host.package_hash, "sample": host.sample_name,
			"selected": host.selected, "tuning": host.tuning.duplicate(true),
			"inputs": host.area_inputs.duplicate(true)}


static func _matches(value: Variant, template: Variant) -> bool:
	if template is Dictionary:
		if not value is Dictionary or value.size() != template.size():
			return false
		for key in template:
			if not value.has(key) or not _matches(value[key], template[key]):
				return false
		return true
	if template is Array:
		if not value is Array or value.size() != template.size():
			return false
		for i in template.size():
			if not _matches(value[i], template[i]):
				return false
		return true
	if template is int or template is float or template is bool:
		if value is bool:
			return true
		return (value is int or value is float) and is_finite(value)
	if template is Color:
		return value is Color and Vector4(value.r, value.g, value.b, value.a).is_finite()
	return value == template


static func restore(host: RefCounted, record: Variant) -> bool:
	if not record is Dictionary or record.get("version") != VERSION:
		return false
	if record.get("source") != host.package_hash or record.get("sample") != host.sample_name:
		return false
	var id = record.get("selected")
	if not id is String or not record.get("inputs") is Array:
		return false
	var template: Dictionary = host.original.duplicate(true)
	if host.has_fft:
		if id == host.STORM_WAVES:
			template.spectrum = host.storm.spectrum
		elif host.spectra.has(id):
			template.spectrum = host.spectra[id]
		else:
			return false
	elif id != "":
		return false
	var values = record.get("tuning")
	# Existing v1 slots predate the UnderwaterRenderer camera controls.
	if values is Dictionary and values.get("camera") is Dictionary and template.has("camera"):
		values = values.duplicate(true)
		for key in ["environment", "weight", "culling", "limit"]:
			if template.camera.has(key) and not values.camera.has(key):
				values.camera[key] = template.camera[key]
	if not _matches(values, template) or bool(values.storm) != (id == host.STORM_WAVES):
		return false
	if not host.set_inputs(record.inputs):
		return false
	host.selected = id
	host.tuning = values.duplicate(true)
	host.apply_tuning()
	return true


static func save(host: RefCounted, slot: int) -> Error:
	if slot < 0 or slot >= SLOTS:
		return ERR_INVALID_PARAMETER
	return write_slot(host.sample_name, slot, snapshot(host))


static func write_slot(renderer: String, slot: int, data: Dictionary) -> Error:
	if slot < 0 or slot >= SLOTS or not renderer.is_valid_filename() or data.get("sample") != renderer:
		return ERR_INVALID_PARAMETER
	var path := slot_path(renderer, slot)
	var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if not file:
		return FileAccess.get_open_error()
	file.store_var(data, false)
	file.flush()
	var result := file.get_error()
	file.close()
	if result != OK:
		return result
	return DirAccess.rename_absolute(path + ".tmp", path)


static func load_slot(host: RefCounted, slot: int) -> bool:
	if slot < 0 or slot >= SLOTS:
		return false
	return restore(host, read_slot(host.sample_name, slot))


static func read_slot(renderer: String, slot: int) -> Dictionary:
	if slot < 0 or slot >= SLOTS or not renderer.is_valid_filename():
		return {}
	var file := FileAccess.open(slot_path(renderer, slot), FileAccess.READ)
	if not file or file.get_length() > 1048576:
		return {}
	var data = file.get_var(false)
	if not data is Dictionary or data.get("version") != VERSION or data.get("sample") != renderer:
		return {}
	return data
