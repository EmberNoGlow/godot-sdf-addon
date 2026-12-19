@tool
extends EditorPlugin

const GizmoPlugin = preload("res://addons/sdf_byeng/src/editor/sdf_gizmo_plugin.gd")
const NODE_SCRIPT_SDF_MODEL = preload("res://addons/sdf_byeng/src/core/sdf_model.gd")

var gizmo_plugin: EditorNode3DGizmoPlugin
var _overlay_root: MarginContainer
var _status_label: Label
var _progress_bar: ProgressBar
var _current_node: Node
var _hide_token: int = 0

func _enter_tree() -> void:
	add_custom_type("SDF Model", "Node3D", NODE_SCRIPT_SDF_MODEL, null)

	gizmo_plugin = GizmoPlugin.new()
	add_node_3d_gizmo_plugin(gizmo_plugin)

	_setup_viewport_overlay()

func _exit_tree() -> void:
	remove_custom_type("SDF Model")
	remove_node_3d_gizmo_plugin(gizmo_plugin)
	_disconnect_current_node()
	
	if is_instance_valid(_overlay_root):
		_overlay_root.queue_free()

func _setup_viewport_overlay() -> void:
	_overlay_root = MarginContainer.new()
	_overlay_root.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_overlay_root.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_overlay_root.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_overlay_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay_root.visible = false
	
	for side in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		_overlay_root.add_theme_constant_override(side, 24)

	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.11, 0.11, 0.13, 0.92)
	style.border_color = Color(0.28, 0.28, 0.32, 0.9)
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(16)
	panel.add_theme_stylebox_override("panel", style)
	_overlay_root.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)

	_status_label = Label.new()
	_status_label.text = "Baking SDF Mesh..."
	_status_label.add_theme_font_size_override("font_size", 16)
	vbox.add_child(_status_label)

	_progress_bar = ProgressBar.new()
	_progress_bar.indeterminate = true
	_progress_bar.show_percentage = false
	_progress_bar.custom_minimum_size = Vector2(280, 14)
	vbox.add_child(_progress_bar)

	var viewport_3d := EditorInterface.get_editor_viewport_3d(0)
	if viewport_3d and viewport_3d.get_parent():
		viewport_3d.get_parent().add_child(_overlay_root)

func _handles(object: Object) -> bool:
	return is_instance_of(object, NODE_SCRIPT_SDF_MODEL)

func _edit(object: Object) -> void:
	_disconnect_current_node()
	
	if is_instance_of(object, NODE_SCRIPT_SDF_MODEL):
		_current_node = object
		_current_node.baking_state_changed.connect(_on_baking_state_changed)
		if _current_node.is_baking:
			_show_baking()
		else:
			_overlay_root.visible = false
	else:
		_overlay_root.visible = false

func _disconnect_current_node() -> void:
	if is_instance_of(_current_node, NODE_SCRIPT_SDF_MODEL):
		if _current_node.baking_state_changed.is_connected(_on_baking_state_changed):
			_current_node.baking_state_changed.disconnect(_on_baking_state_changed)
	_current_node = null

func _on_baking_state_changed(is_baking: bool) -> void:
	if is_baking:
		_show_baking()
	else:
		_show_done()

func _show_baking() -> void:
	_hide_token += 1
	_status_label.text = "Baking SDF to Mesh..."
	_status_label.remove_theme_color_override("font_color")
	_progress_bar.visible = true
	_overlay_root.visible = true

func _show_done() -> void:
	_hide_token += 1
	var current_token := _hide_token
	
	_status_label.text = "SDF Mesh Ready!"
	_status_label.add_theme_color_override("font_color", Color(0.45, 0.9, 0.5))
	_progress_bar.visible = false
	_overlay_root.visible = true
	
	await get_tree().create_timer(2.5).timeout
	
	if _hide_token == current_token and is_instance_valid(_overlay_root):
		_overlay_root.visible = false
