extends "res://tests/test_phase_three.gd"

## All three runs use the same real pickups, deadline clock and station
## recipes. Stop the outer tree so only the specified physics steps elapse.
const STEP := 1.0 / 60.0
var _crops: RefCounted
var _world: RefCounted
var _jobs: RefCounted
var _bag: Node3D
var _mill: Node3D
var _pot: Node3D
var _saw: Node3D
var _plot: RefCounted
var _eye: Camera3D


func _run() -> void:
	seed(2485)
	var entry := current_scene if current_scene else _start_play()
	await _ticks(4)
	paused = true
	var island := entry.get_node("Islet")
	_world = preload("res://scripts/slime_forms/survival_world.gd").new(island.course)
	_jobs = island.valley_region.production
	_bag = island.course.resources
	_crops = _world.crops
	var center: Vector3 = _bag.player.body.body_center()
	_eye = Camera3D.new()
	root.add_child(_eye)
	_eye.global_position = center
	_eye.look_at(center + Vector3.UP, Vector3.FORWARD)
	_eye.make_current()
	for site in island.valley_region.places.values():
		var mill: Node = site.get_node_or_null("Threshing")
		if mill:
			_mill = mill
		var craft: Node = site.get_node_or_null("Workshop")
		if craft and craft.kind == "pottery":
			_pot = craft
		if craft and craft.kind == "timber":
			_saw = craft
	for plot in _world._plots.values():
		if plot.visual.has_node("Heads") and not plot.items.is_empty() and plot.at.distance_to(center) > 80:
			_plot = plot
			break
	if not _plot or not _pot or not _saw or not _mill:
		push_error("Missing village or crop")
		_case_done(1)
		return
	_crops._sync_seats()
	for item in _plot.items:
		_check("plot_harvest", _bag.consume_loose(item))
	_crops.step(0.0)
	var clay: RigidBody3D = _bag.add_item("clay", _pot.to_global(Vector3(0, 0.5, 0.5)))
	clay.linear_velocity = -_pot.global_basis.z
	_pot._fire_clay(clay)
	var oats: RigidBody3D = _bag.add_item("oats", _mill.to_global(_mill.STONE + Vector3.BACK))
	oats.linear_velocity = Vector3.FORWARD
	_mill._feed(oats)
	_saw.progress = _saw.STROKE
	_saw.remaining = 1.0
	_check("inputs_once", clay not in _bag.loose and oats not in _bag.loose
			and _pot.remaining == 2.5 and _mill.grinding == _mill.GRIND and _plot.wait > 3.0)
	var start := _save()
	_failed_output()
	_world.restore(start)
	_order_combinations(start)
	_world.restore(start)
	var args := OS.get_cmdline_user_args()
	var check_cycles := "--check-cycles" in args
	if check_cycles or "--profile-orders" in args:
		await _order_cycles(start, not check_cycles)
		_world.restore(start)
	if check_cycles or "--profile-cycle" in args:
		await _crop_cycles(start, not check_cycles)
		_world.restore(start)
	if not check_cycles and "--profile" in args:
		await _measure(start)
		_world.restore(start)
	var reference := _simulate(false, false)
	_world.restore(start)
	var returning := _simulate(true, false)
	_world.restore(start)
	var saved := _simulate(true, true)
	print("ORDERS reference=", reference.events, " return=", returning.events, " save=", saved.events)
	_check("identical", reference == returning and reference == saved)
	_restored_yields(start)
	_world.restore(start)
	_reentry()
	_world.restore(start)
	_detached_save()
	_world.restore(start)
	_rate()
	_replace_worker()
	_eye.free()
	paused = false
	if not batch_finished.is_valid():
		unload_current_scene()
		for i in 4:
			await process_frame
	print("PASS_region_jobs=", _passed)
	_case_done(0 if _passed else 1)


