@tool
extends "res://scripts/config/definition.gd"


@export_group("Terrace", "terrace__")
@export var terrace__kind: String
@export var terrace__seed: int
@export var terrace__variant_count: int
@export var terrace__materials: Dictionary

@export_group("Terrace · Shape", "terrace__shape__")
@export var terrace__shape__type: String
@export var terrace__shape__width: float
@export var terrace__shape__depth: float
@export var terrace__shape__height: float
@export var terrace__shape__beds: float
@export var terrace__shape__rise: float
@export var terrace__shape__dip: float
@export var terrace__shape__roundness: float
@export var terrace__shape__moss: float
@export var terrace__shape__edge_chips: float
@export var terrace__shape__joint_depth: float
@export var terrace__shape__roughness: float
@export var terrace__shape__value: float

@export_group("Fault", "fault__")
@export var fault__kind: String
@export var fault__seed: int
@export var fault__variant_count: int
@export var fault__materials: Dictionary

@export_group("Fault · Shape", "fault__shape__")
@export var fault__shape__type: String
@export var fault__shape__width: float
@export var fault__shape__depth: float
@export var fault__shape__height: float
@export var fault__shape__gap: float
@export var fault__shape__lean: float
@export var fault__shape__shard_height: float
@export var fault__shape__dip: float
@export var fault__shape__moss: float
@export var fault__shape__edge_chips: float
@export var fault__shape__joint_depth: float
@export var fault__shape__roughness: float
@export var fault__shape__value: float

@export_group("Boulder", "boulder__")
@export var boulder__kind: String
@export var boulder__seed: int
@export var boulder__variant_count: int
@export var boulder__materials: Dictionary

@export_group("Boulder · Shape", "boulder__shape__")
@export var boulder__shape__type: String
@export var boulder__shape__width: float
@export var boulder__shape__depth: float
@export var boulder__shape__height: float
@export var boulder__shape__roundness: float
@export var boulder__shape__waist: float
@export var boulder__shape__dip: float
@export var boulder__shape__moss: float
@export var boulder__shape__edge_chips: float
@export var boulder__shape__joint_depth: float
@export var boulder__shape__roughness: float
@export var boulder__shape__value: float

@export_group("Wind_palm", "wind_palm__")
@export var wind_palm__kind: String
@export var wind_palm__seed: int
@export var wind_palm__variant_count: int
@export var wind_palm__materials: Dictionary

@export_group("Wind_palm · Shape", "wind_palm__shape__")
@export var wind_palm__shape__type: String
@export var wind_palm__shape__height: float
@export var wind_palm__shape__radius: float
@export var wind_palm__shape__lean: float
@export var wind_palm__shape__bark_relief: float
@export var wind_palm__shape__fibres: float
@export var wind_palm__shape__root_span: float
@export var wind_palm__shape__bow: float
@export var wind_palm__shape__fronds: float
@export var wind_palm__shape__span: float
@export var wind_palm__shape__leaflet_span: float
@export var wind_palm__shape__droop: float
@export var wind_palm__shape__value: float
@export var wind_palm__shape__saturation: float

@export_group("Sedge", "sedge__")
@export var sedge__kind: String
@export var sedge__seed: int
@export var sedge__variant_count: int
@export var sedge__blades: int
@export var sedge__materials: Dictionary

@export_group("Sedge · Shape", "sedge__shape__")
@export var sedge__shape__type: String
@export var sedge__shape__height: float
@export var sedge__shape__width: float
@export var sedge__shape__arch: float
@export var sedge__shape__droop: float
@export var sedge__shape__value: float
@export var sedge__shape__saturation: float
@export var sedge__shape__blooms: float
@export var sedge__shape__bloom_size: float
