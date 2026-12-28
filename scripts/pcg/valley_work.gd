extends RefCounted
## Built only after surveying the world. Neither job owns any scene nodes.
const Ground := preload("res://scripts/pcg/valley_ground.gd")
const Cover := preload("res://scripts/pcg/valley_cover.gd")
const Village := preload("res://scripts/pcg/valley_village.gd")
const Landmark := preload("res://scripts/pcg/valley_landmark.gd")
const Commoners := preload("res://scripts/pcg/ember/commoners_block.gd")
var stone := preload("res://scripts/render/lab_stone.gd").new()
var ground := Ground.new()
var cover := Cover.new()
var sites := {}
var times := {}


func begin(plan: RefCounted, scheduler: Node) -> void:
	scheduler.valley_work = self
	var pool := Commoners.new().furniture_pool()
	cover._recipes = Cover.Flora.recipes()
	scheduler.dispatch(&"valley", _prepare.bind(plan, pool))


func _prepare(plan: RefCounted, pool: RefCounted) -> void:
	var tick := Time.get_ticks_usec()
	if plan.valley.mainland:
		stone.prepare()
		times["worker.stone"] = Time.get_ticks_usec() - tick
		tick = Time.get_ticks_usec()
	ground.prepare(plan.valley.field)
	times["worker.ground"] = Time.get_ticks_usec() - tick
	tick = Time.get_ticks_usec()
	cover.prepare(plan)
	times["worker.cover"] = Time.get_ticks_usec() - tick
	if not pool:
		return
	for site in plan.valley.sites:
		tick = Time.get_ticks_usec()
		if site.kind in ["mill", "timber", "pottery"]:
			var village := Village.new()
			village.buildings.pool = pool
			village.village(site, true)
			sites[site.id] = village
		else:
			var landmark := Landmark.new()
			landmark.buildings.pool = pool
			landmark.landmark(site, plan.valley.field, true)
			sites[site.id] = landmark
		sites[site.id].prepare_bounds()
		times["worker.site." + site.kind] = Time.get_ticks_usec() - tick