func _failed_output() -> void:
	var original: Dictionary = _bag.settings.types
	var types := original.duplicate()
	_bag.settings.types = types
	_pot.remaining = STEP
	_mill.grinding = STEP
	types.erase("glazed_ring")
	types.erase("oatcake")
	_pot._fire_pot(STEP)
	_mill._physics_process(STEP)
	_check("local_retry", _pot.remaining == STEP and not _pot.spent and _mill.grinding == STEP)
	types.oatcake = original.oatcake
	_mill._physics_process(STEP)
	_check("mill_recovered", _mill.grinding == 0)
	_pot.remaining = STEP
	var host: Node = _pot.get_parent()
	host.remove_child(_pot)
	var count: int = _jobs.settled
	_jobs.step(STEP)
	var job: RefCounted = _jobs.detached(_pot._site)
	_check("unpaid_output", job and not job.finished and job.left == STEP and not job.state.spent
			and job.item == null and _jobs.settled == count)
	_bag.settings.types = original
	var snapshot := _save()
	_world.restore(snapshot)
	_jobs.step(STEP)
	_jobs.step(STEP)
	host.add_child(_pot)
	_pot.bind_production(_jobs, _pot._site)
	_jobs.step(STEP)
	_check("retried_once", _pot.spent and _bag.is_loose(_pot.reward) and _jobs.settled == count + 1)


func _save() -> Dictionary:
	var data: Dictionary = JSON.parse_string(JSON.stringify(_world.capture(), "", true, true))
	_check("valid_snapshot", _world.valid(data))
	return data


func _production(delta: float) -> void:
	_jobs.step(delta)
	_mill._physics_process(delta)
	_saw._physics_process(delta)
	_pot._physics_process(delta)


func _simulate(unload: bool, reload_game: bool) -> Dictionary:
	_jobs.resident = not unload
	_crops.resident = not unload
	if unload:
		_check("release_growth", _crops.unload_growth(_plot) and not _plot.visual
				and not _crops._growing.has(_plot.order))
		_check("dormant_entity", _crops._plots.resolve_key("crop/" + _plot.identity) == _plot.entity
				and _crops._plots.has_component(_plot.entity, &"dormant"))
	var count: int = _jobs.settled
	var due := {}
	for tick in range(1, 181):
		_production(STEP)
		_crops.step(STEP)
		if _saw.spent:
			due.get_or_add("timber", tick)
		if _mill.grinding == 0:
			due.get_or_add("mill", tick)
		if _pot.spent:
			due.get_or_add("pottery", tick)
		if tick == 30:
			_check("one_owner", _jobs._pending.size() == (3 if unload else 0))
			var snapshot := _save()
			var old_job: RefCounted = _pot._job
			var old_generation: int = _plot.generation
			var work: float = _plot.wait
			_check("frozen_clock", _plot.wait == work and snapshot.plots.has(_plot.identity)
					and is_equal_approx(snapshot.sites[str(_pot._site)].remaining, _pot.remaining))
			if reload_game:
				_world.restore(snapshot)
				_check("stale_event", not _crops.resume_growth(_plot.identity, old_generation)
						and is_equal_approx(_plot.wait, work) and _jobs._pending.is_empty())
				_check("second_departure", _crops.unload_growth(_plot))
				_pot.resume_production(old_job)
				_check("old_order_dropped", is_equal_approx(_pot.remaining, snapshot.sites[str(_pot._site)].remaining))
	_check("settled", _jobs._pending.is_empty() and _jobs.settled - count == (3 if unload else 0)
			and _pot.reward in _bag.loose and _saw.reward in _bag.loose)
	due["left_ms"] = roundi(_plot.wait * 1000.0)
	if unload:
		var generation: int = _plot.generation
		_check("return", _crops.resume_growth(_plot.identity, generation)
				and not _crops.resume_growth(_plot.identity, generation)
				and _plot.visual.get_node("Heads").visible)
		_check("resident_entity", not _crops._plots.has_component(_plot.entity, &"dormant")
				and _crops._plots.read(_plot.entity, &"plot_order") == _plot.order)
		_check("second_unload", _crops.unload_growth(_plot))
	_crops.step(_plot.wait)
	_crops.step(0.0)
	_check("single_harvest", _plot.items.size() == _plot.kinds.size() and _plot.wait == 0
			and _plot.visual and _crops.dormant_count() == 0)
	var inventory := {}
	for item in _bag.loose:
		inventory[item.kind] = inventory.get(item.kind, 0) + 1
	return {"events": due, "inventory": inventory, "id": _plot.identity,
			"saw": _saw.reward.position, "pot": _pot.reward.position}


