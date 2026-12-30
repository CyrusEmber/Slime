extends RefCounted

## Only single-output jobs whose input was already committed can leave the
## regional worker. The buildings, contacts and interactive parts stay real.
const Remote := preload("res://scripts/activity/remote.gd")
const Runtime := preload("res://scripts/activity/runtime.gd")


class Job:
	var site: int
	var kind: String
	var version: int
	var output: String
	var at: Vector3
	var duration: float
	var store: SlimeECS
	var entity := 0
	var left: float:
		get:
			return store.read(entity, &"order_left") if entity else left
	var elapsed := 0.0:
		get:
			return store.read(entity, &"order_elapsed") if entity else elapsed
	var finished := false
	var item: Node3D
	var state := {}


var _region: Node
var _bag: Node3D
var _next := 0
var _pending: Dictionary[int, Job] = {}
var _away := Remote.new()
var _owners: Dictionary[int, Node] = {}
var _working: Dictionary[int, bool] = {}
var _store: SlimeECS
var _query := 0
var _owner_id := 0
var settled := 0
var transferred := 0
var batching := false
var resident := false


func _init(region: Node, bag: Node3D) -> void:
	_region = region
	_bag = bag
	_region.set_physics_process(false)
	attach_orders()


func attach_orders() -> void:
	if _query or OS.get_environment("SLIME_ECS_ORDERS") != "1":
		return
	var runtime := Runtime.find(_region)
	if not runtime or not runtime.entities.has_method(&"step_order"):
		return
	_store = runtime.entities
	_owner_id = _region.get_instance_id()
	var writes := [&"order_left", &"order_elapsed"]
	_query = _store.compile_query([&"region"] + writes, [], [], [], writes)
	for job: Job in _pending.values():
		_acquire(job)


func _publish(job: Job) -> void:
	_next += 1
	job.version = _next
	_pending[job.site] = job
	_away.invalidate()
	_acquire(job)


func _acquire(job: Job) -> void:
	if _query and not job.finished:
		job.entity = _store.spawn({&"region": _owner_id, &"order_left": job.left, &"order_elapsed": job.elapsed})
		if job.entity:
			job.store = _store
			job.left = 0.0
			job.elapsed = 0.0


func _release(job: Job) -> void:
	if not job.entity:
		return
	var handle := job.entity
	job.left = job.store.read(handle, &"order_left")
	job.elapsed = job.store.read(handle, &"order_elapsed")
	job.entity = 0
	job.store.destroy(handle)
	job.store = null


func release_orders() -> void:
	if _query:
		for job: Job in _pending.values():
			_release(job)
		_query = 0
		_store = null


func active() -> bool:
	return is_instance_valid(_region) and _region.is_inside_tree()


## Pay the region traversal only when work can be shared. Registration is
## event-driven, so a single remote site never scans idle neighbours.
func working(site: int, worker: Node, busy: bool) -> void:
	if _owners.get(site) != worker:
		return
	if busy:
		_working[site] = true
	else:
		_working.erase(site)
	batching = _working.size() > 1 or _region.is_physics_processing()


func _remote(at: Vector3, center: Vector3) -> bool:
	if resident or center.distance_squared_to(at) <= Remote.Schedule.FAR_SQ:
		return false
	var camera := _bag.get_viewport().get_camera_3d()
	if not camera:
		return true
	return Remote.outside(at, center, camera.global_position, camera.get_frustum())


## A site may be regenerated while a job is in the world table. An old
## worker must never take the result or overwrite the replacement's clock.
func bind_worker(site: int, kind: String, worker: Node) -> Job:
	_owners[site] = worker
	var job: Job = _pending.get(site)
	if job and job.kind != kind:
		cancel(job)
		job = null
	working(site, worker, job.left > 0 if job else false)
	if job:
		_region.set_physics_process(true)
	return job


func transfer(site: int, kind: String, worker: Node, output: String, at: Vector3,
		left: float, center: Vector3, unloading := false) -> Job:
	if left <= 0 or _pending.has(site) or not _owners.has(site) \
			or _owners[site] != worker or (not unloading and not _remote(at, center)):
		return null
	var job := Job.new()
	job.site = site
	job.kind = kind
	job.output = output
	job.at = at
	job.left = left
	job.duration = left
	_publish(job)
	batching = true
	transferred += 1
	_region.set_physics_process(true)
	return job


