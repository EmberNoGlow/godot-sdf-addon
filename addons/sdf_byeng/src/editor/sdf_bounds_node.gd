@icon("res://addons/sdf_byeng/assets/icons/node/bounds.svg")
@tool
class_name SDFBounds
extends MeshInstance3D

@export var bounds_size := Vector3.ONE*10:
	set(value):
		bounds_size = value.max(Vector3(0.01, 0.01, 0.01))
		_update_box()

@export var gizmo_color := Color(0.1, 0.805, 1.0, 0.09):
	set(value):
		gizmo_color = value
		_update_material()


func _enter_tree() -> void:
	if not Engine.is_editor_hint():
		visible = false
		return
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_update_box()
	_update_material()


func _update_box() -> void:
	var box := mesh as BoxMesh
	if not is_instance_valid(box):
		box = BoxMesh.new()
		mesh = box
	box.size = bounds_size


func _update_material() -> void:
	var mat := material_override as StandardMaterial3D
	if not is_instance_valid(mat):
		mat = StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.no_depth_test = false
		material_override = mat
	mat.albedo_color = gizmo_color
