@tool
class_name SDFShaderBuilder
extends RefCounted

const SHADER_TYPE_SPATIAL := """shader_type spatial;
render_mode cull_front, depth_draw_opaque, shadows_disabled;
"""

const SHADER_TYPE_CANVAS := """shader_type canvas_item;
"""

const SHADER_HEADER := """
struct SurfaceData {
	vec3 albedo;
	vec3 normal;
	float roughness;
	float metallic;
};

"""

const C_HEADER := """
#include <math.h>
#include <stdbool.h>
#include <stddef.h>

#ifdef __TINYC__
    #define SDF_EXPORT
#else
    #ifdef __cplusplus
        #define EXTERN_C extern "C"
    #else
        #define EXTERN_C
    #endif

    #ifdef _WIN32
        #define SDF_EXPORT EXTERN_C __declspec(dllexport)
    #else
        #define SDF_EXPORT EXTERN_C __attribute__((visibility("default")))
    #endif
#endif

typedef struct {
	float dist;
	int mat_a;
	int mat_b;
	float blend;
} HitInfo;

static inline void copy_vec3(const float src[3], float dst[3]) {
	float x = src[0];
	float y = src[1];
	float z = src[2];

	dst[0] = x;
	dst[1] = y;
	dst[2] = z;
}

static inline void transform_point(
	const float m[16],
	const float p[3],
	float out[3]
) {
	float x = p[0];
	float y = p[1];
	float z = p[2];

	out[0] = m[0] * x + m[4] * y + m[8] * z + m[12];
	out[1] = m[1] * x + m[5] * y + m[9] * z + m[13];
	out[2] = m[2] * x + m[6] * y + m[10] * z + m[14];
}

"""

const C_MAP_FUNCTION := """
SDF_EXPORT HitInfo map(
	const float p[3],
	const float (*inv_transforms)[16],
	const float (*data)[4],
	const float *smoothness,
	const float (*grp_inv_transforms)[16],
	const float (*grp_transforms)[16],
	const float (*mod_data)[4],
	const float (*mod_inv_transforms)[16],
	const float (*mod_transforms)[16]
) {
	HitInfo res = {10000.0f, 0, 0, 0.0f};

	float lp[3];
	float d;
	HitInfo cur;

%s

	return res;
}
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

const BOOLEAN_LIBRARY := """float opSmoothUnion(float d1, float d2, float k) {
	if (k <= 0.001) return min(d1, d2);
	float h = clamp(0.5 + 0.5 * (d2 - d1) / k, 0.0, 1.0);
	return mix(d2, d1, h) - k * h * (1.0 - h);
}

float opSmoothSubtraction(float d1, float d2, float k) {
	if (k <= 0.001) return max(-d1, d2);
	float h = clamp(0.5 - 0.5 * (d2 + d1) / k, 0.0, 1.0);
	return mix(d2, -d1, h) + k * h * (1.0 - h);
}

float opSmoothIntersection(float d1, float d2, float k) {
	if (k <= 0.001) return max(d1, d2);
	float h = clamp(0.5 - 0.5 * (d2 - d1) / k, 0.0, 1.0);
	return mix(d2, d1, h) + k * h * (1.0 - h);
}

float opUnion(float d1, float d2) {
	return min(d1, d2);
}

float opSubtraction(float d1, float d2) {
	return max(-d1, d2);
}

float opIntersection(float d1, float d2) {
	return max(d1, d2);
}

