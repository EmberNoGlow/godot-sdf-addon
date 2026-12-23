@icon("res://addons/sdf_byeng/assets/icons/primitive/sphere.svg")
@tool
class_name SDFSphere
extends SDFPrimitive

@export var radius: float = 0.5:
	set(value):
		radius = max(0.05, value)
		update_gizmos()

func get_type_id() -> int: return 0

func get_size_data() -> Vector4:
	return Vector4(radius, 0.0, 0.0, 0.0)

func get_glsl_function() -> String:
	return """float sdSphere(vec3 p, float r) {
	return length(p) - r;
}"""

func get_glsl_call(index: int) -> String:
	return "sdSphere(lp, data[%d].x)" % index

func get_c_function() -> String:
	return """float sdSphere(const float p[3], float r) {
	return sqrtf(p[0]*p[0] + p[1]*p[1] + p[2]*p[2]) - r;
}"""

func get_c_call(index: int) -> String:
	return "sdSphere(lp, data[%d][0])" % index

func get_gizmo_lines() -> PackedVector3Array:
	return PackedVector3Array([Vector3.ZERO, Vector3(radius, 0, 0)])

func get_gizmo_handles() -> PackedVector3Array:
	return PackedVector3Array([Vector3(radius, 0, 0)])

func get_handle_name(handle_id: int) -> String:
	return "Radius"

func get_handle_property(handle_id: int) -> StringName:
	return &"radius"

func set_handle_from_ray(handle_id: int, local_from: Vector3, local_dir: Vector3) -> void:
	radius = _project_ray_on_axis(Vector3.RIGHT, local_from, local_dir, false)
