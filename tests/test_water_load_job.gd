extends "res://tests/batch_case.gd"
## Unloading a world must join its worker without publishing to the next world.

const WaterLoad := preload("res://scripts/gen/water_load.gd")

class Island extends "res://scripts/environment/islet_graybox.gd":
	var pcg_plan := {"valley": null}


class Preview:
	var ready := true
	var floating_box := {"_ObjectWidth": 1.0}
	var generation := 0

	func forget_body(_owner: Node3D) -> void:
		generation += 1


class Sea extends Node:
	var contacts := {"target": null, "level": 0.0}
	var crest_preview := Preview.new()
	var wet := false
	var queries := 0

	func sample(owner: Node3D, _position: Vector2, _radius: float) -> Dictionary:
		if owner:
			queries += 1
		return {"tick": 1, "valid": wet, "depth": 1.2 if wet else 0.0}


var _published := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var island := Island.new()
	root.add_child(island)
	var job := WaterLoad.new()
	island.add_child(job)
	var water := Node.new()
	water.name = "Water"
	island.add_child(water)
	var sea := Sea.new()
	sea.name = "Sea"
	water.add_child(sea)
	job.request_support(Vector3.DOWN, island)
	var checked := true
	sea.wet = true
	var delay := preload("res://scripts/environment/crest_preview.gd").REGISTRATION_FRAMES + 5
	for frame in delay:
		checked = checked and not job.support_ready(false)
	checked = checked and sea.queries == delay and sea.crest_preview.generation == 1
	checked = checked and job.support_ready() and job.support_valid and sea.queries == delay + 1
	sea.wet = false
	job.request_support(Vector3.UP, island)
	checked = checked and job.support_ready() and not job.support_valid and job.support_renewals == 0
	job.bed_ready.connect(func(): _published = true)
	job.begin(island, ShaderMaterial.new(), Vector2(128, 128))
	var started := job.pending()
	island.remove_child(job)
	var passed := checked and started and not job.pending() and not _published
	job.free()
	island.free()
	print("PASS_water_load_job=", passed)
	_case_done(0 if passed else 1)
