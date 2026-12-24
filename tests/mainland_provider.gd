extends Node3D

const Surface := preload("res://scripts/gen/kingdom_surface.gd")

var builds := 0
var responses := 0
var refuse := false
var sources: Array[Dictionary] = []


static func describe(capital: Dictionary) -> Dictionary:
	var origin: Vector3 = capital.center + Vector3.UP * Surface.LIFT
	return {"version": 1, "skyline": PackedVector3Array([origin + Vector3.UP * 18]),
			"corona_center": origin + Vector3.UP * 35, "corona_radius": 8.0,
			"lots": {"chapel": {"half_xz": Vector2(5, 7), "height": 12.0, "door": Vector3(1, 0, 7)},
					"cathedral": {"half_xz": Vector2(11, 15), "height": 25.0, "door": Vector3(0, 0, 15)}}}


func rebuild(_profile: Dictionary, sites: Array[Dictionary], _library: RefCounted,
		_weather: RefCounted, _playable: bool) -> bool:
	if refuse:
		return false
	sources = sites.duplicate(true)
	builds += 1
	return true


func play_resonance(_body: Node3D) -> void:
	responses += 1
