extends "res://tests/batch_case.gd"

const Kit := preload("res://scripts/gen/kingdom_parts.gd")
const Rig := Kit.Motion
const Pool := preload("res://scripts/activity/pose_pool.gd")
const DT := 1.0 / 60.0

var _ok := true


class Reference extends Rig:
	func advance(delta: float, wind_speed: float) -> void:
		if awaiting_batches:
			return
		time += delta
		# Integrate the hub angle so a wind change cannot jump the blades.
		rotation = fposmod(rotation + delta * clampf(wind_speed * 0.2, 0.0, 1.22), TAU)
		for actor in workers:
			actor.update_pose = not actor.pose_sleeping and (actor.pose_interval == 0.0 or time >= actor.next_pose)
			if actor.update_pose:
				actor.boots.clear()
				actor.next_pose = time + actor.pose_interval
		for joint in joints:
			if joint.worker and (awaiting_workers or not joint.worker.update_pose):
				continue
			joint.pose = joint.rest * _motion(joint)
			if joint.parent:
				joint.pose = joint.parent.pose * joint.pose
			if joint.worker and joint.action == Action.BOOT:
				joint.worker.boots.append(joint.pose)
			for piece in joint.pieces:
				piece.mesh.set_instance_transform(piece.index, joint.pose * piece.local)


func _check(label: String, good: bool) -> void:
	print("PASS_", label, "=", good)
	_ok = _ok and good


func _initialize() -> void:
	_run.call_deferred()


func _build(host: Node3D, rig: Rig, count: int) -> void:
	var kit := Kit.new()
	kit.motion = rig
	kit.playable = true
	for i in count:
		kit._figure(Vector3(i % 8, 0, i / 8), i * 15, Kit.WINE, i % 7, 0.95 + i * 0.001)
	kit.attach(host)
	rig.bind(host)


func _same(reference: Rig, rig: Rig) -> bool:
	for i in rig.workers.size():
		if reference.workers[i].boots != rig.workers[i].boots:
			return false
	for i in rig.joints.size():
		if rig.joints[i].pose != reference.joints[i].pose:
			return false
	return true


func _benchmark(rig: Rig, pool: Pool, mode: int) -> float:
	for i in rig.workers.size():
		var actor := rig.workers[i]
		actor.moving = mode in [1, 2]
		actor.pose_sleeping = mode == 3
		actor.feet = 0.93 + (i % 10) * 0.07 if mode == 1 else 0.94 + i * 0.001
		actor.pose_interval = 0.0
		if pool:
			pool.assign(actor, Pool.Priority.ASLEEP if actor.pose_sleeping else Pool.Priority.NEAR)
	rig.advance(DT, 0.0)
	var samples := PackedFloat64Array()
	for n in 5:
		var begin := Time.get_ticks_usec()
		for step in 50:
			rig.advance(DT, 0.0)
		samples.append((Time.get_ticks_usec() - begin) / 50.0)
	samples.sort()
	return samples[2]


func _measure(count: int) -> void:
	var old_site := Node3D.new()
	var site := Node3D.new()
	root.add_child(old_site)
	root.add_child(site)
	var reference := Reference.new()
	var rig := Rig.new()
	_build(old_site, reference, count)
	_build(site, rig, count)
	var pool := Pool.new()
	pool.configure(count)
	for actor in rig.workers:
		pool.assign(actor, Pool.Priority.NEAR)
	var exact := true
	for step in 30:
		for source: Rig in [rig, reference]:
			for i in count:
				var actor := source.workers[i]
				actor.moving = step >= 6 and step < 23
				actor.feet = 0.63 + (i % 3) * 0.042 + step * 0.213
				actor.body.origin = Vector3(0.0, 0.01, 0.15 * clampi(step - 6, 0, 17))
				actor.activity = &"meal" if step > 16 else &"work"
			source.advance(DT, 0.2)
		exact = exact and _same(reference, rig)
	_check("rig_and_contact_%d" % count, exact and rig.stationary_skips > 0 and rig.shared_strides > 0)
	var samples := rig.sampled
	var shared := rig.shared_strides
	for mode in 4:
		var raw := _benchmark(reference, null, mode)
		var cached := _benchmark(rig, pool, mode)
		print("POSE n=", count, " mode=", mode, " us=", raw, " cached=", cached)
	print("GAIT n=", count, " samples=", samples, " shared=", shared,
			" transform_payload=", count * 5 * 48, " bytes")
	pool.configure(2)
	var a := rig.workers[0]
	var b := rig.workers[1]
	var c := rig.workers[2]
	for actor in rig.workers:
		actor.pose_sleeping = false
		actor.moving = false
		actor.pose_interval = 2.0 * DT
		pool.assign(actor, Pool.Priority.VISIBLE)
	shared = rig.shared_strides
	var recycled := a.detail
	_check("capacity", pool.metrics().in_use == 2 and c.detail == null and b.detail != null)
	rig.advance(DT, 0.0)
	c.moving = true
	c.feet = 0.3
	pool.assign(c, Pool.Priority.CRITICAL)
	_check("takeover", c.detail == recycled and c.detail.gait.is_empty() and not c.detail.stationary
			and a.detail == null and a.next_pose == 0.0)
	pool.assign(b, Pool.Priority.CRITICAL)
	pool.assign(a, Pool.Priority.CRITICAL)
	b.moving = true
	b.feet = c.feet
	a.moving = true
	for actor: Rig.Worker in [a, b, c]:
		actor.pose_interval = 0.0
	rig.advance(DT, 0.0)
	_check("independent", rig.shared_strides == shared and a.boots.size() == 2 and pool.bypassed == 1)
	pool.release(c)
	pool.assign(a, Pool.Priority.NEAR)
	_check("renewal", a.detail == recycled and not c.detail and c.priority == Pool.Priority.ASLEEP)
	a.moving = false
	rig.advance(DT, 0.0)
	_check("steady", a.detail.stationary)
	rig.bind(site)
	_check("rebind", not a.detail.stationary)
	rig.advance(DT, 0.0)
	var old := a.boots.duplicate()
	a.pose_sleeping = true
	a.body.origin.x += 0.75
	rig.advance(DT, 0.0)
	_check("sleep", old == a.boots)
	a.pose_sleeping = false
	rig.advance(DT, 0.0)
	_check("wake", old != a.boots and a.boots.size() == 2)
	pool.configure(0)
	_check("unload", a.detail == null and b.detail == null and pool.metrics().in_use == 0)
	old_site.free()
	site.free()


func _run() -> void:
	_measure(4)
	_measure(48)
	_check("resident_poses", _ok)
	_case_done(0 if _ok else 1)