func _restored_yields(snapshot: Dictionary) -> void:
	_crops._sync_seats()
	var owners := {}
	for plot in _world._plots.values():
		for item in plot.items:
			owners[item] = [plot, item.entity]
	_world.restore(snapshot)
	_crops._sync_seats()
	# Reuse by kind can move a physical pickup to another plot. Its previous
	# handle must fail, and the successful harvest must update only its new plot.
	for plot in _world._plots.values():
		for item in plot.items:
			if not owners.has(item) or owners[item][0] == plot:
				continue
			var previous: RefCounted = owners[item][0]
			var original: Array = previous.items.duplicate()
			var changed: int = _crops._dirty.committed
			_check("restored_stale_pick", not _bag.hold_loose(item, self, owners[item][1])
					and not _crops._dirty.pending())
			_check("restored_pick", _bag.hold_loose(item, self, item.entity)
					and (not _crops.notify_seats or (item._seat == plot and _crops._dirty.pending())))
			_crops._sync_seats()
			_check("restored_plot", _crops._dirty.committed == changed + 1 and item not in plot.items
					and not item._seat and previous.items == original)
			_check("restored_release", _bag.return_held(item, self))
			return
	_check("missing_reused_yield", false)


func _reentry() -> void:
	_jobs.resident = false
	for i in 10:
		_production(STEP)
	var left: float = _pot.remaining
	if _jobs._query:
		var old: int = _pot._job.entity
		var store: RefCounted = _jobs._store
		var elapsed: float = _pot._job.elapsed
		_jobs.release_orders()
		_check("orders_detach", old != 0 and not store.alive(old) and _pot.remaining == left
				and _pot._job.elapsed == elapsed)
		_jobs.attach_orders()
		_check("orders_rebind", _pot._job.entity != old and store.alive(_pot._job.entity)
				and _pot.remaining == left and _pot._job.elapsed == elapsed)
	_eye.global_position = _pot.global_position
	_production(STEP)
	_check("near", not _pot._job and is_equal_approx(_pot.remaining, left - STEP))
	_eye.global_position = _bag.player.body.body_center()
	_production(STEP)
	_check("away", _pot._job != null)
	var host: Node = _pot.get_parent()
	host.remove_child(_pot)
	for i in 180:
		_jobs.step(STEP)
	_check("worker_removed", _pot._job.finished and _pot._job.item in _bag.loose)
	host.add_child(_pot)
	_pot.bind_production(_jobs, _pot._site)
	_jobs.step(STEP)
	_check("worker_return", _pot.spent and not _pot._job and _pot.reward in _bag.loose)
	var after := _save()
	_world.restore(after)
	_check("no_duplicate", _pot.spent and _bag.loose.count(_pot.reward) == 1 and _jobs._pending.is_empty())
	_pot.reward = null
	_pot.spent = false
	_pot.remaining = 0.5
	_production(STEP)
	_check("single_resident", not _pot._job and not _jobs.batching)
	host.remove_child(_pot)
	_check("forced_transfer", _pot._job != null and _jobs.batching)
	_jobs.step(0.25)
	host.add_child(_pot)
	_pot.bind_production(_jobs, _pot._site)
	_jobs.step(0.25)
	_check("detached_settlement", _pot.spent and _pot.reward in _bag.loose and not _jobs.batching)


