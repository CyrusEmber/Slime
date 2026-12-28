extends RefCounted
## Visual residency only. AI, collisions and save keys belong to the anchor.
const Reader := preload("res://scripts/gen/model_read.gd")
const Runtime := preload("res://scripts/activity/runtime.gd")
const WORKERS := 2
const NEAR := 16.0
const LEAVE_NEAR := 20.0
const SHOW := 24.0
const IN_VIEW := 30.0
const READ := 32.0
const AHEAD := 36.0
const RELEASE := 38.0

class Ticket:
	signal changed(visual: Node3D)
	var anchor: Node3D
	var reader: Reader
	var visual: Node3D
	var radius := 0.0
	var reads := 0
	var mount_ms := 0
	var attach_ms := 0
	var detail_ms := 0
	var reading := false
	var prepared := {}
	var detailed := false
	var failed := false
	var distance := INF
	var show_now := false
	var reserved := Vector2i.ZERO
	var speculative := false
	var measured := false

	func detail(enable: bool, initial := false) -> void:
		if detailed == enable and not initial:
			return
		detailed = enable
		if visual.has_method("set_model_detail"):
			var start := Time.get_ticks_msec()
			visual.set_model_detail(enable)
			detail_ms = Time.get_ticks_msec() - start

	func mount() -> void:
		var start := Time.get_ticks_msec()
		visual = reader.build(prepared)
		prepared = {}
		if not visual:
			failed = true
			return
		visual.name = "Visual"
		anchor.add_child(visual)
		attach_ms = Time.get_ticks_msec() - start
		detail(distance <= NEAR, true)
		changed.emit(visual)
		mount_ms = Time.get_ticks_msec() - start

	func release() -> void:
		prepared = {}
		failed = false
		if visual:
			var old := visual
			visual = null
			detailed = false
			changed.emit(null)
			old.hide()
			old.process_mode = Node.PROCESS_MODE_DISABLED
			old.queue_free()


var tickets: Array[Ticket] = []
var activity: Runtime
var latency := 0.35
var hits := 0
var misses := 0
var wasted := Vector2i.ZERO
var predictions := 0


## Estimate queue-to-ready lead with guard time for mounting and one missed
## frame. Teleports use the real destination, never the previous heading.
func predict(velocity: Vector2, delta: float) -> Vector2:
	if not velocity.is_finite() or velocity.length() * delta > RELEASE:
		return Vector2.ZERO
	return (velocity * clampf(latency * 1.5 + 0.05, 0.12, 3.0)).limit_length(AHEAD - SHOW)


func _finish(item: Ticket, used: bool) -> void:
	if item.reserved == Vector2i.ZERO:
		return
	if not used and item.speculative:
		wasted += item.reserved
	if activity:
		activity.residency.finish(item.reserved)
	item.reserved = Vector2i.ZERO
	item.speculative = false


func _allowed(channel: StringName, deadline: int) -> bool:
	if not deadline:
		return true
	return activity.allow(channel, false, deadline) if activity else Time.get_ticks_usec() < deadline


func register(anchor: Node3D, reader: Reader, radius := 0.0) -> Ticket:
	var ticket := Ticket.new()
	ticket.anchor = anchor
	ticket.reader = reader
	ticket.radius = maxf(0.0, radius)
	tickets.append(ticket)
	return ticket


func _priority(a: Ticket, b: Ticket) -> bool:
	if a.show_now != b.show_now:
		return a.show_now
	return a.distance < b.distance


## With no camera, only gate the validated landing. Never wait for read-ahead.
func update(at: Vector3, ahead: Vector3, camera: Camera3D = null, deadline := 0) -> bool:
	if tickets.is_empty():
		return true
	if activity:
		activity.residency.collect()
	var candidates: Array[Ticket] = []
	var running := 0
	for i in range(tickets.size() - 1, -1, -1):
		var item := tickets[i]
		if item.reading:
			if item.reader.busy():
				running += 1
			else:
				item.prepared = item.reader.take()
				item.reading = false
				item.failed = item.prepared.is_empty()
				if item.failed:
					_finish(item, false)
				else:
					latency = lerpf(latency, item.reader.elapsed_ms * 0.001, 0.25)
		if not is_instance_valid(item.anchor) or not item.anchor.is_inside_tree():
			if not item.reading:
				_finish(item, false)
				tickets.remove_at(i)
			continue
		var point := item.anchor.global_position
		var distance := at.distance_to(point)
		if camera:
			distance = minf(distance, camera.global_position.distance_to(point))
		item.distance = distance - item.radius
		var pressure := activity != null and activity.residency.pressure
		if item.distance > RELEASE:
			if (item.visual or not item.prepared.is_empty() or item.failed) and _allowed(&"release", deadline):
				_finish(item, false)
				item.release()
				item.measured = false
				if activity:
					activity.complete(&"release")
			continue
		if item.visual:
			var detailed := item.distance <= (LEAVE_NEAR if item.detailed else NEAR)
			if item.detailed != detailed and _allowed(&"model_detail", deadline):
				item.detail(detailed)
				if activity:
					activity.complete(&"model_detail")
			continue
		if item.failed:
			continue
		item.show_now = item.distance <= SHOW or (camera != null and item.distance <= IN_VIEW \
				and camera.is_position_in_frustum(point))
		if not item.show_now:
			var predicted := item.distance <= AHEAD and ahead.distance_to(point) <= READ + item.radius
			if pressure or (item.distance > READ and not predicted):
				if not item.prepared.is_empty() and _allowed(&"release", deadline):
					_finish(item, false)
					item.release()
					if activity:
						activity.complete(&"release")
				continue
		elif not item.measured:
			item.measured = true
			hits += int(not item.prepared.is_empty())
			misses += int(item.prepared.is_empty())
		candidates.append(item)
	candidates.sort_custom(_priority)
	var committed := false
	var ready := true
	for item in candidates:
		if item.reading or (item.prepared.is_empty() and running >= WORKERS):
			if item.show_now:
				ready = false
			continue
		# Only a real read or mount may spend the channel's overdue grant.
		if not item.prepared.is_empty() and (not item.show_now or committed):
			if item.show_now:
				ready = false
			continue
		if item.prepared.is_empty() and not item.show_now and activity and not activity.residency.can_prefetch(item.reader.staging_bytes):
			continue
		if not _allowed(&"model", deadline):
			return ready and not item.show_now
		if not item.prepared.is_empty():
			item.mount()
			if activity and item.visual:
				activity.residency.visual(item.visual)
			_finish(item, item.visual != null)
			committed = true
		else:
			item.speculative = not item.show_now
			predictions += int(item.speculative)
			item.reserved = item.reader.staging_bytes
			if activity:
				activity.residency.reserve(item.reserved)
			item.reader.begin()
			item.reading = true
			item.reads += 1
			running += 1
		if activity and deadline:
			activity.complete(&"model")
		if item.show_now and not item.visual and not item.failed:
			ready = false
	return ready


func close() -> void:
	for item in tickets:
		if item.reading:
			item.reader.take()
		_finish(item, false)
	tickets.clear()
