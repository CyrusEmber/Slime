extends SceneTree
## Stage 4.3. Exercise the actual solver clock, not a second CPU integrator.
const Adapter := preload("res://scripts/environment/island_shallows.gd")
const Shallow := preload("res://scripts/environment/crest_shallow.gd")
const DX := 0.125
const SIDE := 128
var rd: RenderingDevice
var failed := false


func _initialize() -> void:
	_run.call_deferred()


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


func _observe(raw: PackedFloat32Array, slope: float, tick: int, metrics: Dictionary) -> bool:
	if raw.size() != SIDE * SIDE * 4:
		return false
	var change := 0.0
	for cell in SIDE * SIDE:
		var i := 4 * cell
		var x := (cell % SIDE + 0.5 - SIDE / 2) * DX
		var rest := clampf(-x * slope, 0.0, 2.0)
		var h := raw[i]
		var v := Vector2(raw[i + 1], raw[i + 2])
		if not is_finite(h) or h < -0.000001 or not v.is_finite() or not is_finite(raw[i + 3]):
			return false
		change += h - rest
		metrics.drift = maxf(metrics.drift, absf(h - rest))
		metrics.speed = maxf(metrics.speed, v.length())
		if cell / SIDE != SIDE / 2:
			continue
		if rest == 0.0 and h >= 0.001:
			metrics.front = maxf(metrics.front, x)
		if cell % SIDE == SIDE / 2 - 8:
			metrics.trace.append(h - rest)
			metrics.peak = maxf(metrics.peak, absf(h - rest))
			if tick > 300:
				metrics.late = maxf(metrics.late, absf(h - rest))
	metrics.change = change * DX * DX
	return true


func _run() -> void:
	rd = RenderingServer.create_local_rendering_device()
	if not rd:
		quit(1)
		return
	for slope in [0.1, 0.2]:
		for fps in [30, 60]:
			_beach(slope, fps, false)
			_beach(slope, fps, true)
	# An incident trough alone must not extract water from a closed shelf.
	_beach(0.2, 60, false, true)
	_beach(0.2, 60, true, true)
	_channel()
	_check_tile_reset()
	rd.free()
	print("PASS_stage4=", not failed)
	quit(int(failed))


func _sync() -> void:
	rd.submit()
	rd.sync()


func _check_tile_reset() -> void:
	# Flood a high shelf that was entirely excluded, then dry it again.
	var adapter := Adapter.new()
	var pixels := PackedVector4Array()
	pixels.resize(SIDE * SIDE)
	pixels.fill(Vector4(0.75, 0, 0, 0))
	if not adapter.create_input(rd, pixels, SIDE * DX):
		failed = true
		adapter.close()
		return
	var solver := adapter.solver
	var source := _incident(0.0)
	if not solver.bind_incident(source):
		failed = true
		adapter.close()
		rd.free_rid(source)
		return
	for level in [0.0, 1.0, 0.0, 5.0]:
		solver.step(source, 0.02, level, true)
		solver.step(source, 0.02, level, false)
		_sync()
		var commands := rd.buffer_get_data(solver._commands).to_int32_array()
		var middle := (SIDE / 2 * SIDE + SIDE / 2) * 4
		var state := rd.texture_get_data(solver.state[0], 0).to_float32_array()
		var display := rd.texture_get_data(solver.state[2], 0).to_float32_array()
		var total := (SIDE / 8) * (SIDE / 8)
		if level == 0.0 and (commands[0] != 0 or commands[4] != 0 or state[middle] != 0.0):
			push_error("Dry plateau was not retired")
			failed = true
		# State stores liquid depth. Display stores surface offset and the bed above the deep limit.
		if level == 1.0 and (commands[0] != total or commands[4] != total \
				or not is_equal_approx(state[middle], 0.25) or not is_zero_approx(display[middle]) \
				or not is_equal_approx(display[middle + 1], 1.75) or display[middle + 3] <= 0.0):
			push_error("Flooded tiles did not rejoin the simulation")
			failed = true
		if level == 5.0 and (commands[4] != 0 or display[middle + 3] != 0.0):
			push_error("Deep tiles with no shallow influence were published")
			failed = true
		print("PLATEAU level=", level, " physics=", commands[0], " display=", commands[4])
	adapter.close()
	rd.free_rid(source)


