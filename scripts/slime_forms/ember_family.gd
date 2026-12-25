extends "res://scripts/slime_forms/colony.gd"

## A settlement with its own children, no player, food deliveries or interactive HUD.
## Birth and physics use the same companions, blackboards and decisions as survival.
const Tables := preload("res://scripts/slime_forms/survival_catalog.gd")
var _air: Dictionary


func _init() -> void:
	super(true)


func build(center: Vector3, air: Dictionary) -> void:
	var tables := Tables.read_tables()
	settings = tables.settings
	catalog = {"oil_reaction": settings.oil_reaction}
	_air = air
	_den = center - nursery.PLAY_OFFSET
	add_child(nursery)
	var growth := 0.0
	for item in tables.items:
		if item.id == "berry":
			growth = float(item.nutrition) / 100.0
			break
	var count := int(settings.home_limit)
	for i in count:
		var foot := center + Vector3.RIGHT.rotated(Vector3.UP, TAU * i / count) * 0.73
		var child := add_resident(foot)
		# Different starting ages, in whole berry portions below the adult threshold.
		var portions := count - i
		while portions > 0 and child.volume + growth < float(settings.initial_limit):
			child.grow(growth)
			portions -= 1
		child.position.y += child._body.scale.y


func _physics_process(delta: float) -> void:
	if home:
		step_residents(delta, _air.temperature)