func _detached_save() -> void:
	var workers := [_mill, _pot, _saw]
	var hosts := workers.map(func(worker): return worker.get_parent())
	var ids := workers.map(func(worker): return str(worker._site))
	for i in workers.size():
		hosts[i].remove_child(workers[i])
	for i in 30:
		_jobs.step(STEP)
	var old: RefCounted = _pot._job
	var in_flight := _save()
	var region: Node = _jobs._region
	var complete := true
	for id in ids:
		complete = complete and in_flight.sites.has(id)
	_check("detached_all_sites", complete)
	if complete:
		_check("detached_remaining", is_equal_approx(in_flight.sites[ids[0]].grinding, _mill.GRIND - 0.5)
				and is_equal_approx(in_flight.sites[ids[1]].remaining, 2.0)
				and is_equal_approx(in_flight.sites[ids[2]].remaining, 0.5))
	for i in 180:
		_jobs.step(STEP)
	var delivered := _save()
	_check("no_finished_poll", not region.is_physics_processing() and _jobs._pending.size() == 3)
	_check("completed_saved", complete and delivered.sites[ids[1]].spent and delivered.sites[ids[2]].item >= 0)
	_world.restore(in_flight)
	_jobs.cancel(old)
	_check("restore_pending", region.is_physics_processing() and _jobs._pending.size() == 3
			and _jobs._pending[_pot._site] != old and _save().sites == in_flight.sites)
	var count: int = _jobs.settled
	for i in 180:
		_jobs.step(STEP)
	var after := _save()
	_check("restore_yield", after.sites == delivered.sites and _jobs.settled == count + 3
			and after.loose.size() == delivered.loose.size())
	_world.restore(after)
	for i in workers.size():
		hosts[i].add_child(workers[i])
		workers[i].bind_production(_jobs, workers[i]._site)
	_check("woke_bound", region.is_physics_processing())
	_jobs.step(STEP)
	_jobs.step(STEP)
	_check("restored_once", _jobs._pending.is_empty() and _jobs.settled == count + 3
			and _pot.spent and _saw.spent and _pot.reward in _bag.loose and _saw.reward in _bag.loose
			and _mill.grinding == 0 and not region.is_physics_processing())


func _replace_worker() -> void:
	var old := _pot
	var host := old.get_parent()
	var site: int = old._site
	var frame := old.transform
	old.spent = false
	old.remaining = 0.5
	host.remove_child(old)
	var order: RefCounted = old._job
	_jobs.step(0.25)
	_pot = preload("res://scripts/pcg/valley_craft.gd").new()
	_pot.name = "Workshop"
	_pot.transform = frame
	host.add_child(_pot)
	_pot.setup("pottery", _world.island._material_library, _bag)
	_pot.bind_production(_jobs, site)
	old.remaining = 0
	old.free()
	_check("rebind_with_remaining", _pot._job == order and is_equal_approx(_pot.remaining, 0.25)
			and _jobs._pending.get(site) == order)
	var count: int = _jobs.settled
	_jobs.step(0.25)
	_check("replacement_delivery", _pot.spent and _pot.reward in _bag.loose
			and _jobs.settled == count + 1 and not _jobs._pending.has(site) and not _jobs._working.has(site))


func _rate() -> void:
	var family: Node3D = _world.family
	var source: Dictionary = family.catalog.structures.mycelium_bed
	var bed: RefCounted = _crops.plant_plot(source, _plot.at + Vector3.RIGHT, false)
	bed.wait = 8.0
	_check("bed_unload", _crops.unload_growth(bed))
	_crops.step(2.0)
	_crops.mill_culture = true
	_crops.step(2.99)
	_check("rate_rescale", bed.items.is_empty() and is_equal_approx(bed.wait, 0.02))
	_crops.step(0.01)
	_check("rate_maturity", bed.items.size() == bed.kinds.size() and bed.wait == 0)


func _select_stations(mask: int) -> int:
	if not (mask & 1):
		_mill.grinding = 0
	if not (mask & 2):
		_pot.remaining = 0
	if not (mask & 4):
		_saw.remaining = 0
	return int(bool(mask & 1)) + int(bool(mask & 2)) + int(bool(mask & 4))


