extends RefCounted

## One publisher per live world owner. Snapshots contain values only, so that
## unloading cannot retain a scene or accidentally dispatch to the next world.
const Schedule := preload("res://scripts/activity/schedule.gd")
var captures := 0
var reuses := 0
var _current := {}


func observe(world: Node, body: Node3D, center: Vector3, water: float,
		phase: StringName = &"gameplay") -> Dictionary:
	var viewport := world.get_viewport()
	var view := Schedule.capture(viewport)
	var region := Vector2i(floori(center.x / Schedule.FAR_M), floori(center.z / Schedule.FAR_M))
	var paused := world.get_tree().paused
	var body_id := body.get_instance_id() if is_instance_valid(body) else 0
	if not _current.is_empty() and _current.view_version == view.get_instance_id() \
			and _current.owner_id == world.get_instance_id() and _current.phase == phase \
			and _current.body_id == body_id and _current.center == center and _current.paused == paused \
			and _current.water_level == water:
		reuses += 1
		return _current
	captures += 1
	_current = {
		"version": captures, "tick": view.tick, "world_id": view.world_id,
		"owner_id": world.get_instance_id(), "phase": phase, "region": region,
		"view_version": view.get_instance_id(), "camera_id": view.camera_id,
		"visibility_known": view.visibility_known,
		"eye": view.eye, "body_id": body_id, "center": center,
		"water_level": water, "paused": paused,
	}
	_current.make_read_only()
	return _current


func invalidate() -> void:
	_current = {}
