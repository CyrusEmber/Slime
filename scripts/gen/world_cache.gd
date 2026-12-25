extends RefCounted
## Derived arrays only. Never deserialize objects or trust a size from disk.
const DIGEST_BYTES := 32
var _path := ""
var _key := PackedByteArray()


func _init(folder: String, kind: String, inputs: Array, source := PackedByteArray()) -> void:
	if folder.is_empty():
		return
	_key = _digest(var_to_bytes([kind, Engine.get_version_info().hex, inputs]), source)
	_path = folder.path_join(kind + "-" + _key.hex_encode() + ".bin")


static func _digest(header: PackedByteArray, data: PackedByteArray) -> PackedByteArray:
	var hash_context := HashingContext.new()
	hash_context.start(HashingContext.HASH_SHA256)
	hash_context.update(header)
	if not data.is_empty():
		hash_context.update(data)
	return hash_context.finish()


func read(size: int, limit := 0) -> PackedByteArray:
	if _path.is_empty() or not FileAccess.file_exists(_path):
		return PackedByteArray()
	var file := FileAccess.open(_path, FileAccess.READ)
	if file and size < 0:
		size = file.get_length() - DIGEST_BYTES
		if size <= 0 or size > limit:
			return PackedByteArray()
	if not file or file.get_length() != DIGEST_BYTES + size:
		return PackedByteArray()
	var checksum := file.get_buffer(DIGEST_BYTES)
	var data := file.get_buffer(size)
	if data.size() != size or checksum != _digest(_key, data):
		return PackedByteArray()
	return data


func store(data: PackedByteArray) -> bool:
	if _path.is_empty() or DirAccess.make_dir_recursive_absolute(_path.get_base_dir()) != OK:
		return false
	var pending := "%s.%d.%d.tmp" % [_path, OS.get_process_id(), Time.get_ticks_usec()]
	var file := FileAccess.open(pending, FileAccess.WRITE)
	if not file:
		return false
	file.store_buffer(_digest(_key, data))
	file.store_buffer(data)
	file.flush()
	var ok := file.get_error() == OK and file.get_length() == DIGEST_BYTES + data.size()
	file.close()
	if ok and DirAccess.rename_absolute(pending, _path) == OK:
		return true
	DirAccess.remove_absolute(pending)
	return false
