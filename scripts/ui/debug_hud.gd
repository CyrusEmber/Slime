extends Label

const UI := preload("res://scripts/ui/gm_theme.gd")

@onready var _slime: SoftBody3D = $"../../Slime"

var _previous_center := Vector3.ZERO
var _has_sample := false

func _ready() -> void:
	add_theme_stylebox_override("normal", UI.frame(16, 12, true))
	add_theme_color_override("font_color", UI.TEXT)


func _physics_process(delta: float) -> void:
	var center: Vector3 = _slime.body_center()
	var speed := center.distance_to(_previous_center) / delta if _has_sample else 0.0
	_previous_center = center
	_has_sample = true
	text = "\n".join([
		tr("Speed   %.2f m/s     Height   %.2f m") % [speed, center.y],
		tr("Grounded   %s") % (tr("yes") if _slime.is_grounded() else tr("no")),
		tr("{key.movement} / {key.alternates}  Crawl     {key.roll} + Move  Roll"),
		tr("{key.crawl} + Move  Squeeze     {key.reset_playground}  Reset"),
		tr("Mouse  Look     {key.close_menu}  Release cursor"),
		tr("{key.station_1}  Start   {key.station_2}  Drop   {key.station_3}  Wall   {key.station_4}  Slot   {key.station_5}  Tunnel   {key.station_6}  Slope   {key.station_7}  Step   {key.station_8}  Ramp"),
	])