"""

const COMMON_FUNC_LIBRARY = """float opExtrude(float d, vec3 p, float h) {
	vec2 w = vec2(d, abs(p.z) - h);
	return min(max(w.x, w.y), 0.0) + length(max(w, 0.0));
}
vec3 opRevolution(vec3 p, float o) {
	return vec3(length(p.xz) - o, p.y, 0.0);
}"""

const COMMON_FUNC_C_LIBRARY = """float opExtrude(float d, const float p[3], float h) {
	float wx = d;
	float wy = fabsf(p[2]) - h;
	float max_w = wx > wy ? wx : wy;
	float inside = max_w < 0.0f ? max_w : 0.0f;
	float cx = wx > 0.0f ? wx : 0.0f;
	float cy = wy > 0.0f ? wy : 0.0f;
	float outside = sqrtf(cx * cx + cy * cy);
	return inside + outside;
}
void opRevolution(const float p[3], float o, float out_p[3]) {
	out_p[0] = sqrtf(p[0]*p[0] + p[2]*p[2]) - o;
	out_p[1] = p[1];
	out_p[2] = 0.0f;
}"""

const C_BOOLEAN_LIBRARY := """
HitInfo opSmoothUnion(HitInfo d1, HitInfo d2, float k) {
	if (k <= 0.001f) return d1.dist < d2.dist ? d1 : d2;

	float h = fminf(fmaxf(0.5f + 0.5f * (d2.dist - d1.dist) / k, 0.0f), 1.0f);
	float dist = d2.dist * (1.0f - h) + d1.dist * h - k * h * (1.0f - h);

	int ma = (h > 0.5f) ? d1.mat_a : d2.mat_a;
	int mb = (h > 0.5f) ? d2.mat_a : d1.mat_a;
	float b = (h > 0.5f) ? (1.0f - h) : h;

	return (HitInfo){dist, ma, mb, b};
}

HitInfo opSmoothSubtraction(HitInfo d1, HitInfo d2, float k) {
	if (k <= 0.001f) {
		return -d1.dist > d2.dist
			? (HitInfo){-d1.dist, d1.mat_a, d1.mat_b, d1.blend}
			: d2;
	}

	float h = fminf(fmaxf(0.5f - 0.5f * (d2.dist + d1.dist) / k, 0.0f), 1.0f);
	float dist = d2.dist * (1.0f - h) + (-d1.dist) * h + k * h * (1.0f - h);

	int ma = (h > 0.5f) ? d1.mat_a : d2.mat_a;
	int mb = (h > 0.5f) ? d2.mat_a : d1.mat_a;
	float b = (h > 0.5f) ? (1.0f - h) : h;

	return (HitInfo){dist, ma, mb, b};
}

HitInfo opSmoothIntersection(HitInfo d1, HitInfo d2, float k) {
	if (k <= 0.001f) return d1.dist > d2.dist ? d1 : d2;

	float h = fminf(fmaxf(0.5f - 0.5f * (d2.dist - d1.dist) / k, 0.0f), 1.0f);
	float dist = d2.dist * (1.0f - h) + d1.dist * h + k * h * (1.0f - h);

	int ma = (h > 0.5f) ? d1.mat_a : d2.mat_a;
	int mb = (h > 0.5f) ? d2.mat_a : d1.mat_a;
	float b = (h > 0.5f) ? (1.0f - h) : h;

	return (HitInfo){dist, ma, mb, b};
}

HitInfo opUnion(HitInfo d1, HitInfo d2) {
	return d1.dist < d2.dist ? d1 : d2;
}

HitInfo opSubtraction(HitInfo d1, HitInfo d2) {
	return -d1.dist > d2.dist
		? (HitInfo){-d1.dist, d1.mat_a, d1.mat_b, d1.blend}
		: d2;
}

