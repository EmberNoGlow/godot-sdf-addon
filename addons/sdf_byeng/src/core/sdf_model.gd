@icon("res://addons/sdf_byeng/assets/icons/node/model.svg")
@tool
class_name SDFModel
extends Node3D

@export_tool_button("Export to OBJ", "GeometryInstance3D") var export_mesh = bake_sdf_mesh

@export var bake_bounds: SDFBounds

@export_category("Dual Contouring")
@export_range(16, 512, 8) var resolution: int = 64
@export_range(1, 64, 1) var bisection_iterations: int = 16
@export_range(0.000001, 0.1, 0.000001) var gradient_epsilon: float = 0.0001
@export_range(0.0000001, 0.01, 0.0000001) var qef_regularization: float = 0.000001

@export_category("Adaptive Topology")
@export var adaptive := true
@export var max_depth: int = 6
@export_range(0.0000001, 0.01, 0.0000001) var error_threshold: float = 0.000001

@export_category("Elastic Relaxation")
@export_range(0, 64, 1) var elastic_iterations: int = 8
@export_range(0.0, 1.0, 0.01) var elastic_relaxation: float = 0.05
@export_range(0, 16, 1) var projection_iterations: int = 2
@export_range(0.0, 1.0, 0.01) var feature_cos: float = 0.75
@export_range(0.0, 1.0, 0.005) var feature_scale: float = 0.05

@export_category("Decimate")
@export var decimate_enabled: bool = true
@export_range(0.0001, 0.5, 0.0001) var decimate_error_factor: float = 0.01
@export_range(0.0, 180.0, 1.0) var normals_crease_angle: float = 45.0

@export_group("Debug Tools")
@export_tool_button("Export C", "Save") var export_c = export_c_file
@export_tool_button("Bake 3D Texture", "ImageTexture3D") var bake_3d_tex_btn = debug_bake_3d_texture
@export_subgroup("3D Texture Baking")
@export var bake_grid_size := Vector2i(8, 8)
@export var bake_slice_resolution := Vector2i(64, 64)

var _mesh_instance: MeshInstance3D
var _material: ShaderMaterial
var _default_material: SDFMaterial
var _materials: Array[SDFMaterial] = []
var _material_indices: Dictionary = {}
var _last_structure_hash: int = -1
var _last_params_hash: int = -1

var is_baking: bool = false
var _bake_thread: Thread

const export_res_dir : String = "res://addons/sdf_byeng/data"

signal baking_state_changed(is_baking: bool)

func _enter_tree() -> void:
	if not is_instance_valid(_default_material):
		_default_material = SDFMaterial.new()
	_setup_render_mesh()
	_last_structure_hash = -1


func _setup_render_mesh() -> void:
	if is_instance_valid(_mesh_instance):
		return
	_mesh_instance = MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(40, 40, 40) # TODO
	_mesh_instance.mesh = box
	_material = ShaderMaterial.new()
	_mesh_instance.material_override = _material
	_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mesh_instance)


func _process(_delta: float) -> void:
	if not is_instance_valid(_material) or not is_instance_valid(_mesh_instance):
		return
	_materials = []
	_material_indices = {}
	var global_mods := _get_modifiers(self)
	var items := _capture_items(self, Transform3D.IDENTITY, {})
	var structure_hash := _get_structure_hash(items, global_mods)
	if structure_hash != _last_structure_hash:
		_last_structure_hash = structure_hash
		_last_params_hash = -1
		_rebuild_shader(false, items, global_mods)
	if items.is_empty():
		return
	var params_hash := _get_params_hash(items, global_mods)
	if params_hash != _last_params_hash:
		_last_params_hash = params_hash
		_update_shader_uniforms(items, global_mods)


func _get_modifiers(parent: Node) -> Array[SDFModifier]:
	var mods: Array[SDFModifier] = []
	for child in parent.get_children():
		if child is SDFModifier and child.visible:
			mods.append(child)
	return mods


