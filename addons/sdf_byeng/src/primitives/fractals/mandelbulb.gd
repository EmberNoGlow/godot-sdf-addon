@icon("res://addons/sdf_byeng/assets/icons/primitive/fractal.svg")
@tool
class_name SDFMandelbulb
extends SDFPrimitive

@export var scale_factor: float = 1.0:
	set(value):
		scale_factor = maxf(0.1, value)
		update_gizmos()

@export var power: float = 8.0:
	set(value):
		power = maxf(0.1, value)
		update_gizmos()

@export_range(2, 64, 1) var iterations: int = 8:
	set(value):
		iterations = clampi(value, 2, 64)
		update_gizmos()

@export var bailout: float = 2.0:
	set(value):
		bailout = maxf(1.0, value)
		update_gizmos()

func get_type_id() -> int:
	return 200

func get_size_data() -> Vector4:
	return Vector4(scale_factor, power, float(iterations), bailout)

func get_glsl_function() -> String:
	return """float sdMandelbulb(vec3 p, float s, float power, float iter, float bailout) {
	vec3 z = p / s;
	float dr = 1.0;
	float r = 0.0;
	int max_iter = int(iter);
	for (int i = 0; i < 16; i++) {
		if (i >= max_iter) break;
		r = length(z);
		if (r > bailout) break;
		float theta = acos(clamp(z.z / r, -1.0, 1.0));
		float phi = atan(z.y, z.x);
		dr = pow(r, power - 1.0) * power * dr + 1.0;
		float zr = pow(r, power);
		theta *= power;
		phi *= power;
		z = zr * vec3(sin(theta) * cos(phi), sin(phi) * sin(theta), cos(theta));
		z += p / s;
	}
	return 0.5 * log(r) * r / dr * s;
}"""

func get_glsl_call(index: int) -> String:
	return "sdMandelbulb(lp, data[%d].x, data[%d].y, data[%d].z, data[%d].w)" % [index, index, index, index]

func get_c_function() -> String:
	return """float sdMandelbulb(const float p[3], float s, float power, float iter, float bailout) {
    float px = p[0] / s;
    float py = p[1] / s;
    float pz = p[2] / s;
    float zx = px, zy = py, zz = pz;
    float dr = 1.0f;
    float r = 0.0f;
    int max_iter = (int)iter;
    for (int i = 0; i < max_iter; i++) {
        r = sqrtf(zx * zx + zy * zy + zz * zz);
        if (r > bailout) break;
        float cos_theta = zz / r;
        if (cos_theta < -1.0f) cos_theta = -1.0f;
        if (cos_theta > 1.0f) cos_theta = 1.0f;
        float theta = acosf(cos_theta);
        float phi = atan2f(zy, zx);
        dr = powf(r, power - 1.0f) * power * dr + 1.0f;
        float zr = powf(r, power);
        theta *= power;
        phi *= power;
        zx = zr * sinf(theta) * cosf(phi) + px;
        zy = zr * sinf(phi) * sinf(theta) + py;
        zz = zr * cosf(theta) + pz;
    }
    return 0.5f * logf(r) * r / dr * s;
}"""

func get_c_call(index: int) -> String:
	return "sdMandelbulb(lp, data[%d][0], data[%d][1], data[%d][2], data[%d][3])" % [index, index, index, index]

func get_gizmo_lines() -> PackedVector3Array:
	var r := scale_factor * 1.15
	var points := PackedVector3Array()
	var segments := 32
	for i in range(segments):
		var a0 := (float(i) / segments) * TAU
		var a1 := (float(i + 1) / segments) * TAU
		points.append(Vector3(cos(a0) * r, sin(a0) * r, 0.0))
		points.append(Vector3(cos(a1) * r, sin(a1) * r, 0.0))
		points.append(Vector3(cos(a0) * r, 0.0, sin(a0) * r))
		points.append(Vector3(cos(a1) * r, 0.0, sin(a1) * r))
		points.append(Vector3(0.0, cos(a0) * r, sin(a0) * r))
		points.append(Vector3(0.0, cos(a1) * r, sin(a1) * r))
	return points

func get_gizmo_handles() -> PackedVector3Array:
	return PackedVector3Array([
		Vector3(scale_factor * 1.15, 0.0, 0.0)
	])

func get_handle_name(handle_id: int) -> String:
	return "Scale"

func get_handle_property(handle_id: int) -> StringName:
	return &"scale_factor"

func set_handle_from_ray(handle_id: int, local_from: Vector3, local_dir: Vector3) -> void:
	var dist := _project_ray_on_axis(Vector3.RIGHT, local_from, local_dir, true)
	scale_factor = maxf(0.1, absf(dist) / 1.15)
