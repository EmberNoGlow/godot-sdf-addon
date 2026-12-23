@icon("res://addons/sdf_byeng/assets/icons/node/group.svg")
@tool
class_name SDFGroup
extends Node3D

@export var operation: SDFPrimitive.Operation = SDFPrimitive.Operation.UNION
@export_range(0.0, 2.0, 0.001) var smoothness: float = 0.0
@export var source_group: SDFGroup
