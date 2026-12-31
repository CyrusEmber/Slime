extends RefCounted

static var _rest_points := PackedVector3Array()
static var _cells := PackedInt32Array()

var points: PackedVector3Array
var cells: PackedInt32Array


func _init(radius: float, editable := false) -> void:
	if _cells.is_empty():
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/player_tets.json"))
		_rest_points = PackedFloat32Array(data.points).to_byte_array().to_vector3_array()
		_cells = PackedInt32Array(data.cells)
	var scale_factor := radius * 2.0
	points = _rest_points
	if not is_equal_approx(scale_factor, 1.0):
		points = Transform3D(Basis.from_scale(Vector3.ONE * scale_factor), Vector3.ZERO) * points
	cells = _cells
	if editable:
		cells = cells.duplicate()
		if is_equal_approx(scale_factor, 1.0):
			points = points.duplicate()
