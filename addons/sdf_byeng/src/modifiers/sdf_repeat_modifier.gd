@icon("res://addons/sdf_byeng/assets/icons/modifier/repeat.svg")
@tool
class_name SDFRepeatModifier
extends SDFModifier

@export var spacing: Vector3 = Vector3(2.0, 2.0, 2.0):
	set(value):
		spacing = value.max(Vector3(0.01, 0.01, 0.01))
		update_gizmos()

@export var count: Vector3i = Vector3i(3, 1, 3):
	set(value):
		count = value.max(Vector3i.ONE)
		update_gizmos()

func get_size_data() -> Vector4:
	return Vector4(spacing.x, spacing.y, spacing.z, 0.0)

func get_glsl_function() -> String:
	return """vec3 opRepeatCount(vec3 p, vec3 c, vec3 n) {
	vec3 count = max(n, vec3(1.0));
	vec3 half_span = (count - 1.0) * 0.5;
	vec3 id = clamp(round(p / c + half_span), vec3(0.0), count - 1.0);
	return p - c * (id - half_span);
}"""

func get_glsl_call(var_name: String, index: int) -> String:
	return "%s = opRepeatCount(%s, mod_data[%d].xyz, vec3(%f, %f, %f));" % [
		var_name, var_name, index, float(count.x), float(count.y), float(count.z)
	]

func get_c_function() -> String:
	return """void opRepeatCount(float p[3], const float c[3], const float n[3]) {
	for (int i = 0; i < 3; i++) {
		if (c[i] == 0.0f) continue;
		float cnt = n[i] > 1.0f ? n[i] : 1.0f;
		float half = (cnt - 1.0f) * 0.5f;
		float id = roundf(p[i] / c[i] + half);
		if (id < 0.0f) id = 0.0f;
		if (id > cnt - 1.0f) id = cnt - 1.0f;
		p[i] -= c[i] * (id - half);
	}
}"""

func get_c_call(var_name: String, index: int) -> String:
	return "opRepeatCount(%s, mod_data[%d], (const float[]){%f, %f, %f});" % [
		var_name, index, float(count.x), float(count.y), float(count.z)
	]

func get_gizmo_lines() -> PackedVector3Array:
	return PackedVector3Array([
		Vector3.ZERO, Vector3(spacing.x, 0, 0),
		Vector3.ZERO, Vector3(0, spacing.y, 0),
		Vector3.ZERO, Vector3(0, 0, spacing.z)
	])

func get_gizmo_handles() -> PackedVector3Array:
	return PackedVector3Array([
		Vector3(spacing.x, 0, 0),
		Vector3(0, spacing.y, 0),
		Vector3(0, 0, spacing.z)
	])

func get_handle_name(handle_id: int) -> String:
	var names := ["Spacing X", "Spacing Y", "Spacing Z"]
	return names[handle_id]

func get_handle_property(handle_id: int) -> StringName:
	return &"spacing"

func set_handle_from_ray(handle_id: int, local_from: Vector3, local_dir: Vector3) -> void:
	var axis := Vector3.ZERO
	axis[handle_id] = 1.0
	var val := _project_ray_on_axis(axis, local_from, local_dir, false)
	var new_spacing := spacing
	new_spacing[handle_id] = val
	spacing = new_spacing

func get_structure_data() -> Variant:
	return count
