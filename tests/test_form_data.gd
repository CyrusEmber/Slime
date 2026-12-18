extends SceneTree

const Profiles := preload("res://scripts/slime_forms/profile.gd")
const Player := preload("res://scripts/slime_forms/player.gd")


func _initialize() -> void:
	var types := {"primitive": "soft", "water": "soft", "stone": "rigid", "rock": "rigid", "fire": "soft", "ice": "rigid"}
	var player := Player.new()
	if not player.setup(types.keys(), {}, {}):
		player.free()
		quit(1)
		return
	var rows := player.profiles
	player.free()
	for id: String in types:
		var row: Dictionary = rows[id]
		if row.id != id or row.body_type != types[id]:
			push_error("Unexpected form identity or body type: " + id)
			quit(1)
			return
	if rows.rock.get("food_kind") != "stone" or rows.ice.has("food_kind") \
			or rows.fire.has("food_kind") or not rows.ice.visual.has("solid"):
		push_error("Incorrect food or solid body mapping")
		quit(1)
		return
	if rows.primitive.body != rows.water.body or rows.primitive.inventory_slots != rows.water.inventory_slots \
			or rows.primitive.material.color == rows.water.material.color or rows.primitive.control.squeeze_enabled \
			or not rows.water.control.squeeze_enabled or is_same(rows.primitive.body, rows.water.body):
		push_error("Primitive must have independent soft-body settings")
		quit(1)
		return
	rows.fire.body.mass_kg = -1.0
	rows.ice.visual.solid.material.clear()
	if rows.water.body.mass_kg <= 0 or rows.rock.visual.solid.material.is_empty() \
			or Profiles.load_form("fire").is_empty() or Profiles.load_form("ice").is_empty():
		push_error("Form edits leaked into a shared preset")
		quit(1)
		return
	print("PASS_form_data=true")
	quit(0)