func _check_mainland_flow(adapter: Adapter) -> void:
	adapter.solver.prepare_flow(adapter.incoming)
	_sync()
	var data := rd.texture_get_data(adapter.solver.flow, 0).to_float32_array()
	if data.size() < SIDE * SIDE * 4:
		push_error("Missing mainland flow layer")
		failed = true
		return
	var peak := 0.0
	for x in range(1, SIDE - 1):
		var i := 4 * (SIDE / 2 * SIDE + x)
		var flow := Vector2(data[i + 1], data[i + 2])
		# The published components live on the east and north faces. A
		# shoreline face can still carry water from its wet neighbour.
		var dry_x := data[i] < 0.001 and data[i + 4] < 0.001
		var dry_z := data[i] < 0.001 and data[i + 4 * SIDE] < 0.001
		if not flow.is_finite() or (dry_x and flow.x != 0.0) or (dry_z and flow.y != 0.0):
			push_error("Invalid or dry-face current at column %d" % x)
			failed = true
			return
		peak = maxf(peak, flow.length())
	print("MAINLAND peak current=", peak)
	if peak <= 0.0:
		push_error("Missing current during mainland run-up and drainage")
		failed = true


func _beach(slope: float, fps: int, forced: bool, mainland := false) -> void:
	var adapter := Adapter.new()
	adapter.solver.track_balance = true
	var pixels := PackedVector4Array()
	for z in SIDE:
		for x in SIDE:
			pixels.append(Vector4((x + 0.5 - SIDE / 2) * DX * slope, 0, 1, 0))
	if not adapter.create_input(rd, pixels, SIDE * DX):
		failed = true
		adapter.close()
		return
	var solver := adapter.solver
	solver.set_mainland(mainland)
	var still := _incident(-0.08 if mainland else 0.0)
	var pulse := _incident(0.08)
	if not solver.bind_incident(pulse) or not solver.bind_incident(still):
		failed = true
	if not forced:
		solver._params.encode_float(36, 0.0) # Closed fixture, no drainage.
	var metrics := {"trace": [], "front": 0.0, "peak": 0.0, "late": 0.0, "speed": 0.0, "drift": 0.0, "change": 0.0}
	var peak_front_time := 0.0
	var source := adapter.incoming
	var duration := 0.0
	var ledger := PackedFloat32Array()
	for block in (60 if forced else 20):
		# Pulse ends at 0.4 s. One 200 ms frame replaces twelve ordinary frames.
		var frames := 1 if fps == 60 and block == 5 else fps / 5
		adapter.incoming = pulse if forced and block < 2 else still
		for frame in frames:
			var dt := 0.2 / frames
			duration += dt
			adapter.prepare(0, true, dt)
			adapter.step(dt)
		_sync()
		var raw := rd.texture_get_data(solver.state[0], 0).to_float32_array()
		var before: float = metrics.front
		if block < 20 and not _observe(raw, slope, (block+1)*20, metrics):
			failed = true
			break
		if metrics.front > before:
			peak_front_time = duration
		if mainland and forced and block in [1, 19]:
			_check_mainland_flow(adapter)
		if block == 19:
			var flags := rd.buffer_get_data(solver._activity).to_int32_array()
			var tiles := (SIDE / 8) * (SIDE / 8)
			var idle := flags.slice(tiles, 2 * tiles).count(1)
			if idle == 0 or idle == tiles:
				push_error("Expected both dry and active tiles on the beach")
				failed = true
				break
			ledger = rd.buffer_get_data(solver.balance).to_float32_array()
			var display := rd.texture_get_data(solver.state[2], 0).to_float32_array()
			if ledger.size() != SIDE * SIDE * 4 or display.size() != raw.size():
				failed = true
				break
			for x in SIDE:
				var i := 4 * (SIDE / 2 * SIDE + x)
				# The rendered trough must follow the wet gauge used by _observe.
				if mainland and forced and x == SIDE / 2 - 8:
					print("MAINLAND trough gauge=", metrics.trace.back(), " surface=", display[i])
					if display[i] >= 0.0 or display[i] <= pixels[x].x:
						push_error("Expected a submerged gauge with surface below still water")
						failed = true
				if mainland and display[i] < -2.0:
					push_error("Empty height escaped into the surface at column %d" % x)
					failed = true
				if not is_finite(display[i]) or not is_equal_approx(display[i + 1], pixels[x].x + 2.0) \
						or display[i + 2] != 0 or display[i + 3] != raw[i + 3]:
					push_error("Invalid beach output at column %d" % x)
					failed = true
					break
	adapter.incoming = source
	var budget := Vector4.ZERO
	for i in range(0, ledger.size(), 4):
		budget += Vector4(ledger[i],ledger[i+1],ledger[i+2],ledger[i+3]) * DX * DX
	if mainland and forced:
		var trace: Array = metrics.trace
		if trace.is_empty() or trace.max() <= 0.0 or trace.back() >= 0.0:
			push_error("Expected mainland run-up followed by a trough below still water")
			failed = true
		print("MAINLAND shelf=", trace)
	metrics.erase("trace")
	var steps := roundi((duration - solver._time_to_simulate) / Shallow.DT)
	print("COAST ", slope, " fps=", fps, " pulse=", forced, " steps=", steps, " ", metrics,
			" front_s=", peak_front_time, " budget=", budget,
			" residual=", metrics.change - budget.dot(Vector4.ONE))
	if steps != (1200 if forced else 400) or not budget.is_finite():
		failed = true
	if not forced and (metrics.drift >= 0.0001 or metrics.speed >= 0.0001 or budget != Vector4.ZERO):
		push_error("Closed shelf moved without a positive incident wave")
		failed = true
	if forced and metrics.front <= 0.0:
		failed = true
	# Check the same run-up after 30 Hz batches and the delayed 60 Hz frame.
	var expected := 1.1875 if slope == 0.1 else 0.5625
	if forced and not mainland and absf(metrics.front - expected) > DX:
		push_error("Run-up changed by more than one cell on slope %s at %d Hz" % [slope, fps])
		failed = true
	adapter.close()
	rd.free_rid(still)
	rd.free_rid(pulse)


