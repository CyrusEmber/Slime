@tool
extends BTCondition

@export_enum("Hungry", "Juvenile", "FruitReady") var check: String


func _tick(_delta: float) -> Status:
	var family: Node = blackboard.get_var(&"system")
	match check:
		"Hungry":
			return SUCCESS if family.bowl_full and not family._home_grown() else FAILURE
		"Juvenile":
			return SUCCESS if not family._home_grown() else FAILURE
		"FruitReady":
			return SUCCESS if family.foraging.can_gather() else FAILURE
	push_error("Unknown companion condition: " + check)
	return FAILURE
