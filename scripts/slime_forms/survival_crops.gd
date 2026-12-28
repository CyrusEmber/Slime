extends RefCounted

const Sounds := preload("res://data/GameAudio.tres")
const Schedule := preload("res://scripts/activity/schedule.gd")
const Remote := preload("res://scripts/activity/remote.gd")
const ViewBatch := preload("res://scripts/activity/view_batch.gd")
const Runtime := preload("res://scripts/activity/runtime.gd")
const BATCH_MIN := 4

## Track real, individually collectible pickups. A display socket never grants a second copy.
const Plot := preload("res://scripts/slime_forms/crop_plot.gd")
var plots: Array[Plot] = []
var quotas: Array[Dictionary] = []
var mill_culture := false:
	set(value):
		if mill_culture == value:
			return
		mill_culture = value
		for plot in plots:
			if plot.cultivated:
				plot.change_rate(growth_rate(plot))
var _catalog: Dictionary
var _bag: Node3D
var _view: Node3D
var _race: Node3D
var _clock := preload("res://scripts/activity/deadlines.gd").new()
var _growing: Dictionary[int, Plot] = {}
var _views := ViewBatch.new()
var batch_growth := OS.get_environment("SLIME_GROWTH_BATCH") != "0"
var _unloaded: Dictionary[String, Plot] = {}
var _away := Remote.new()
var _planes: Array[Plane] = []
var resident := false
var unloads := 0
var returns := 0
var _seated: Array[RigidBody3D] = []
var _last_loose: Array = []
var _owners: Array[Plot] = []
var _dirty := preload("res://scripts/activity/changes.gd").new()
var _sample: Variant
var _runtime: Runtime


func setup(catalog: Dictionary, bag: Node3D, view: Node3D, race: Node3D, origin: Vector3) -> void:
	_catalog = catalog
	_bag = bag
	_runtime = Runtime.find(bag) as Runtime
	_view = view
	_race = race
	for source: Dictionary in catalog.habitats.values():
		add_habitat(source, origin)
		if source.id == "chia" and bag.terrain != null:
			_seed_bank(origin)
	refill()


func _seed_bank(origin: Vector3) -> void:
	var island: Node3D = _bag.terrain
	var source: Dictionary = _catalog.habitats.chia
	var level: float = _bag.water.level
	for side in [1.0, -1.0]:
		var z: float = origin.z + side * 1.35
		var found := false
		for i in 120:
			var x: float = origin.x + i * 0.1
			var depth: float = level - island.height_at(x, z)
			if depth < 0.18 or depth > 0.32:
				continue
			var bank := Vector3(x - 0.8, island.height_at(x - 0.8, z), z)
			if bank.y <= level or bank.y - level > 0.55:
				continue
			found = true
			if side > 0:
				var plot := plant_plot(source, bank, true)
				var seed: RigidBody3D = plot.items.front()
				seed.get_child(1).transform = Transform3D.IDENTITY
				seed.position = Vector3(x, level, z)
				seed.freeze = false
				_check_seats(plot)
			break
		if not found:
			push_error("No reachable shallow bank on side %s" % side)


func add_habitat(source: Dictionary, origin: Vector3) -> void:
	var plant: Dictionary = _catalog.plants[source.plant_id]
	var outputs: Dictionary = _catalog.harvests[source.harvest_id].outputs
	var spots: Array[Vector3] = []
	var sockets := {}
	for point in source.anchors:
		var at := origin + Vector3(point[0], point[1], point[2])
		match source.renewal:
			"contested":
				_view.patch(plant, at, "")
			"shared_quota":
				var patch: Node3D = _view.patch(plant, at - Vector3.UP * 0.16, _bag.item_label("berry"))
				var bush := patch.get_node("Bush")
				for i in int(outputs.berry):
					var spot := at + Vector3.RIGHT.rotated(Vector3.UP, i * TAU / outputs.berry) * 0.22
					spots.append(spot)
					sockets[spot] = _berry_socket(bush, i, outputs.berry)
			"individual":
				plant_plot(source, at, true)
	if not spots.is_empty():
		quotas.append({"spots": spots, "sockets": sockets, "period": source.regrow_seconds, "wait": 0.0})


