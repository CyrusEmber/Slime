extends Node3D

const Reaction := preload("res://scripts/slime_forms/oil_reaction.gd")
const Flames := preload("res://scripts/slime_forms/flames.gd")
var _volume: MeshInstance3D
var _plume: ShaderMaterial
var _home_layer: ShaderMaterial


func draw_home(home: Node3D) -> void:
	if not _home_layer:
		_home_layer = ShaderMaterial.new()
		_home_layer.shader = preload("res://assets/shaders/companion_oil.gdshader")
		_home_layer.render_priority = 1
	home.shell.material_overlay = _home_layer
	_draw(home.oil_reaction, _home_layer, home._body.global_position, home._body.global_basis.get_scale())


func draw_player(player: Node3D, oil: Reaction) -> void:
	if player.form_id != "primitive" or not oil:
		hide()
		return
	var body: Node3D = player.body
	var gel: ShaderMaterial = body.body_surface_material()
	var center: Vector3 = body.body_center()
	gel.set_shader_parameter("oil_center", center)
	var extent := Vector3.ZERO
	if oil.burning:
		for point: Vector3 in body.body_surface_points():
			extent = extent.max((point - center).abs())
	_draw(oil, gel, center, extent)


func _draw(oil: Reaction, gel: ShaderMaterial, center: Vector3, extent: Vector3) -> void:
	var drops := 0.0
	if oil.digesting and oil.burn_elapsed == 0.0 and not oil.burning:
		drops = smoothstep(0.0, 0.5, oil.settings.digestion_s - oil.elapsed)
	var film: float = oil.film() * oil.settings.film_opacity
	gel.set_shader_parameter("oil_state", Vector4(oil.elapsed, drops, film, float(oil.scorched)))
	visible = oil.burning and extent.min_axis_index() >= 0 and extent[extent.min_axis_index()] > 0.0
	if not visible:
		return
	if not _volume:
		_volume = MeshInstance3D.new()
		_plume = ShaderMaterial.new()
		Flames.setup_plume(_volume, _plume)
		add_child(_volume)
		_volume.show()
	global_position = center
	_volume.scale = extent
	var t := oil.burn_elapsed
	var strength: float = oil.settings.flame_strength * smoothstep(0.0, 0.35, oil.settings.burn_s - t)
	_plume.set_shader_parameter("fire_origin", center)
	_plume.set_shader_parameter("fire_extent", extent)
	_plume.set_shader_parameter("burn", strength)
	_plume.set_shader_parameter("fire_time", t)
	_plume.set_shader_parameter("spread_origin", oil.contact_local.normalized())
	_plume.set_shader_parameter("spread", smoothstep(0.0, 0.65, t))
