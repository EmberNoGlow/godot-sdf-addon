@icon("res://addons/sdf_byeng/assets/icons/modifier/mirror.svg")
@tool
class_name SDFMirrorModifier
extends SDFModifier

@export var mirror_x: bool = true
@export var mirror_y: bool = false
@export var mirror_z: bool = false
@export var offset: Vector3 = Vector3.ZERO

func get_size_data() -> Vector4:
	return Vector4(offset.x, offset.y, offset.z, 0.0)

func get_glsl_function() -> String:
	return """vec3 opMirror(vec3 p, vec3 mask, vec3 off) {
	p -= off;
	p = mix(p, abs(p), mask);
	return p + off;
}"""

func get_glsl_call(var_name: String, index: int) -> String:
	return "%s = opMirror(%s, vec3(%f, %f, %f), mod_data[%d].xyz);" % [
		var_name, var_name,
		1.0 if mirror_x else 0.0,
		1.0 if mirror_y else 0.0,
		1.0 if mirror_z else 0.0,
		index
	]

func get_c_function() -> String:
	return """void opMirror(float p[3], int mask, const float off[3]) {
	for (int i = 0; i < 3; i++) {
		if (mask & (1 << i)) {
			float d = p[i] - off[i];
			p[i] = (d < 0.0f ? -d : d) + off[i];
		}
	}
}"""

func get_c_call(var_name: String, index: int) -> String:
	var mask := (1 if mirror_x else 0) | (2 if mirror_y else 0) | (4 if mirror_z else 0)
	return "opMirror(%s, %d, mod_data[%d]);" % [var_name, mask, index]

func get_structure_data() -> Variant:
	return {
		"mirror_x": mirror_x,
		"mirror_y": mirror_y,
		"mirror_z": mirror_z
	}
