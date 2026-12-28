extends RefCounted
## One immutable direction atlas per distinct distant crown in this world.
## A missing atlas leaves the selector's original MultiMesh and trunk intact.
const Volume := preload("res://scripts/pcg/crown_volume.gd")
const TILE := 48
const VIEWS := 12
const ROWS := 7
const KEY := &"crown_impostors"
const SHADER := preload("res://assets/shaders/environment/crown_impostor.gdshader")
const FINISH := [&"oak_lobes", &"weather_history", &"roughness_dry", &"roughness_wet", &"albedo_scale_dry",
		&"albedo_scale_wet", &"snow_retention", &"snow_slope", &"shore_mirror_plane"]


class Card:
	var atlas: Texture2D
	var mesh: QuadMesh
	var material: ShaderMaterial


var cards := {}
var bytes := 0
var bake_usec := 0
var bind_usec := 0
var tracked := false
var _plane := Vector2.INF


static func enabled() -> bool:
	return OS.get_environment("SLIME_CROWN_CARDS") != "0" and RenderingServer.get_rendering_device() \
			and ClassDB.class_exists(&"SlimeProxyMesh")


## Recipes and volumes belong to a single material library. Build only once,
## on the tree worker during normal loading or inline for a direct entry.
static func prepare(recipes: RefCounted, foliage: ShaderMaterial) -> void:
	if not recipes or foliage.has_meta(KEY):
		return
	var bank := new()
	for species in ["pine", "shore_pine"]:
		if not recipes.has_recipe(species):
			continue
		var parts: Array = recipes.get_parts(species, 0)
		var source: ArrayMesh = parts.back().levels.back()
		source = source.get_meta(&"volume_source", source)
		for small in [false, true]:
			bank.bake(Volume.build(source, true, small), foliage)
	foliage.set_meta(KEY, bank)


func publish(target: ShaderMaterial) -> void:
	for name: StringName in FINISH:
		var value: Variant = target.get_shader_parameter(name)
		if value != null:
			uniform(name, value)
	target.set_meta(KEY, self)


func track(activity: RefCounted) -> void:
	if tracked or not activity:
		return
	for card: Card in cards.values():
		activity.residency.track(card.atlas, Vector2i(0, bytes / cards.size()))
	tracked = true


func bake(source: ArrayMesh, foliage: ShaderMaterial) -> bool:
	if cards.has(source):
		return true
	if not source or source.get_surface_count() != 1 or not ClassDB.class_exists(&"SlimeProxyMesh"):
		return false
	var begin := Time.get_ticks_usec()
	var builder: RefCounted = ClassDB.instantiate(&"SlimeProxyMesh")
	var bounds := source.get_aabb()
	var surface := source.surface_get_arrays(0)
	# Oak sprays get their opacity and pigment from a separate cutout atlas.
	# A vertex-only bake would turn them into opaque white rectangles.
	if surface[Mesh.ARRAY_TEX_UV2] != null:
		for tag: Vector2 in surface[Mesh.ARRAY_TEX_UV2]:
			if tag.x > 1.5:
				return false
	var data: PackedByteArray = builder.crown_atlas(surface, bounds, TILE, VIEWS)
	if data.size() != TILE * TILE * VIEWS * ROWS * 8:
		return false
	var image := Image.create_from_data(TILE * VIEWS, TILE * ROWS * 2, false, Image.FORMAT_RGBA8, data)
	if not image or image.generate_mipmaps() != OK:
		return false
	bake_usec += Time.get_ticks_usec() - begin
	begin = Time.get_ticks_usec()
	var card := Card.new()
	card.atlas = ImageTexture.create_from_image(image)
	if not card.atlas:
		return false
	card.mesh = QuadMesh.new()
	card.mesh.custom_aabb = bounds
	card.material = ShaderMaterial.new()
	card.material.shader = SHADER
	card.material.set_shader_parameter(&"directions", card.atlas)
	card.material.set_shader_parameter(&"center", bounds.get_center())
	card.material.set_shader_parameter(&"diameter", bounds.size.length() * TILE / float(TILE - 2))
	card.material.set_shader_parameter(&"views", float(VIEWS))
	for name: StringName in FINISH:
		var value: Variant = foliage.get_shader_parameter(name)
		if value != null:
			card.material.set_shader_parameter(name, value)
	cards[source] = card
	bytes += image.get_data_size()
	bind_usec += Time.get_ticks_usec() - begin
	return true


func uniform(name: StringName, value: Variant) -> void:
	if name == &"shore_mirror_plane":
		if _plane == value:
			return
		_plane = value
	for card: Card in cards.values():
		card.material.set_shader_parameter(name, value)


func apply(node: MultiMeshInstance3D, source: Mesh, foliage: ShaderMaterial, active: bool) -> bool:
	var card: Card = cards.get(source)
	if not card:
		node.multimesh.mesh = source
		node.material_override = foliage
		return false
	var usable: bool = active and card.atlas and card.mesh and card.material \
			and card.material.get_shader_parameter(&"directions") == card.atlas
	node.multimesh.mesh = card.mesh if usable else source
	node.material_override = card.material if usable else foliage
	return usable
