@tool
extends EditorPlugin

const GizmoPlugin = preload("res://addons/sdf_byeng/src/editor/sdf_gizmo_plugin.gd")
var gizmo_plugin: EditorNode3DGizmoPlugin

const NODE_SCRIPT_SDF_MODEL = preload("res://addons/sdf_byeng/src/core/sdf_model.gd")


func _enter_tree() -> void:
	add_custom_type(
		"SDF Model", "Node3D", NODE_SCRIPT_SDF_MODEL, null
	)

	gizmo_plugin = GizmoPlugin.new()
	add_node_3d_gizmo_plugin(gizmo_plugin)

func _exit_tree() -> void:
	remove_custom_type("SDF Model")
	remove_node_3d_gizmo_plugin(gizmo_plugin)
