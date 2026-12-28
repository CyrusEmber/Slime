extends RefCounted

const Schedule := preload("res://scripts/activity/schedule.gd")
enum Backend { AUTO, SCRIPT, NATIVE, PARALLEL }
const PARALLEL_MIN := 131072

var backend := Backend.AUTO
var points := PackedVector3Array()
var levels := PackedByteArray()
var native: RefCounted
var evaluations := 0
var _last_player := Vector3.INF
var _last_eye := Vector3.INF
var _last_backend := -1
var _pending: Request


## Each concurrent query owns its native counters and copy-on-write input.
## Only the owner calls request(), publish() and reset(), on its own thread.
class Request:
	var points: PackedVector3Array
	var player: Vector3
	var eye: Vector3
	var backend: int
	var worker: RefCounted
	var result: PackedByteArray
	var ready := false

	func compute() -> void:
		result = worker.classify(points, player, eye, Schedule.NEAR_SQ, Schedule.FAR_SQ, true)
		ready = true


func _init() -> void:
	if ClassDB.class_exists(&"SlimeActivityQuery"):
		native = ClassDB.instantiate(&"SlimeActivityQuery")


## The owner publishes positions in business order. Invalidate even when a
## rebuild replaces a population by another one with exactly the same size.
func reset(positions: PackedVector3Array) -> void:
	_pending = null
	points = positions
	_last_backend = -1


func request(player: Vector3, eye: Vector3) -> Request:
	var job := Request.new()
	job.points = points
	job.player = player
	job.eye = eye
	job.backend = backend
	job.worker = ClassDB.instantiate(&"SlimeActivityQuery")
	_pending = job
	return job


## Call after joining the worker. Superseding requests, even with identical
## input, cannot deliver an old result to a replacement habitat.
func publish(job: Request) -> bool:
	if not job or job != _pending or not job.ready or job.backend != backend:
		return false
	_pending = null
	_last_player = job.player
	_last_eye = job.eye
	_last_backend = backend
	evaluations += 1
	levels = job.result
	native = job.worker
	return true


func evaluate(player: Vector3, eye: Vector3) -> PackedByteArray:
	_pending = null
	if backend == _last_backend and player == _last_player and eye == _last_eye:
		return levels
	if native and (backend == Backend.PARALLEL or (backend == Backend.AUTO and points.size() >= PARALLEL_MIN)):
		var job := request(player, eye)
		job.compute()
		publish(job)
		return levels
	_last_player = player
	_last_eye = eye
	_last_backend = backend
	evaluations += 1
	if native and backend != Backend.SCRIPT:
		levels = native.classify(points, player, eye, Schedule.NEAR_SQ, Schedule.FAR_SQ, false)
	else:
		levels.resize(points.size())
		for i in points.size():
			levels[i] = Schedule.distance_level(points[i], player, eye)
	return levels
