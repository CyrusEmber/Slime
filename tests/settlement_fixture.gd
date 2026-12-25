extends RefCounted

const Rules := preload("res://scripts/gen/poi_regions.gd")
const Village := preload("res://scripts/pcg/valley_village.gd")
const Landmark := preload("res://scripts/pcg/valley_landmark.gd")
const Kit := preload("res://scripts/pcg/valley_kit.gd")
const Post := preload("res://scripts/gen/island_outpost.gd")

var plan := Rules.new()
var detail: int


func load_world(terrain := 2485) -> bool:
	if not plan.read_file(Rules.WORLD):
		return false
	var capital: Dictionary = plan.regions.filter(func(r): return r.get("full_size", false))[0]
	detail = plan._roll(capital).seed
	plan.valley = Rules.Valley.new(terrain)
	plan.generate(func(_x, _z): return 1.0, 0.0)
	return plan.valley.sites.size() == 6


func valley(site: Dictionary, play: bool) -> Kit:
	if site.kind in ["mill", "timber", "pottery"]:
		var village := Village.new()
		village.village(site, play)
		return village
	var landmark := Landmark.new()
	landmark.landmark(site, plan.valley.field, play)
	return landmark


func deck(host: Post, walled: bool, play: bool) -> Post.Architecture:
	# The settlement owns the deck, gate, weather and contact transforms.
	# Keep the wandering guards off the route under test.
	host.set_physics_process(false)
	if play:
		host._player = host
	return host._build_camp(walled, detail)