func _get_effective_material(prim: SDFPrimitive) -> SDFMaterial:
	if not is_instance_valid(_default_material):
		_default_material = SDFMaterial.new()
	var mat = prim.get("material")
	return mat if mat is SDFMaterial else _default_material


func _register_material(mat: SDFMaterial) -> int:
	if not _material_indices.has(mat):
		_material_indices[mat] = _materials.size()
		_materials.append(mat)
	return _material_indices[mat]


func _capture_items(parent: Node, space: Transform3D, visited: Dictionary) -> Array[SDFShaderBuilder.Item]:
	var items: Array[SDFShaderBuilder.Item] = []
	for child in parent.get_children():
		if not ((child is SDFPrimitive or child is SDFGroup) and child.visible):
			continue
		var item := SDFShaderBuilder.Item.new()
		item.node = child
		item.space = space
		item.modifiers = _get_modifiers(child)
		if child is SDFPrimitive:
			item.material = _get_effective_material(child)
			item.material_index = _register_material(item.material)
		else:
			var target: SDFGroup = child.source_group if is_instance_valid(child.source_group) else child
			item.target = target
			if visited.has(target):
				item.skipped = true
			else:
				var next_space := space
				if target != child:
					next_space = space * child.global_transform * target.global_transform.affine_inverse()
				var next_visited := visited.duplicate()
				next_visited[target] = true
				item.children = _capture_items(target, next_space, next_visited)
		items.append(item)
	return items


func _get_structure_hash(items: Array[SDFShaderBuilder.Item], global_mods: Array[SDFModifier]) -> int:
	var tokens := []
	_append_modifier_structure(tokens, global_mods)
	_append_items_structure(tokens, items)
	return tokens.hash()


func _append_modifier_structure(tokens: Array, mods: Array[SDFModifier]) -> void:
	for m in mods:
		tokens.append(m.get_script())
		tokens.append(m.get_structure_data())


func _append_items_structure(tokens: Array, items: Array[SDFShaderBuilder.Item]) -> void:
	for item in items:
		tokens.append(item.node.get_script())
		tokens.append(item.node.operation)
		tokens.append(item.node.smoothness <= 0.001)
		_append_modifier_structure(tokens, item.modifiers)
		if item.is_group:
			tokens.append(item.target.get_instance_id())
			_append_items_structure(tokens, item.children)
		else:
			var mat := item.material
			tokens.append(item.node.get_structure_data())
			tokens.append(mat.get_instance_id())
			tokens.append(is_instance_valid(mat.albedo_texture))
			tokens.append(is_instance_valid(mat.normal_texture))
			tokens.append(is_instance_valid(mat.roughness_texture))


func _get_params_hash(items: Array[SDFShaderBuilder.Item], global_mods: Array[SDFModifier]) -> int:
	var tokens := []
	_append_modifier_params(tokens, global_mods)
	_append_items_params(tokens, items)
	return tokens.hash()


func _append_modifier_params(tokens: Array, mods: Array[SDFModifier]) -> void:
	for m in mods:
		tokens.append(m.transform)
		tokens.append(m.get_size_data())
		tokens.append(m.get_distance_multiplier())


func _append_items_params(tokens: Array, items: Array[SDFShaderBuilder.Item]) -> void:
	for item in items:
		tokens.append(item.node.global_transform)
		tokens.append(item.node.smoothness)
		_append_modifier_params(tokens, item.modifiers)
		if item.is_group:
			_append_items_params(tokens, item.children)
		else:
			tokens.append(item.node.get_size_data())
			var mat := item.material
			tokens.append(mat.albedo_color)
			tokens.append(mat.albedo_texture)
			tokens.append(mat.normal_texture)
			tokens.append(mat.normal_strength)
			tokens.append(mat.roughness_texture)
			tokens.append(mat.roughness)
			tokens.append(mat.metallic)
			tokens.append(mat.uv_scale)


