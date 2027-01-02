class_name E33Vfx
extends RefCounted
## 灵动战斗 · 原创古风 3D 特效组件库 (程序化网格/ShaderMaterial + 原版武器 GLB 复用)
## 坐标约定: 全部使用 bt.to_world(gpos) 后的 Godot 世界坐标 (1 game unit = 0.01 m)
## 渲染约定: 全部 unshaded + blend_add + cull_disabled + depth_draw_never, 杜绝暗场/景深/Z-fighting 干扰

const HELD_MORPH := preload("res://scripts/held_morph.gd")
const XUANYUAN_GLB := "game/held/item_4115_1.glb"


const SHADER_BAGUA := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;

uniform vec4 col_main : source_color = vec4(1.0, 0.84, 0.38, 1.0);
uniform vec4 col_core : source_color = vec4(1.0, 0.96, 0.80, 1.0);
uniform float time_val = 0.0;
uniform float charge = 0.0;
uniform float alpha_mul = 1.0;

float ring_line(float r, float target, float width) {
	return smoothstep(width, width * 0.18, abs(r - target));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r > 1.0) { discard; }
	float ang = atan(p.y, p.x);

	float spd = 0.45 + charge * 0.38;
	float a_outer = ang + time_val * spd;
	float a_inner = ang - time_val * (spd * 1.45);

	// 外双环 + 星宿细环
	float l = 0.0;
	l += ring_line(r, 0.94, 0.022) * 1.15;
	l += ring_line(r, 0.86, 0.014) * 0.85;
	l += ring_line(r, 0.67, 0.018) * 1.0;
	l += ring_line(r, 0.36, 0.016) * 0.95;

	// 外环星宿刻度 (32 等分)
	float ticks = smoothstep(0.06, 0.0, abs(fract(a_outer * 5.092958) - 0.5) - 0.02);
	float tick_band = smoothstep(0.86, 0.88, r) * (1.0 - smoothstep(0.92, 0.94, r));
	l += ticks * tick_band * 0.7;

	// 八卦八段卦象符文 (r in [0.69, 0.84], 按 8 卦扇区绘制阴阳三爻)
	float sec_f = fract((a_outer + 3.14159265) / 6.2831853 * 8.0);
	float sec_i = floor(fract((a_outer + 3.14159265) / 6.2831853) * 8.0);
	float sec_gap = smoothstep(0.11, 0.16, sec_f) * smoothstep(0.11, 0.16, 1.0 - sec_f);
	float r_bar = (r - 0.69) / 0.15;
	if (r_bar > 0.0 && r_bar < 1.0) {
		float yao = floor(r_bar * 3.0);
		float yao_f = fract(r_bar * 3.0);
		float yao_m = smoothstep(0.18, 0.28, yao_f) * smoothstep(0.18, 0.28, 1.0 - yao_f);
		float bit_idx = mod(sec_i + yao, 3.0);
		float is_yin = step(1.5, mod(sec_i * 1.37 + yao * 2.13 + bit_idx, 3.0));
		float center_break = smoothstep(0.06, 0.10, abs(sec_f - 0.5));
		float bar = mix(1.0, center_break, is_yin);
		l += sec_gap * yao_m * bar * (0.78 + 0.22 * charge);
	}

	// 内圈双交错旋转正方形 (八芒星几何阵)
	vec2 p1 = mat2(vec2(cos(a_inner - ang), -sin(a_inner - ang)), vec2(sin(a_inner - ang), cos(a_inner - ang))) * p;
	float box1 = max(abs(p1.x), abs(p1.y));
	float rot45 = a_inner - ang + 0.78539816;
	vec2 p2 = mat2(vec2(cos(rot45), -sin(rot45)), vec2(sin(rot45), cos(rot45))) * p;
	float box2 = max(abs(p2.x), abs(p2.y));
	l += ring_line(box1, 0.47, 0.017) * (0.78 + 0.18 * charge);
	l += ring_line(box2, 0.47, 0.017) * (0.78 + 0.18 * charge);

	// 八向放射剑纹
	float rays = pow(abs(cos(a_inner * 4.0)), 24.0) * smoothstep(0.36, 0.42, r) * (1.0 - smoothstep(0.62, 0.67, r));
	l += rays * 0.9;

	// 中心太极阴阳柔光 + 蓄势脉动
	float pulse = 0.85 + 0.15 * sin(time_val * (4.0 + charge * 2.0));
	float core = exp(-r * r * 14.0) * (0.55 + 0.35 * charge) * pulse;
	float rim_glow = exp(-pow((r - 0.86) * 8.0, 2.0)) * 0.28 * (1.0 + charge * 0.4);
	float taiji_s = sin(p1.x * 9.0 + p1.y * 5.0 + time_val * 2.2) * smoothstep(0.34, 0.10, r);
	float yin_yang = smoothstep(-0.08, 0.08, taiji_s) * smoothstep(0.35, 0.28, r) * 0.32;

	float edge_fade = 1.0 - smoothstep(0.95, 1.0, r);
	float intensity = (l * (1.0 + charge * 0.28) + core + rim_glow + yin_yang) * edge_fade;
	vec3 c = mix(col_main.rgb, col_core.rgb, clamp(core * 0.9 + l * 0.35, 0.0, 1.0));
	ALBEDO = c * intensity * (1.25 + charge * 0.25);
	ALPHA = clamp(intensity * alpha_mul, 0.0, 1.0);
}
"""

const SHADER_IMPACT_RING := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;

uniform vec4 col_main : source_color = vec4(1.0, 0.82, 0.32, 1.0);
uniform float progress = 0.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float ang = atan(p.y, p.x);
	float front = mix(0.08, 0.94, 1.0 - pow(1.0 - progress, 2.4));
	float w = mix(0.14, 0.045, progress);
	float ring = smoothstep(w, w * 0.12, abs(r - front));
	float inner = smoothstep(w * 2.4, 0.0, front - r) * step(r, front) * 0.28 * (1.0 - progress);
	float crack = pow(abs(sin(ang * 10.0 + progress * 4.0)), 10.0) * ring * 0.45;
	float fade = (1.0 - smoothstep(0.35, 1.0, progress)) * (1.0 - smoothstep(0.93, 1.0, r));
	float val = (ring * 1.45 + inner + crack) * fade;
	ALBEDO = mix(col_main.rgb, vec3(1.0, 0.98, 0.90), ring * 0.55) * val * 2.1;
	ALPHA = clamp(val, 0.0, 1.0);
}
"""

const SHADER_PILLAR := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;

uniform vec4 col_main : source_color = vec4(1.0, 0.85, 0.40, 1.0);
uniform float time_val = 0.0;
uniform float alpha_mul = 1.0;