static func _berry_socket(bush: Node3D, index: int, count: int) -> Vector3:
	var t := float(index) / (count - 1) if count > 1 else 0.5
	var socket: MeshInstance3D = bush.items[roundi(t * (bush.items.size() - 1))]
	return socket.to_global(socket.mesh.get_aabb().get_center())


func plant_plot(source: Dictionary, at: Vector3, ripe: bool, saved := {},
		ground := Callable()) -> Plot:
	var plant: Dictionary = _catalog.plants[source.plant_id]
	var harvest: Dictionary = _catalog.harvests[source.harvest_id]
	var primary: String = harvest.primary_item_id
	var order: Array = harvest.outputs.keys()
	order.erase(primary)
	order.sort()
	order.push_front(primary)
	var kinds := []
	for kind in order:
		for i in int(harvest.outputs[kind]):
			kinds.append(kind)
	var title: String = _bag.item_label(primary) if ripe else ""
	var plot := Plot.new()
	plot.clock = _clock
	plot.order = plots.size()
	plot.id = source.id
	plot.identity = source.id + "/%.3f/%.3f/%.3f" % [at.x, at.y, at.z]
	plot.plant = plant
	plot.at = at
	plot.primary = primary
	plot.kinds = kinds
	plot.phase = Schedule.phase(hash([source.id, at]))
	plot.cluster = plant.shape == "cluster"
	plot.cultivated = source.get("behavior") == "bed"
	plot.period = source.regrow_seconds
	plot.duration = saved.get("duration", plant.growth_seconds)
	plot.ground = ground
	plot.visual = _view.patch(plant, at, title, ground.is_valid())
	plots.append(plot)
	plot.rate = growth_rate(plot)
	plot.wait = saved.get("wait", 0.0 if ripe else plant.growth_seconds)
	if saved.is_empty() and plot.cultivated and not ripe:
		Sounds.play_at(_bag, "plant_bed", at)
	_show_harvest(plot)
	_restore(plot)
	return plot


func _fruit(kind: String, at: Vector3) -> RigidBody3D:
	var pickup: RigidBody3D = _bag.add_item(kind, at)
	pickup.freeze = true
	return pickup


func step(delta: float) -> void:
	_sample = null
	_planes.clear()
	for group in quotas:
		group.wait -= delta
		if group.wait <= 0.0:
			_refill_group(group)
	_clock.now += delta
	# Ownership changes have priority. An emptied socket begins regrowing
	# now, without consuming the step which detached the last pickup.
	_sync_seats()
	var key := _clock.pop_due()
	while key >= 0:
		var plot := plots[key]
		if plot.sprout_pending and plot.deadline > _clock.now + 1e-9:
			plot.sprout_pending = false
			_clock.schedule(key, plot.deadline)
			Sounds.play_at(_bag, "sprout", plot.at)
		elif plot.items.is_empty():
			_harvest(plot, true)
		key = _clock.pop_due()
	# Cosmetic work cannot generate harvests. Hidden plots retain deadlines.
	if not _unloaded.is_empty():
		_resume_visible()
	if _growing.is_empty():
		if not _views.members.is_empty():
			_views.bind([])
		return
	var meter := _runtime.audit.growth if _runtime and _runtime.audit else null
	if batch_growth and _growing.size() >= BATCH_MIN and RenderingServer.get_rendering_device():
		if not _sample:
			_sample = _bag.observe_environment()
		if _sample.camera_id:
			var start := Time.get_ticks_usec() if meter else 0
			_collect_growth()
			var ready := Time.get_ticks_usec() if meter else 0
			var sent := _apply_growth(_views) if _views.count else 0
			if meter:
				meter.run_us += Time.get_ticks_usec() - ready
				meter.schedule_us += ready - start
				meter.visits += _views.members.size()
				meter.batches += int(_views.count > 0)
				meter.due += _views.count
				meter.delivered += sent
				for i in _views.count:
					meter.wakes += _views.resumed[i]
					meter.max_gap = maxi(meter.max_gap, roundi(_views.elapsed[i] * Engine.physics_ticks_per_second))
				for plot: Plot in _views.members:
					meter.levels[plot.view_level] += 1
			return
	if not _views.members.is_empty():
		_views.bind([])
		_views.dirty = true
	for plot: Plot in _growing.values():
		var start := Time.get_ticks_usec() if meter else 0
		var previous := plot.last_growth
		var level := plot.view_level
		var due := plot.visual.is_visible_in_tree() and _show_growth(plot)
		if meter:
			meter.schedule_us += Time.get_ticks_usec() - start
			meter.visits += 1
			meter.levels[plot.view_level] += 1
			meter.wakes += int(plot.view_level < level)
			if due:
				meter.due += 1
				if previous >= 0:
					meter.max_gap = maxi(meter.max_gap, plot.last_growth - previous)
				start = Time.get_ticks_usec()
		if due:
			_view.growth(plot.visual, 1.0 - plot.wait / plot.duration, plot.cluster)
			if meter:
				meter.delivered += 1
				meter.run_us += Time.get_ticks_usec() - start
		elif _sample and plot.hidden_since >= 0 and not resident and _growing.size() + _unloaded.size() >= 4:
			_try_unload(plot, Engine.physics_ticks_per_second)


