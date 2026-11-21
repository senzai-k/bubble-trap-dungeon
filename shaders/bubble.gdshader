shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, unshaded;

// シャボン玉シェーダー: フレネルの縁 + 虹色の干渉膜 + ぷるぷる揺れ
uniform vec4 tint : source_color = vec4(1.0);
uniform float tint_amount = 0.25;
uniform float alpha_base = 0.06;
uniform float alpha_rim = 0.85;
uniform float alpha_mul = 1.0;
uniform float wobble = 0.04;
uniform float wobble_speed = 2.0;
uniform float pulse = 0.0;
uniform float phase = 0.0;
uniform float glow = 1.0;
uniform float hard = 0.0;     // 1.0 = 割れないシャボン玉 (金の縞)
uniform float rainbow = 0.0;  // 1.0 = 虹色のシャボン玉 (色がぐるぐる変わる)

varying vec3 inst_col;

void vertex() {
	inst_col = COLOR.rgb;
	float t = TIME * wobble_speed + phase;
	float w = sin(VERTEX.y * 3.0 + t) * cos(VERTEX.x * 2.5 + t * 1.3) + sin(VERTEX.z * 3.5 - t * 0.7) * 0.5;
	float p = sin(TIME * 30.0 + VERTEX.y * 6.0) * pulse * 0.05;
	VERTEX += NORMAL * (w * (wobble + pulse * 0.05) + p);
}

void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 v = normalize(VIEW);
	float ndv = clamp(dot(n, v), 0.0, 1.0);
	float fres = pow(1.0 - ndv, 2.2);
	float swirl = sin(UV.x * 18.0 + TIME * 0.6 + phase) * 0.15 + sin(UV.y * 14.0 - TIME * 0.4 + phase) * 0.15;
	vec3 irid = 0.5 + 0.5 * cos(6.2831 * (fres * 1.3 + swirl + TIME * 0.05 + phase * 0.1 + vec3(0.0, 0.33, 0.67)));
	irid = mix(irid, vec3(1.0), 0.22);
	vec3 tcol = tint.rgb * inst_col;
	vec3 col = mix(irid, tcol, tint_amount);
	// 虹色: 色相が流れるように変わる
	vec3 rb = 0.5 + 0.5 * cos(6.2831 * (UV.y * 2.0 + TIME * 0.45 + vec3(0.0, 0.33, 0.67)));
	col = mix(col, rb, rainbow * 0.75);
	// ビュー空間の擬似ハイライト
	vec3 l1 = normalize(vec3(-0.45, 0.65, 0.6));
	vec3 l2 = normalize(vec3(0.5, -0.4, 0.75));
	float s1 = pow(max(dot(n, l1), 0.0), 60.0);
	float s2 = pow(max(dot(n, l2), 0.0), 30.0) * 0.35;
	float spec = s1 + s2;
	// 割れない膜: 金色の縞
	float band = smoothstep(0.55, 0.95, sin(UV.y * 50.0 + UV.x * 6.0 + TIME * 1.5)) * hard;
	col = mix(col, vec3(1.0, 0.8, 0.35), band * 0.85);
	ALBEDO = col * glow * (0.55 + fres * 0.9) + vec3(spec) * 1.6;
	float film = alpha_base + tint_amount * 0.12;
	ALPHA = clamp((film + fres * alpha_rim + spec + pulse * 0.08 + band * 0.45 + rainbow * 0.1) * alpha_mul, 0.0, 1.0);
}
