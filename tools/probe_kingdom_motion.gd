extends "res://tools/probe_kingdom_lights.gd"

## Move across two shots with one abrupt camera cut. Use --frames=<scratch>
## for an optional numbered PNG sequence. Timings exclude readback and reference.
var _sets: Array[RID] = []
var _old_eye: Vector3
var _old_forward: Vector3
var _slot := 0
var _mode := 2
var _params: PackedByteArray


func _ray_source() -> String:
	var declarations := HEADER.replace("uvec4 mode;", "uvec4 mode; vec4 old_eye, old_forward;")
	var common := RAY.substr(0, RAY.find("void main()"))
	var shader := FileAccess.get_file_as_string("res://tools/kingdom_restir.glslinc")
	return declarations + common + shader + "\nvoid main() { motion_main(); }"


func _bind(shader: RID, buffers: Array) -> bool:
	var size := SIZE.x * SIZE.y * 64
	var a := _keep(rd.storage_buffer_create(size))
	var b := _keep(rd.storage_buffer_create(size))
	var scratch := _keep(rd.storage_buffer_create(size))
	_sets.append(_uniforms(shader, buffers + [a, scratch, b]))
	_sets.append(_uniforms(shader, buffers + [b, scratch, a]))
	return _sets[0].is_valid() and _sets[1].is_valid()


func _pass(stage: int, mode: int) -> void:
	_params.encode_u32(36, mode)
	_params.encode_u32(44, stage)
	rd.buffer_update(settings, 0, _params.size(), _params)
	var list := rd.raytracing_list_begin()
	rd.raytracing_list_bind_raytracing_pipeline(list, pipeline)
	rd.raytracing_list_bind_uniform_set(list, _sets[_slot], 0)
	rd.raytracing_list_trace_rays(list, 0, sbt, SIZE.x, SIZE.y, 1)
	rd.raytracing_list_end()
	rd.submit()
	rd.sync()


func _frame(eye: Vector3, target: Vector3, frame: int) -> float:
	var look := eye.direction_to(target)
	_params = PackedFloat32Array([eye.x, eye.y, eye.z, tan(deg_to_rad(31.0)),
			look.x, look.y, look.z, 0.0]).to_byte_array()
	_params.append_array(PackedInt32Array([256, _mode, frame, 0]).to_byte_array())
	_params.append_array(PackedFloat32Array([_old_eye.x, _old_eye.y, _old_eye.z, 0,
			_old_forward.x, _old_forward.y, _old_forward.z, 0]).to_byte_array())
	_old_eye = eye
	_old_forward = look
	var start := Time.get_ticks_usec()
	_pass(0, _mode)
	if _mode >= 2:
		_pass(1, _mode)
	if _mode == 3:
		_pass(2, _mode)
		_pass(3, _mode)
	return (Time.get_ticks_usec() - start) / 1000.0


func _compare(data: PackedFloat32Array, frame: int) -> float:
	_pass(0, 0)
	var reference := rd.buffer_get_data(output).to_float32_array()
	if data.size() != SIZE.x * SIZE.y * 4 or reference.size() != data.size():
		return INF
	var sum := 0.0
	var error := 0.0
	var temporal := 0.0
	var spatial := 0.0
	for j in range(0, data.size(), 4):
		var value := data[j]
		if value < 0.0 or not is_finite(value):
			return INF
		sum += reference[j] * reference[j]
		error += (value - reference[j]) * (value - reference[j])
		temporal += data[j + 1]
		spatial += data[j + 2]
	if sum <= 0.0 or (_mode >= 2 and (spatial <= 0.0 or (frame == 0) != (temporal == 0.0))):
		push_error("Invalid history acceptance or empty frame")
		return INF
	var relative := sqrt(error / sum)
	print("RAY frame=", frame, " L2=", relative, " temporal=", temporal, " spatial=", spatial)
	return relative


func _trace() -> bool:
	var frames := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--frames="):
			frames = arg.trim_prefix("--frames=")
		if arg == "--single":
			_mode = 1
		if arg == "--denoise":
			_mode = 3
	var times := []
	var errors := []
	for i in 90:
		var frame := i % 45
		var eye := EYE if i < 45 else Vector3(5.8, 1.55, 18.0)
		var target := AIM if i < 45 else Vector3(6.68, 0.86, 14.91)
		eye.x += (smoothstep(0.0, 44.0, frame) - 0.5) * 1.4
		times.append(_frame(eye, target, frame))
		var measure := frame in [0, 12, 22, 34, 44]
		if measure or not frames.is_empty():
			var data := rd.buffer_get_data(output).to_float32_array() if measure else PackedFloat32Array()
			_pass(4, _mode)
			var bytes := rd.buffer_get_data(output)
			if bytes.size() != SIZE.x * SIZE.y * 16:
				return false
			var image := Image.create_from_data(SIZE.x, SIZE.y, false, Image.FORMAT_RGBAF, bytes)
			image.convert(Image.FORMAT_L8)
			if not frames.is_empty() and image.save_png(frames.path_join("%04d.png" % i)) != OK:
				return false
			if measure:
				if image.save_png(directory.path_join("view_%02d.png" % i)) != OK:
					return false
				var error := _compare(data, frame)
				if not is_finite(error):
					return false
				errors.append(error)
		_slot = 1 - _slot
	times.sort()
	print("RAY mode=", _mode, " median=", times[44], " p95=", times[85],
			" mean_L2=", errors.reduce(func(a, b): return a + b, 0.0) / errors.size())
	return true
