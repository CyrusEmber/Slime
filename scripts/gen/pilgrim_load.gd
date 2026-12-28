extends "res://scripts/gen/model_read.gd"
## Load the offline fit first. The importer is a fallback for clean checkouts.
const Files := preload("res://addons/hero1_export/files.gd")
var preassembled := false


## The job owns the world pose, hurtbox and route. Only the local limb
## animation is borrowed from a town resident.
class Resident extends Node3D:
	const Parts := preload("res://scripts/gen/kingdom_parts.gd")
	const Motion := preload("res://scripts/gen/kingdom_motion.gd")
	var _motion: Motion
	var _job: Motion.Worker

	func dress(job: Motion.Worker, library: RefCounted) -> void:
		_job = job
		var parts := Parts.new()
		parts.populate_people = true
		# Cancel the assembly's scale here so the resident keeps its usual size.
		parts._figure(Vector3.ZERO, 0.0, Parts.COOL, Parts.Pose.SHOP, 1.0 / scale.y)
		parts.attach(self)
		Parts.bind(self, library)
		_motion = parts.motion
		_motion.bind(self)

	func set_pose_sleeping(sleeping: bool) -> void:
		set_process(not sleeping)
		_motion.workers[0].next_pose = 0.0

	func _process(delta: float) -> void:
		var pose := _motion.workers[0]
		pose.activity = _job.activity
		pose.moving = _job.moving
		pose.feet = _job.feet
		pose.pose_interval = _job.pose_interval
		_motion.advance(delta, 0.0)


class Anchor extends Node3D:
	var presentation: RefCounted
	var wind_receiver: Node:
		get:
			return presentation.visual.wind_receiver if presentation and presentation.visual else null


func _init() -> void:
	# Reserve space for the assembly and clothing until their GLTF readers finish.
	staging_bytes = Vector2i(32, 32) * 1024 * 1024


func decode() -> Dictionary:
	preassembled = false
	var result := {"hero": load("res://scripts/hero1/hero1.gd")}
	var args := OS.get_cmdline_user_args()
	if not (OS.is_debug_build() and (args.has("--hero1-finish") or args.has("--hero1-shoulders"))):
		result.merge(_parts())
	return result


func _parts() -> Dictionary:
	var parts := {}
	for id in ["assembly", "vespers"]:
		var selected := Files.resolve(id)
		if selected.is_empty():
			return {}
		parts[id] = selected
	var native := Files.prebuilt_path(parts, OS.has_feature("editor"))
	if not native.is_empty():
		var fit := ResourceLoader.load(native, "Resource", ResourceLoader.CACHE_MODE_IGNORE)
		if fit and fit.get_meta("key", "") == Files.build_key(parts):
			preassembled = true
			return {"fit": fit}
	var result := {}
	for id in parts:
		var selected: Dictionary = parts[id]
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		if doc.append_from_file(selected.file, state) != OK:
			return {}
		result[id] = {"selected": selected, "doc": doc, "state": state}
	return result


func build(data: Dictionary) -> Node3D:
	var hero: Node3D = data.hero.new()
	hero.prepared = data
	return hero
