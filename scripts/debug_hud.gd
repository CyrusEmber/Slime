extends Label

@onready var _slime: SoftBody3D = $"../../Slime"

var _previous_center := Vector3.ZERO
var _has_sample := false

func _physics_process(delta: float) -> void:
	var center: Vector3 = _slime.body_center()
	var speed := center.distance_to(_previous_center) / delta if _has_sample else 0.0
	_previous_center = center
	_has_sample = true
	text = (
		"Speed   %.2f m/s     Height   %.2f m\n" +
		"Grounded   %s\n" +
		"WASD / Arrows  Crawl     Shift + Move  Roll\n" +
		"Ctrl + Move  Squeeze     R  Reset\n" +
		"Hold Space  Charge     Release Space  Jump\n" +
		"Mouse  Look     Left click  Poke     Esc  Release cursor\n" +
		"1  Start   2  Drop   3  Wall   4  Slot   5  Tunnel   6  Slope   7  Step   8  Ramp"
	) % [speed, center.y, "yes" if _slime.is_grounded() else "no"]