func _rebuild_shader(is3dtex: bool, items: Array[SDFShaderBuilder.Item], global_mods: Array[SDFModifier]) -> void:
	var builder := SDFShaderBuilder.new()
	var code := builder.build(is3dtex, items, global_mods, _materials)
	if code.is_empty():
		_mesh_instance.visible = false
		return
	_mesh_instance.visible = true
	var shader := Shader.new()
	shader.code = code
	_material.shader = shader


func _update_shader_uniforms(items: Array[SDFShaderBuilder.Item], global_mods: Array[SDFModifier]) -> void:
	var buffers := UniformBuffers.new()
	for m in global_mods:
		buffers.add_modifier(m)
	_collect_uniforms(items, buffers)
	buffers.apply(_material, _materials)


func _collect_uniforms(items: Array[SDFShaderBuilder.Item], buffers: UniformBuffers) -> void:
	for item in items:
		buffers.smoothness.append(item.node.smoothness)
		if item.skipped:
			continue
		for m in item.modifiers:
			buffers.add_modifier(m)
		if item.is_group:
			buffers.group_inv_transforms.append(item.node.global_transform.affine_inverse())
			buffers.group_transforms.append(item.node.global_transform)
			_collect_uniforms(item.children, buffers)
		else:
			buffers.prim_inv_transforms.append((item.space * item.node.global_transform).affine_inverse())
			buffers.prim_data.append(item.node.get_size_data())


class UniformBuffers:
	var prim_inv_transforms: Array[Transform3D] = []
	var prim_data: Array[Vector4] = []
	var smoothness: Array[float] = []
	var group_inv_transforms: Array[Transform3D] = []
	var group_transforms: Array[Transform3D] = []
	var mod_data: Array[Vector4] = []
	var mod_inv_transforms: Array[Transform3D] = []
	var mod_transforms: Array[Transform3D] = []

	var bounds_transform: Transform3D = Transform3D.IDENTITY
	var bounds_size: Vector3 = Vector3.ONE
	var has_bounds: bool = false

	func set_bounds(bounds: SDFBounds) -> void:
		if not is_instance_valid(bounds):
			has_bounds = false
			return

		bounds_transform = bounds.global_transform
		bounds_size = bounds.bounds_size
		has_bounds = true

	func add_modifier(modifier: SDFModifier) -> void:
		mod_data.append(modifier.get_size_data())
		mod_inv_transforms.append(modifier.transform.affine_inverse())
		mod_transforms.append(modifier.transform)

	func apply(material: ShaderMaterial, materials: Array[SDFMaterial]) -> void:
		if not prim_inv_transforms.is_empty():
			material.set_shader_parameter("inv_transforms", prim_inv_transforms)
			material.set_shader_parameter("data", prim_data)
		if not smoothness.is_empty():
			material.set_shader_parameter("smoothness", smoothness)
		if not group_inv_transforms.is_empty():
			material.set_shader_parameter("grp_inv_transforms", group_inv_transforms)
			material.set_shader_parameter("grp_transforms", group_transforms)
		if not mod_data.is_empty():
			material.set_shader_parameter("mod_data", mod_data)
			material.set_shader_parameter("mod_inv_transforms", mod_inv_transforms)
			material.set_shader_parameter("mod_transforms", mod_transforms)
		if materials.is_empty():
			return
		var albedos: Array[Color] = []
		var pbr: Array[Vector4] = []
		for i in materials.size():
			var mat := materials[i]
			albedos.append(mat.albedo_color)
			pbr.append(Vector4(mat.roughness, mat.metallic, mat.normal_strength, 0.0))
			material.set_shader_parameter("mat_uv_scale_%d" % i, mat.uv_scale)
			for channel in SDFShaderBuilder.TEXTURE_CHANNELS:
				var texture = mat.get(channel.property)
				if is_instance_valid(texture):
					material.set_shader_parameter(channel.sampler % i, texture)
		material.set_shader_parameter("mat_albedos", albedos)
		material.set_shader_parameter("mat_pbr", pbr)

	func save_to_file(path: String, settings: Dictionary = {}) -> void:
		var data := {
			"inv_transforms": _flatten_transforms(prim_inv_transforms),
			"data": _flatten_vectors(prim_data),
			"smoothness": smoothness,

			"grp_inv_transforms": _flatten_transforms(group_inv_transforms),
			"grp_transforms": _flatten_transforms(group_transforms),

			"mod_data": _flatten_vectors(mod_data),
			"mod_inv_transforms": _flatten_transforms(mod_inv_transforms),
			"mod_transforms": _flatten_transforms(mod_transforms),
		
			"bounds": {
				"transform": _flatten_transforms([bounds_transform]),
				"size": [
					bounds_size.x,
					bounds_size.y,
					bounds_size.z
				],
				"enabled": has_bounds
			},
			
			"settings": settings
		}

		var file := FileAccess.open(path, FileAccess.WRITE)
		if file == null:
			push_error("Cannot save SDF parameters")
			return

		file.store_string(JSON.stringify(data))
		file.close()


	func _flatten_vectors(values: Array[Vector4]) -> Array:
		var result := []
		for v in values:
			result.append_array([v.x, v.y, v.z, v.w])
		return result


	func _flatten_transforms(values: Array[Transform3D]) -> Array:
		var result := []
		for t in values:
			var b := t.basis
			var o := t.origin

			result.append_array([
				b.x.x, b.x.y, b.x.z, 0.0,
				b.y.x, b.y.y, b.y.z, 0.0,
				b.z.x, b.z.y, b.z.z, 0.0,
				o.x, o.y, o.z, 1.0
			])

		return result