func _try_unload(plot: Plot, rate: int) -> void:
	# Four distant views save less per step than eight. Allow a longer
	# payback window for the same release and reattachment cost.
	var hold := 8.0 if _growing.size() + _unloaded.size() < 8 else 4.0
	if _sample.tick - plot.hidden_since >= rate and plot.wait > hold * plot.rate \
			and plot.visual.is_visible_in_tree() and _remote(plot):
		unload_growth(plot)


func _collect_growth() -> void:
	if _views.dirty:
		_views.bind(_growing.values())
		var draw := Engine.get_frames_drawn()
		for i in _views.members.size():
			var plot: Plot = _views.members[i]
			_views.visuals[i] = plot.visual
			_views.notifiers[i] = plot.visibility
			# Both backends treat a missing notifier as possibly visible.
			if plot.visibility and draw <= plot.visibility_draw:
				_views.notifiers[i] = null
				_views.dirty = true
	var tick: int = _sample.tick
	var rate := Engine.physics_ticks_per_second
	var growth: Array = _runtime.profile.growth if _runtime else Schedule.GROWTH
	_views.begin(tick, rate)
	var levels := _views.levels(_sample.center, _sample.eye, _sample.get("visibility_known", false))
	for i in levels.size():
		var level := levels[i]
		if level == Schedule.Level.DORMANT:
			continue
		var plot: Plot = _views.members[i]
		if level == plot.view_level:
			if level == Schedule.Level.BACKGROUND:
				if not resident:
					_try_unload(plot, rate)
				continue
			if Schedule.due(tick, plot.phase, growth[level], rate, plot.last_growth):
				_views.enqueue(i, plot.generation, plot.last_growth, false)
			continue
		if level != Schedule.Level.FULL and not plot.visibility:
			plot.watch_visibility()
			_views.dirty = true
		plot.hidden_since = tick if level == Schedule.Level.BACKGROUND else -1
		_views.offer(i, plot.generation, plot.last_growth, plot.phase, growth[level], level < plot.view_level)
		plot.view_level = level


func _apply_growth(batch: ViewBatch) -> int:
	var sent := 0
	var tick: int = _sample.tick
	for i in batch.count:
		var plot: Plot = batch.members[batch.slots[i]]
		if plot.generation != batch.generations[i] or plot.last_growth == tick \
				or _growing.get(plot.order) != plot or not plot.visual.is_visible_in_tree():
			continue
		plot.last_growth = tick
		_view.growth(plot.visual, 1.0 - plot.wait / plot.duration, plot.cluster)
		sent += 1
	return sent


func _remote(plot: Plot) -> bool:
	if _planes.is_empty() and _sample.camera_id:
		var eye := _view.get_viewport().get_camera_3d()
		if not eye or not eye.is_inside_tree():
			return false
		_planes = eye.get_frustum()
	return Remote.outside(_view.to_global(plot.at), _sample.center, _sample.eye, _planes)


