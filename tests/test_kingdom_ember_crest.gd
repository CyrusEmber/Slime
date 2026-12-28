extends "res://tests/batch_case.gd"

## Bake the same A panel used by tools/hero1_cape.py. Only the mesh ships.
const ART := "res://ref/models/shared/artwork/last-ember/crest-standard-and-fractured.png"
const OUTPUT := "res://data/ember/standard_crest.tres"
const PANEL := Vector2i(887, 710)
const CENTER := Vector2(444, 404)
const HALF_WIDTH := 400.0


func _initialize() -> void:
	var sheet := Image.load_from_file(ART)
	if not sheet or sheet.get_size().x < PANEL.x or sheet.get_size().y < PANEL.y:
		_case_done(1)
		return
	var mask := BitMap.new()
	mask.create(PANEL)
	for y in PANEL.y:
		for x in PANEL.x:
			if sheet.get_pixel(x, y).r > 0.14 + 0.65 * 0.5:
				mask.set_bit(x, y, true)
	if "--bake" in OS.get_cmdline_user_args():
		var mesh := _trace(mask)
		if not mesh or not _matches(mesh, mask):
			_case_done(1)
			return
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT.get_base_dir()))
		if ResourceSaver.save(mesh, OUTPUT) != OK:
			_case_done(1)
			return
	var saved := load(OUTPUT) as ArrayMesh
	var passed := saved != null and _matches(saved, mask)
	print("PASS_KINGDOM_EMBER_CREST=", passed)
	_case_done(0 if passed else 1)


func _trace(mask: BitMap) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var parts := mask.opaque_to_polygons(Rect2i(Vector2i.ZERO, PANEL), 0.9)
	print("Standard A parts=", parts.size())
	for outline in parts:
		var indices := Geometry2D.triangulate_polygon(outline)
		if indices.is_empty():
			push_error("Cannot triangulate crest contour")
			return null
		# CCW in image coordinates becomes clockwise on the +Z face.
		for index in indices:
			var p := (outline[index] - CENTER) / HALF_WIDTH
			tool.set_normal(Vector3.BACK)
			tool.add_vertex(Vector3(p.x, -p.y, 0))
	tool.index()
	return tool.commit()


func _matches(mesh: ArrayMesh, mask: BitMap) -> bool:
	var pixels := BitMap.new()
	pixels.create(PANEL)
	var faces := mesh.get_faces()
	for i in range(0, faces.size(), 3):
		var tri := PackedVector2Array()
		for j in 3:
			var v := faces[i + j]
			tri.append(CENTER + Vector2(v.x, -v.y) * HALF_WIDTH)
		var bounds := Rect2(tri[0], Vector2.ZERO).expand(tri[1]).expand(tri[2])
		for y in range(floori(bounds.position.y), ceili(bounds.end.y)):
			for x in range(floori(bounds.position.x), ceili(bounds.end.x)):
				# Include shared edges so there are no false cracks between triangles.
				var p := Vector2(x + 0.5, y + 0.5)
				if (tri[1] - tri[0]).cross(p - tri[0]) >= 0 and (tri[2] - tri[1]).cross(p - tri[1]) >= 0 \
						and (tri[0] - tri[2]).cross(p - tri[2]) >= 0:
					pixels.set_bit(x, y, true)
	var overlap := 0
	for y in PANEL.y:
		for x in PANEL.x:
			if pixels.get_bit(x, y) and mask.get_bit(x, y):
				overlap += 1
	var iou := float(overlap) / (pixels.get_true_bit_count() + mask.get_true_bit_count() - overlap)
	print("Crest triangles=", faces.size() / 3, " mask IoU=", iou)
	return iou > 0.98
