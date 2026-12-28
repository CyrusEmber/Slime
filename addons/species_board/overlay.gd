@tool
extends Node2D

const Actor := preload("res://scripts/biomes/meadow/actor.gd")
var actor: Node3D
var legs: Array = []
var camera: Camera3D
var flags := 0
var prints: Array[Vector3] = []
var supported := [false, false, false, false]
var speed := 0.0
var turn := 0.0


func reset() -> void:
	actor = null
	legs = []
	prints.clear()
	supported.fill(false)
	queue_redraw()


func update_pose(velocity: float, angular: float) -> void:
	speed = velocity
	turn = rad_to_deg(angular)
	for i in legs.size():
		var leg: Variant = legs[i]
		var planted: bool = leg.support > 0.8
		if planted and not supported[i]:
			prints.append(leg.anchor)
			if prints.size() > 48:
				prints.pop_front()
		supported[i] = planted
	if flags:
		queue_redraw()


func _draw() -> void:
	if not actor or not flags:
		return
	if flags & 8:
		for point in prints:
			var local := point - actor.position
			if not camera.is_position_behind(local):
				draw_circle(camera.unproject_position(local), 4, Color("b3e5ff99"))
	for leg in legs:
		var rig: Skeleton3D = leg.rig
		var tint := Color("66ffad") if leg.support > 0.8 else Color("54c6ff")
		var points := PackedVector2Array()
		for joint in [Vector3.ZERO, leg._knee, leg._ankle, leg.sole]:
			var bone := mini(points.size(), 2)
			var world: Vector3 = rig.global_transform * (rig.get_bone_pose(bone) * joint)
			points.append(camera.unproject_position(world))
		if flags & 1:
			draw_polyline(points, tint, 2, true)
		if flags & 2:
			for point in points:
				draw_circle(point, 3, Color.WHITE)
		if flags & 4:
			draw_circle(points[3], 5, tint)
		if flags & 16:
			var target := camera.unproject_position(leg.anchor - actor.position)
			draw_arc(target, 8, 0, TAU, 24, Color.GOLD, 2, true)
	if flags & 32:
		draw_string(ThemeDB.fallback_font, Vector2(14, 25),
				"%.2f m/s    %.1f °/s" % [speed, turn], HORIZONTAL_ALIGNMENT_LEFT, -1, 16)