void fragment() {
	float v = UV.y;
	float u = UV.x;
	float streaks = 0.60 + 0.40 * sin(u * 37.699 + time_val * 5.0) * sin(v * 18.0 - time_val * 16.0);
	float vert_fade = smoothstep(0.0, 0.10, v) * (1.0 - smoothstep(0.55, 1.0, v));
	float rim = pow(max(0.0, abs(dot(normalize(NORMAL), normalize(VIEW)))), 0.75);
	float val = streaks * vert_fade * (0.55 + 0.65 * rim) * alpha_mul;
	ALBEDO = mix(col_main.rgb, vec3(1.0, 0.98, 0.88), clamp(rim * 0.55 + (1.0 - v) * 0.25, 0.0, 1.0)) * val * 1.9;
	ALPHA = clamp(val, 0.0, 1.0);
}
"""

const SHADER_SLASH_ARC := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;

uniform vec4 col_main : source_color = vec4(1.0, 0.78, 0.28, 1.0);
uniform float progress = 0.0;

void fragment() {
	float u = UV.x;
	float v = UV.y;
	float head = mix(0.0, 1.25, clamp(progress * 1.55, 0.0, 1.0));
	float tail = max(0.0, head - mix(0.65, 0.28, progress));
	float along = smoothstep(tail, tail + 0.16, u) * (1.0 - smoothstep(head - 0.08, head, u));
	float across = sin(v * 3.14159265);
	float core = pow(across, 3.0);
	float edge_w = smoothstep(0.0, 0.18, u) * smoothstep(1.0, 0.82, u);
	float fade = 1.0 - smoothstep(0.42, 1.0, progress);
	float val = along * (0.45 * across + 1.15 * core) * edge_w * fade;
	ALBEDO = mix(col_main.rgb, vec3(1.0, 0.98, 0.90), core * 0.72) * val * 2.4;
	ALPHA = clamp(val, 0.0, 1.0);
}
"""

const SHADER_SWORD_BLADE := """
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled;

uniform vec4 col_core : source_color = vec4(1.0, 0.98, 0.88, 1.0);
uniform vec4 col_edge : source_color = vec4(0.95, 0.72, 0.25, 1.0);
uniform float lit = 0.35;
uniform float time_val = 0.0;
uniform float alpha_mul = 1.0;

void fragment() {
	float x_norm = clamp(abs(UV.x * 2.0 - 1.0), 0.0, 1.0);
	float y_norm = clamp(UV.y, 0.0, 1.0);
	// 中心锐利炽亮剑脊 + 流动剑纹 + 刃缘琥珀金辉
	float spine = exp(-x_norm * x_norm * 18.0);
	float edge = smoothstep(0.55, 1.0, x_norm);
	float flow = 0.80 + 0.20 * sin(y_norm * 16.0 - time_val * 10.0);
	float tip_glow = smoothstep(0.55, 1.0, y_norm) * 0.45;
	vec3 dark_steel = mix(vec3(0.18, 0.24, 0.30), col_edge.rgb * 0.65, lit);
	vec3 c = mix(dark_steel, col_edge.rgb * flow, 0.35 + edge * 0.55 + lit * 0.35);
	c = mix(c, col_core.rgb, clamp(spine * (0.65 + lit * 0.55) + tip_glow * lit, 0.0, 1.0));
	c *= (0.95 + lit * 0.95);
	ALBEDO = c;
	ALPHA = clamp((0.88 + spine * 0.12) * alpha_mul, 0.0, 1.0);
}
"""

const SHADER_SWORD_AURA := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;

uniform vec4 col_core : source_color = vec4(1.0, 0.96, 0.80, 1.0);
uniform vec4 col_edge : source_color = vec4(1.0, 0.68, 0.20, 1.0);
uniform float lit = 0.2;
uniform float time_val = 0.0;
uniform float alpha_mul = 1.0;

