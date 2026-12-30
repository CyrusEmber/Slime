extends RefCounted

## Runtime data only. Saves still store remaining work and duration in seconds.
const Deadlines := preload("res://scripts/activity/deadlines.gd")
const Changes := preload("res://scripts/activity/changes.gd")
var id: String
var identity: String
var entity := 0
var plant: Dictionary
var generation := 0
var at: Vector3
var primary: String
var kinds: Array
var items := []
var seats: Array[int] = []
var cultivated: bool
var cluster: bool
var ground: Callable
var visual: Node3D
var visibility: VisibleOnScreenNotifier3D
var visibility_draw := -1
var phase: int
var last_growth := -1
var hidden_since := -1
var view_level: int
var period: float
var duration: float
var order: int
var clock: Deadlines
var changes: Changes
var rate := 1.0
var deadline := 0.0
var sprout_pending := false
var wait: float:
	get:
		return maxf(0.0, (deadline - clock.now) * rate)
	set(value):
		deadline = clock.now + value / rate
		sprout_pending = cultivated and value > duration * 0.5
		if items.is_empty():
			clock.schedule(order, deadline - duration * 0.5 / rate if sprout_pending else deadline)
		else:
			clock.cancel(order)


func watch_visibility() -> void:
	visibility = VisibleOnScreenNotifier3D.new()
	visual.add_child(visibility)
	visibility_draw = Engine.get_frames_drawn()


func change_rate(next: float) -> void:
	if rate == next:
		return
	var remaining := wait
	rate = next
	wait = remaining
