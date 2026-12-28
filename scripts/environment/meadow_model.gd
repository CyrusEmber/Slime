@tool
extends Resource

## Local vertices rotate about these Blender pivots. Instances own only their poses.
@export var meshes: Dictionary[String, ArrayMesh] = {}
@export var pivots: Dictionary[String, Vector3] = {}

## Derived once per loaded resource. Never mutate the baked geometry.
var leg_meshes: Dictionary[StringName, ArrayMesh] = {}