void fragment() {
	float fres = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 1.6);
	float pulse = 0.78 + 0.22 * sin(time_val * 10.0 + VERTEX.z * 6.0);
	float val = (0.28 + lit * 0.95) * (0.42 + fres * 0.85) * pulse * alpha_mul;
	ALBEDO = mix(col_edge.rgb, col_core.rgb, clamp(lit * 0.65 + (1.0 - fres) * 0.35, 0.0, 1.0)) * val * 1.85;
	ALPHA = clamp(val, 0.0, 1.0);
}
"""

static var _sh_bagua: Shader
static var _sh_ring: Shader
static var _sh_pillar: Shader
static var _sh_slash: Shader
static var _sh_blade: Shader
static var _sh_aura: Shader


static func _shader(slot: String) -> Shader:
	match slot:
		"bagua":
			if _sh_bagua == null:
				_sh_bagua = Shader.new()
				_sh_bagua.code = SHADER_BAGUA
			return _sh_bagua
		"ring":
			if _sh_ring == null:
				_sh_ring = Shader.new()
				_sh_ring.code = SHADER_IMPACT_RING
			return _sh_ring
		"pillar":
			if _sh_pillar == null:
				_sh_pillar = Shader.new()
				_sh_pillar.code = SHADER_PILLAR
			return _sh_pillar
		"slash":
			if _sh_slash == null:
				_sh_slash = Shader.new()
				_sh_slash.code = SHADER_SLASH_ARC
			return _sh_slash
		"blade":
			if _sh_blade == null:
				_sh_blade = Shader.new()
				_sh_blade.code = SHADER_SWORD_BLADE
			return _sh_blade
		_:
			if _sh_aura == null:
				_sh_aura = Shader.new()
				_sh_aura.code = SHADER_SWORD_AURA
			return _sh_aura


## 让节点局部 -Z 轴稳妥指向目标世界坐标 (避免与 UP 共线报错)
static func orient_toward(node: Node3D, target_world: Vector3) -> void:
	if node == null or not is_instance_valid(node):
		return
	var dir := target_world - node.global_position
	if dir.length_squared() < 0.0001:
		return
	var up := Vector3.UP if absf(dir.normalized().dot(Vector3.UP)) < 0.96 else Vector3.RIGHT
	node.look_at(target_world, up)


## 1. 地面 3D 太极八卦星宿剑阵
class BaguaSeal extends Node3D:
	var mat: ShaderMaterial
	var t := 0.0
	var charge_target := 0.0
	var charge_cur := 0.0
	var fading := false
	var fade_t := 0.0
	var fade_dur := 0.45

	func set_charge(level: float) -> void:
		charge_target = clampf(level, 0.0, 3.0)

	func fade_out(dur := 0.42) -> void:
		if fading:
			return
		fading = true
		fade_t = 0.0
		fade_dur = maxf(0.05, dur)

	func _process(delta: float) -> void:
		t += delta
		charge_cur = lerpf(charge_cur, charge_target, minf(1.0, delta * 6.5))
		var intro := clampf(t / 0.28, 0.0, 1.0)
		var sc := lerpf(0.35, 1.0, 1.0 - pow(1.0 - intro, 3.0))
		scale = Vector3(sc, 1.0, sc)
		if mat:
			mat.set_shader_parameter("time_val", t)
			mat.set_shader_parameter("charge", charge_cur)
			if fading:
				fade_t += delta
				var a := 1.0 - clampf(fade_t / fade_dur, 0.0, 1.0)
				mat.set_shader_parameter("alpha_mul", a)
				if fade_t >= fade_dur:
					queue_free()
			else:
				mat.set_shader_parameter("alpha_mul", intro)


static func spawn_bagua_seal(parent: Node, pos: Vector3, radius := 2.4, col := Color(1.0, 0.84, 0.36, 1.0)) -> BaguaSeal:
	var node := BaguaSeal.new()
	node.position = pos + Vector3(0.0, 0.06, 0.0)
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(radius * 2.0, radius * 2.0)
	mi.mesh = pm
	var sm := ShaderMaterial.new()
	sm.shader = _shader("bagua")
	sm.set_shader_parameter("col_main", col)
	sm.set_shader_parameter("col_core", Color(1.0, 0.97, 0.84, 1.0))
	sm.set_shader_parameter("alpha_mul", 0.0)
	mi.material_override = sm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(mi)
	node.mat = sm
	parent.add_child(node)
	return node


## 2. 轩辕圣剑节点 (优先加载原版解封轩辕剑 GLB + 官方剑身流光 UV 动画, 失败时回退程序化古剑)
class SpiritSword extends Node3D:
	var blade_mat: ShaderMaterial
	var guard_mat: StandardMaterial3D
	var hilt_mat: StandardMaterial3D
	var model_mats: Array = []   # [[StandardMaterial3D, base_color: Color, is_add: bool, base_trans: int]]
	var aura_mat: ShaderMaterial
	var trail_mat: ShaderMaterial
	var trail_node: MeshInstance3D
	var col_core: Color
	var col_edge: Color
	var t := 0.0
	var lit_target := 0.0
	var lit_cur := 0.0
	var fading := false
	var fade_t := 0.0
	var fade_dur := 0.42
	var base_scale := 1.0

	func set_lit(v: float) -> void:
		lit_target = clampf(v, 0.0, 1.0)

	func set_trail(on: bool) -> void:
		if trail_node:
			trail_node.visible = on

	func fade_out(dur := 0.42) -> void:
		if fading:
			return
		fading = true
		fade_t = 0.0
		fade_dur = maxf(0.05, dur)
		set_trail(false)

	func _process(delta: float) -> void:
		t += delta
		lit_cur = lerpf(lit_cur, lit_target, minf(1.0, delta * 9.0))
		var alpha := 1.0
		if fading:
			fade_t += delta
			alpha = 1.0 - clampf(fade_t / fade_dur, 0.0, 1.0)
			if fade_t >= fade_dur:
				queue_free()
				return
		# 原版 GLB 材质: 随 QTE 点亮提亮, 淡出时平滑透明
		for entry in model_mats:
			var sm: StandardMaterial3D = entry[0]
			var base_c: Color = entry[1]
			var is_add: bool = bool(entry[2])
			var base_trans: int = int(entry[3])
			if is_add:
				var gain := lerpf(0.75, 1.95, lit_cur) * alpha
				sm.albedo_color = Color(base_c.r * gain, base_c.g * gain, base_c.b * gain, base_c.a * alpha)
			else:
				var b_mul := lerpf(0.95, 1.38, lit_cur)
				sm.albedo_color = Color(base_c.r * b_mul, base_c.g * b_mul, base_c.b * b_mul * 0.92, base_c.a * alpha)
				if fading and base_trans != BaseMaterial3D.TRANSPARENCY_ALPHA:
					sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		if blade_mat:
			blade_mat.set_shader_parameter("lit", lit_cur)
			blade_mat.set_shader_parameter("time_val", t)
			blade_mat.set_shader_parameter("alpha_mul", alpha)
		if guard_mat:
			var gc := Color(0.56, 0.40, 0.16, 1.0).lerp(Color(0.95, 0.76, 0.34, 1.0), lit_cur)
			guard_mat.albedo_color = Color(gc.r, gc.g, gc.b, (0.90 + lit_cur * 0.10) * alpha)
		if hilt_mat:
			hilt_mat.albedo_color = Color(0.14, 0.11, 0.09, 0.96 * alpha)
		if aura_mat:
			aura_mat.set_shader_parameter("lit", lit_cur)
			aura_mat.set_shader_parameter("time_val", t)
			aura_mat.set_shader_parameter("alpha_mul", alpha * (0.28 + lit_cur * 0.42 if not model_mats.is_empty() else 1.0))
		if trail_mat and trail_node and trail_node.visible:
			trail_mat.set_shader_parameter("time_val", t)
			trail_mat.set_shader_parameter("alpha_mul", alpha)


static func _make_blade_mesh(half_w: float, half_t: float, len_body: float, len_tip: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var b_l := Vector3(-half_w, 0.0, 0.0)
	var b_r := Vector3(half_w, 0.0, 0.0)
	var b_u := Vector3(0.0, half_t, 0.0)
	var b_d := Vector3(0.0, -half_t, 0.0)
	var m_l := Vector3(-half_w * 0.76, 0.0, -len_body)
	var m_r := Vector3(half_w * 0.76, 0.0, -len_body)
	var m_u := Vector3(0.0, half_t * 0.72, -len_body)
	var m_d := Vector3(0.0, -half_t * 0.72, -len_body)
	var tip := Vector3(0.0, 0.0, -(len_body + len_tip))

	var quad_uv := func(a: Vector3, ua: Vector2, b: Vector3, ub: Vector2, c: Vector3, uc: Vector2, d: Vector3, ud: Vector2) -> void:
		st.set_uv(ua); st.add_vertex(a)
		st.set_uv(ub); st.add_vertex(b)
		st.set_uv(uc); st.add_vertex(c)
		st.set_uv(ua); st.add_vertex(a)
		st.set_uv(uc); st.add_vertex(c)
		st.set_uv(ud); st.add_vertex(d)
	var tri_uv := func(a: Vector3, ua: Vector2, b: Vector3, ub: Vector2, c: Vector3, uc: Vector2) -> void:
		st.set_uv(ua); st.add_vertex(a)
		st.set_uv(ub); st.add_vertex(b)
		st.set_uv(uc); st.add_vertex(c)

	# 4 条带 UV 的棱面剑身 (u=0.5 剑脊, u=0/1 剑刃, v=0 护手 → v=1 剑尖)
	quad_uv.call(b_u, Vector2(0.5, 0.0), b_r, Vector2(1.0, 0.0), m_r, Vector2(1.0, 0.74), m_u, Vector2(0.5, 0.74))
	quad_uv.call(b_r, Vector2(1.0, 0.0), b_d, Vector2(0.5, 0.0), m_d, Vector2(0.5, 0.74), m_r, Vector2(1.0, 0.74))
	quad_uv.call(b_d, Vector2(0.5, 0.0), b_l, Vector2(0.0, 0.0), m_l, Vector2(0.0, 0.74), m_d, Vector2(0.5, 0.74))
	quad_uv.call(b_l, Vector2(0.0, 0.0), b_u, Vector2(0.5, 0.0), m_u, Vector2(0.5, 0.74), m_l, Vector2(0.0, 0.74))
	# 4 条修长锋利剑尖
	tri_uv.call(m_u, Vector2(0.5, 0.74), m_r, Vector2(1.0, 0.74), tip, Vector2(0.5, 1.0))
	tri_uv.call(m_r, Vector2(1.0, 0.74), m_d, Vector2(0.5, 0.74), tip, Vector2(0.5, 1.0))
	tri_uv.call(m_d, Vector2(0.5, 0.74), m_l, Vector2(0.0, 0.74), tip, Vector2(0.5, 1.0))
	tri_uv.call(m_l, Vector2(0.0, 0.74), m_u, Vector2(0.5, 0.74), tip, Vector2(0.5, 1.0))
	st.generate_normals()
	return st.commit()


static func _make_guard_mesh() -> ArrayMesh:
	# 双翼上翘纤薄古铜剑格 (彻底取代厚重方块)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c_f := Vector3(0.0, 0.0, -0.09)
	var c_b := Vector3(0.0, 0.0, 0.05)
	var c_u := Vector3(0.0, 0.055, -0.01)
	var c_d := Vector3(0.0, -0.055, -0.01)
	var l_tip := Vector3(-0.29, 0.0, -0.065)
	var r_tip := Vector3(0.29, 0.0, -0.065)
	var tri := func(a: Vector3, b: Vector3, c: Vector3) -> void:
		st.add_vertex(a); st.add_vertex(b); st.add_vertex(c)
	# 左翼尖
	tri.call(c_u, l_tip, c_f); tri.call(c_u, c_b, l_tip)
	tri.call(c_d, c_f, l_tip); tri.call(c_d, l_tip, c_b)
	# 右翼尖
	tri.call(c_u, c_f, r_tip); tri.call(c_u, r_tip, c_b)
	tri.call(c_d, r_tip, c_f); tri.call(c_d, c_b, r_tip)
	st.generate_normals()
	return st.commit()


static func _prep_held_materials(root: Node, out_mats: Array) -> void:
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var m := mi.get_active_material(s)
			if m is StandardMaterial3D:
				var sm := (m as StandardMaterial3D).duplicate() as StandardMaterial3D
				sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				sm.cull_mode = BaseMaterial3D.CULL_DISABLED
				sm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
				if sm.albedo_texture == null:
					sm.vertex_color_use_as_albedo = true
				var is_add := sm.blend_mode == BaseMaterial3D.BLEND_MODE_ADD
				if is_add:
					sm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
				mi.set_surface_override_material(s, sm)
				out_mats.append([sm, sm.albedo_color, is_add, sm.transparency])


## 通用手持武器 GLB 构造器 (挂接原版武器模型、贴图与 UV 光流动画; 局部 -Z 朝武器前端)
static func build_spirit_sword(col_core := Color(1.0, 0.96, 0.78, 1.0), col_edge := Color(0.98, 0.72, 0.24, 1.0), scale_f := 1.0, glb_path := XUANYUAN_GLB) -> SpiritSword:
	var root := SpiritSword.new()
	root.col_core = col_core
	root.col_edge = col_edge
	root.base_scale = scale_f
	root.scale = Vector3.ONE * scale_f

	var loaded := false
	if glb_path != "" and FileAccess.file_exists(Game.asset_path(glb_path)):
		var glb_node := Game.load_glb(glb_path)
		if glb_node != null:
			loaded = true
			var holder := Node3D.new()
			# item_4115_1.glb 剑尖在 +Y (~0.90m), 剑格在 +Y (~0.19m)
			# 绕 X 轴转 -90° → 剑尖精准映射为局部 -Z, 剑面 X 宽正面朝向镜头
			holder.scale = Vector3.ONE * 2.15
			holder.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
			holder.position = Vector3(0.0, 0.0, 0.42)
			holder.add_child(glb_node)
			root.add_child(holder)

			_prep_held_materials(glb_node, root.model_mats)
			var aps := glb_node.find_children("*", "AnimationPlayer", true, false)
			if aps.size() and (aps[0] as AnimationPlayer).has_animation("held"):
				(aps[0] as AnimationPlayer).get_animation("held").loop_mode = Animation.LOOP_LINEAR
				(aps[0] as AnimationPlayer).play("held")
			HELD_MORPH.attach(glb_node, glb_path)

	if not loaded:
		# 回退: 程序化棱形修长双刃剑身
		var blade := MeshInstance3D.new()
		blade.mesh = _make_blade_mesh(0.088, 0.032, 1.56, 0.62)
		var bm := ShaderMaterial.new()
		bm.shader = _shader("blade")
		bm.set_shader_parameter("col_core", col_core)
		bm.set_shader_parameter("col_edge", col_edge)
		bm.set_shader_parameter("lit", 0.35)
		blade.material_override = bm
		blade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(blade)
		root.blade_mat = bm

		var gm := StandardMaterial3D.new()
		gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		gm.cull_mode = BaseMaterial3D.CULL_DISABLED
		gm.albedo_color = Color(0.84, 0.64, 0.26, 0.96)
		root.guard_mat = gm

		var hm := StandardMaterial3D.new()
		hm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		hm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		hm.albedo_color = Color(0.14, 0.11, 0.09, 0.96)
		root.hilt_mat = hm

		var guard := MeshInstance3D.new()
		guard.mesh = _make_guard_mesh()
		guard.position = Vector3(0.0, 0.0, 0.02)
		guard.material_override = gm
		guard.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(guard)

		var hilt := MeshInstance3D.new()
		var hcyl := CylinderMesh.new()
		hcyl.top_radius = 0.026
		hcyl.bottom_radius = 0.028
		hcyl.height = 0.36
		hcyl.radial_segments = 8
		hilt.mesh = hcyl
		hilt.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		hilt.position = Vector3(0.0, 0.0, 0.22)
		hilt.material_override = hm
		hilt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(hilt)

		var pommel := MeshInstance3D.new()
		var psph := TorusMesh.new()
		psph.inner_radius = 0.024
		psph.outer_radius = 0.048
		psph.rings = 10
		psph.ring_segments = 8
		pommel.mesh = psph
		pommel.position = Vector3(0.0, 0.0, 0.43)
		pommel.material_override = gm
		pommel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(pommel)

	# 外层流动剑气能量壳 (用原版模型时更纤薄通透, 衬托轩辕剑铭文与剑齿而不遮挡贴图)
	var aura := MeshInstance3D.new()
	aura.mesh = _make_blade_mesh(0.145, 0.062, 1.24, 0.48)
	aura.position = Vector3(0.0, 0.0, 0.08 if loaded else 0.0)
	var am := ShaderMaterial.new()
	am.shader = _shader("aura")
	am.set_shader_parameter("col_core", col_core)
	am.set_shader_parameter("col_edge", col_edge)
	am.set_shader_parameter("lit", 0.20)
	am.set_shader_parameter("alpha_mul", 0.35 if loaded else 1.0)
	aura.material_override = am
	aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(aura)
	root.aura_mat = am

	# 飞行彗尾光锥 (纤长流光, 俯冲时开启)
	var trail := MeshInstance3D.new()
	var tcyl := CylinderMesh.new()
	tcyl.top_radius = 0.015
	tcyl.bottom_radius = 0.13
	tcyl.height = 2.9
	tcyl.radial_segments = 10
	tcyl.cap_top = false
	tcyl.cap_bottom = false
	trail.mesh = tcyl
	trail.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	trail.position = Vector3(0.0, 0.0, 1.56)
	var tm := ShaderMaterial.new()
	tm.shader = _shader("pillar")
	tm.set_shader_parameter("col_main", col_core)
	tm.set_shader_parameter("alpha_mul", 0.88)
	trail.material_override = tm
	trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	trail.visible = false
	root.add_child(trail)
	root.trail_node = trail
	root.trail_mat = tm

	return root


## 3. 3D 地面剑气冲击波扩散环
class ImpactRing extends Node3D:
	var mat: ShaderMaterial
	var t := 0.0
	var dur := 0.55

	func _process(delta: float) -> void:
		t += delta
		var p := clampf(t / dur, 0.0, 1.0)
		if mat:
			mat.set_shader_parameter("progress", p)
		if t >= dur:
			queue_free()


static func spawn_impact_ring(parent: Node, pos: Vector3, max_radius := 2.8, col := Color(1.0, 0.82, 0.34, 1.0), dur := 0.55) -> Node3D:
	var node := ImpactRing.new()
	node.position = pos + Vector3(0.0, 0.08, 0.0)
	node.dur = maxf(0.08, dur)
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(max_radius * 2.0, max_radius * 2.0)
	mi.mesh = pm
	var sm := ShaderMaterial.new()
	sm.shader = _shader("ring")
	sm.set_shader_parameter("col_main", col)
	sm.set_shader_parameter("progress", 0.0)
	mi.material_override = sm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(mi)
	node.mat = sm
	parent.add_child(node)
	return node


## 4. 3D 双层冲天流光柱
class LightPillar extends Node3D:
	var outer_mi: MeshInstance3D
	var inner_mi: MeshInstance3D
	var outer_mat: ShaderMaterial
	var inner_mat: ShaderMaterial
	var t := 0.0
	var dur := 0.70

	func _process(delta: float) -> void:
		t += delta
		var p := clampf(t / dur, 0.0, 1.0)
		var r_scale := lerpf(0.35, 1.25, 1.0 - pow(1.0 - minf(p * 3.2, 1.0), 3.0)) * (1.0 - smoothstep(0.38, 1.0, p) * 0.72)
		var alpha := (1.0 - smoothstep(0.30, 1.0, p))
		scale = Vector3(r_scale, 1.0, r_scale)
		if outer_mat:
			outer_mat.set_shader_parameter("time_val", t)
			outer_mat.set_shader_parameter("alpha_mul", alpha * 0.92)
		if inner_mat:
			inner_mat.set_shader_parameter("time_val", t * 1.4)
			inner_mat.set_shader_parameter("alpha_mul", alpha * 1.15)
		if t >= dur:
			queue_free()


static func spawn_light_pillar(parent: Node, pos: Vector3, radius := 0.55, height := 8.5, col := Color(1.0, 0.85, 0.40, 1.0), dur := 0.70) -> Node3D:
	var node := LightPillar.new()
	node.position = pos + Vector3(0.0, height * 0.5, 0.0)
	node.dur = maxf(0.10, dur)

	var cm1 := CylinderMesh.new()
	cm1.top_radius = radius * 0.88
	cm1.bottom_radius = radius * 1.05
	cm1.height = height
	cm1.radial_segments = 20
	cm1.cap_top = false
	cm1.cap_bottom = false
	var mi1 := MeshInstance3D.new()
	mi1.mesh = cm1
	var sm1 := ShaderMaterial.new()
	sm1.shader = _shader("pillar")
	sm1.set_shader_parameter("col_main", col)
	mi1.material_override = sm1
	mi1.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(mi1)

	var cm2 := CylinderMesh.new()
	cm2.top_radius = radius * 0.34
	cm2.bottom_radius = radius * 0.46
	cm2.height = height * 1.02
	cm2.radial_segments = 14
	cm2.cap_top = false
	cm2.cap_bottom = false
	var mi2 := MeshInstance3D.new()
	mi2.mesh = cm2
	var sm2 := ShaderMaterial.new()
	sm2.shader = _shader("pillar")
	sm2.set_shader_parameter("col_main", Color(1.0, 0.98, 0.88, 1.0))
	mi2.material_override = sm2
	mi2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(mi2)

	node.outer_mi = mi1
	node.inner_mi = mi2
	node.outer_mat = sm1
	node.inner_mat = sm2
	parent.add_child(node)
	return node


## 5. 3D 弧形刀光带 (扫掠溶解着色器)
class SlashArc extends Node3D:
	var mat: ShaderMaterial
	var t := 0.0
	var dur := 0.36

	func _process(delta: float) -> void:
		t += delta
		var p := clampf(t / dur, 0.0, 1.0)
		if mat:
			mat.set_shader_parameter("progress", p)
		if t >= dur:
			queue_free()


static func _make_arc_mesh(radius: float, width: float, span_rad: float, segs := 28) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r_in := radius - width * 0.5
	var r_out := radius + width * 0.5
	var start_a := -span_rad * 0.5
	for i in segs:
		var t0 := float(i) / float(segs)
		var t1 := float(i + 1) / float(segs)
		var a0 := start_a + span_rad * t0
		var a1 := start_a + span_rad * t1
		var p00 := Vector3(cos(a0) * r_in, 0.0, sin(a0) * r_in)
		var p01 := Vector3(cos(a0) * r_out, 0.0, sin(a0) * r_out)
		var p10 := Vector3(cos(a1) * r_in, 0.0, sin(a1) * r_in)
		var p11 := Vector3(cos(a1) * r_out, 0.0, sin(a1) * r_out)
		st.set_uv(Vector2(t0, 0.0)); st.add_vertex(p00)
		st.set_uv(Vector2(t0, 1.0)); st.add_vertex(p01)
		st.set_uv(Vector2(t1, 1.0)); st.add_vertex(p11)
		st.set_uv(Vector2(t0, 0.0)); st.add_vertex(p00)
		st.set_uv(Vector2(t1, 1.0)); st.add_vertex(p11)
		st.set_uv(Vector2(t1, 0.0)); st.add_vertex(p10)
	st.generate_normals()
	return st.commit()


static func spawn_slash_arc(parent: Node, pos: Vector3, rot_deg: Vector3, radius := 2.2, col := Color(1.0, 0.78, 0.28, 1.0), dur := 0.36) -> Node3D:
	var node := SlashArc.new()
	node.position = pos
	node.rotation_degrees = rot_deg
	node.dur = maxf(0.08, dur)
	var mi := MeshInstance3D.new()
	mi.mesh = _make_arc_mesh(radius, radius * 0.42, deg_to_rad(155.0))
	var sm := ShaderMaterial.new()
	sm.shader = _shader("slash")
	sm.set_shader_parameter("col_main", col)
	sm.set_shader_parameter("progress", 0.0)
	mi.material_override = sm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(mi)
	node.mat = sm
	parent.add_child(node)
	return node


## 6. MultiMeshInstance3D 炽金星火 / 剑屑粒子爆发 (跨渲染器与录屏 100% 稳定)
class Sparks3D extends Node3D:
	var mmi: MultiMeshInstance3D
	var positions: Array[Vector3] = []
	var vels: Array[Vector3] = []
	var scales: Array[float] = []
	var lives: Array[float] = []
	var t := 0.0
	var dur := 0.75

	func _process(delta: float) -> void:
		t += delta
		if t >= dur or mmi == null:
			queue_free()
			return
		var mm := mmi.multimesh
		var count := positions.size()
		for i in count:
			var life := lives[i]
			var p_n := t / life
			if p_n >= 1.0:
				mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
				continue
			vels[i] *= maxf(0.0, 1.0 - delta * 2.1)
			vels[i].y -= 9.2 * delta
			positions[i] += vels[i] * delta
			var v := vels[i]
			var fwd := v.normalized() if v.length_squared() > 0.0001 else Vector3.UP
			var up := Vector3.UP if absf(fwd.dot(Vector3.UP)) < 0.92 else Vector3.RIGHT
			var b := Basis.looking_at(fwd, up)
			var fade := 1.0 - p_n
			var s := scales[i] * fade
			var stretch := clampf(v.length() * 0.42, 0.8, 3.6) * s
			b = b.scaled_local(Vector3(s, s, stretch))
			mm.set_instance_transform(i, Transform3D(b, positions[i]))


static func spawn_sparks_3d(parent: Node, pos: Vector3, col := Color(1.0, 0.86, 0.42, 1.0), count := 36, speed := 6.5, dur := 0.75) -> Node3D:
	var node := Sparks3D.new()
	node.position = pos
	node.dur = maxf(0.12, dur)

	var mmi := MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.instance_count = count
	var bm := BoxMesh.new()
	bm.size = Vector3(0.10, 0.10, 0.24)
	mm.mesh = bm
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	sm.cull_mode = BaseMaterial3D.CULL_DISABLED
	sm.albedo_color = col
	mmi.material_override = sm
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(mmi)
	node.mmi = mmi

	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for i in count:
		var ang := rng.randf_range(0.0, TAU)
		var elev := rng.randf_range(0.18, 1.25)
		var spd := speed * rng.randf_range(0.45, 1.35)
		var v := Vector3(cos(ang) * cos(elev), sin(elev), sin(ang) * cos(elev)) * spd
		node.positions.append(Vector3(rng.randf_range(-0.18, 0.18), rng.randf_range(0.0, 0.25), rng.randf_range(-0.18, 0.18)))
		node.vels.append(v)
		node.scales.append(rng.randf_range(0.65, 1.55))
		node.lives.append(node.dur * rng.randf_range(0.55, 1.0))

	parent.add_child(node)
	return node


## 7. 黑底视频加法混合特效层 (去黑底 + 四边软羽化 + BLEND_MODE_ADD, 严格夹在 3D 战场 layer=1 与 HUD layer=7 之间)
const SHADER_ADDITIVE_VIDEO := """
shader_type canvas_item;
render_mode blend_add;

