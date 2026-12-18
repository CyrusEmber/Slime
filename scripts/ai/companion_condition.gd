@tool
extends BTCondition

@export_enum("Burning", "Reunion", "Hungry", "Juvenile", "Loaded", "VisitReady", "FruitReady") var check: String


func _tick(_delta: float) -> Status:
	var family: Node = blackboard.get_var(&"system")
	if agent != family.home:
		return FAILURE
	match check:
		"Burning":
			return SUCCESS if agent.oil_reaction.burning else FAILURE
		"Reunion":
			return SUCCESS if family.reunion > 0.0 else FAILURE
		"Loaded":
			return SUCCESS if family.foraging.cargo != null or not family.dinner_cargo.is_empty() else FAILURE
		"VisitReady":
			return SUCCESS if family.can_visit() else FAILURE
		"Hungry":
			return SUCCESS if family.bowl_full and not family._home_grown() else FAILURE
		"Juvenile":
			return SUCCESS if not family._home_grown() else FAILURE
		"FruitReady":
			return SUCCESS if family.foraging.can_gather() else FAILURE
	push_error("Unknown companion condition: " + check)
	return FAILURE