func debug_bake_3d_texture() -> ImageTexture3D:
	if not is_instance_valid(bake_bounds):
		push_warning("SDFBounds node not specified on SDFModel")
		return null
	
	_materials = []
	_material_indices = {}
	var global_mods := _get_modifiers(self)
	var items := _capture_items(self, Transform3D.IDENTITY, {})
	if items.is_empty():
		push_warning("No active primitives for baking.")
		return null

	var builder := SDFShaderBuilder.new()
	var code := builder.build(true, items, global_mods, [])
	if code.is_empty():
		return null

	var bake_mat := ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = code
	bake_mat.shader = shader

	var buffers := UniformBuffers.new()
	for m in global_mods:
		buffers.add_modifier(m)
	_collect_uniforms(items, buffers)
	buffers.apply(bake_mat, _materials)

	bake_mat.set_shader_parameter("grid_size", bake_grid_size)
	bake_mat.set_shader_parameter("bounds_transform", bake_bounds.global_transform)
	bake_mat.set_shader_parameter("bounds_size", bake_bounds.bounds_size)

	var total_size := bake_slice_resolution * bake_grid_size
	var viewport := SubViewport.new()
	viewport.size = total_size
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	viewport.transparent_bg = false
	viewport.use_hdr_2d = false

	var rect := ColorRect.new()
	rect.size = Vector2(total_size)
	rect.material = bake_mat
	viewport.add_child(rect)

	add_child(viewport)
	await RenderingServer.frame_post_draw

	var atlas_image: Image = viewport.get_texture().get_image()
	viewport.queue_free()

	var slices: Array = []
	for y in bake_grid_size.y:
		for x in bake_grid_size.x:
			var region := Rect2i(Vector2i(x, y) * bake_slice_resolution, bake_slice_resolution)
			slices.append(atlas_image.get_region(region))

	var tex3d := ImageTexture3D.new()
	var err := tex3d.create(
		atlas_image.get_format(),
		bake_slice_resolution.x,
		bake_slice_resolution.y,
		slices.size(),
		false,
		slices
	)

	if err != OK:
		push_error("SDFModel ImageTexture3D: %s" % error_string(err))
		return null

	var path : String = export_res_dir+"/baked_sdf_atlas"

	var dir := path.get_base_dir()

	if not DirAccess.dir_exists_absolute(dir):
		var derr := DirAccess.make_dir_recursive_absolute(dir)
		if derr != OK:
			push_error("Cannot create directory: " + dir)
			return

	ResourceSaver.save(tex3d, path+".res")
	atlas_image.save_png(path+".png")
	print("3D texture baked successfully. (%dx%dx%d)" % [
		bake_slice_resolution.x, bake_slice_resolution.y, slices.size()
	])
	return tex3d