uniform float black_cut = 0.09;
uniform float soft_band = 0.16;
uniform float boost = 1.38;
uniform float alpha_mul = 1.0;
uniform vec4 tint_col : source_color = vec4(1.0, 1.0, 1.0, 1.0);

void fragment() {
	vec3 c = texture(TEXTURE, UV).rgb;
	float luma = max(c.r, max(c.g, c.b));
	float key = smoothstep(black_cut, black_cut + soft_band, luma);
	// 四边软羽化, 彻底消除视频矩形边框
	float edge_x = smoothstep(0.0, 0.09, UV.x) * smoothstep(1.0, 0.91, UV.x);
	float edge_y = smoothstep(0.0, 0.09, UV.y) * smoothstep(1.0, 0.91, UV.y);
	float mask = key * edge_x * edge_y * alpha_mul;
	COLOR = vec4(c * tint_col.rgb * boost * mask, 1.0);
}
"""

static var _sh_add_vid: Shader


class AdditiveVideoVfx extends CanvasLayer:
	var vp: VideoStreamPlayer
	var mat: ShaderMaterial
	var t := 0.0
	var dur_est := 3.04
	var fading_out := false
	var fade_t := 0.0
	var fade_dur := 0.28

	func start_fade_out(dur := 0.28) -> void:
		if fading_out:
			return
		fading_out = true
		fade_t = 0.0
		fade_dur = maxf(0.05, dur)

	func is_active() -> bool:
		return vp != null and is_instance_valid(vp) and vp.is_playing()

	func _process(delta: float) -> void:
		t += delta
		var a := clampf(t / 0.18, 0.0, 1.0)
		if fading_out:
			fade_t += delta
			a *= 1.0 - clampf(fade_t / fade_dur, 0.0, 1.0)
			if fade_t >= fade_dur:
				queue_free()
				return
		elif vp != null and is_instance_valid(vp):
			var pos := float(vp.stream_position)
			if pos >= dur_est - 0.30:
				a *= 1.0 - clampf((pos - (dur_est - 0.30)) / 0.30, 0.0, 1.0)
			if not vp.is_playing() and t > 0.25:
				queue_free()
				return
		if mat:
			mat.set_shader_parameter("alpha_mul", a)


static func spawn_video_vfx(bt: Node, ogv_path: String, layer_idx := 4, black_cut := 0.09, boost := 1.38) -> AdditiveVideoVfx:
	if ogv_path == "" or not FileAccess.file_exists(ogv_path):
		return null
	if _sh_add_vid == null:
		_sh_add_vid = Shader.new()
		_sh_add_vid.code = SHADER_ADDITIVE_VIDEO
	var host := AdditiveVideoVfx.new()
	host.layer = layer_idx
	var st := VideoStreamTheora.new()
	st.file = ogv_path
	var vp := VideoStreamPlayer.new()
	vp.stream = st
	vp.expand = true
	vp.set_anchors_preset(Control.PRESET_FULL_RECT)
	vp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sm := ShaderMaterial.new()
	sm.shader = _sh_add_vid
	sm.set_shader_parameter("black_cut", black_cut)
	sm.set_shader_parameter("soft_band", 0.16)
	sm.set_shader_parameter("boost", boost)
	sm.set_shader_parameter("alpha_mul", 0.0)
	vp.material = sm
	host.add_child(vp)
	host.vp = vp
	host.mat = sm
	bt.add_child(host)
	vp.play()
	Game.fit_video(vp, ogv_path)
	return host


## 8. 墨家青铜齿轮星仪阵 (24齿外轮 + 12齿反旋内星环 + 墨矩刻度 + 苍碧玉核, 可平铺地面或竖直悬于身后!)
const SHADER_MECH_GEAR := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;

uniform vec4 col_bronze : source_color = vec4(0.96, 0.76, 0.30, 1.0);
uniform vec4 col_jade : source_color = vec4(0.24, 0.96, 0.78, 1.0);
uniform float time_val = 0.0;
uniform float charge = 0.0;
uniform float alpha_mul = 1.0;

float ring_l(float r, float tgt, float w) {
	return smoothstep(w, w * 0.16, abs(r - tgt));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r > 1.0) { discard; }
	float ang = atan(p.y, p.x);

	float spd = 0.55 + charge * 0.45;
	float a1 = ang + time_val * spd;
	float a2 = ang - time_val * (spd * 1.55);
	float a3 = ang + time_val * (spd * 2.2);

	float bronze = 0.0;
	float jade = 0.0;

	// 外 24 齿古铜大齿轮
	float tooth_out = smoothstep(0.18, 0.30, sin(a1 * 24.0)) * 0.055;
	float r_out = 0.87 + tooth_out;
	bronze += smoothstep(0.025, 0.004, abs(r - r_out)) * 1.35;
	bronze += smoothstep(0.84, 0.85, r) * (1.0 - smoothstep(0.86, 0.88 + tooth_out, r)) * 0.42;
	bronze += ring_l(r, 0.78, 0.015) * 1.1;

	// 墨家鲁班刻度 (48 格)
	float ticks = smoothstep(0.08, 0.0, abs(fract(a1 * 7.6394) - 0.5) - 0.04);
	bronze += ticks * smoothstep(0.72, 0.735, r) * (1.0 - smoothstep(0.765, 0.78, r)) * 0.85;

	// 6 根辐射铜轮辐
	float spokes = pow(abs(cos(a1 * 3.0)), 36.0) * smoothstep(0.32, 0.36, r) * (1.0 - smoothstep(0.74, 0.78, r));
	bronze += spokes * 0.95;

	// 中圈 12 齿反旋苍碧星仪轮
	float tooth_in = smoothstep(0.12, 0.28, sin(a2 * 12.0)) * 0.045;
	float r_in = 0.56 + tooth_in;
	jade += smoothstep(0.024, 0.004, abs(r - r_in)) * 1.45;
	jade += ring_l(r, 0.46, 0.016) * 1.15;

	// 内圈双交叉旋转墨家三角 (六芒机关锁)
	vec2 p1 = mat2(vec2(cos(a3 - ang), -sin(a3 - ang)), vec2(sin(a3 - ang), cos(a3 - ang))) * p;
	float b1 = max(abs(p1.x), abs(p1.y));
	float rt = a3 - ang + 0.78539816;
	vec2 p2 = mat2(vec2(cos(rt), -sin(rt)), vec2(sin(rt), cos(rt))) * p;
	float b2 = max(abs(p2.x), abs(p2.y));
	jade += ring_l(b1, 0.28, 0.015) * (0.95 + charge * 0.18);
	bronze += ring_l(b2, 0.28, 0.015) * (0.90 + charge * 0.18);

	// 中心苍碧能源核
	float pulse = 0.85 + 0.15 * sin(time_val * (6.0 + charge * 2.5));
	float core = exp(-r * r * 20.0) * (0.75 + charge * 0.30) * pulse;
	jade += core * 1.35;

	float edge_fade = 1.0 - smoothstep(0.95, 1.0, r);
	vec3 col = col_bronze.rgb * bronze + col_jade.rgb * jade;
	float mag = (bronze + jade) * edge_fade * (1.05 + charge * 0.18);
	ALBEDO = col * (1.28 + charge * 0.22) * edge_fade;
	ALPHA = clamp(mag * alpha_mul, 0.0, 1.0);
}
"""

