extends RefCounted

## Exists only while the GM overlay or editor is inspecting this world.
## Counters are cumulative over the same sampling window. No subject is held.
class Channel:
	var visits := 0
	var due := 0
	var delivered := 0
	var extra := 0
	var urgent := 0
	var wakes := 0
	var batches := 0
	var max_gap := 0
	var schedule_us := 0
	var run_us := 0
	var levels := PackedInt64Array([0, 0, 0, 0, 0])

	func row() -> Dictionary:
		return {"visits": visits, "due": due, "delivered": delivered, "extra": extra,
				"urgent": urgent, "wakes": wakes, "batches": batches, "max_gap": max_gap, "schedule_us": schedule_us,
				"run_us": run_us, "levels": levels.duplicate()}


var start := Engine.get_physics_frames()
var routine := Channel.new()
var pose := Channel.new()
var growth := Channel.new()
var habitats := Channel.new()
var pickups := Channel.new()
var food := {"searches": 0, "cells": 0, "candidates": 0, "membership": 0,
		"scan_rows": 0, "native_membership": 0, "player_native": 0, "player_script": 0}
var owners: Dictionary[String, Channel] = {}


func decision(owner: String, level: int, due: bool, pose_due: bool, urgent: bool,
		resumed: bool, scheduled_us: int, visual_level := -1) -> void:
	if not owners.has(owner):
		owners[owner] = Channel.new()
	var sector := owners[owner]
	sector.visits += 1
	sector.levels[level] += 1
	sector.due += int(due)
	sector.urgent += int(urgent)
	sector.wakes += int(resumed)
	sector.schedule_us += scheduled_us
	routine.visits += 1
	routine.due += int(due)
	routine.urgent += int(urgent)
	routine.wakes += int(resumed)
	routine.levels[level] += 1
	routine.schedule_us += scheduled_us
	pose.visits += 1
	pose.levels[visual_level if visual_level >= 0 else level] += 1
	pose.due += int(pose_due)


func delivered(owner: String, usec: int, gap: int, scheduled := true) -> void:
	routine.extra += int(not scheduled)
	routine.delivered += 1
	routine.run_us += usec
	routine.max_gap = maxi(routine.max_gap, gap)
	if owners.has(owner):
		var sector := owners[owner]
		sector.delivered += 1
		sector.extra += int(not scheduled)
		sector.run_us += usec
		sector.max_gap = maxi(sector.max_gap, gap)


func snapshot() -> Dictionary:
	var sources := {}
	for key in owners:
		sources[key] = owners[key].row()
	return {"steps": Engine.get_physics_frames() - start, "routine": routine.row(),
			"pose": pose.row(), "growth": growth.row(), "habitats": habitats.row(),
			"pickups": pickups.row(), "food": food.duplicate(), "owners": sources}