## Plot identity, yield, order, rate and deadlines already live on the
## world clock. Release the regional growth slot and visual together. A
## socket with a live pickup, a bush or an externally hidden node stays put.
func unload_growth(plot: Plot) -> bool:
	if not _growing.has(plot.order) or _growing[plot.order] != plot or not plot.items.is_empty() \
			or _unloaded.has(plot.identity) or not plot.visual.is_visible_in_tree():
		return false
	_views.dirty = true
	_growing.erase(plot.order)
	plot.generation += 1
	plot.view_level = Schedule.Level.DORMANT
	plot.hidden_since = -1
	_unloaded[plot.identity] = plot
	_away.invalidate()
	plot.visibility = null
	plot.visual.hide()
	plot.visual.queue_free()
	plot.visual = null
	unloads += 1
	return true


func resume_growth(identity: String, generation: int, refresh_now := true) -> bool:
	var plot: Plot = _unloaded.get(identity)
	if not plot or plot.generation != generation:
		return false
	_unloaded.erase(identity)
	_away.invalidate()
	plot.generation += 1
	plot.visual = _view.patch(plot.plant, plot.at, "", plot.ground.is_valid())
	plot.last_growth = -1
	_show_harvest(plot)
	if plot.items.is_empty() and plot.wait > 0:
		_views.dirty = true
		_growing[plot.order] = plot
		if refresh_now:
			_view.growth(plot.visual, 1.0 - plot.wait / plot.duration, plot.cluster)
	returns += 1
	return true


func _resume_visible() -> void:
	# The regular dispatch immediately following this call owns the first
	# update, including the headless path. DORMANT promotes on this step.
	if resident:
		for plot: Plot in _unloaded.values():
			resume_growth(plot.identity, plot.generation, false)
		return
	if not _sample:
		_sample = _bag.observe_environment()
	var plots_away := _away.prepare(_unloaded)
	var camera := _view.get_viewport().get_camera_3d() if _sample.camera_id else null
	for i in _away.waking(_view.global_transform, _sample.center, _sample.eye, camera):
		var plot: Plot = plots_away[i]
		resume_growth(plot.identity, plot.generation, false)


func _sync_seats() -> void:
	var loose: Array = _bag.loose
	if loose != _last_loose or not _still_seated():
		# Even callers which edit the array directly or unfreeze an item in
		# place invalidate its owner. A same-size swap cannot bypass this.
		for slot in preload("res://scripts/activity/physics_batch.gd").detached_indices(_seated, loose):
			_dirty.mark(_owners[slot].order)
		_last_loose = loose.duplicate()
	if _dirty.pending():
		for order in _dirty.take():
			var plot := plots[order]
			_unseat(plot)
			if not plot.items.is_empty():
				_check_seats(plot)
			for item in plot.items:
				plot.seats.append(_seated.size())
				_seated.append(item)
				_owners.append(plot)


func _unseat(plot: Plot) -> void:
	# Compact only the removed sockets. Ownership order is independent of
	# the physical slot, including when both sockets belong to one plot.
	while not plot.seats.is_empty():
		var slot: int = plot.seats.pop_back()
		var last := _seated.size() - 1
		if slot != last:
			var owner := _owners[last]
			owner.seats[owner.seats.find(last)] = slot
			_owners[slot] = owner
			_seated[slot] = _seated[last]
		_seated.pop_back()
		_owners.pop_back()


func _still_seated() -> bool:
	return preload("res://scripts/activity/physics_batch.gd").all_frozen(_seated)


func growth_rate(plot: Variant) -> float:
	return 2.0 if mill_culture and plot.cultivated else 1.0


func _check_seats(plot: Plot) -> void:
	var before := plot.items.size()
	for i in range(before - 1, -1, -1):
		var item: Variant = plot.items[i]
		if not is_instance_valid(item) or item not in _bag.loose or not item.freeze:
			plot.items.remove_at(i)
	if before == plot.items.size():
		return
	_show_harvest(plot)
	if plot.items.is_empty():
		plot.duration = plot.period
		plot.wait = plot.period
		_restore(plot)


## Restore after planting, detachment or loading. Never replay a sound here.
func _restore(plot: Plot) -> void:
	if not plot.visual:
		resume_growth(plot.identity, plot.generation, false)
	if not plot.seats.is_empty() or not plot.items.is_empty():
		_dirty.mark(plot.order)
	_views.dirty = true
	_growing.erase(plot.order)
	if not plot.items.is_empty():
		_clock.cancel(plot.order)
		return
	if plot.wait <= 0.0:
		_harvest(plot, false)
		return
	plot.view_level = Schedule.Level.DORMANT
	if plot.visual.has_node("Heads"):
		_growing[plot.order] = plot
		_view.growth(plot.visual, 1.0 - plot.wait / plot.duration, plot.cluster)


