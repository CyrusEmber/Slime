extends "res://tests/batch_case.gd"

const Ripples := preload("res://scripts/render/street_ripples.gd")
const Snow := Ripples.Tracks
const Shape := Snow.Shape
const Style := Snow.Style
var passed := true


func _check(label: String, ok: bool) -> void:
	print("PASS_", label, "=", ok)
	passed = passed and ok


func _initialize() -> void:
	_check_takeoff()
	_check_deposits()
	var response := Ripples.new()
	var snow := response.snow
	var contacts := response.impacts
	contacts.contact.connect(snow.record)
	contacts.liquid = false
	snow.advance(0.1, true, 0.0)
	var point := Vector3.RIGHT * 0.25
	response.sample_player(0.1, point, Vector3.RIGHT, 0.25, true, false)
	var slide := snow.player.back() as Snow.Stamp
	response.sample_player(0.1, point, Vector3(6, 2, 0), 0.25, true, true)
	var dash := snow.player.back() as Snow.Stamp
	_check("directional_dash", dash.style == Style.DASH and dash.size.x > slide.size.x
			and dash.at.x < point.x and dash.axis == Vector2.RIGHT)
	response.sample_player(0.1, Vector3.ONE, Vector3.UP, 0.25, false, false)
	response.sample_player(0.1, Vector3.ONE, Vector3.DOWN * 4, 0.25, false, false)
	_check("no_air_trail", snow.player.size() == 2 and contacts.active == 0)
	response.sample_player(0.1, Vector3.RIGHT * 3, Vector3.ZERO, 0.25, true, false)
	var land := snow.player.back() as Snow.Stamp
	_check("round_landing", land.style == Style.LAND and land.size.x == land.size.y
			and land.size.y > slide.size.y and land.depth > slide.depth and land.at.x == 3.0)
	response.sample_player(0.1, Vector3.RIGHT * 3.21, Vector3.RIGHT * 3.5, 0.25, true, false)
	_check("rebound_preserves_impact", snow.player.back() == land)
	response.sample_player(0.1, Vector3.RIGHT * 4, Vector3.RIGHT, 0.25, true, false)
	response.sample_player(0.1, Vector3.ONE, Vector3.UP * 2, 0.25, false, false)
	_check("launch_at_last_support", snow.player.back().at == Vector3.RIGHT * 4)
	contacts.foot(1, point, 0.2, true, Shape.SLIME)
	contacts.foot(2, point, 0.12, true, Shape.HOOF)
	contacts.foot(3, point, 0.17, true, Shape.BOOT)
	contacts.foot(4, point, 0.09, true, Shape.PAW)
	contacts.foot(5, point, 0.08, true, Shape.TALON)
	_check("feet", snow.feet.map(func(m): return m.style) == [
			Style.BODY, Style.HOOF, Style.BOOT, Style.PAW, Style.TALON])
	contacts.advance(0.1)
	contacts.foot(1, Vector3.UP * 0.6, 0.2, false, Shape.SLIME)
	contacts.foot(2, point, 0.12, true, Shape.HOOF)
	_check("quiet", snow.feet.size() == 5)
	contacts.advance(0.1)
	contacts.foot(1, Vector3.RIGHT, 0.2, true, Shape.SLIME)
	_check("child_lands", snow.feet.size() == 6 and snow.feet.back().style == Style.LAND)
	for shape in [Shape.HOOF, Shape.BOOT, Shape.PAW, Shape.TALON]:
		snow.record(point, Vector3.RIGHT, 0.14, Snow.Action.STEP, false, shape)
		var walk: Snow.Stamp = snow.feet.back()
		snow.record(point, Vector3.FORWARD * 4, 0.14, Snow.Action.STEP, false, shape)
		var sprint: Snow.Stamp = snow.feet.back()
		snow.record(point, Vector3.DOWN * 3, 0.14, Snow.Action.LAND, false, shape)
		var impact: Snow.Stamp = snow.feet.back()
		_check("gait_%d" % shape, walk.style == sprint.style and walk.style == impact.style
				and sprint.axis == Vector2.UP and sprint.size.x > walk.size.x
				and impact.size.y > walk.size.y and impact.depth > sprint.depth)
	for i in Snow.FOOT_LIMIT:
		contacts.foot(i + 10, point, 0.1, true)
	_check("crowd", snow.feet.size() == Snow.FOOT_LIMIT and snow.player.size() == 5)
	snow.advance(0.0, true, 1.0)
	snow.advance(10.0, true, 0.0)
	_check("retained", snow.player.size() == 5)
	snow.advance(10.0, true, 1.0)
	_check("buried", snow.player.is_empty() and snow.feet.is_empty())
	contacts.foot(6, point, 0.1, true)
	snow.advance(0.1, false, 0.0)
	contacts.foot(7, point, 0.1, true)
	_check("bare", snow.feet.is_empty())
	_case_done(0 if passed else 1)


