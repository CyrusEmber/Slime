extends Label

const UI := preload("res://scripts/gm_theme.gd")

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
		tr("WASD / Arrows  Crawl     Shift + Move  Roll"),
		tr("Ctrl + Move  Squeeze     R  Reset"),
		tr("Mouse  Look     Esc  Release cursor"),
		tr("1  Start   2  Drop   3  Wall   4  Slot   5  Tunnel   6  Slope   7  Step   8  Ramp"),
	])
