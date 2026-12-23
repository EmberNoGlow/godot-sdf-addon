@icon("res://addons/sdf_byeng/assets/icons/node/primitive.svg")
@abstract
@tool
class_name SDFPrimitive
extends Node3D

enum Operation { UNION = 0, SUBTRACTION = 1, INTERSECTION = 2 }

@export var operation: Operation = Operation.UNION
@export_range(0.0, 2.0, 0.001) var smoothness: float = 0.0
@export var material: SDFMaterial


func get_type_id() -> int:
	# 0-99: Basic 3D
	# 100-199: Basic 2D
	# 200-299: Exotic shapes
	return -1

func get_size_data() -> Vector4:
	return Vector4.ZERO

func get_glsl_function() -> String:
	return ""

func get_glsl_call(index: int) -> String:
	return "1000.0"

func get_c_function() -> String:
	return ""

func get_c_call(index: int) -> String:
	return "1000.0"

func get_gizmo_lines() -> PackedVector3Array:
	return PackedVector3Array()

func get_gizmo_handles() -> PackedVector3Array:
	return PackedVector3Array()

func get_handle_name(handle_id: int) -> String:
	return ""

func get_handle_property(handle_id: int) -> StringName:
	return &""

func set_handle_from_ray(handle_id: int, local_from: Vector3, local_dir: Vector3) -> void:
	pass

func _project_ray_on_axis(axis: Vector3, local_from: Vector3, local_dir: Vector3, allow_negative: bool = true) -> float:
	var start := -axis * 10000.0 if allow_negative else Vector3.ZERO
	var closest := Geometry3D.get_closest_points_between_segments(
		start, axis * 10000.0,
		local_from, local_from + local_dir * 10000.0
	)
	return closest[0].dot(axis)

func get_structure_data() -> Variant:
	# Parameters that, when changed, trigger a shader rebuild
	return null
