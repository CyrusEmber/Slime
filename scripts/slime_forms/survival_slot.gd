extends RefCounted

## Only a fully decoded, compatible snapshot may replace the recovery copy.
const VERSION := 2
const COUNT := 3
const MAX_BYTES := 8 * 1024 * 1024
var path: String
var recovered := false
var _validate: Callable


func _init(folder: String, validate: Callable, index := 0) -> void:
	path = folder.path_join("survival.save" if index == 0 else "survival_%d.save" % (index + 1))
	_validate = validate


func exists() -> bool:
	return FileAccess.file_exists(path) or FileAccess.file_exists(path + ".bak")


func read() -> Dictionary:
	recovered = false
	var data := _read(path)
	if data.is_empty():
		data = _read(path + ".bak")
		recovered = not data.is_empty()
	return data


func _read(source: String) -> Dictionary:
	if not FileAccess.file_exists(source):
		return {}
	var file := FileAccess.open(source, FileAccess.READ)
	if not file or file.get_length() < 67 or file.get_length() > MAX_BYTES:
		return {}
	var digest := file.get_buffer(64).get_string_from_ascii()
	if file.get_8() != 10:
		return {}
	var payload := file.get_buffer(file.get_length() - file.get_position()).get_string_from_utf8()
	if digest != payload.sha256_text():
		return {}
	var decoded := JSON.new()
	if decoded.parse(payload) != OK or not decoded.data is Dictionary:
		return {}
	var data: Dictionary = decoded.data
	# The original single-file journal did not store a world or a timestamp.
	# Migrate in memory only. Opening the menu must never rewrite a save.
	if data.get("version") == 1:
		data.saved_at = FileAccess.get_modified_time(source) * 1000
		data.played = 0.0
	elif data.get("version") != VERSION:
		return {}
	if not _validate.call(data):
		return {}
	return data


func timestamp(data: Dictionary) -> int:
	return int(data.get("saved_at", 0))


func write(data: Dictionary, replace := false) -> bool:
	data.version = VERSION
	data.saved_at = int(Time.get_unix_time_from_system() * 1000)
	var payload := JSON.stringify(data, "", true, true)
	var pending := path + ".tmp"
	var backup := path + ".bak"
	var file := FileAccess.open(pending, FileAccess.WRITE)
	if not file:
		return false
	file.store_string(payload.sha256_text() + "\n" + payload)
	file.flush()
	var error := file.get_error()
	file.close()
	if error != OK or _read(pending).is_empty():
		return false
	if FileAccess.file_exists(path):
		if _read(path).is_empty():
			if DirAccess.remove_absolute(path) != OK:
				return false
		elif DirAccess.rename_absolute(path, backup) != OK:
			return false
	if DirAccess.rename_absolute(pending, path) != OK:
		return false
	if replace and FileAccess.file_exists(backup):
		DirAccess.remove_absolute(backup)
	return true