static var _sh_gear: Shader


class MechGearArray extends Node3D:
	var mat: ShaderMaterial
	var t := 0.0
	var charge_target := 0.0
	var charge_cur := 0.0
	var fading := false
	var fade_t := 0.0
	var fade_dur := 0.42

	func set_charge(level: float) -> void:
		charge_target = clampf(level, 0.0, 3.0)

	func fade_out(dur := 0.42) -> void:
		if fading:
			return
		fading = true
		fade_t = 0.0
		fade_dur = maxf(0.05, dur)

	func _process(delta: float) -> void:
		t += delta
		charge_cur = lerpf(charge_cur, charge_target, minf(1.0, delta * 7.0))
		var intro := clampf(t / 0.28, 0.0, 1.0)
		var sc := lerpf(0.28, 1.0, 1.0 - pow(1.0 - intro, 3.0))
		scale = Vector3.ONE * sc
		if mat:
			mat.set_shader_parameter("time_val", t)
			mat.set_shader_parameter("charge", charge_cur)
			if fading:
				fade_t += delta
				var a := 1.0 - clampf(fade_t / fade_dur, 0.0, 1.0)
				mat.set_shader_parameter("alpha_mul", a)
				if fade_t >= fade_dur:
					queue_free()
			else:
				mat.set_shader_parameter("alpha_mul", intro)


