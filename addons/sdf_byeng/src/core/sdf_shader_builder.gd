@tool
class_name SDFShaderBuilder
extends RefCounted

const SHADER_TYPE_SPATIAL := """shader_type spatial;
render_mode cull_front, depth_draw_opaque, shadows_disabled;
"""

const SHADER_TYPE_CANVAS := """shader_type canvas_item;
"""

const SHADER_HEADER := """
struct HitInfo {
	float dist;
	int mat_a;
	int mat_b;
	float blend;
};

struct SurfaceData {
	vec3 albedo;
	vec3 normal;
	float roughness;
	float metallic;
};

"""

const BASE_UNIFORMS := """uniform mat4 inv_transforms[%d];
uniform vec4 data[%d];
uniform float smoothness[%d];
uniform vec4 mat_albedos[%d];
uniform vec4 mat_pbr[%d];
"""

const GROUP_UNIFORMS := """uniform mat4 grp_inv_transforms[%d];
uniform mat4 grp_transforms[%d];
"""

const MODIFIER_UNIFORMS := """uniform vec4 mod_data[%d];
uniform mat4 mod_inv_transforms[%d];
uniform mat4 mod_transforms[%d];
"""

const TEXTURE_CHANNELS := [
	{
		"property": "albedo_texture",
		"sampler": "mat_albedo_tex_%d",
		"hint": "source_color",
		"statement": "s.albedo *= triplanarAlbedo({tex}, p, w, {uv});",
	},
	{
		"property": "normal_texture",
		"sampler": "mat_normal_tex_%d",
		"hint": "hint_normal",
		"statement": "s.normal = triplanarNormal({tex}, p, n, w, {uv}, mat_pbr[{idx}].z);",
	},
	{
		"property": "roughness_texture",
		"sampler": "mat_rough_tex_%d",
		"hint": "hint_roughness_r",
		"statement": "s.roughness *= triplanarFloat({tex}, p, w, {uv});",
	},
]

const BOOLEAN_OPS := {
	SDFPrimitive.Operation.UNION: {"sharp": "opUnion", "smooth": "opSmoothUnion", "reversed": false},
	SDFPrimitive.Operation.SUBTRACTION: {"sharp": "opSubtraction", "smooth": "opSmoothSubtraction", "reversed": true},
	SDFPrimitive.Operation.INTERSECTION: {"sharp": "opIntersection", "smooth": "opSmoothIntersection", "reversed": false},
}

const BOOLEAN_LIBRARY := """HitInfo opSmoothUnion(HitInfo d1, HitInfo d2, float k) {
	if (k <= 0.001) return (d1.dist < d2.dist) ? d1 : d2;
	float h = clamp(0.5 + 0.5 * (d2.dist - d1.dist) / k, 0.0, 1.0);
	float dist = mix(d2.dist, d1.dist, h) - k * h * (1.0 - h);
	int ma = (h > 0.5) ? d1.mat_a : d2.mat_a;
	int mb = (h > 0.5) ? d2.mat_a : d1.mat_a;
	float b = (h > 0.5) ? (1.0 - h) : h;
	return HitInfo(dist, ma, mb, b);
}

HitInfo opSmoothSubtraction(HitInfo d1, HitInfo d2, float k) {
	if (k <= 0.001) return (-d1.dist > d2.dist) ? HitInfo(-d1.dist, d1.mat_a, d1.mat_b, d1.blend) : d2;
	float h = clamp(0.5 - 0.5 * (d2.dist + d1.dist) / k, 0.0, 1.0);
	float dist = mix(d2.dist, -d1.dist, h) + k * h * (1.0 - h);
	int ma = (h > 0.5) ? d1.mat_a : d2.mat_a;
	int mb = (h > 0.5) ? d2.mat_a : d1.mat_a;
	float b = (h > 0.5) ? (1.0 - h) : h;
	return HitInfo(dist, ma, mb, b);
}

HitInfo opSmoothIntersection(HitInfo d1, HitInfo d2, float k) {
	if (k <= 0.001) return (d1.dist > d2.dist) ? d1 : d2;
	float h = clamp(0.5 - 0.5 * (d2.dist - d1.dist) / k, 0.0, 1.0);
	float dist = mix(d2.dist, d1.dist, h) + k * h * (1.0 - h);
	int ma = (h > 0.5) ? d1.mat_a : d2.mat_a;
	int mb = (h > 0.5) ? d2.mat_a : d1.mat_a;
	float b = (h > 0.5) ? (1.0 - h) : h;
	return HitInfo(dist, ma, mb, b);
}

HitInfo opUnion(HitInfo d1, HitInfo d2) {
	return (d1.dist < d2.dist) ? d1 : d2;
}

HitInfo opSubtraction(HitInfo d1, HitInfo d2) {
	return (-d1.dist > d2.dist) ? HitInfo(-d1.dist, d1.mat_a, d1.mat_b, d1.blend) : d2;
}

HitInfo opIntersection(HitInfo d1, HitInfo d2) {
	return (d1.dist > d2.dist) ? d1 : d2;
}

"""