func detach(job: Job, worker: Node, state: Dictionary) -> void:
	if _pending.get(job.site) != job or _owners.get(job.site) != worker:
		return
	job.state = state
	_owners.erase(job.site)
	_refresh()


func cancel(job: Job, worker: Node = null) -> void:
	if worker and _owners.get(job.site) != worker:
		return
	if _pending.get(job.site) == job:
		_release(job)
		_pending.erase(job.site)
		_away.invalidate()
		_refresh()


## A completed detached order is retained for its owner, without a per-step
## poll or another output. Binding the site wakes that single delivery.
func _refresh() -> void:
	for job: Job in _pending.values():
		var worker: Node = _owners.get(job.site) as Node
		if not job.finished or (is_instance_valid(worker) and worker.is_inside_tree()):
			_region.set_physics_process(true)
			return
	_region.set_physics_process(false)
	batching = _working.size() > 1


func detached(site: int) -> Job:
	var job: Job = _pending.get(site)
	return job if job and not job.state.is_empty() else null


## Restore uses a new identity. A callback carrying the previous job can
## neither deliver it nor cancel its replacement, even at the same site.
func restore_detached(site: int, row: Dictionary, loose: Array) -> void:
	var previous := detached(site)
	if not previous or previous.kind != row.kind:
		return
	var job := Job.new()
	job.site = site
	job.kind = previous.kind
	job.output = previous.output
	job.at = previous.at
	var item: Node = loose[int(row.item)] if row.item >= 0 else null
	if row.kind == "mill":
		job.left = row.grinding
		job.state = {"travel": row.travel, "rest": row.rest, "harvest": item, "stock": {}}
		for kind in row.stock:
			var pair: Array = row.stock[kind]
			job.state.stock[kind] = [loose[int(pair[0])] if pair[0] >= 0 else null, pair[1]]
	else:
		job.left = row.remaining
		job.item = item
		job.state = {"progress": row.progress, "away": row.away, "spent": row.spent}
	job.duration = job.left
	job.finished = job.left <= 0
	_release(previous)
	_publish(job)
	if job.finished:
		_working.erase(site)
	else:
		_working[site] = true
		batching = true
	_refresh()


func step(delta: float) -> void:
	if _pending.is_empty() or not is_instance_valid(_bag.player.body):
		return
	var center: Vector3 = _bag.player.body.body_center()
	var camera := _bag.get_viewport().get_camera_3d()
	var eye := camera.global_position if camera else Vector3.INF
	var jobs := _away.prepare(_pending)
	var visible := _away.waking(Transform3D.IDENTITY, center, eye, camera)
	for i in jobs.size():
		var job: Job = jobs[i]
		if _pending.get(job.site) != job:
			continue
		var worker: Node = _owners.get(job.site) as Node
		var attached := is_instance_valid(worker) and worker.is_inside_tree() and not worker.is_queued_for_deletion()
		if not job.finished and (not attached or (not resident and not visible.has(i))):
			# Use exactly the resident fixed-step subtraction, including the
			# last partial step. No wall time, geometric query or new input.
			var prior := job.left
			var status := -1
			if job.entity:
				status = _store.step_order(_query, _owner_id, job.entity, delta)
				if status == 0:
					continue
				if status < 0 and _store.read(job.entity, &"region") != _owner_id:
					push_error("Production order lost its region at site %d" % job.site)
					continue
				_release(job)
			if status < 0:
				job.left = maxf(0.0, job.left - delta)
				job.elapsed += delta
				if job.left > 0.0:
					continue
			job.item = _bag.add_item(job.output, job.at)
			if not job.item:
				# Save and retry the paid last step, including on a detached site.
				job.left = prior
				job.elapsed -= delta
				continue
			job.finished = true
			settled += 1
			_working.erase(job.site)
			if not attached:
				if job.kind != "mill":
					job.state.spent = true
				_refresh()
		if attached:
			cancel(job)
			worker.resume_production(job)