func _harvest(plot: Plot, notify: bool) -> void:
	if not plot.visual:
		resume_growth(plot.identity, plot.generation, false)
	_clock.cancel(plot.order)
	_views.dirty = true
	_growing.erase(plot.order)
	plot.deadline = _clock.now
	plot.sprout_pending = false
	_view.growth(plot.visual, 1.0, plot.cluster)
	if notify and plot.cultivated:
		Sounds.play_at(_bag, "ripe", plot.at)
	_dirty.mark(plot.order)
	for i in plot.kinds.size():
		var x: float = (i - (plot.kinds.size() - 1) * 0.5) * 0.38
		var pickup := _fruit(plot.kinds[i], plot.at + Vector3(x, 0.32, 0))
		pickup.cultivated = plot.cultivated
		if plot.visual.has_node("Heads"):
			_view.seat_pickup(pickup, plot.at, plot.ground)
		elif plot.visual.has_node("Bush"):
			pickup.get_child(1).global_position = _berry_socket(plot.visual.get_node("Bush"), i, plot.kinds.size())
		plot.items.append(pickup)
	_show_harvest(plot)


func _show_growth(plot: Plot) -> bool:
	# Visibility gates intermediate mesh changes only. Timers, audio, harvest
	# sockets and the fully grown mesh always advance on the simulation clock.
	var visual: Node3D = plot.visual
	if not visual.has_node("Heads"):
		return false
	if not _sample:
		_sample = _bag.observe_environment()
	if not _sample.camera_id or not RenderingServer.get_rendering_device():
		return true
	var base := Schedule.distance_level(visual.global_position, _sample.center, _sample.eye)
	var hidden := false
	if base != Schedule.Level.FULL and not plot.visibility:
		plot.watch_visibility()
	elif base != Schedule.Level.FULL and _sample.get("visibility_known", false) \
			and Engine.get_frames_drawn() > plot.visibility_draw:
		hidden = not plot.visibility.is_on_screen()
	var level := Schedule.resolve(base, hidden, false)
	# Avoid a release and immediate rebuild on a quick turn. Keep the
	# original visibility cadence throughout the short grace period.
	if level != Schedule.Level.BACKGROUND:
		plot.hidden_since = -1
	elif plot.hidden_since < 0:
		plot.hidden_since = _sample.tick
	var promoted: bool = level < plot.view_level
	plot.view_level = level
	var hz: int = _runtime.profile.growth[level] if _runtime else Schedule.GROWTH[level]
	if not Schedule.due(_sample.tick, plot.phase, hz, Engine.physics_ticks_per_second, plot.last_growth, promoted):
		return false
	plot.last_growth = _sample.tick
	return true


func _show_harvest(plot: Plot) -> void:
	if not plot.visual:
		return
	var heads: Node3D = plot.visual.get_node_or_null("Heads")
	if heads == null:
		return
	var available := PackedStringArray()
	heads.visible = false
	for item in plot.items:
		heads.visible = heads.visible or item.kind == plot.primary
		var label: String = _bag.item_label(item.kind)
		if label not in available:
			available.append(label)
	plot.visual.get_node("Harvest").text = " + ".join(available)


func refill() -> void:
	for group in quotas:
		_refill_group(group)


func _refill_group(group: Dictionary) -> void:
	group.wait = group.period
	var available: Array = group.spots.duplicate()
	var count := 0
	for item in _bag.loose:
		if item.kind != "berry" or item == _race.fruit or item == _race.reserve:
			continue
		# Released fruit counts immediately, even before its old plot updates.
		# Fixed fruit outside this group's sockets belongs to other bushes or
		# settlement stock. A released fruit is unfrozen and counts anywhere.
		if item.freeze and not group.sockets.has(item.position):
			continue
		count += 1
		for spot in available:
			if item.position.distance_squared_to(spot) < 0.04:
				available.erase(spot)
				break
	for spot in available:
		if count >= group.spots.size():
			break
		var berry := _fruit("berry", spot)
		berry.get_child(1).global_position = group.sockets[spot]
		count += 1