func export_c_file() -> void:
	_materials = []
	_material_indices = {}

	var global_mods := _get_modifiers(self)
	var items := _capture_items(self, Transform3D.IDENTITY, {})

	if items.is_empty():
		push_warning("SDFModel: No active primitives to export.")
		return

	var builder := SDFShaderBuilder.new()
	var code := builder.build_c(items, global_mods)

	if code.is_empty():
		push_warning("SDFModel: Failed to generate C code.")
		return

	var path : String = export_res_dir+"/generated.c"

	var dir := path.get_base_dir()

	if not DirAccess.dir_exists_absolute(dir):
		var err := DirAccess.make_dir_recursive_absolute(dir)
		if err != OK:
			push_error("Cannot create directory: " + dir)
			return

	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("SDFModel: Cannot save C file: " + error_string(FileAccess.get_open_error()))
		return

	file.store_string(code)
	file.close()

	print("C code exported successfully: ", path)

	var buffers := UniformBuffers.new()

	for m in global_mods:
		buffers.add_modifier(m)

	_collect_uniforms(items, buffers)

	buffers.set_bounds(bake_bounds)
	buffers.save_to_file(export_res_dir + "/generated.json", {
		"resolution":               resolution,
		"bisection_iterations":     bisection_iterations,
		"gradient_epsilon":         gradient_epsilon,
		"qef_regularization":       qef_regularization,
		"elastic_iterations":       elastic_iterations,
		"elastic_relaxation":       elastic_relaxation,
		"projection_iterations":    projection_iterations,
		"feature_cos":              feature_cos,
		"feature_scale":            feature_scale,
		"adaptive":                 adaptive,
		"max_depth":                max_depth,
		"error_threshold":          error_threshold,
		"decimate_enabled":         decimate_enabled,
		"decimate_error_factor":    decimate_error_factor,
		"normals_crease_angle":     normals_crease_angle
	})

func bake_sdf_mesh() -> void:
	if is_baking:
		return
	
	is_baking = true
	baking_state_changed.emit(true)
	
	export_c_file()
	
	var bin_name := "iso2m.exe" if OS.get_name() == "Windows" else "iso2m"
	var bin_path: String = ProjectSettings.globalize_path("res://addons/sdf_byeng/bin/" + bin_name)
	
	_bake_thread = Thread.new()
	_bake_thread.start(_run_mesher_in_thread.bind(bin_path))


func _run_mesher_in_thread(bin_path: String) -> void:
	if OS.get_name() == "Linux":
		OS.execute("chmod", ["+x", bin_path])
		
	var output := []
	var exit_code := OS.execute(bin_path, [], output, true)
	
	_on_bake_finished.call_deferred(exit_code, output)


func _on_bake_finished(exit_code: int, output: Array) -> void:
	if _bake_thread != null:
		_bake_thread.wait_to_finish()
		_bake_thread = null
		
	is_baking = false
	baking_state_changed.emit(false)
		
	if exit_code != 0:
		push_error("SDF Mesher failed:\n" + "\n".join(output))
		return
		
	print("\n".join(output))
	
	if Engine.is_editor_hint():
		EditorInterface.get_resource_filesystem().scan()