static func spawn_mech_gear_array(parent: Node, pos: Vector3, radius := 2.4, col_bronze := Color(0.96, 0.76, 0.30, 1.0), col_jade := Color(0.24, 0.96, 0.78, 1.0), upright := false) -> MechGearArray:
	if _sh_gear == null:
		_sh_gear = Shader.new()
		_sh_gear.code = SHADER_MECH_GEAR
	var node := MechGearArray.new()
	node.position = pos if upright else (pos + Vector3(0.0, 0.06, 0.0))
	if upright:
		node.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(radius * 2.0, radius * 2.0)
	mi.mesh = pm
	var sm := ShaderMaterial.new()
	sm.shader = _sh_gear
	sm.set_shader_parameter("col_bronze", col_bronze)
	sm.set_shader_parameter("col_jade", col_jade)
	sm.set_shader_parameter("alpha_mul", 0.0)
	mi.material_override = sm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(mi)
	node.mat = sm
	parent.add_child(node)
	return node


## 9. 3D 苍碧机关流光箭矢 (从星仪齿轮发射飞向目标后自动释放)
class LaserBolt extends Node3D:
	var start_w: Vector3
	var end_w: Vector3
	var t := 0.0
	var dur := 0.24

	func _process(delta: float) -> void:
		t += delta
		var p := clampf(t / dur, 0.0, 1.0)
		global_position = start_w.lerp(end_w, p * p)
		if t >= dur:
			queue_free()


