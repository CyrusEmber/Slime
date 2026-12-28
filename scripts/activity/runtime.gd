extends RefCounted

## Owned by one world root. Descendants resolve the service once on attachment.
const Presets := preload("res://scripts/activity/presets.gd")
const Audit := preload("res://scripts/activity/audit.gd")
const KEY := &"_world_activity"
const MAX_DEFERRAL := 3
const CAPTURE := &"slime_activity"
# A debug connection can outlive a world. Nothing is sent to vanilla debuggers.
static var _observing: bool = "res://addons/world_activity/plugin.cfg" in ProjectSettings.get_setting(
		"editor_plugins/enabled", PackedStringArray())
var _listening := false
var audit: Audit
var _observers := {}
var _preview_base := {}
var error_field := ""
var residency := preload("res://scripts/activity/residency.gd").new()
var poses := preload("res://scripts/activity/pose_pool.gd").new()
var particles := preload("res://scripts/activity/particles.gd").new()
var voices := preload("res://scripts/audio/virtual_voices.gd").new()
var profile := Presets.validated(Presets.DEFAULTS)
var version := 1
# A discarded debugger preview must never become the next GM undo target.
var _committed := profile
var _previous := {}
var _pending := {}
var _owner: WeakRef
var _frame := -1
var _deadline := 0
var _waiting: Dictionary[StringName, Vector2i] = {}
var _limits := {}
var _forced := {}
var frames := 0
var deferred := 0
var over_budget := 0
var max_wait := 0


static func find(node: Node) -> RefCounted:
	while node:
		if node.has_meta(KEY):
			return node.get_meta(KEY)
		node = node.get_parent()
	return null


func attach(owner: Node) -> void:
	_owner = weakref(owner)
	poses.configure(profile.resident_limit)
	particles.configure(profile.particle_limit)
	voices.configure(profile.ambient_voices)
	owner.set_meta(KEY, self)
	owner.tree_exiting.connect(_close, CONNECT_ONE_SHOT)
	if OS.has_feature("editor") and OS.is_debug_build() and EngineDebugger.is_active() \
			and not EngineDebugger.has_capture(CAPTURE):
		EngineDebugger.register_message_capture(CAPTURE, _receive)
		_listening = true
		if _observing:
			watch(&"editor", true)
			_report()


func _close() -> void:
	if _listening:
		EngineDebugger.unregister_message_capture(CAPTURE)
		_listening = false
	_observers.clear()
	audit = null
	_preview_base = {}
	var node: Node = _owner.get_ref()
	if node:
		var tree := node.get_tree()
		if tree and tree.physics_frame.is_connected(_publish):
			tree.physics_frame.disconnect(_publish)
		node.remove_meta(KEY)
	_owner = null
	_pending = {}
	_previous = {}
	_waiting.clear()
	_forced.clear()
	poses.configure(0)
	particles.clear()
	voices.clear()
	version += 1


func request(values: Variant) -> bool:
	var next := Presets.validated(values)
	error_field = "" if not next.is_empty() else Presets.problem(values)
	if not _stage(next):
		return false
	_preview_base = {}
	return true


func reload_file(path := Presets.PREVIEW) -> bool:
	error_field = "activity_preview.json"
	var file := FileAccess.open(path, FileAccess.READ)
	if not file or file.get_length() > 8192:
		return false
	var data := JSON.new()
	return data.parse(file.get_as_text()) == OK and request(data.data)


func undo() -> bool:
	error_field = ""
	if not _preview_base.is_empty():
		return _undo_preview()
	if not _pending.is_empty():
		_pending = {}
		return profile == _committed or _stage(_committed)
	return _stage(_previous)


func _stage(next: Dictionary) -> bool:
	var node: Node = _owner.get_ref() if _owner else null
	if not node or not node.is_inside_tree() or next.is_empty():
		return false
	_pending = next
	var tree := node.get_tree()
	if not tree.physics_frame.is_connected(_publish):
		tree.physics_frame.connect(_publish, CONNECT_ONE_SHOT)
	return true