const TRIPLANAR_LIBRARY := """vec3 triplanarAlbedo(sampler2D tex, vec3 p, vec3 w, vec2 scale) {
	vec3 x = texture(tex, p.zy * scale).rgb;
	vec3 y = texture(tex, p.xz * scale).rgb;
	vec3 z = texture(tex, p.xy * scale).rgb;
	return x * w.x + y * w.y + z * w.z;
}

float triplanarFloat(sampler2D tex, vec3 p, vec3 w, vec2 scale) {
	float x = texture(tex, p.zy * scale).r;
	float y = texture(tex, p.xz * scale).r;
	float z = texture(tex, p.xy * scale).r;
	return x * w.x + y * w.y + z * w.z;
}

vec3 triplanarNormal(sampler2D tex, vec3 p, vec3 n, vec3 w, vec2 scale, float strength) {
	vec3 tnormalX = texture(tex, p.zy * scale).xyz * 2.0 - 1.0;
	vec3 tnormalY = texture(tex, p.xz * scale).xyz * 2.0 - 1.0;
	vec3 tnormalZ = texture(tex, p.xy * scale).xyz * 2.0 - 1.0;

	tnormalX.xy *= strength;
	tnormalY.xy *= strength;
	tnormalZ.xy *= strength;

	vec3 axisSign = sign(n);
	tnormalX.z *= axisSign.x;
	tnormalY.z *= axisSign.y;
	tnormalZ.z *= axisSign.z;

	vec3 worldX = vec3(tnormalX.z, tnormalX.y + n.y, tnormalX.x + n.z);
	vec3 worldY = vec3(tnormalY.x + n.x, tnormalY.z, tnormalY.y + n.z);
	vec3 worldZ = vec3(tnormalZ.x + n.x, tnormalZ.y + n.y, tnormalZ.z);

	return normalize(worldX * w.x + worldY * w.y + worldZ * w.z);
}


"""

const MATERIAL_EVAL := """SurfaceData evalMaterial(int id, vec3 p, vec3 n, vec3 w) {
	SurfaceData s;
	s.albedo = mat_albedos[id].rgb;
	s.normal = n;
	s.roughness = mat_pbr[id].x;
	s.metallic = mat_pbr[id].y;
%s	return s;
}

"""

const MAP_FUNCTION := """HitInfo map(vec3 p) {
	HitInfo res = HitInfo(10000.0, 0, 0, 0.0);
	vec3 lp;
	float d;
	HitInfo cur;
%s	return res;
}

"""

const NORMAL_FUNCTION := """vec3 calcNormal(vec3 p) {
	const float h = 0.001;
	const vec2 k = vec2(1.0, -1.0);
	return normalize(
		k.xyy * map(p + k.xyy * h).dist +
		k.yyx * map(p + k.yyx * h).dist +
		k.yxy * map(p + k.yxy * h).dist +
		k.xxx * map(p + k.xxx * h).dist
	);
}

"""

const FRAGMENT_FUNCTION := """void fragment() {
	vec3 ro = (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 world_pos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 rd = normalize(world_pos - ro);

	int max_steps = 128;
	float t = 0.0;
	bool hit = false;
	HitInfo res;

	for (int i = 0; i < max_steps; i++) {
		vec3 p = ro + rd * t;
		res = map(p);
		float eps = 0.001;
		if (res.dist < eps) {
			hit = true;
			break;
		}
		t += res.dist;
		if (t > 100.0) break;
	}

	if (!hit) discard;

	vec3 p = ro + rd * t;
	vec3 n = calcNormal(p);

	vec3 blend_weights = pow(abs(n), vec3(4.0));
	blend_weights /= max(blend_weights.x + blend_weights.y + blend_weights.z, 0.0001);

	SurfaceData surf = evalMaterial(res.mat_a, p, n, blend_weights);
	if (res.blend > 0.01 && res.mat_a != res.mat_b) {
		SurfaceData surf_b = evalMaterial(res.mat_b, p, n, blend_weights);
		surf.albedo = mix(surf.albedo, surf_b.albedo, res.blend);
		surf.normal = normalize(mix(surf.normal, surf_b.normal, res.blend));
		surf.roughness = mix(surf.roughness, surf_b.roughness, res.blend);
		surf.metallic = mix(surf.metallic, surf_b.metallic, res.blend);
	}

	vec4 view_pos = VIEW_MATRIX * vec4(p, 1.0);
	LIGHT_VERTEX = view_pos.xyz;

	vec4 clip_pos = PROJECTION_MATRIX * view_pos;
	float ndc_depth = clip_pos.z / clip_pos.w;
	
	#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		DEPTH = ndc_depth * 0.5 + 0.5;
	#else
		DEPTH = ndc_depth;
	#endif

	NORMAL = normalize((VIEW_MATRIX * vec4(surf.normal, 0.0)).xyz);
	ALBEDO = surf.albedo;
	ROUGHNESS = surf.roughness;
	METALLIC = surf.metallic;
}
"""

