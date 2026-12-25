@tool
extends "res://scripts/ai/utility_branch.gd"


func eligible(action: String) -> bool:
	var family: Node = blackboard.get_var(&"system")
	match action:
		"Escape":
			return agent.thermal.ai.current == &"flee_fire"
		"Travel":
			return agent == family.outing.adult
		"Eat":
			return agent == family.diner
		"HomeWork":
			return family.care.assigned(agent)
		"Roam":
			return family.in_nursery(agent)
	if agent != family.home or not family.foraging:
		return false
	match action:
		"Reunite":
			return family.reunion > 0.0
		"Deliver":
			var berry: bool = not family.care.enabled and family.foraging.cargo != null
			return berry or not family.dinner_cargo.is_empty()
		"Visit":
			return family.can_visit()
		"Gather":
			return not family.care.enabled and family.foraging.can_gather()
		"ReturnHome":
			return true
	push_error("Unknown companion action: " + action)
	return false