func _publish() -> void:
	if _pending.is_empty():
		return
	if _preview_base.is_empty() and _committed != _pending:
		_previous = _committed
		_committed = _pending
	if profile != _pending:
		profile = _pending
		poses.configure(profile.resident_limit)
		particles.configure(profile.particle_limit)
		voices.configure(profile.ambient_voices)
		version += 1
	_pending = {}
	if _listening and _observing:
		_report()


func _undo_preview() -> bool:
	if _preview_base.is_empty():
		return false
	var base := _preview_base
	_preview_base = {}
	return _stage(base)


## No polling, editor classes or saved overrides in the game.
func debug_command(message: String, data: Array) -> bool:
	match message:
		"inspect":
			return data.is_empty()
		"preview":
			if data.size() != 1:
				return false
			var next := Presets.validated(data[0])
			if next.is_empty():
				error_field = Presets.problem(data[0])
				return false
			if _preview_base.is_empty():
				_preview_base = _committed if _pending.is_empty() else _pending
			error_field = ""
			return _stage(next)
		"undo":
			return data.is_empty() and _undo_preview()
	return false


## Two independent readers share one sampling window. Closing either must
## not reset the other. Ordinary gameplay has no audit buffers or clocks.
func watch(source: StringName, enabled: bool) -> void:
	if enabled and _owner and _owner.get_ref():
		_observers[source] = true
		if not audit:
			audit = Audit.new()
	else:
		_observers.erase(source)
		if _observers.is_empty():
			audit = null


func snapshot() -> Dictionary:
	var owner: Node = _owner.get_ref() if _owner else null
	return {"world": str(owner.get_path()) if owner else "", "version": version,
		"residency": residency.metrics(), "poses": poses.metrics(), "particles": particles.metrics(),
		"voices": voices.metrics(), "audit": audit.snapshot() if audit else {},
		"profile": profile, "deferred": deferred, "max_wait": max_wait, "over_budget": over_budget,
		"budget": _limits.duplicate(true),
		"pending": not _pending.is_empty(), "preview": not _preview_base.is_empty()}


func _receive(message: String, data: Array) -> bool:
	if message == "detach" and data.is_empty():
		_observing = false
		watch(&"editor", false)
		_undo_preview()
		return true
	_observing = true
	watch(&"editor", true)
	var accepted := debug_command(message, data)
	_report("" if accepted else (error_field if error_field != "" else message))
	return true


func _report(problem := "") -> void:
	EngineDebugger.send_message("slime_activity:stats", [snapshot(), problem])


## A common absolute deadline across all presentation queues. Critical work
## always bypasses it. Count forced submissions instead of hiding starvation.
func deadline() -> int:
	var frame := Engine.get_process_frames()
	if _frame != frame:
		_frame = frame
		_deadline = Time.get_ticks_usec() + int(profile.frame_usec)
		frames += 1
	return _deadline


func _limit(channel: StringName) -> Dictionary:
	if not _limits.has(channel):
		_limits[channel] = {"late": 0, "forced": 0, "deferred": 0, "max_wait": 0}
	return _limits[channel]


func allow(channel: StringName, critical := false, cutoff := 0) -> bool:
	var end := deadline()
	if cutoff:
		end = mini(end, cutoff)
	if critical or Time.get_ticks_usec() < end:
		_waiting.erase(channel)
		return true
	# A canceled queue does not transfer its age to a later request.
	var wait: Vector2i = _waiting.get(channel, Vector2i(_frame, _frame))
	if wait.y < _frame - 1:
		wait.x = _frame
	wait.y = _frame
	var lag := _frame - wait.x
	max_wait = maxi(max_wait, lag)
	var row := _limit(channel)
	row.max_wait = maxi(row.max_wait, lag)
	if lag >= MAX_DEFERRAL and _forced.get(channel, -1) != _frame:
		_forced[channel] = _frame
		_waiting.erase(channel)
		row.forced += 1
		over_budget += 1
		return true
	_waiting[channel] = wait
	row.deferred += 1
	deferred += 1
	return false


func complete(channel: StringName = &"other") -> void:
	if _frame == Engine.get_process_frames() and Time.get_ticks_usec() > _deadline \
			and _forced.get(channel, -1) != _frame:
		var row := _limit(channel)
		row.late += 1
		over_budget += 1
