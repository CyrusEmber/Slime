@tool
extends BTCondition

@export_enum("Burning", "Reunion", "Hungry", "Juvenile", "Loaded", "VisitReady", "FruitReady") var check: String


func _tick(_delta: float) -> Status:
	var family: Node = blackboard.get_var(&"system")
	if check == "Hungry":
		return SUCCESS if agent == family.diner else FAILURE
	if check == "Juvenile":
		return SUCCESS if agent != family.home or not family._home_grown() else FAILURE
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
		"FruitReady":
			return SUCCESS if family.foraging.can_gather() else FAILURE
	push_error("Unknown companion condition: " + check)
	return FAILURE