func _channel() -> void:
	# Analytic reach, separate from the package terrain review. A raised bed
	# constricts the reach, then a central island divides it into two arms.
	const N := 256
	const PITCH := 0.0625
	var pixels := PackedVector4Array()
	var levels := PackedFloat32Array()
	for z in N:
		for x in N:
			var u := (x + 0.5 - N/2) * PITCH
			var v := absf((z + 0.5 - N/2) * PITCH)
			var width := 1.6 - 0.7 * maxf(0.0, 1.0 - absf(u+2.0)/1.5)
			var bank := clampf((v-width) * 2.0, 0.0, 1.0)
			var rock := clampf((0.65 - Vector2(u-1.5,v).length()) * 4.0, 0.0, 1.0)
			var ground := 0.4 - 0.04*u + maxf(bank, rock)
			pixels.append(Vector4(ground,0,0,0))
			levels.append(1.05 if u < -5 and v < 1.6 else 0.0)
	var coast := []
	for friction in [0.02, 0.1]:
		var adapter := Adapter.new()
		adapter.river_levels = levels
		if not adapter.create_input(rd, pixels, N * PITCH):
			failed = true
			adapter.close()
			return
		var solver := adapter.solver
		var off := _incident(0)
		if not solver.bind_incident(off):
			failed = true
		solver.advance(adapter.incoming, 0, true)
		for block in 24:
			solver.advance(adapter.incoming, 60)
			_sync()
			if block in [11, 17, 23] and friction == 0.1:
				var raw := rd.texture_get_data(solver.state[0], 0).to_float32_array()
				var flow := PackedFloat32Array()
				for col in [64, 96, 152, 192]:
					var q := Vector2.ZERO
					for z in N:
						var i: int = (z*N + col)*4
						var vx := raw[i+1]
						var h := raw[i] if vx >= 0 else raw[i+4]
						q[int(z >= N/2)] += vx*h*PITCH
					flow.append(q.x+q.y)
					if col == 152:
						var obstacle := raw[(N/2*N + col)*4]
						print("SPLIT ", block+1, " arms=", q, " rock_h=", obstacle)
						if block == 23 and (q.x <= 0 or q.y <= 0 or obstacle >= 0.001):
							failed = true
				print("REACH ", block+1, " m3_s=", flow)
				for q in flow:
					if not is_finite(q) or (block == 23 and q <= 0):
						failed = true
		# The two coasts start from identical forcing and friction history.
		solver._params.encode_float(24, friction)
		solver.advance(off, 12)
		_sync()
		var state := rd.texture_get_data(solver.state[0], 0).to_float32_array()
		var speed := 0.0
		var depth := 0.0
		for i in range(0, state.size(), 4):
			speed += state[i] * Vector2(state[i+1], state[i+2]).length()
			depth += state[i]
		coast.append(speed / maxf(0.000001, depth))
		adapter.close()
		rd.free_rid(off)
	print("COAST_SPEED low/high friction=", coast)
	if not (coast[0] > coast[1] and coast[1] > 0):
		failed = true
