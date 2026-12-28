extends "res://tests/batch_case.gd"

## Use the shipped meadow behavior tree, including its species alias and
## the same manual BTPlayer update and observable result as live actors.
const Brain := preload("res://scripts/ai/island_brain.gd")
const TREE := preload("res://scripts/ai/meadow.tres")
const Lod := preload("res://scripts/ai/actor_lod.gd")
const Selector := preload("res://scripts/ai/utility_selector.gd")
const STEP := 1.0 / 60.0
var _passed := true


class Actor extends Node3D:
	var ai: Selector
	var brain: BTPlayer
	var lod := Lod.new()
	var alarm := false
	var alerts := 0
	var moves := 0
	var status := 0
	var scores := 0
	var travel := 0.0

	func start() -> void:
		add_child(lod)
		brain = Brain.attach(self, TREE, self)
		brain.updated.connect(_updated)

	func bind_behaviors(branch: BTTask) -> void:
		ai = branch.ai
		branch.bind_action(&"reaction", _react, _danger, &"flee")
		branch.bind_action(&"roam", _walk)

	func _danger() -> bool:
		scores += 1
		return alarm

	func _react(delta: float) -> void:
		alerts += 1
		travel -= delta

	func _walk(delta: float) -> void:
		moves += 1
		travel += delta

	func _updated(result: int) -> void:
		status += 1 if result == BTTask.SUCCESS else -1000


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool) -> void:
	if not ok:
		_passed = false
		push_error(label)


func _run() -> void:
	var actors: Array[Actor] = []
	for i in 64:
		var animal := Actor.new()
		root.add_child(animal)
		animal.start()
		actors.append(animal)
	var reference := []
	for mode in [false, true]:
		var animal := actors[int(mode)]
		var task := animal.brain.get_bt_instance().get_root_task()
		task.direct = mode
		var states := []
		for tick in 120:
			animal.alarm = tick >= 13 and tick < 32
			var select := tick % 60 == 0 or tick == 13 or tick == 32
			animal.lod.tick_tree(animal.brain, animal.ai, STEP, select)
			states.append([animal.ai.current, animal.alerts, animal.moves, animal.status,
					animal.scores, animal.travel])
		if not mode:
			reference = states
		else:
			_check("step, leaf, alias, signal", states == reference)
		_check("interrupt", animal.status == 120 and animal.alerts == 19 and animal.moves == 101
				and animal.scores == 4 and animal.lod.decisions == 4)
	if "--profile" in OS.get_cmdline_user_args():
		_measure(actors)
	var changed := actors[1]
	var called := []
	changed.ai.register(&"roam", func(): return 10.0, func(delta): called.append(delta))
	changed.lod.tick_tree(changed.brain, changed.ai, STEP, false)
	_check("re-register", called == [STEP] and not changed.ai.reuse_once)
	print("PASS_ai_delivery=", _passed)
	_case_done(0 if _passed else 1)


func _measure(actors: Array[Actor]) -> void:
	for interval in [1, 4, 12, 60]:
		var series := [[], []]
		for cycle in 9:
			for mode in [cycle % 2, 1 - cycle % 2]:
				for animal in actors:
					animal.brain.get_bt_instance().get_root_task().direct = bool(mode)
				var start := Time.get_ticks_usec()
				for tick in 180:
					for i in actors.size():
						var animal := actors[i]
						animal.lod.tick_tree(animal.brain, animal.ai, STEP, (tick + i) % interval == 0)
				if cycle:
					series[mode].append((Time.get_ticks_usec() - start) / 180.0)
		for samples in series:
			samples.sort()
		print("TREE interval=", interval, " callable=", (series[0][3] + series[0][4]) / 2.0,
				" direct=", (series[1][3] + series[1][4]) / 2.0)