const TEX3D_FUNCTION := """
uniform ivec2 grid_size = ivec2(8, 8);
uniform mat4 bounds_transform;
uniform vec3 bounds_size = vec3(10.0);

void fragment() {
	vec2 grid_f = vec2(grid_size);
	vec2 cell_coord = floor(UV * grid_f);
	vec2 local_uv = fract(UV * grid_f);

	float total_slices = grid_f.x * grid_f.y;
	float slice_index = cell_coord.y * grid_f.x + cell_coord.x;
	float z_norm = (slice_index + 0.5) / total_slices;

	vec3 uvw = vec3(local_uv.x, 1.0 - local_uv.y, z_norm);
	vec3 local_p = (uvw - 0.5) * bounds_size;
	
	vec3 p = (bounds_transform * vec4(local_p, 1.0)).xyz;

	HitInfo res = map(p);

	float narrow_band = 0.5;
	float encoded_sdf = clamp(res.dist / narrow_band * 0.5 + 0.5, 0.0, 1.0);
	COLOR = vec4(vec3(encoded_sdf), 1.0);
}
"""

class Item:
	var node: Node3D
	var material: SDFMaterial
	var material_index: int = -1
	var target: SDFGroup
	var space: Transform3D = Transform3D.IDENTITY
	var modifiers: Array[SDFModifier] = []
	var children: Array[Item] = []
	var skipped: bool = false

	var is_group: bool:
		get:
			return node is SDFGroup


var _items: Array[Item] = []
var _global_modifiers: Array[SDFModifier] = []
var _materials: Array[SDFMaterial] = []
var _shape_funcs: Dictionary = {}
var _modifier_funcs: Dictionary = {}
var _prim_count: int = 0
var _smooth_count: int = 0
var _group_count: int = 0
var _modifier_count: int = 0
var _body: String = ""


func build(is3dtex: bool, items: Array[Item], global_modifiers: Array[SDFModifier], materials: Array[SDFMaterial]) -> String:
	_items = items
	_global_modifiers = global_modifiers
	_materials = materials
	var body := _build_map_body()
	if body.is_empty():
		return ""
	
	var shader_type := SHADER_TYPE_CANVAS if is3dtex else SHADER_TYPE_SPATIAL
	var code := shader_type + SHADER_HEADER + _build_uniform_declarations() + "\n"
	
	for fn_code in _shape_funcs.values():
		code += fn_code + "\n\n"
	for fn_code in _modifier_funcs.values():
		code += fn_code + "\n\n"
		
	code += BOOLEAN_LIBRARY
	
	if is3dtex:
		code += MAP_FUNCTION % body
		code += TEX3D_FUNCTION
	else:
		code += TRIPLANAR_LIBRARY
		code += _build_material_eval()
		code += MAP_FUNCTION % body
		code += NORMAL_FUNCTION
		code += FRAGMENT_FUNCTION
		
	return code


func _build_map_body() -> String:
	var dist_mult := _apply_modifiers("p", _global_modifiers)
	var has_content := _build_block(_items, "p", "res")
	if not has_content or _prim_count == 0:
		return ""
	if dist_mult < 0.999:
		_emit("res.dist *= %f;" % dist_mult)
	return _body


func _build_block(items: Array[Item], pos_var: String, res_var: String) -> bool:
	var has_content := false
	for item in items:
		var smooth_idx := _smooth_count
		_smooth_count += 1
		if item.skipped:
			continue
		if item.is_group:
			if _build_group(item, pos_var, res_var, smooth_idx, not has_content):
				has_content = true
		else:
			_build_primitive(item, pos_var, res_var, smooth_idx, not has_content)
			has_content = true
	return has_content


func _build_primitive(item: Item, pos_var: String, res_var: String, smooth_idx: int, is_first: bool) -> void:
	var prim: SDFPrimitive = item.node
	_register_func(_shape_funcs, prim.get_script(), prim.get_glsl_function())
	var prim_idx := _prim_count
	_prim_count += 1
	_emit("lp = (inv_transforms[%d] * vec4(%s, 1.0)).xyz;" % [prim_idx, pos_var])
	var dist_mult := _apply_modifiers("lp", item.modifiers)
	_emit("d = %s * %f;" % [prim.get_glsl_call(prim_idx), dist_mult])
	_emit("cur = HitInfo(d, %d, %d, 0.0);" % [item.material_index, item.material_index])
	_emit_boolean_op(res_var, "cur", prim.operation, prim.smoothness <= 0.001, smooth_idx, is_first)


