@tool
extends BTCondition

@export_enum("Incapacitated", "SeesPlayer", "OffPatrol") var check: String


func _tick(_delta: float) -> Status:
	var person: Dictionary = blackboard.get_var(&"person")
	match check:
		"Incapacitated":
			return SUCCESS if agent.rest > 0.0 else FAILURE
		"SeesPlayer":
			return SUCCESS if blackboard.get_var(&"system").sees_player(person) else FAILURE
		"OffPatrol":
			return SUCCESS if person.state in ["alert", "return"] else FAILURE
	push_error("Unknown resident condition: " + check)
	return FAILURE
