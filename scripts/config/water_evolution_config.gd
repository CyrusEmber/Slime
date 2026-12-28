@tool
extends "res://scripts/config/definition.gd"
@export var capacity: float
@export_range(0, 1000, 0.01, "suffix:/s") var absorb_per_s: float
@export_range(0, 1000, 0.01, "suffix:/s") var loss_per_s: float
@export_range(0, 1000, 0.01, "suffix:/s") var gel_loss_per_s: float
@export_range(0, 1000, 0.01, "suffix:/s") var water_loss_per_s: float
@export_range(0, 1000, 0.01, "suffix:s") var digestion_s: float
