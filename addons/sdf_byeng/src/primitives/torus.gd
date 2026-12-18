@tool
class_name SDFTorus
extends SDFPrimitive

@export var major_radius: float = 0.6:
	set(value):
		major_radius = max(0.05, value)
		update_gizmos()

@export var minor_radius: float = 0.2:
	set(value):
		minor_radius = max(0.02, value)
		update_gizmos()

func get_type_id() -> int: return 2
func get_size_data() -> Vector4: return Vector4(major_radius, minor_radius, 0.0, 0.0)

func get_glsl_function() -> String:
	return """float sdTorus(vec3 p, vec2 t) {
	vec2 q = vec2(length(p.xz) - t.x, p.y);
	return length(q) - t.y;
}"""

func get_glsl_call(index: int) -> String:
	return "sdTorus(lp, data[%d].xy)" % index

func get_c_function() -> String:
	return """float sdTorus(const float p[3], const float t[2]) {
	float qx = sqrtf(p[0]*p[0] + p[2]*p[2]) - t[0];
	return sqrtf(qx*qx + p[1]*p[1]) - t[1];
}"""

func get_c_call(index: int) -> String:
	return "sdTorus(lp, data[%d])" % index

func get_gizmo_lines() -> PackedVector3Array:
	var lines := PackedVector3Array()
	var segments := 32
	for i in segments:
		var a0 := (float(i) / segments) * TAU
		var a1 := (float(i + 1) / segments) * TAU
		lines.append(Vector3(cos(a0) * major_radius, 0.0, sin(a0) * major_radius))
		lines.append(Vector3(cos(a1) * major_radius, 0.0, sin(a1) * major_radius))
	lines.append_array([
		Vector3(major_radius, 0.0, 0.0),
		Vector3(major_radius + minor_radius, 0.0, 0.0)
	])
	return lines

func get_gizmo_handles() -> PackedVector3Array:
	return PackedVector3Array([
		Vector3(major_radius, 0.0, 0.0),
		Vector3(major_radius + minor_radius, 0.0, 0.0)
	])

func get_handle_name(handle_id: int) -> String:
	return "Major Radius" if handle_id == 0 else "Minor Radius"

func get_handle_property(handle_id: int) -> StringName:
	return &"major_radius" if handle_id == 0 else &"minor_radius"

func set_handle_from_ray(handle_id: int, local_from: Vector3, local_dir: Vector3) -> void:
	var dist := _project_ray_on_axis(Vector3.RIGHT, local_from, local_dir, false)
	if handle_id == 0:
		major_radius = dist
	else:
		minor_radius = dist - major_radius
