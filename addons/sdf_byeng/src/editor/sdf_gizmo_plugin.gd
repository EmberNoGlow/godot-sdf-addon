@tool
extends EditorNode3DGizmoPlugin


func _init() -> void:
	create_material("main", Color.ORANGE)
	create_material("modifier", Color.CYAN)
	create_handle_material("handles")


func _get_gizmo_name() -> String:
	return "SDFGizmos"


func _has_gizmo(for_node_3d: Node3D) -> bool:
	return for_node_3d is SDFPrimitive or for_node_3d is SDFModifier


func _redraw(gizmo: EditorNode3DGizmo) -> void:
	gizmo.clear()
	var node := gizmo.get_node_3d()
	var lines: PackedVector3Array = node.get_gizmo_lines()
	var handles: PackedVector3Array = node.get_gizmo_handles()
	var mat := get_material("modifier" if node is SDFModifier else "main", gizmo)

	if not lines.is_empty():
		gizmo.add_lines(lines, mat, false)
	if not handles.is_empty():
		gizmo.add_handles(handles, get_material("handles", gizmo), [])


func _get_handle_name(gizmo: EditorNode3DGizmo, handle_id: int, secondary: bool) -> String:
	return gizmo.get_node_3d().get_handle_name(handle_id)


func _get_handle_value(gizmo: EditorNode3DGizmo, handle_id: int, secondary: bool) -> Variant:
	var node := gizmo.get_node_3d()
	var prop: StringName = node.get_handle_property(handle_id)
	return {
		"value": node.get(prop) if prop != &"" else null,
		"position": node.position
	}


func _set_handle(gizmo: EditorNode3DGizmo, handle_id: int, secondary: bool, camera: Camera3D, screen_pos: Vector2) -> void:
	var node := gizmo.get_node_3d()
	var ray_from := camera.project_ray_origin(screen_pos)
	var ray_dir := camera.project_ray_normal(screen_pos)
	var inv_transform := node.global_transform.affine_inverse()
	var local_from := inv_transform * ray_from
	var local_dir := (inv_transform.basis * ray_dir).normalized()
	node.set_handle_from_ray(handle_id, local_from, local_dir)



func _commit_handle(gizmo: EditorNode3DGizmo, handle_id: int, secondary: bool, restore: Variant, cancel: bool) -> void:
	var node := gizmo.get_node_3d()
	var prop: StringName = node.get_handle_property(handle_id)
	if prop == &"":
		return

	var old_value: Variant = restore["value"]
	var old_position: Vector3 = restore["position"]

	if cancel:
		node.set(prop, old_value)
		node.position = old_position
		return

	var undo_redo := EditorInterface.get_editor_undo_redo()
	undo_redo.create_action("Change SDF Property")
	undo_redo.add_do_property(node, prop, node.get(prop))
	undo_redo.add_do_property(node, &"position", node.position)
	undo_redo.add_undo_property(node, prop, old_value)
	undo_redo.add_undo_property(node, &"position", old_position)
	undo_redo.commit_action()
