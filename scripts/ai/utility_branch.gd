@tool
extends BTComposite

## Each runtime tree registers its own leaves in tree order for tie breaking.
const Selector := preload("res://scripts/ai/utility_selector.gd")

var ai: Selector
var _result := FAILURE


func _setup() -> void:
	ai = Selector.new()
	for index in get_child_count():
		var leaf := get_child(index)
		ai.register(leaf.action, leaf.get.bind(&"score"), _run.bind(leaf), eligible.bind(leaf.action))
	agent.ai = ai


func eligible(_action: String) -> bool:
	return true


func _run(delta: float, leaf: BTTask) -> void:
	_result = leaf.execute(delta)


func _tick(delta: float) -> Status:
	_result = FAILURE
	ai.step(delta)
	return _result
