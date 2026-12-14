extends "res://tools/compare_shallows.gd"
## Stage 4.3. Exercise the actual solver clock, not a second CPU integrator.
const Adapter := preload("res://scripts/environment/island_shallows.gd")


func _run() -> void:
	rd = RenderingServer.create_local_rendering_device()
	if not rd:
		quit(1)
		return
	for slope in [0.1, 0.2]:
		for fps in [30, 60]:
			_beach(slope, fps, false)
			_beach(slope, fps, true)
	_channel()
	rd.free()
	print("PASS_stage4=", not failed)
	quit(int(failed))


func _sync() -> void:
	rd.submit()
	rd.sync()


func _beach(slope: float, fps: int, forced: bool) -> void:
	var adapter := Adapter.new()
	var pixels := PackedVector4Array()
	for z in side:
		for x in side:
			pixels.append(Vector4((x + 0.5 - side / 2) * DX * slope, 0, 1, 0))
	if not adapter.create_input(rd, pixels, side * DX):
		failed = true
		adapter.close()
		return
	var solver := adapter.solver
	var still := _incident(0)
	var pulse := _incident(0.08)
	if not solver.bind_incident(pulse) or not solver.bind_incident(still):
		failed = true
	if not forced:
		solver._params.encode_float(36, 0.0) # Closed fixture, no drainage.
	var metrics := {"trace": [], "front": 0.0, "peak": 0.0, "late": 0.0, "speed": 0.0, "drift": 0.0, "change": 0.0}
	var last_mark := PackedFloat32Array()
	var fading := 0
	var exposed := 0
	var peak_front_time := 0.0
	var source := adapter.incoming
	var dry_time := 0.0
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
		if block < 20 and not _observe(raw, slope, true, (block+1)*20, metrics):
			failed = true
			break
		if metrics.front > before:
			peak_front_time = duration
		var mark := rd.texture_get_data(adapter.shore, 0).to_float32_array()
		for x in range(side / 2, side):
			var i := (side / 2 * side + x) * 4
			if mark[i] < 0.001 and mark[i+2] > 0:
				exposed += 1
				if dry_time == 0.0:
					dry_time = duration
				if not last_mark.is_empty() and last_mark[i] < 0.001 and last_mark[i+2] > mark[i+2]:
					fading += 1
		last_mark = mark
		if block == 19:
			ledger = rd.buffer_get_data(solver.balance).to_float32_array()
	adapter.incoming = source
	var budget := Vector4.ZERO
	for i in range(0, ledger.size(), 4):
		budget += Vector4(ledger[i],ledger[i+1],ledger[i+2],ledger[i+3]) * DX * DX
	metrics.erase("trace")
	var steps := roundi((duration - solver._time_to_simulate) / Shallow.DT)
	print("COAST ", slope, " fps=", fps, " pulse=", forced, " steps=", steps, " ", metrics,
			" front_s=", peak_front_time, " dry_s=", dry_time, " exposed=", exposed, " fading=", fading, " budget=", budget,
			" residual=", metrics.change - budget.dot(Vector4.ONE))
	if steps != (1200 if forced else 400) or not budget.is_finite():
		failed = true
	if not forced and (metrics.drift >= 0.0001 or metrics.speed >= 0.0001 or budget != Vector4.ZERO):
		failed = true
	if forced and (fading == 0 or metrics.front <= 0.0):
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
