@tool
class_name SDFTwistModifier
extends SDFModifier

@export var strength: float = 1.0

func get_size_data() -> Vector4:
	return Vector4(strength, 0.0, 0.0, 0.0)

func get_glsl_function() -> String:
	return """vec3 opTwist(vec3 p, float k) {
	float c = cos(k * p.y);
	float s = sin(k * p.y);
	mat2 m = mat2(vec2(c, -s), vec2(s, c));
	p.xz = m * p.xz;
	return p;
}"""

func get_glsl_call(var_name: String, index: int) -> String:
	return "%s = opTwist(%s, mod_data[%d].x);" % [var_name, var_name, index]

func get_distance_multiplier() -> float:
	return clamp(1.0 / (1.0 + abs(strength) * 0.5), 0.2, 1.0)
