@icon("res://addons/sdf_byeng/assets/icons/primitive/box.svg")
@tool
class_name SDFBox
extends SDFPrimitive

@export var size: Vector3 = Vector3.ONE:
	set(value):
		size = Vector3(
			maxf(0.05, value.x),
			maxf(0.05, value.y),
			maxf(0.05, value.z)
		)
		update_gizmos()

@export_range(0.0, 0.5, 0.005) var roundness: float = 0.0:
	set(value):
		roundness = maxf(0.0, value)
		update_gizmos()

func get_type_id() -> int: return 1

func get_size_data() -> Vector4:
	var min_half: float = min(size.x, min(size.y, size.z)) * 0.5
	var r: float = min(roundness, min_half - 0.001)
	var b := (size * 0.5) - Vector3.ONE * r
	return Vector4(b.x, b.y, b.z, r)

func get_glsl_function() -> String:
	return """float sdRoundBox(vec3 p, vec3 b, float r) {
	vec3 q = abs(p) - b;
	return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0) - r;
}"""

func get_glsl_call(index: int) -> String:
	return "sdRoundBox(lp, data[%d].xyz, data[%d].w)" % [index, index]

func get_c_function() -> String:
	return """float sdRoundBox(const float p[3], const float b[3], float r) {
    float s = 0.0f, m = -1e9f;
    for (int i = 0; i < 3; i++) {
        float q = (p[i] < 0.0f ? -p[i] : p[i]) - b[i];
        if (q > 0.0f) s += q * q;
        if (q > m) m = q;
    }
    return sqrtf(s) + (m < 0.0f ? m : 0.0f) - r;
}"""

func get_c_call(index: int) -> String:
	return "sdRoundBox(lp, data[%d], data[%d][3])" % [index, index]

func get_gizmo_lines() -> PackedVector3Array:
	var h := size * 0.5
	var p000 := Vector3(-h.x, -h.y, -h.z)
	var p001 := Vector3(-h.x, -h.y,  h.z)
	var p010 := Vector3(-h.x,  h.y, -h.z)
	var p011 := Vector3(-h.x,  h.y,  h.z)
	var p100 := Vector3( h.x, -h.y, -h.z)
	var p101 := Vector3( h.x, -h.y,  h.z)
	var p110 := Vector3( h.x,  h.y, -h.z)
	var p111 := Vector3( h.x,  h.y,  h.z)
	return PackedVector3Array([
		p000, p001, p001, p011, p011, p010, p010, p000,
		p100, p101, p101, p111, p111, p110, p110, p100,
		p000, p100, p001, p101, p010, p110, p011, p111
	])

func get_gizmo_handles() -> PackedVector3Array:
	var h := size * 0.5
	return PackedVector3Array([
		Vector3( h.x, 0, 0),
		Vector3(-h.x, 0, 0),
		Vector3(0,  h.y, 0),
		Vector3(0, -h.y, 0),
		Vector3(0, 0,  h.z),
		Vector3(0, 0, -h.z)
	])

func get_handle_name(handle_id: int) -> String:
	var names := ["Size +X", "Size -X", "Size +Y", "Size -Y", "Size +Z", "Size -Z"]
	return names[handle_id]

func get_handle_property(handle_id: int) -> StringName:
	return &"size"

func set_handle_from_ray(handle_id: int, local_from: Vector3, local_dir: Vector3) -> void:
	var axis_index := handle_id / 2
	var sign_dir := 1.0 if (handle_id % 2 == 0) else -1.0
	
	var axis := Vector3.ZERO
	axis[axis_index] = 1.0
	
	var dist := _project_ray_on_axis(axis, local_from, local_dir, true)
	var new_size := size
	
	if Input.is_key_pressed(KEY_ALT):
		new_size[axis_index] = absf(dist) * 2.0
		size = new_size
	else:
		var old_val := size[axis_index]
		var opposite_edge := -sign_dir * (old_val * 0.5)
		
		var new_val := maxf(0.05, (dist - opposite_edge) * sign_dir)
		var delta := new_val - old_val
		
		new_size[axis_index] = new_val
		size = new_size
		
		var offset := Vector3.ZERO
		offset[axis_index] = sign_dir * (delta * 0.5)
		translate_object_local(offset)