func _check_takeoff() -> void:
	for pounce in [false, true]:
		var response := Ripples.new()
		var last := Vector3(0.17, 0.02, 0)
		response.sample_player(0.1, Vector3.ZERO, Vector3.ZERO, 0.25, true, false)
		response.sample_player(0.1, last, Vector3.RIGHT, 0.25, true, false)
		_check("below_stride", response.steps == 0)
		response.sample_player(0.1, Vector3.ONE, Vector3(4, 2, 0), 0.25, false, pounce)
		var origin := response.impacts.waves[0]
		_check("pounce_origin" if pounce else "jump_origin",
				Vector3(origin.x, origin.y, origin.z).is_equal_approx(last) and response.impacts.active == 1)


func _check_deposits() -> void:
	var snow := Snow.new()
	snow.exposure = preload("res://scripts/environment/weather_exposure.gd").new()
	snow.exposure.add_cover(AABB(Vector3(-1, 2, -1), Vector3(2, 0.2, 2)))
	snow.exposure.build()
	snow.water_level = -1.0
	var road := ShaderMaterial.new()
	road.shader = preload("res://assets/shaders/environment/valley_ground.gdshader")
	var sand := road.duplicate() as ShaderMaterial
	var surfaces: Array[ShaderMaterial] = [road, sand]
	road.set_shader_parameter("weather_history", Vector3(0, 0.8, 0))
	sand.set_shader_parameter("weather_history", Vector3.ZERO)
	snow.advance(0.1, snow.sample_materials(surfaces), 0.0)
	for at in [Vector3.ZERO, Vector3(2, -1, 0)]:
		snow.record(at, Vector3.ZERO, 0.2, Snow.Action.STEP, true, Shape.SLIME)
	_check("roof_and_water", snow.player.is_empty())
	var point := Vector3.RIGHT * 2
	snow.record(point, Vector3.ZERO, 0.2, Snow.Action.STEP, true, Shape.SLIME)
	sand.set_shader_parameter("weather_history", Vector3(0, 0.9, 0))
	snow.sample_materials(surfaces)
	snow.record(point, Vector3.ZERO, 0.2, Snow.Action.STEP, false, Shape.BOOT)
	_check("no_retroactive_snow", snow.player[0].deposits[1] == 0.0 and snow.feet[0].deposits[1] > 0.8)
	road.set_shader_parameter("weather_history", Vector3.ZERO)
	snow.sample_materials(surfaces)
	road.set_shader_parameter("weather_history", Vector3(0, 0.8, 0))
	snow.sample_materials(surfaces)
	_check("local_thaw", snow.player[0].deposits[0] == 0.0 and snow.feet[0].deposits[0] == 0.0)
	snow.record(point, Vector3.ZERO, 0.2, Snow.Action.STEP, true, Shape.SLIME)
	_check("same_tick_order", snow.ordered() == [snow.player[0], snow.feet[0], snow.player[1]])