func _order_combinations(snapshot: Dictionary) -> void:
	var native := OS.get_environment("SLIME_ECS_ORDERS") == "1"
	var store: RefCounted = _crops._plots
	var query: int = store.compile_query([&"order_left", &"order_elapsed"])
	var before: int = store.count(query)
	for mask in 8:
		_world.restore(snapshot)
		var count := _select_stations(mask)
		_jobs.resident = false
		_production(STEP)
		var expected := count if count > 1 else 0
		_check("active_orders_%d" % mask, _jobs._pending.size() == expected
				and store.count(query) == before + (expected if native else 0))
		for job in _jobs._pending.values():
			_check("order_owner", (job.entity != 0) == native and (not native or job.store == store))
		var initial := [_mill.grinding, _pot.remaining, _saw.remaining]
		_production(STEP)
		_check("order_path_%d" % mask, _jobs._pending.size() == expected
				and store.count(query) == before + (expected if native else 0))
		for job in _jobs._pending.values():
			_check("order_elapsed", job.elapsed == STEP and (not native or (job.entity
					and store.read(job.entity, &"order_elapsed") == STEP)))
		var current := [_mill.grinding, _pot.remaining, _saw.remaining]
		for i in 3:
			_check("one_subtraction", current[i] == maxf(0.0, initial[i] - STEP))
		# Return before any station finishes. The worker advances this tick,
		# the outgoing order keeps the elapsed time of the remote tick alone.
		var outgoing: Array = _jobs._pending.values()
		var settled: int = _jobs.settled
		_jobs.resident = true
		_production(STEP)
		var returned := [_mill.grinding, _pot.remaining, _saw.remaining]
		_check("order_return_%d" % mask, _jobs._pending.is_empty() and store.count(query) == before
				and not _mill._job and not _pot._job and not _saw._job and _jobs.settled == settled)
		for job in outgoing:
			_check("returned_clock", not job.entity and job.elapsed == STEP and not job.finished)
		for i in 3:
			_check("one_worker_step", returned[i] == maxf(0.0, current[i] - STEP))
		_jobs.resident = false
		_production(STEP)
		_check("order_depart_again_%d" % mask, _jobs._pending.size() == expected
				and store.count(query) == before + (expected if native else 0))
		for job in _jobs._pending.values():
			_check("fresh_order", job not in outgoing and job.elapsed == 0.0)
		_world.restore(snapshot)
		_check("order_release", _jobs._pending.is_empty() and store.count(query) == before)


## Compare identical station transfers. Include the first transfer, final partial
## step, item creation and worker handback. The old --profile changes residency.
func _order_cycles(snapshot: Dictionary, timed: bool) -> void:
	var query: int = _jobs._query
	if not query:
		_check("order_cycles_require_native", false)
		return
	var reverse := "--reverse" in OS.get_cmdline_user_args()
	_jobs.resident = false
	for mask in 8:
		var reference := []
		for pair in (18 if timed else 1):
			var order := "ABBA" if (pair % 2 == 0) != reverse else "BAAB"
			var totals := [0, 0]
			for arm in order:
				_world.restore(snapshot)
				# Flush the previous world's queued item removals outside the timed interval.
				await process_frame
				var count := _select_stations(mask)
				var side := int(arm == "B")
				_jobs._query = query if side else 0
				var before: int = _jobs.settled
				var start := Time.get_ticks_usec() if timed else 0
				for frame in 180:
					_production(STEP)
				if timed:
					totals[side] += Time.get_ticks_usec() - start
				var result := [_mill.grinding, _pot.remaining, _saw.remaining, _pot.spent, _saw.spent,
						_jobs.settled - before, _bag.loose.size()]
				if reference.is_empty():
					reference = result
				_check("order_cycle_%d" % mask, _jobs._pending.is_empty() and result == reference
						and _jobs.settled - before == (count if count > 1 else 0))
			if pair >= 2:
				print("ORDER_CYCLE ", JSON.stringify([mask, order, totals]))
	_jobs._query = query


## Keep the real crop deadline. Only the selected plot leaves the active view.
func _crop_cycles(snapshot: Dictionary, timed: bool) -> void:
	var reverse := "--reverse" in OS.get_cmdline_user_args()
	var reference := []
	for pair in (18 if timed else 1):
		var order := "ABBA" if (pair % 2 == 0) != reverse else "BAAB"
		var totals := [0, 0]
		for arm in order:
			_world.restore(snapshot)
			var side := int(arm == "B")
			_crops.resident = not side
			if timed:
				await RenderingServer.frame_post_draw
			else:
				await process_frame
			var steps := ceili(_plot.wait / _plot.rate / STEP) + 1
			var start := Time.get_ticks_usec() if timed else 0
			var released: bool = side and _crops.unload_growth(_plot)
			var harvest := -1
			var early_wake := false
			for tick in steps:
				_crops.step(STEP)
				if side and _plot.visual and _plot.items.is_empty():
					early_wake = true
				if harvest == -1 and not _plot.items.is_empty():
					harvest = tick
			_crops.resident = true
			_crops.step(STEP)
			if timed:
				totals[side] += Time.get_ticks_usec() - start
			var result := [harvest, _plot.wait, _plot.items.size(), _bag.loose.size()]
			if reference.is_empty():
				reference = result
			_check("crop_full_cycle", not early_wake and released == bool(side) and result == reference and harvest >= 0
					and _plot.items.size() == _plot.kinds.size() and _plot.visual and not _crops.dormant_count())
		if pair >= 2:
			print("CROP_CYCLE ", JSON.stringify([_plot.identity, order, totals, reference]))
	_crops.resident = false