func _build_group(item: Item, pos_var: String, res_var: String, smooth_idx: int, is_first: bool) -> bool:
	var group: SDFGroup = item.node
	var group_idx := _group_count
	_group_count += 1
	var group_pos := "gp_%d" % group_idx
	var group_res := "gres_%d" % group_idx
	_emit("vec3 %s = %s;" % [group_pos, pos_var])
	var dist_mult := 1.0
	if not item.modifiers.is_empty():
		_emit("%s = (grp_inv_transforms[%d] * vec4(%s, 1.0)).xyz;" % [group_pos, group_idx, group_pos])
		dist_mult = _apply_modifiers(group_pos, item.modifiers)
		_emit("%s = (grp_transforms[%d] * vec4(%s, 1.0)).xyz;" % [group_pos, group_idx, group_pos])
	_emit("HitInfo %s = HitInfo(10000.0, 0, 0, 0.0);" % group_res)
	if not _build_block(item.children, group_pos, group_res):
		return false
	if dist_mult < 0.999:
		_emit("%s.dist *= %f;" % [group_res, dist_mult])
	_emit_boolean_op(res_var, group_res, group.operation, group.smoothness <= 0.001, smooth_idx, is_first)
	return true


func _apply_modifiers(pos_var: String, modifiers: Array[SDFModifier]) -> float:
	var dist_mult := 1.0
	for m in modifiers:
		_register_func(_modifier_funcs, m.get_script(), m.get_glsl_function())
		var mod_idx := _modifier_count
		_modifier_count += 1
		_emit("%s = (mod_inv_transforms[%d] * vec4(%s, 1.0)).xyz;" % [pos_var, mod_idx, pos_var])
		_emit(m.get_glsl_call(pos_var, mod_idx))
		_emit("%s = (mod_transforms[%d] * vec4(%s, 1.0)).xyz;" % [pos_var, mod_idx, pos_var])
		dist_mult *= m.get_distance_multiplier()
	return dist_mult


func _emit_boolean_op(res_var: String, cur_var: String, operation: int, is_sharp: bool, smooth_idx: int, is_first: bool) -> void:
	if is_first:
		_emit("%s = %s;" % [res_var, cur_var])
		return
	if not BOOLEAN_OPS.has(operation):
		return
	var op: Dictionary = BOOLEAN_OPS[operation]
	var left := cur_var if op.reversed else res_var
	var right := res_var if op.reversed else cur_var
	if is_sharp:
		_emit("%s = %s(%s, %s);" % [res_var, op.sharp, left, right])
	else:
		_emit("%s = %s(%s, %s, smoothness[%d]);" % [res_var, op.smooth, left, right, smooth_idx])


func _build_uniform_declarations() -> String:
	var mat_count := maxi(1, _materials.size())
	var smooth_count := maxi(1, _smooth_count)
	var code := BASE_UNIFORMS % [_prim_count, _prim_count, smooth_count, mat_count, mat_count]
	for i in _materials.size():
		var mat := _materials[i]
		code += "uniform vec2 mat_uv_scale_%d;\n" % i
		for channel in TEXTURE_CHANNELS:
			if is_instance_valid(mat.get(channel.property)):
				code += "uniform sampler2D %s : %s;\n" % [channel.sampler % i, channel.hint]
	if _group_count > 0:
		code += GROUP_UNIFORMS % [_group_count, _group_count]
	if _modifier_count > 0:
		code += MODIFIER_UNIFORMS % [_modifier_count, _modifier_count, _modifier_count]
	return code


func _build_material_eval() -> String:
	var branches := ""
	for i in _materials.size():
		var mat := _materials[i]
		var branch := ""
		for channel in TEXTURE_CHANNELS:
			if not is_instance_valid(mat.get(channel.property)):
				continue
			var args := {"tex": channel.sampler % i, "uv": "mat_uv_scale_%d" % i, "idx": i}
			branch += "\t\t" + channel.statement.format(args) + "\n"
		if not branch.is_empty():
			branches += "\tif (id == %d) {\n%s\t}\n" % [i, branch]
	return MATERIAL_EVAL % branches


func _register_func(funcs: Dictionary, script: Script, code: String) -> void:
	if not funcs.has(script) and not code.is_empty():
		funcs[script] = code


func _emit(line: String) -> void:
	_body += "\t" + line + "\n"
