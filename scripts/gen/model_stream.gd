extends RefCounted
## Visual residency only. AI, collisions and save keys belong to the anchor.
const Reader := preload("res://scripts/gen/model_read.gd")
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
func update(at: Vector3, ahead: Vector3, camera: Camera3D = null) -> bool:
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
		if not is_instance_valid(item.anchor) or not item.anchor.is_inside_tree():
			if not item.reading:
				tickets.remove_at(i)
			continue
		var point := item.anchor.global_position
		var distance := at.distance_to(point)
		if camera:
			distance = minf(distance, camera.global_position.distance_to(point))
		item.distance = distance - item.radius
		if item.distance > RELEASE:
			if item.visual or not item.prepared.is_empty() or item.failed:
				item.release()
			continue
		if item.visual:
			item.detail(item.distance <= (LEAVE_NEAR if item.detailed else NEAR))
			continue
		if item.failed:
			continue
		if item.distance > READ and (item.distance > AHEAD or ahead.distance_to(point) > READ + item.radius):
			continue
		item.show_now = item.distance <= SHOW or (camera != null and item.distance <= IN_VIEW \
				and camera.is_position_in_frustum(point))
		candidates.append(item)
	candidates.sort_custom(_priority)
	var committed := false
	var ready := true
	for item in candidates:
		if not item.prepared.is_empty():
			if item.show_now and not committed:
				item.mount()
				committed = true
		elif not item.reading and running < WORKERS:
			item.reader.begin()
			item.reading = true
			item.reads += 1
			running += 1
		if item.show_now and not item.visual and not item.failed:
			ready = false
	return ready


func close() -> void:
	for item in tickets:
		if item.reading:
			item.reader.take()
	tickets.clear()