static func spawn_laser_bolt(parent: Node, start_w: Vector3, end_w: Vector3, col_core := Color(0.86, 1.0, 0.96, 1.0), col_edge := Color(0.18, 0.96, 0.78, 1.0), dur := 0.24) -> LaserBolt:
	var node := LaserBolt.new()
	node.start_w = start_w
	node.end_w = end_w
	node.dur = maxf(0.06, dur)

	var core := MeshInstance3D.new()
	var cc := CylinderMesh.new()
	cc.top_radius = 0.01
	cc.bottom_radius = 0.065
	cc.height = 1.65
	cc.radial_segments = 8
	core.mesh = cc
	core.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	var cm := StandardMaterial3D.new()
	cm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	cm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	cm.albedo_color = col_core
	core.material_override = cm
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(core)

	var glow := MeshInstance3D.new()
	var gc := CylinderMesh.new()
	gc.top_radius = 0.02
	gc.bottom_radius = 0.14
	gc.height = 2.35
	gc.radial_segments = 10
	gc.cap_top = false
	gc.cap_bottom = false
	glow.mesh = gc
	glow.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	glow.position = Vector3(0.0, 0.0, 0.35)
	var gm := StandardMaterial3D.new()
	gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	gm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	gm.albedo_color = Color(col_edge.r, col_edge.g, col_edge.b, 0.85)
	glow.material_override = gm
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(glow)

	parent.add_child(node)
	node.global_position = start_w
	orient_toward(node, end_w)
	return node


