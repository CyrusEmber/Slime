extends Node3D

const Island := preload("res://scripts/gen/islet.gd")


## Shared key bindings. Edit the resource to change the controls on the next launch.
@export var controls := preload("res://data/PlayerBindings.tres")


func _enter_tree() -> void:
	if controls and controls != preload("res://data/PlayerBindings.tres"):
		controls.apply()


func _init() -> void:
	if not ClassDB.class_exists("SlimeCage3D") or not ClassDB.class_has_method("SlimeCage3D", "set_drive") \
			or ProjectSettings.get_setting_with_override("physics/3d/physics_engine") != "Jolt Physics":
		push_error("Playing requires SlimeCage3D with Jolt Physics. Open run-slime.bat and press F5. Build the editor with ./engine/build.ps1 if needed.")
		_missing_engine.call_deferred()
		return
	var island := Island.new()
	island.name = "Islet"
	island.playable = true
	add_child(island)


func _missing_engine() -> void:
	if is_inside_tree():
		get_tree().quit(1)
