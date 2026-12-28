@tool
extends BTAction

@export_enum("Recover", "Alert", "Return", "Watch", "Break", "Patrol") var action: String
@export var score := 10.0


func _tick(delta: float) -> Status:
	var camp: Node = blackboard.get_var(&"system")
	var person: Dictionary = blackboard.get_var(&"person")
	match action:
		"Recover":
			camp.recover(person, delta)
		"Alert":
			camp.alert(person, delta)
		"Return":
			camp.rejoin(person, delta)
		"Watch":
			camp.watch(person, delta)
		"Break":
			camp.take_break(person, delta)
		"Patrol":
			camp.walk_route(person, delta)
		_:
			push_error("Unknown resident action: " + action)
			return FAILURE
	return SUCCESS