HitInfo opIntersection(HitInfo d1, HitInfo d2) {
	return d1.dist > d2.dist ? d1 : d2;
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

const MAP_FUNCTION := """float mapDist(vec3 p) {
	float res = 10000.0;
	vec3 lp;
	float d;
%s	return res;
}

"""

const SHADE_FUNCTION := """SurfaceData evalSurface(vec3 p, vec3 n, vec3 tri_w) {
	const int MAT_COUNT = %d;
	float res_w[MAT_COUNT];
	float cur_w[MAT_COUNT];
	for (int i = 0; i < MAT_COUNT; i++) {
		res_w[i] = 0.0;
		cur_w[i] = 0.0;
	}
	float res_d = 10000.0;
	vec3 lp;
	float d;
	float k;
	float h;
%s
	SurfaceData acc;
	acc.albedo = vec3(0.0);
	acc.normal = vec3(0.0);
	acc.roughness = 0.0;
	acc.metallic = 0.0;
	float total_w = 0.0;

	for (int i = 0; i < MAT_COUNT; i++) {
		float mw = res_w[i];
		if (mw > 0.005) {
			SurfaceData s = evalMaterial(i, p, n, tri_w);
			acc.albedo += s.albedo * mw;
			acc.normal += s.normal * mw;
			acc.roughness += s.roughness * mw;
			acc.metallic += s.metallic * mw;
			total_w += mw;
		}
	}

	if (total_w > 0.0001) {
		acc.albedo /= total_w;
		acc.normal = normalize(acc.normal);
		acc.roughness /= total_w;
		acc.metallic /= total_w;
		return acc;
	}
	return evalMaterial(0, p, n, tri_w);
}

"""

const NORMAL_FUNCTION := """vec3 calcNormal(vec3 p) {
	const float h = 0.001;
	const vec2 k = vec2(1.0, -1.0);
	return normalize(
		k.xyy * mapDist(p + k.xyy * h) +
		k.yyx * mapDist(p + k.yyx * h) +
		k.yxy * mapDist(p + k.yxy * h) +
		k.xxx * mapDist(p + k.xxx * h)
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
	float dist = 0.0;

	for (int i = 0; i < max_steps; i++) {
		vec3 p = ro + rd * t;
		dist = mapDist(p);
		float eps = 0.001;
		if (dist < eps) {
			hit = true;
			break;
		}
		t += dist;
		if (t > 100.0) break;
	}

	if (!hit) discard;

	vec3 p = ro + rd * t;
	vec3 n = calcNormal(p);

	vec3 blend_weights = pow(abs(n), vec3(4.0));
	blend_weights /= max(blend_weights.x + blend_weights.y + blend_weights.z, 0.0001);

	SurfaceData surf = evalSurface(p, n, blend_weights);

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

	float dist = mapDist(p);

	float narrow_band = 0.5;
	float encoded_sdf = clamp(dist / narrow_band * 0.5 + 0.5, 0.0, 1.0);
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
var _is_c := false
var _is_shading := false
var _parent_smooth_expr := "0.0"

func _reset() -> void:
	_body = ""
	_is_c = false
	_is_shading = false
	_parent_smooth_expr = "0.0"

	_prim_count = 0
	_smooth_count = 0
	_group_count = 0
	_modifier_count = 0

	_shape_funcs.clear()
	_modifier_funcs.clear()

func build(
	is3dtex: bool,
	items: Array[Item],
	global_modifiers: Array[SDFModifier],
	materials: Array[SDFMaterial]
) -> String:
	_reset()

	_items = items
	_global_modifiers = global_modifiers
	_materials = materials

	var dist_body := _build_map_body()

	if dist_body.is_empty():
		return ""

	var shade_body := ""
	if not is3dtex:
		_body = ""
		_prim_count = 0
		_smooth_count = 0
		_group_count = 0
		_modifier_count = 0
		_is_shading = true
		_parent_smooth_expr = "0.0"
		shade_body = _build_map_body()
		_is_shading = false

	var shader_type := SHADER_TYPE_CANVAS if is3dtex else SHADER_TYPE_SPATIAL

	var code := shader_type + SHADER_HEADER
	code += _build_uniform_declarations() + "\n"

	for fn_code in _shape_funcs.values():
		code += fn_code + "\n\n"

	for fn_code in _modifier_funcs.values():
		code += fn_code + "\n\n"

	code += BOOLEAN_LIBRARY
	code += COMMON_FUNC_LIBRARY

	if is3dtex:
		code += MAP_FUNCTION % dist_body
		code += TEX3D_FUNCTION
	else:
		var mat_count := maxi(1, _materials.size())
		code += TRIPLANAR_LIBRARY
		code += _build_material_eval()
		code += MAP_FUNCTION % dist_body
		code += SHADE_FUNCTION % [mat_count, shade_body]
		code += NORMAL_FUNCTION
		code += FRAGMENT_FUNCTION

	return code

func build_c(
	items: Array[Item],
	global_modifiers: Array[SDFModifier]
) -> String:
	_reset()

	_items = items
	_global_modifiers = global_modifiers
	_is_c = true

	var body := _build_map_body()

	_is_c = false

	if body.is_empty():
		return ""

	var code := C_HEADER

	for fn_code in _shape_funcs.values():
		code += fn_code + "\n\n"

	for fn_code in _modifier_funcs.values():
		code += fn_code + "\n\n"

	code += C_BOOLEAN_LIBRARY
	code += COMMON_FUNC_C_LIBRARY
	code += C_MAP_FUNCTION % body

	return code

func _build_map_body() -> String:
	var pos_var := "p_local" if _is_c else "p"

	if _is_c:
		_emit("float p_local[3];")
		_emit("copy_vec3(p, p_local);")

	var dist_mult := _apply_modifiers(pos_var, _global_modifiers)
	var root_res := "res_d" if _is_shading else "res"
	var has_content := _build_block(_items, pos_var, root_res)

	if not has_content or _prim_count == 0:
		return ""

	if not _is_shading and dist_mult < 0.999:
		if _is_c:
			_emit("res.dist *= %f;" % dist_mult)
		else:
			_emit("res *= %f;" % dist_mult)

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

	_register_func(
		_shape_funcs,
		prim.get_script(),
		prim.get_c_function() if _is_c else prim.get_glsl_function()
	)

	var prim_idx := _prim_count
	_prim_count += 1

	if _is_c:
		_emit("transform_point(inv_transforms[%d], %s, lp);" % [prim_idx, pos_var])
	else:
		_emit("lp = (inv_transforms[%d] * vec4(%s, 1.0)).xyz;" % [prim_idx, pos_var])

	var dist_mult := _apply_modifiers("lp", item.modifiers)

	var call := prim.get_c_call(prim_idx) if _is_c else prim.get_glsl_call(prim_idx)
	_emit("d = %s * %f;" % [call, dist_mult])

	if _is_shading:
		var w_prefix := res_var.replace("_d", "_w")
		_emit("for (int i = 0; i < MAT_COUNT; i++) cur_w[i] = (i == %d) ? 1.0 : 0.0;" % item.material_index)
		_emit_shading_op(res_var, w_prefix, "d", "cur_w", prim.operation, prim.smoothness <= 0.001, smooth_idx, is_first)
		return

	if _is_c:
		_emit("cur = (HitInfo){d, %d, %d, 0.0f};" % [item.material_index, item.material_index])
		_emit_boolean_op(res_var, "cur", prim.operation, prim.smoothness <= 0.001, smooth_idx, is_first)
	else:
		_emit_boolean_op(res_var, "d", prim.operation, prim.smoothness <= 0.001, smooth_idx, is_first)

func _build_group(item: Item, pos_var: String, res_var: String, smooth_idx: int, is_first: bool) -> bool:
	var group: SDFGroup = item.node
	var group_idx := _group_count
	_group_count += 1
	var group_pos := "gp_%d" % group_idx
	var group_res := "gres_%d" % group_idx

	if _is_c:
		_emit("float %s[3];" % group_pos)
		_emit("copy_vec3(%s, %s);" % [pos_var, group_pos])
	else:
		_emit("vec3 %s = %s;" % [group_pos, pos_var])

	var dist_mult := 1.0
	if not item.modifiers.is_empty():
		if _is_c:
			_emit("transform_point(grp_inv_transforms[%d], %s, %s);" % [group_idx, group_pos, group_pos])
		else:
			_emit("%s = (grp_inv_transforms[%d] * vec4(%s, 1.0)).xyz;" % [group_pos, group_idx, group_pos])

		dist_mult = _apply_modifiers(group_pos, item.modifiers)

		if _is_c:
			_emit("transform_point(grp_transforms[%d], %s, %s);" % [group_idx, group_pos, group_pos])
		else:
			_emit("%s = (grp_transforms[%d] * vec4(%s, 1.0)).xyz;" % [group_pos, group_idx, group_pos])

	if _is_shading:
		var g_d := "gd_%d_d" % group_idx
		var g_w := "gd_%d_w" % group_idx
		var res_w := res_var.replace("_d", "_w")
		_emit("float %s = 10000.0;" % g_d)
		_emit("float %s[MAT_COUNT];" % g_w)
		_emit("for (int i = 0; i < MAT_COUNT; i++) %s[i] = 0.0;" % g_w)
		if not _build_block(item.children, group_pos, g_d):
			return false
		if dist_mult < 0.999:
			_emit("%s *= %f;" % [g_d, dist_mult])
		_emit_shading_op(res_var, res_w, g_d, g_w, group.operation, group.smoothness <= 0.001, smooth_idx, is_first)
		return true

	if _is_c:
		_emit("HitInfo %s = {10000.0f, 0, 0, 0.0f};" % group_res)
	else:
		_emit("float %s = 10000.0;" % group_res)

	if not _build_block(item.children, group_pos, group_res):
		return false

	if dist_mult < 0.999:
		if _is_c:
			_emit("%s.dist *= %f;" % [group_res, dist_mult])
		else:
			_emit("%s *= %f;" % [group_res, dist_mult])

	_emit_boolean_op(res_var, group_res, group.operation, group.smoothness <= 0.001, smooth_idx, is_first)
	return true

func _emit_shading_op(res_d: String, res_w: String, cur_d: String, cur_w: String, operation: int, is_sharp: bool, smooth_idx: int, is_first: bool) -> void:
	if is_first:
		_emit("%s = %s;" % [res_d, cur_d])
		_emit("for (int i = 0; i < MAT_COUNT; i++) %s[i] = %s[i];" % [res_w, cur_w])
		return

	if operation == SDFPrimitive.Operation.UNION:
		if is_sharp:
			_emit("h = (%s < %s) ? 1.0 : 0.0;" % [cur_d, res_d])
			_emit("%s = min(%s, %s);" % [res_d, res_d, cur_d])
		else:
			_emit("k = smoothness[%d];" % smooth_idx)
			_emit("h = clamp(0.5 + 0.5 * (%s - %s) / k, 0.0, 1.0);" % [res_d, cur_d])
			_emit("%s = mix(%s, %s, h) - k * h * (1.0 - h);" % [res_d, res_d, cur_d])
	elif operation == SDFPrimitive.Operation.SUBTRACTION:
		if is_sharp:
			_emit("h = (-%s > %s) ? 1.0 : 0.0;" % [cur_d, res_d])
			_emit("%s = max(-%s, %s);" % [res_d, cur_d, res_d])
		else:
			_emit("k = smoothness[%d];" % smooth_idx)
			_emit("h = clamp(0.5 - 0.5 * (%s + %s) / k, 0.0, 1.0);" % [res_d, cur_d])
			_emit("%s = mix(%s, -%s, h) + k * h * (1.0 - h);" % [res_d, res_d, cur_d])
	elif operation == SDFPrimitive.Operation.INTERSECTION:
		if is_sharp:
			_emit("h = (%s > %s) ? 1.0 : 0.0;" % [cur_d, res_d])
			_emit("%s = max(%s, %s);" % [res_d, res_d, cur_d])
		else:
			_emit("k = smoothness[%d];" % smooth_idx)
			_emit("h = clamp(0.5 - 0.5 * (%s - %s) / k, 0.0, 1.0);" % [res_d, cur_d])
			_emit("%s = mix(%s, %s, h) + k * h * (1.0 - h);" % [res_d, res_d, cur_d])

	_emit("for (int i = 0; i < MAT_COUNT; i++) %s[i] = mix(%s[i], %s[i], h);" % [res_w, res_w, cur_w])

func _skip_counts(items: Array[Item]) -> void:
	for item in items:
		_smooth_count += 1
		if item.skipped:
			continue
		_modifier_count += item.modifiers.size()
		if item.is_group:
			_group_count += 1
			_skip_counts(item.children)
		else:
			_prim_count += 1

func _apply_modifiers(pos_var: String, modifiers: Array[SDFModifier]) -> float:
	var dist_mult := 1.0
	for m in modifiers:
		_register_func(
			_modifier_funcs,
			m.get_script(),
			m.get_c_function() if _is_c else m.get_glsl_function()
		)
		var mod_idx := _modifier_count
		_modifier_count += 1
		if _is_c:
			_emit("transform_point(mod_inv_transforms[%d], %s, %s);" % [mod_idx, pos_var, pos_var])
		else:
			_emit("%s = (mod_inv_transforms[%d] * vec4(%s, 1.0)).xyz;" % [pos_var, mod_idx, pos_var])
		_emit(m.get_c_call(pos_var, mod_idx) if _is_c else m.get_glsl_call(pos_var, mod_idx))
		if _is_c:
			_emit("transform_point(mod_transforms[%d], %s, %s);" % [mod_idx, pos_var, pos_var])
		else:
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
		_emit("%s = %s(%s, %s, smoothness[%d]);" % [
			res_var, op.smooth, left, right, smooth_idx
		])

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
