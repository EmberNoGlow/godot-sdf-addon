@icon("res://addons/sdf_byeng/assets/icons/primitive2D/rect.svg")
@tool
class_name SDFRect
extends SDF2DPrimitive

@export var size: Vector2 = Vector2(0.5, 0.5):
	set(value):
		size = Vector2(max(0.05, value.x), max(0.05, value.y))
		update_gizmos()

@export_range(-180.0, 180.0, 0.1, "radians_as_degrees") var angle: float = 0.0:
	set(value):
		angle = value
		update_gizmos()

func get_type_id() -> int:
	return 101

func get_size_data() -> Vector4:
	var d := super.get_size_data()
	d.x = size.x
	d.y = size.y
	d.z = angle
	return d

func get_glsl_function() -> String:
	return """
float sdBox(vec3 p, vec2 b, float a) {
	float c = cos(a), s = sin(a);
	vec2 q = mat2(vec2(c, -s), vec2(s, c)) * p.xy;
	vec2 d = abs(q) - b;
	return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
}"""

func get_glsl_call(index: int) -> String:
	var call_tpl := "sdBox(%%s, data[%d].xy, data[%d].z)" % [index, index]
	return wrap_glsl_2d(call_tpl, index)

func get_c_function() -> String:
	return """
float sdBox(const float p[3], float bx, float by, float a) {
	float c = cosf(a);
	float s = sinf(a);
	float qx = c * p[0] + s * p[1];
	float qy = -s * p[0] + c * p[1];
	float dx = fabsf(qx) - bx;
	float dy = fabsf(qy) - by;
	float mx = dx > 0.0f ? dx : 0.0f;
	float my = dy > 0.0f ? dy : 0.0f;
	float m = dx > dy ? dx : dy;
	return sqrtf(mx * mx + my * my) + (m < 0.0f ? m : 0.0f);
}"""

func get_c_call(index: int) -> String:
	return wrap_c_2d("sdBox", "data[%d][0], data[%d][1], data[%d][2]" % [index, index, index], index)

func get_gizmo_lines() -> PackedVector3Array:
	var points := super.get_gizmo_lines()
	var w := size.x
	var h := size.y
	var corners := [
		Vector2(-w, -h).rotated(angle),
		Vector2(w, -h).rotated(angle),
		Vector2(w, h).rotated(angle),
		Vector2(-w, h).rotated(angle)
	]

	if mod == 0:
		for i in range(4):
			var p1: Vector2 = corners[i]
			var p2: Vector2 = corners[(i + 1) % 4]

			points.append(Vector3(p1.x, p1.y, height))
			points.append(Vector3(p2.x, p2.y, height))
			points.append(Vector3(p1.x, p1.y, -height))
			points.append(Vector3(p2.x, p2.y, -height))
	else:
		var segments := 64
		for corner in corners:
			var r := maxf(0.0, offset + corner.x)
			if r > 0.0:
				for i in range(segments):
					var a := TAU * float(i) / segments
					var b := TAU * float(i + 1) / segments
					points.append(Vector3(cos(a) * r, corner.y, sin(a) * r))
					points.append(Vector3(cos(b) * r, corner.y, sin(b) * r))

		for i in range(4):
			var p1: Vector2 = corners[i] + Vector2(offset, 0.0)
			var p2: Vector2 = corners[(i + 1) % 4] + Vector2(offset, 0.0)
			points.append(Vector3(p1.x, p1.y, 0.0))
			points.append(Vector3(p2.x, p2.y, 0.0))

	var base := Vector2.ZERO if mod == 0 else Vector2(offset, 0.0)
	var rot_p1 := base + Vector2(size.x, size.y).rotated(angle)
	var rot_p2 := base + Vector2(size.x + 0.25, size.y).rotated(angle)
	points.append(Vector3(rot_p1.x, rot_p1.y, 0.0))
	points.append(Vector3(rot_p2.x, rot_p2.y, 0.0))

	return points

func get_gizmo_handles() -> PackedVector3Array:
	var handles := super.get_gizmo_handles()
	var base := Vector2.ZERO if mod == 0 else Vector2(offset, 0.0)
	var px := base + Vector2(size.x, 0.0).rotated(angle)
	var py := base + Vector2(0.0, size.y).rotated(angle)
	var prot := base + Vector2(size.x + 0.25, size.y).rotated(angle)
	handles.append(Vector3(px.x, px.y, 0.0))
	handles.append(Vector3(py.x, py.y, 0.0))
	handles.append(Vector3(prot.x, prot.y, 0.0))
	return handles

func get_handle_name(handle_id: int) -> String:
	match handle_id:
		0: return super.get_handle_name(handle_id)
		1: return "Size X"
		2: return "Size Y"
		_: return "Angle"

func get_handle_property(handle_id: int) -> StringName:
	match handle_id:
		0: return super.get_handle_property(handle_id)
		1, 2: return &"size"
		_: return &"angle"

func set_handle_from_ray(handle_id: int, local_from: Vector3, local_dir: Vector3) -> void:
	if handle_id == 0:
		super.set_handle_from_ray(handle_id, local_from, local_dir)
		return

	var base := Vector3.ZERO if mod == 0 else Vector3(offset, 0.0, 0.0)
	if handle_id == 1:
		var dir2 := Vector2.RIGHT.rotated(angle)
		var val := _project_ray_on_axis(Vector3(dir2.x, dir2.y, 0.0), local_from - base, local_dir, false)
		size.x = max(0.05, val)
	elif handle_id == 2:
		var dir2 := Vector2(0.0, 1.0).rotated(angle)
		var val := _project_ray_on_axis(Vector3(dir2.x, dir2.y, 0.0), local_from - base, local_dir, false)
		size.y = max(0.05, val)
	elif handle_id == 3:
		if abs(local_dir.z) > 0.0001:
			var t := -local_from.z / local_dir.z
			var hit := local_from + local_dir * t
			var rel := Vector2(hit.x - base.x, hit.y - base.y)
			var base_angle := atan2(size.y, size.x + 0.25)
			angle = wrapf(rel.angle() - base_angle, -PI, PI)
