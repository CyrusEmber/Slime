extends RefCounted
## The viewport owns the lease. Render-thread pose checks reject a stale
## submission after a camera cut. Mirrors, probes and shadows use their own lists.
const Room := preload("res://scripts/render/room_openings.gd")

var enabled := ClassDB.class_exists(&"SlimeRoomView") and DisplayServer.get_name() != "headless":
	set(value):
		enabled = value
		if not value:
			clear()
var interior: Room
var clipped := false
var _lease: RefCounted
var _view: Viewport
var _camera: Camera3D
var _eye: Transform3D
var _projection: Projection
var _region: AABB


func clear() -> void:
	if clipped:
		_lease.clear()
		if interior and interior.topology_changed.is_connected(clear):
			interior.topology_changed.disconnect(clear)
	clipped = false
	interior = null
	_camera = null
	_view = null


func update(view: Viewport, camera: Camera3D) -> void:
	if not enabled or not camera or camera.get_viewport() != view or camera.projection != Camera3D.PROJECTION_PERSPECTIVE:
		clear()
		return
	if not _lease:
		if not ClassDB.class_exists(&"SlimeRoomView"):
			enabled = false
			return
		_lease = ClassDB.instantiate(&"SlimeRoomView")
	var pose := camera.get_camera_transform()
	var found := Room.candidates(view, pose.origin) as Room
	var region := found.closed_set(camera) if found else AABB()
	if not region.has_volume():
		clear()
		interior = found
		return
	var projection := camera.get_camera_projection()
	if clipped and _view == view and _camera == camera and _eye == pose and _projection == projection \
			and interior == found and _region == region:
		return
	if not clipped or found != interior:
		clear()
		found.topology_changed.connect(clear)
	interior = found
	_camera = camera
	_view = view
	_eye = pose
	_projection = projection
	_region = region
	_lease.publish(view.get_viewport_rid(), pose, projection, region)
	clipped = true
