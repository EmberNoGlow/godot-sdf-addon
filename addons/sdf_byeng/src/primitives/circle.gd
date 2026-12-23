@icon("res://addons/sdf_byeng/assets/icons/primitive2D/circle.svg")
@tool
class_name SDFCircle
extends SDF2DPrimitive

@export var radius: float = 0.5:
	set(value):
		radius = max(0.05, value)
		update_gizmos()

func get_type_id() -> int:
	return 100

func get_size_data() -> Vector4:
	var d := super.get_size_data()
	d.x = radius
	return d

func get_glsl_function() -> String:
	return """
float sdCircle(vec3 p, float r) {
	return length(p.xy) - r;
}"""

func get_glsl_call(index: int) -> String:
	var call_tpl := "sdCircle(%%s, data[%d].x)" % index
	return wrap_glsl_2d(call_tpl, index)

func get_c_function() -> String:
	return """
float sdCircle(const float p[3], float r) {
	return sqrtf(p[0]*p[0] + p[1]*p[1]) - r;
}"""

func get_c_call(index: int) -> String:
	return wrap_c_2d("sdCircle", "data[%d][0]" % index, index)

func get_gizmo_lines() -> PackedVector3Array:
	var points := super.get_gizmo_lines()
	var segments = 64

	if mod == 0:
		for i in range(segments):
			var a = TAU * float(i) / segments
			var b = TAU * float(i + 1) / segments
			var p1 = Vector2(cos(a), sin(a)) * radius
			var p2 = Vector2(cos(b), sin(b)) * radius

			points.append(Vector3(p1.x, p1.y, height))
			points.append(Vector3(p2.x, p2.y, height))
			points.append(Vector3(p1.x, p1.y, -height))
			points.append(Vector3(p2.x, p2.y, -height))
	else:
		for i in range(segments):
			var a = TAU * float(i) / segments
			var b = TAU * float(i + 1) / segments
			var r_in = max(0.0, offset - radius)
			var r_out = offset + radius

			points.append(Vector3(cos(a) * r_out, 0.0, sin(a) * r_out))
			points.append(Vector3(cos(b) * r_out, 0.0, sin(b) * r_out))
			if r_in > 0.0:
				points.append(Vector3(cos(a) * r_in, 0.0, sin(a) * r_in))
				points.append(Vector3(cos(b) * r_in, 0.0, sin(b) * r_in))

			var c1 = Vector2(offset + cos(a) * radius, sin(a) * radius)
			var c2 = Vector2(offset + cos(b) * radius, sin(b) * radius)
			points.append(Vector3(c1.x, c1.y, 0.0))
			points.append(Vector3(c2.x, c2.y, 0.0))

	return points

func get_gizmo_handles() -> PackedVector3Array:
	var handles := super.get_gizmo_handles()
	var handle_x := radius if mod == 0 else offset + radius
	handles.append(Vector3(handle_x, 0.0, 0.0))
	return handles

func get_handle_name(handle_id: int) -> String:
	return super.get_handle_name(handle_id) if handle_id == 0 else "Radius"

func get_handle_property(handle_id: int) -> StringName:
	return super.get_handle_property(handle_id) if handle_id == 0 else &"radius"

func set_handle_from_ray(handle_id: int, local_from: Vector3, local_dir: Vector3) -> void:
	if handle_id == 0:
		super.set_handle_from_ray(handle_id, local_from, local_dir)
	else:
		var val := _project_ray_on_axis(Vector3.RIGHT, local_from, local_dir, false)
		radius = val if mod == 0 else max(0.05, val - offset)