## 10. 3D 墨家鲁班奇门星笼 (双层反旋发光棱柱笼, 支持 collapse() 极速坍缩引爆!)
class EnergyCage extends Node3D:
	var outer: Node3D
	var inner: Node3D
	var outer_mat: StandardMaterial3D
	var inner_mat: StandardMaterial3D
	var t := 0.0
	var collapsing := false
	var col_t := 0.0
	var col_dur := 0.28
	var fading := false
	var fade_t := 0.0
	var fade_dur := 0.35

	func collapse(dur := 0.28) -> void:
		collapsing = true
		col_t = 0.0
		col_dur = maxf(0.08, dur)

	func fade_out(dur := 0.35) -> void:
		fading = true
		fade_t = 0.0
		fade_dur = maxf(0.05, dur)

	func _process(delta: float) -> void:
		t += delta
		var spd := 2.8 if collapsing else 1.25
		if outer:
			outer.rotation.y += delta * spd
			outer.rotation.x += delta * spd * 0.42
		if inner:
			inner.rotation.y -= delta * spd * 1.45
			inner.rotation.z += delta * spd * 0.65
		if collapsing:
			col_t += delta
			var p := clampf(col_t / col_dur, 0.0, 1.0)
			var sc := lerpf(1.0, 0.06, p * p)
			scale = Vector3.ONE * sc
			if outer_mat:
				outer_mat.albedo_color.a = 1.0 - smoothstep(0.75, 1.0, p)
			if inner_mat:
				inner_mat.albedo_color.a = 1.0 - smoothstep(0.75, 1.0, p)
			if col_t >= col_dur:
				queue_free()
		elif fading:
			fade_t += delta
			var a := 1.0 - clampf(fade_t / fade_dur, 0.0, 1.0)
			if outer_mat:
				outer_mat.albedo_color.a = a
			if inner_mat:
				inner_mat.albedo_color.a = a
			if fade_t >= fade_dur:
				queue_free()
		else:
			var intro := clampf(t / 0.28, 0.0, 1.0)
			scale = Vector3.ONE * lerpf(1.65, 1.0, 1.0 - pow(1.0 - intro, 3.0))


static func _make_octa_edges(radius: float, col: Color) -> Array:
	var verts := [
		Vector3(0.0, radius, 0.0), Vector3(0.0, -radius, 0.0),
		Vector3(radius, 0.0, 0.0), Vector3(-radius, 0.0, 0.0),
		Vector3(0.0, 0.0, radius), Vector3(0.0, 0.0, -radius),
	]
	var pairs := [
		[0, 2], [0, 3], [0, 4], [0, 5],
		[1, 2], [1, 3], [1, 4], [1, 5],
		[2, 4], [4, 3], [3, 5], [5, 2],
	]
	var holder := Node3D.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.albedo_color = col
	for pr in pairs:
		var a: Vector3 = verts[pr[0]]
		var b: Vector3 = verts[pr[1]]
		var len := a.distance_to(b)
		var bar := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = radius * 0.022
		cm.bottom_radius = radius * 0.022
		cm.height = len
		cm.radial_segments = 6
		bar.mesh = cm
		bar.material_override = mat
		bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bar.position = (a + b) * 0.5
		var dir := (b - a).normalized()
		var up := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.96 else Vector3.RIGHT
		var q := Quaternion(Vector3.UP, dir)
		if absf(dir.dot(Vector3.UP)) > 0.999:
			q = Quaternion.IDENTITY
		bar.basis = Basis(q)
		holder.add_child(bar)
	return [holder, mat]


static func spawn_energy_cage(parent: Node, pos: Vector3, radius := 2.35, col_jade := Color(0.24, 0.96, 0.78, 1.0), col_bronze := Color(0.96, 0.76, 0.30, 1.0)) -> EnergyCage:
	var node := EnergyCage.new()
	node.position = pos + Vector3(0.0, 1.35, 0.0)
	var o := _make_octa_edges(radius, col_jade)
	var i := _make_octa_edges(radius * 0.72, col_bronze)
	node.outer = o[0]
	node.outer_mat = o[1]
	node.inner = i[0]
	node.inner_mat = i[1]
	node.add_child(node.outer)
	node.add_child(node.inner)
	parent.add_child(node)
	return node


