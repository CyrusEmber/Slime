class_name PhysicsLayers
extends RefCounted

## Godot numbers layers from 1. Masks use zero-based bits.
const NONE := 0
const ALL := 0xffffffff
const WORLD := 1 << 0
const PICKUP := 1 << 1
const PLAYER := 1 << 2
const TARGET := 1 << 9
const IMPACT_SOLID := 1 << 11
const CAMERA_BLOCKER := 1 << 12

const WORLD_AND_PLAYER := WORLD | PLAYER
const WORLD_AND_TARGET := WORLD | TARGET
const SOLID_WORLD := WORLD | CAMERA_BLOCKER
