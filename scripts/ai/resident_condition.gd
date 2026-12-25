@tool
extends "res://scripts/ai/utility_branch.gd"


func eligible(action: String) -> bool:
	var person: Dictionary = blackboard.get_var(&"person")
	match action:
		"Recover":
			return agent.rest > 0.0
		"Alert":
			return agent.rest <= 0.0 and blackboard.get_var(&"system").sees_player(person)
		"Return":
			return person.state in ["alert", "return"]
		"Watch":
			return agent.encounter.interested() and blackboard.get_var(&"system").can_watch(person)
		"Break":
			return person.duty != &"patrol" and blackboard.get_var(&"system").can_pause(person)
		"Patrol":
			return true
	push_error("Unknown resident action: " + action)
	return false
