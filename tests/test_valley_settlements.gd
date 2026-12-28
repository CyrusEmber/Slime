extends "res://tests/batch_case.gd"

## Build both versions from the same surveyed site. The editor omits collision
## but its silhouettes, shelter and pickup anchors must agree with play.
const Rules := preload("res://scripts/gen/poi_regions.gd")
const Village := preload("res://scripts/pcg/valley_village.gd")
const Landmark := preload("res://scripts/pcg/valley_landmark.gd")
const Kit := preload("res://scripts/pcg/valley_kit.gd")

var _passed := true
var _reduced_surfaces := 0


func _initialize() -> void:
	for terrain in [2485, 76]:
		var plan := Rules.new()
		if not plan.read_file(Rules.WORLD):
			push_error("Missing kingdom plan")
			_case_done(1)
			return
		plan.valley = Rules.Valley.new(terrain)
		plan.generate(func(_x, _z): return 1.0, 0.0)
		_check(plan.valley.sites.size() == 6, "six settlements")
		for site in plan.valley.sites:
			_compare(site, plan.valley.field)
	_check(_reduced_surfaces > 0, "distant houses omit small fittings")
	print("PASS_VALLEY_SETTLEMENTS=", _passed)
	_case_done(0 if _passed else 1)


func _check(ok: bool, label: String) -> void:
	if not ok:
		push_error(label)
		_passed = false


func _build(site: Dictionary, field: Kit.Field, playable: bool) -> Kit:
	if site.kind in ["mill", "timber", "pottery"]:
		var village := Village.new()
		village.village(site, playable)
		return village
	var landmark := Landmark.new()
	landmark.landmark(site, field, playable)
	return landmark


func _compare(site: Dictionary, field: Kit.Field) -> void:
	var preview := _build(site, field, false)
	var play := _build(site, field, true)
	var label := "%s %d " % [site.kind, site.seed]
	_check(preview._fixed.is_empty() and not play._fixed.is_empty(), label + "physics ownership")
	for house in play.buildings.models:
		for batch in house.groups.values():
			_check(batch.distant.size() <= batch.far.size() and batch.distant.size() % 3 == 0,
					label + "distant house triangle count")
			if not batch.distant.is_empty() and batch.distant.size() < batch.far.size():
				_reduced_surfaces += 1
				var cursor := 0
				for index in batch.far:
					if cursor < batch.distant.size() and batch.distant[cursor] == index:
						cursor += 1
				_check(cursor == batch.distant.size(), label + "distant indices preserve source order")
	_check(preview.weather_cover == play.weather_cover, label + "roof footprints")
	_check(preview.work_frame == play.work_frame, label + "matching workshop anchors")
	_check((play.work_frame == Transform3D.IDENTITY) == (site.kind == "mill"), label + "workshop placement")
	var count := 3 if site.kind == "mill" else 2
	_check(preview.pickups == play.pickups and play.pickups.size() == count, label + "supplies")
	_check(preview._groups.keys() == play._groups.keys(), label + "mesh families")
	_check(preview.trees == play.trees, label + "tree species, variants and poses")
	if site.kind in ["mill", "timber", "pottery"]:
		var species := preview.trees.map(func(tree): return tree.asset)
		_check("oak" in species and "cypress" in species, label + "shade and boundary trees")
	for key: String in preview._groups:
		var batch: Dictionary = preview._groups[key]
		_check(batch.poses == play._groups[key].poses and batch.tints == play._groups[key].tints,
				label + key + " preview poses and palette")
	if play is Landmark:
		_check(play.passage == preview.passage, label + "passage")
	for deck in play._walkways:
		_check(deck.size.is_finite() and deck.pose.is_finite(), label + "deck recipe")
	# Check representative roof spans in local metres. Roof cover for a
	# new workshop must not disappear when switching out a generic shed.
	match site.kind:
		"mill":
			_roof(play, Vector2(5.13, -9.48), 4.0, label + "grain store")
		"timber":
			_roof(play, Vector2(-7.6, -7.4), 5.0, label + "saw hall ridge")
		"pottery":
			_roof(play, Vector2(-7.3, 7.79), 2.7, label + "drying racks")
		"mine":
			_roof(play, Vector2(6.25, 4.93), 2.8, label + "forge")
		"harbour":
			_roof(play, Vector2(6.28, -4.93), 3.2, label + "sail loft")
		"ruins":
			_check(play.passage.size() == 2 and play.passage[0].y < field.water_level - site.origin.y,
					label + "submerged connection")


func _roof(kit: Kit, point: Vector2, minimum: float, label: String) -> void:
	for roof in kit.weather_cover:
		var span := Rect2(Vector2(roof.position.x, roof.position.z), Vector2(roof.size.x, roof.size.z))
		if span.has_point(point) and roof.position.y >= minimum:
			return
	_check(false, label)
