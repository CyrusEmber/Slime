@tool
extends BTComposite

## Each runtime tree registers its own leaves in tree order for tie breaking.
const Selector := preload("res://scripts/ai/utility_selector.gd")

var ai: Selector
var _result := FAILURE
var direct := OS.get_environment("SLIME_DIRECT_ACTION") != "0"
var _leaf: BTTask
var _choice: Selector.Action


func _setup() -> void:
	ai = Selector.new()
	for index in get_child_count():
		var leaf := get_child(index)
		ai.register(leaf.action, leaf.get.bind(&"score"), _run.bind(leaf), eligible.bind(leaf.action), leaf)
	agent.ai = ai


func eligible(_action: String) -> bool:
	return true


func _run(delta: float, leaf: BTTask) -> void:
	_result = leaf.execute(delta)


func _tick(delta: float) -> Status:
	# Selection and reuse still run inside BTPlayer. The registered leaf
	# handles its normal lifecycle without a round trip through _run.
	if direct and ai.reuse_once and _leaf and _choice == ai.selected:
		ai.reuse_once = false
		return _leaf.execute(delta)
	var action := ai.choose()
	if not action:
		return FAILURE
	if direct and action.target:
		if action != _choice:
			_choice = action
			_leaf = action.target
		return _leaf.execute(delta)
	_result = FAILURE
	action.act.call(delta)
	return _result
