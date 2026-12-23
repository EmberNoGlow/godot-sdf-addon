@icon("res://addons/sdf_byeng/assets/icons/node/primitive2d.svg")
@abstract
@tool
class_name SDF2DPrimitive
extends SDFPrimitive

@export_enum("Extrude", "Revolution") var mod: int = 0:
	set(value):
		mod = value
		notify_property_list_changed()
		update_gizmos()

@export var height: float = 0.5:
	set(value):
		height = max(0.01, value)
		update_gizmos()

@export var offset: float = 0.5:
	set(value):
		offset = max(0.0, value)
		update_gizmos()

func _validate_property(property: Dictionary) -> void:
	if property.name == "height":
		property.usage = PROPERTY_USAGE_DEFAULT if mod == 0 else PROPERTY_USAGE_NO_EDITOR
	elif property.name == "offset":
		property.usage = PROPERTY_USAGE_DEFAULT if mod == 1 else PROPERTY_USAGE_NO_EDITOR

func get_type_id() -> int:
	return -2

func get_size_data() -> Vector4:
	return Vector4(0.0, 0.0, 0.0, height if mod == 0 else offset)

func wrap_glsl_2d(call_template: String, index: int) -> String:
	if mod == 0:
		var call_str := call_template % "lp"
		return "opExtrude(%s, lp, data[%d].w)" % [call_str, index]
	else:
		var rev_lp := "opRevolution(lp, data[%d].w)" % index
		return call_template % rev_lp

func wrap_c_2d(func_name: String, args_str: String, index: int) -> String:
	if mod == 0:
		return "opExtrude(%s(lp, %s), lp, data[%d][3])" % [func_name, args_str, index]
	else:
		return "({ float _rp[3]; opRevolution(lp, data[%d][3], _rp); %s(_rp, %s); })" % [index, func_name, args_str]

func get_gizmo_lines() -> PackedVector3Array:
	var points = PackedVector3Array()
	if mod == 0:
		points.append(Vector3(0.0, 0.0, -height))
		points.append(Vector3(0.0, 0.0, height))
	else:
		var segments = 64
		for i in range(segments):
			var a = TAU * float(i) / segments
			var b = TAU * float(i + 1) / segments
			points.append(Vector3(cos(a) * offset, 0.0, sin(a) * offset))
			points.append(Vector3(cos(b) * offset, 0.0, sin(b) * offset))
	return points

func get_gizmo_handles() -> PackedVector3Array:
	if mod == 0:
		return PackedVector3Array([Vector3(0.0, 0.0, height)])
	else:
		return PackedVector3Array([Vector3(offset, 0.0, 0.0)])

func get_handle_name(handle_id: int) -> String:
	return "Height" if mod == 0 else "Offset"

func get_handle_property(handle_id: int) -> StringName:
	return &"height" if mod == 0 else &"offset"

func set_handle_from_ray(handle_id: int, local_from: Vector3, local_dir: Vector3) -> void:
	if mod == 0:
		height = _project_ray_on_axis(Vector3.BACK, local_from, local_dir, false)
	else:
		offset = _project_ray_on_axis(Vector3.RIGHT, local_from, local_dir, false)

func get_structure_data() -> Variant:
	return mod
