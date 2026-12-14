extends SceneTree
## Compare the unmodified beach flux and Shallow Water 1.4.7 on one GPU.
const Shallow := preload("res://scripts/environment/crest_shallow.gd")
const Trial := preload("res://scripts/environment/water_flow.gd")
const DX := 0.125
const BLOCK := 10
var rd: RenderingDevice
var failed := false
var side := 128
var traces := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	rd = RenderingServer.create_local_rendering_device()
	if not rd:
		push_error("A local rendering device is required")
		quit(1)
		return
	var still := _incident(0.0)
	var crest := _incident(0.08)
	for case in [[0.1, false], [0.1, true], [0.2, true]]:
		var bed := _bed(case[0])
		for use_crest in [true, false]:
			if not _measure(bed, still, crest, case[0], case[1], use_crest):
				failed = true
		rd.free_rid(bed)
	if OS.get_cmdline_user_args().has("--edges"):
		for slope in [0.1, 0.2]:
			for size in [128, 256]:
				side = size
				var bed := _bed(slope)
				for use_crest in [true, false]:
					for pulse in [false, true]:
						if not _measure(bed, still, crest, slope, true, use_crest, not pulse):
							failed = true
				rd.free_rid(bed)
			for solver in ["Crest", "FV"]:
				var difference := 0.0
				for i in range(30, 40):
					var a: float = traces[solver][128][0][i] - traces[solver][128][1][i]
					var b: float = traces[solver][256][0][i] - traces[solver][256][1][i]
					difference = maxf(difference, absf(a - b))
				print("EDGE ", solver, " slope=", slope, " late_difference_m=", difference)
	rd.free_rid(crest)
	rd.free_rid(still)
	rd.free()
	print("PASS_shallows_comparison=", not failed)
	quit(int(failed))


func _incident(rise: float) -> RID:
	var format := RDTextureFormat.new()
	format.width = 1
	format.height = 1
	format.texture_type = RenderingDevice.TEXTURE_TYPE_2D_ARRAY
	format.array_layers = 2
	format.format = RenderingDevice.DATA_FORMAT_R32G32B32A32_SFLOAT
	format.usage_bits = RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT
	return rd.texture_create(format, RDTextureView.new(), [
		PackedFloat32Array([0, rise, 0, 0]).to_byte_array(),
		PackedFloat32Array([0, 0, 0, 0]).to_byte_array()])


func _bed(slope: float) -> RID:
	var values := PackedFloat32Array()
	for z in side:
		for x in side:
			values.append((x + 0.5 - side / 2) * DX * slope)
	var format := RDTextureFormat.new()
	format.width = side
	format.height = side
	format.format = RenderingDevice.DATA_FORMAT_R32_SFLOAT
	format.usage_bits = RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT
	return rd.texture_create(format, RDTextureView.new(), [values.to_byte_array()])


func _measure(bed: RID, still: RID, crest: RID, slope: float, forced: bool, use_crest: bool, boundary_only := false) -> bool:
	var shallow := Shallow.new()
	var trial := Trial.new()
	var result: RID
	if use_crest:
		if not shallow.start(rd, bed, (side * DX), 0.0, -0.01 if forced else 0.0) \
				or not shallow.bind_incident(still) or not shallow.bind_incident(crest):
			shallow.close()
			push_error("Shallow pipeline creation failed")
			return false
		shallow.advance(still, 0, true)
		result = shallow.state[0]
	else:
		trial._rd = rd
		trial._size = side
		trial._substeps = BLOCK
		trial._allocate(bed)
		if trial._sets.size() != 4:
			trial._free()
			push_error("Beach pipeline creation failed")
			return false
		result = trial._states[0]
	rd.submit()
	rd.sync()
	var p := PackedFloat32Array([-(side * DX) / 2, -(side * DX) / 2, DX, Shallow.DT, (side * DX), 0, 2, 0])
	p.resize(32)
	var contacts := PackedFloat32Array()
	contacts.resize(20)
	contacts[19] = 1.0
	var metrics := {"trace": [], "front": 0.0, "peak": 0.0, "late": 0.0, "speed": 0.0, "drift": 0.0, "change": 0.0}
	var elapsed := 0
	var ok := true
	for tick in range(0, 400, BLOCK):
		var wave := crest if forced and not boundary_only and tick < 40 else still
		var start := Time.get_ticks_usec()
		if use_crest:
			shallow.advance(wave, BLOCK)
		else:
			trial._dispatch(p, Vector2i.ZERO, 0, Vector2.ZERO, 0, contacts.to_byte_array(), wave)
		rd.submit()
		rd.sync()
		elapsed += Time.get_ticks_usec() - start
		var raw := rd.texture_get_data(result, 0).to_float32_array()
		if not _observe(raw, slope, use_crest, tick + BLOCK, metrics):
			ok = false
			break
	if use_crest:
		var ledger := rd.buffer_get_data(shallow.balance).to_float32_array()
		var totals := Vector4.ZERO
		for i in range(0, ledger.size(), 4):
			totals += Vector4(ledger[i], ledger[i+1], ledger[i+2], ledger[i+3]) * DX * DX
		metrics.pump = totals.x
		metrics.drain = totals.y
		metrics.correction = totals.w
		metrics.residual = metrics.change - totals.dot(Vector4.ONE)
		shallow.close()
	else:
		trial._free()
	if not forced and (metrics.drift >= 0.0001 or metrics.speed >= 0.0001):
		ok = false
	var solver := "Crest" if use_crest else "FV"
	if not traces.has(solver):
		traces[solver] = {}
	traces[solver][side] = traces[solver].get(side, [[], []])
	traces[solver][side][int(boundary_only)] = metrics.trace
	metrics.erase("trace")
	print("SHALLOW ", solver, " side=", side, " boundary_only=", boundary_only, " slope=", slope, " forced=", forced,
			" dispatch_sync_ms=", elapsed / 1000.0, " ", metrics, " valid=", ok)
	if not ok:
		push_error("Shallow comparison exceeded registered limits")
	return ok


func _observe(raw: PackedFloat32Array, slope: float, use_crest: bool, tick: int, metrics: Dictionary) -> bool:
	if raw.size() != side * side * 4:
		return false
	var change := 0.0
	for cell in side * side:
		var i := 4 * cell
		var x := (cell % side + 0.5 - side / 2) * DX
		var rest := clampf(-x * slope, 0.0, 2.0)
		var h := raw[i] if use_crest else raw[i] + rest
		var v := Vector2(raw[i+1], raw[i+2])
		if not is_finite(h) or h < -0.000001 or not v.is_finite() or not is_finite(raw[i+3]):
			return false
		change += h - rest
		metrics.drift = maxf(metrics.drift, absf(h - rest))
		metrics.speed = maxf(metrics.speed, v.length() if use_crest else v.length() / maxf(h, 0.0002))
		if cell / side != side / 2:
			continue
		if rest == 0.0 and h >= 0.001:
			metrics.front = maxf(metrics.front, x)
		if cell % side == side / 2 - 8:
			metrics.trace.append(h - rest)
			metrics.peak = maxf(metrics.peak, absf(h - rest))
			if tick > 300:
				metrics.late = maxf(metrics.late, absf(h - rest))
	metrics.change = change * DX * DX
	return true