func _measure(snapshot: Dictionary) -> void:
	var labels := ["idle", "mill", "pottery", "mill_pottery", "timber", "mill_timber", "pair", "all"]
	for mask in 8:
		var active: String = labels[mask]
		var orders := [[], []]
		var paths := true
		for cycle in 12:
			for mode in [cycle % 2, 1 - cycle % 2]:
				for station in [_mill, _pot, _saw]:
					station._production = _jobs
				_world.restore(snapshot)
				var count := _select_stations(mask)
				_jobs.resident = mode == 0
				for station in [_mill, _pot, _saw]:
					station._production = _jobs if mode else null
				_production(STEP)
				var expected := count if count > 1 else 0
				paths = paths and _jobs._pending.size() == (expected if mode else 0)
				var start := Time.get_ticks_usec()
				for frame in 48:
					_production(STEP)
				orders[mode].append((Time.get_ticks_usec() - start) / 48.0)
		for station in [_mill, _pot, _saw]:
			station._production = _jobs
		_check("order_paths", paths)
		for values in orders:
			values.sort()
		print("PRODUCTION ", active, " busy_us=", orders[0][6], " parked_us=", orders[1][6])
	_world.restore(snapshot)
	var plots: Array = []
	for plot in _world._plots.values():
		if not plot.visual.has_node("Heads") or plot.at.distance_to(_eye.global_position) < 80:
			continue
		for item in plot.items:
			_check("remote_harvest", _bag.consume_loose(item))
		plots.append(plot)
	_crops.resident = true
	_crops.step(0)
	await RenderingServer.frame_post_draw
	for count in [1, 4, 8, plots.size()]:
		for i in plots.size():
			var plot: RefCounted = plots[i]
			if i >= count:
				_crops._growing.erase(plot.order)
			else:
				_crops._growing[plot.order] = plot
		_crops._views.dirty = true
		var timings := [[], []]
		var lod_cost := []
		var unload := []
		var reloads := []
		for cycle in 6:
			for mode in [cycle % 2, 1 - cycle % 2]:
				_crops.resident = true
				_crops.step(0)
				for frame in 3:
					await RenderingServer.frame_post_draw
				var before := Time.get_ticks_usec()
				if mode:
					_crops.resident = false
					for i in count:
						_crops.unload_growth(plots[i])
					unload.append(Time.get_ticks_usec() - before)
				var start := Time.get_ticks_usec()
				for frame in 200:
					_crops.step(0)
				timings[mode].append((Time.get_ticks_usec() - start) / 200.0)
				_check("plot_paths", _crops.dormant_count() == (count if mode else 0))
				if not mode:
					var heads: Array[Node3D] = []
					for i in count:
						var node: Node3D = plots[i].visual.get_node("Heads")
						if node.is_processing():
							heads.append(node)
					start = Time.get_ticks_usec()
					for frame in 200:
						for node in heads:
							node._process(STEP)
					lod_cost.append((Time.get_ticks_usec() - start) / 200.0)
				if mode:
					start = Time.get_ticks_usec()
					_crops.resident = true
					_crops.step(0)
					reloads.append(Time.get_ticks_usec() - start)
		for samples in timings + [unload, reloads, lod_cost]:
			samples.sort()
		print("CROPS count=", count, " resident_us=", timings[0][3], " remote_us=", timings[1][3],
				" depart_us=", unload[3], " return_us=", reloads[3], " lod_us=", lod_cost[3])
	_crops.resident = false
