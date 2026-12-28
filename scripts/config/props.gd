@tool
extends "res://scripts/config/definition.gd"


@export_group("Meadow", "meadow__")
@export var meadow__kind: String
@export var meadow__seed: int
@export var meadow__variant_count: int
@export var meadow__blades: int
@export var meadow__materials: Dictionary

@export_group("Meadow · Shape", "meadow__shape__")
@export var meadow__shape__type: String
@export var meadow__shape__height: float
@export var meadow__shape__width: float
@export var meadow__shape__arch: float
@export var meadow__shape__droop: float
@export var meadow__shape__saturation: float
@export var meadow__shape__value: float

@export_group("Reed", "reed__")
@export var reed__kind: String
@export var reed__seed: int
@export var reed__variant_count: int
@export var reed__blades: int
@export var reed__materials: Dictionary

@export_group("Reed · Shape", "reed__shape__")
@export var reed__shape__type: String
@export var reed__shape__height: float
@export var reed__shape__width: float
@export var reed__shape__arch: float
@export var reed__shape__droop: float
@export var reed__shape__saturation: float
@export var reed__shape__value: float

@export_group("Tuft", "tuft__")
@export var tuft__kind: String
@export var tuft__seed: int
@export var tuft__variant_count: int
@export var tuft__blades: int
@export var tuft__materials: Dictionary

@export_group("Tuft · Shape", "tuft__shape__")
@export var tuft__shape__type: String
@export var tuft__shape__height: float
@export var tuft__shape__width: float
@export var tuft__shape__arch: float
@export var tuft__shape__droop: float
@export var tuft__shape__saturation: float
@export var tuft__shape__value: float

@export_group("Deadwood", "deadwood__")
@export var deadwood__kind: String
@export var deadwood__seed: int
@export var deadwood__variant_count: int
@export var deadwood__materials: Dictionary

@export_group("Deadwood · Shape", "deadwood__shape__")
@export var deadwood__shape__type: String
@export var deadwood__shape__height: float
@export var deadwood__shape__radius: float
@export var deadwood__shape__saturation: float
@export var deadwood__shape__value: float

@export_group("Stone", "stone__")
@export var stone__kind: String
@export var stone__seed: int
@export var stone__variant_count: int
@export var stone__materials: Dictionary

@export_group("Stone · Shape", "stone__shape__")
@export var stone__shape__type: String
@export var stone__shape__width: float
@export var stone__shape__depth: float
@export var stone__shape__height: float
@export var stone__shape__roundness: float
@export var stone__shape__moss: float
@export var stone__shape__edge_chips: float
@export var stone__shape__joint_depth: float
@export var stone__shape__roughness: float
@export var stone__shape__value: float

@export_group("Palm", "palm__")
@export var palm__kind: String
@export var palm__seed: int
@export var palm__variant_count: int
@export var palm__materials: Dictionary

@export_group("Palm · Shape", "palm__shape__")
@export var palm__shape__type: String
@export var palm__shape__height: float
@export var palm__shape__radius: float
@export var palm__shape__lean: float
@export var palm__shape__bow: float
@export var palm__shape__bark_relief: float
@export var palm__shape__fibres: float
@export var palm__shape__root_span: float
@export var palm__shape__fronds: float
@export var palm__shape__span: float
@export var palm__shape__leaflet_span: float
@export var palm__shape__droop: float
@export var palm__shape__saturation: float
@export var palm__shape__value: float

@export_group("Shell", "shell__")
@export var shell__kind: String
@export var shell__seed: int
@export var shell__variant_count: int
@export var shell__materials: Dictionary

@export_group("Shell · Shape", "shell__shape__")
@export var shell__shape__type: String
@export var shell__shape__width: float
@export var shell__shape__length: float
@export var shell__shape__height: float
@export var shell__shape__value: float
