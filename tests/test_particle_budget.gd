extends SceneTree

const Runtime := preload("res://scripts/activity/runtime.gd")
const Budget := preload("res://scripts/activity/particles.gd")
const Burst := preload("res://scripts/slime_forms/impact_burst.gd")
var _ok := true


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, passed: bool) -> void:
	print("PASS_", label, "=", passed)
	_ok = _ok and passed


func _run() -> void:
	var world := Node3D.new()
	var runtime := Runtime.new()
	root.add_child(world)
	runtime.attach(world)
	var pool: Budget = runtime.particles
	var owner := Node.new()
	world.add_child(owner)
	var grid := pool.register(owner, Budget.Tier.CONTACT, 1156)
	var field := pool.register(owner, Budget.Tier.WEATHER, 22400)
	var fire := pool.register(owner, Budget.Tier.LOCAL, 256)
	_check("full_quality", pool.used == pool.requested and field.granted == 22400)
	pool.configure(16384)
	_check("near_first", grid.granted == 1156 and fire.granted == 256 and field.granted >= 8000
			and pool.used == pool.limit and pool.throttled > 0)
	var count := pool.allocations
	pool.resize(field, field.demand)
	_check("unchanged", pool.allocations == count)
	pool.resize_pair(grid, 0, field, 11200)
	_check("single_field", pool.allocations == count + 1 and grid.granted == 0 and field.granted == 11200)
	_check("stage", runtime.request({"particle_limit": 64}) and pool.limit > 64)
	await physics_frame
	await process_frame
	_check("limit", pool.limit == 64 and pool.used == 64 and fire.granted == 64)
	var impact := Node.new()
	world.add_child(impact)
	var cue := pool.register(impact, Budget.Tier.HIT, 97)
	_check("protected", cue.granted == 97 and pool.used == 97 and pool.metrics().overflow == 33
			and field.granted == 0 and fire.granted == 0)
	impact.free()
	_check("restore", pool.used == 64 and pool.protected == 0 and fire.granted == 64)
	owner.free()
	_check("one_owner_many_claims", pool.used == 0 and pool.requested == 0)
	runtime.undo()
	await physics_frame
	await process_frame
	_check("undo", pool.limit == runtime.profile.particle_limit and pool.limit > 64)

	var single := _hit(world, 0)
	var batch := single._drops
	_check("hit", pool.protected == 7 and batch.visible_instance_count == 7 and single._glint.visible)
	single.queue_free()
	await process_frame
	var next := _hit(world, 1)
	_check("clear_and_reuse", next._drops == batch and next._age < 0.02 and pool.reused == 1
			and batch.visible_instance_count == 7 and next._velocities.size() == 7)
	var concurrent := _hit(world, 2)
	_check("live_distinct", concurrent._drops != batch and pool.protected == 14)
	next.queue_free()
	concurrent.queue_free()
	await process_frame
	var control := Node3D.new()
	root.add_child(control)
	var original := PackedFloat32Array()
	var pooled := PackedFloat32Array()
	for step in 68:
		for host: Node in ([world, control] if step % 2 else [control, world]):
			var hits: Array[Burst] = []
			var start := Time.get_ticks_usec()
			for n in 6:
				hits.append(_hit(host, n))
			var elapsed := Time.get_ticks_usec() - start
			if step >= 4:
				if host == control:
					original.append(elapsed)
				else:
					pooled.append(elapsed)
			for hit in hits:
				hit.queue_free()
		await process_frame
	original.sort()
	pooled.sort()
	_check("bounded", pool.protected == 0 and pool.metrics().pooled == 6 and pool.reused >= 384)
	print("PARTICLE_CPU six_hits_us=", original[32], " pooled_us=", pooled[32],
			" p95_us=", original[60], "/", pooled[60], " ", pool.metrics())
	control.free()
	world.free()
	_check("release", pool.metrics().pooled == 0 and pool.used == 0)
	_check("particle_budget", _ok)
	quit(0 if _ok else 1)


func _hit(parent: Node, index: int) -> Burst:
	var burst := Burst.new(&"counter")
	parent.add_child(burst)
	burst.start(Vector3.RIGHT * index, Vector3.UP, 0.75, null)
	return burst
