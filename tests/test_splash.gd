extends SceneTree

const Slime = preload("res://scenes/slime.tscn")
const DROPS := [[0.02, "slow"], [1.00, "fast"]]

var _level := 0.0
var _index := 0
var _elapsed := 0.0
var _counts: Array[int] = [0, 0]
var _slime: SoftBody3D

func _initialize() -> void:
	print("=== TEST: entry splash threshold ===")
	var environment: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/environment.json"))
	_level = float(environment["water"]["level"])
	_spawn()

func _spawn() -> void:
	_slime = Slime.instantiate() as SoftBody3D
	_slime.position = Vector3(0.0, _level + float(DROPS[_index][0]), 0.0)
	_slime.entered_water.connect(_on_entry.bind(_index))
	root.add_child(_slime)
	_elapsed = 0.0

func _on_entry(_speed: float, index: int) -> void:
	_counts[index] += 1

func _physics_process(_delta: float) -> bool:
	_elapsed += _delta
	if _elapsed < 1.5:
		return false
	_slime.queue_free()
	_index += 1
	if _index < DROPS.size():
		_spawn()
		return false
	var slow := _counts[0]
	var fast := _counts[1]
	print("slow_drop_splashes=%d fast_drop_splashes=%d" % [slow, fast])
	print("PASS_slow_silent=%s (count==0)" % str(slow == 0))
	print("PASS_fast_fires=%s (count>=1)" % str(fast >= 1))
	quit(0 if slow == 0 and fast >= 1 else 1)
	return true
