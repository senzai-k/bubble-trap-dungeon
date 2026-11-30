shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

// 体を挟むシャボン玉の膜: シャボン玉の見た目 (bubble.gdshader と同じ) のまま、
// 体 (cap_a から cap_b を結ぶ太さ cap_r の形) に当たる所だけ、膜のほうがへこんで体に沿う。体は変形しない。
uniform vec4 tint : source_color = vec4(1.0);
uniform float tint_amount = 0.3;
uniform float alpha_base = 0.1;
uniform float alpha_rim = 0.8;
uniform float alpha_mul = 1.0;
uniform float wobble = 0.03;
uniform float pulse = 0.0;
uniform float phase = 0.0;
uniform vec3 cap_a = vec3(0.0, -100.0, 0.0);
uniform vec3 cap_b = vec3(0.0, -99.0, 0.0);
uniform float cap_r = 0.34;
uniform vec3 side = vec3(1.0, 0.0, 0.0);   // 体から見て、膜のある向き (膜は体の向こう側へは抜けない)

varying float press_amount;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME * 2.0 + phase + wp.x * 1.7 + wp.z * 1.3;
	float w = sin(VERTEX.y * 3.0 + t) * cos(VERTEX.x * 2.5 + t * 1.3) + sin(VERTEX.z * 3.5 - t * 0.7) * 0.5;
	float p = sin(TIME * 30.0 + VERTEX.y * 6.0) * pulse * 0.05;
	wp = (MODEL_MATRIX * vec4(VERTEX + NORMAL * (w * (wobble + pulse * 0.05) + p), 1.0)).xyz;
	vec3 ab = cap_b - cap_a;
	float u = clamp(dot(wp - cap_a, ab) / max(dot(ab, ab), 0.0001), 0.0, 1.0);
	vec3 c = cap_a + ab * u;
	vec3 d = wp - c;
	float far = cap_r * 1.7;
	press_amount = 0.0;
	if (length(d) < far) {
		float along = dot(d, side);
		if (along < 0.06) {
			d += side * (0.06 - along);
		}
		float len = max(length(d), 0.001);
		if (len < far) {
			float k = len / far;
			float want = cap_r + (far - cap_r) * k * k;
			press_amount = clamp((want - len) / cap_r, 0.0, 1.0);
			wp = c + d / len * want;
		} else {
			wp = c + d;
		}
	}
	VERTEX = (inverse(MODEL_MATRIX) * vec4(wp, 1.0)).xyz;
}

void fragment() {
	vec3 n = normalize(NORMAL);
	if (!FRONT_FACING) {
		n = -n;
	}
	vec3 v = normalize(VIEW);
	float ndv = clamp(dot(n, v), 0.0, 1.0);
	float fres = pow(1.0 - ndv, 2.2);
	float swirl = sin(UV.x * 18.0 + TIME * 0.6 + phase) * 0.15 + sin(UV.y * 14.0 - TIME * 0.4 + phase) * 0.15;
	vec3 irid = 0.5 + 0.5 * cos(6.2831 * (fres * 1.3 + swirl + TIME * 0.05 + phase * 0.1 + vec3(0.0, 0.33, 0.67)));
	irid = mix(irid, vec3(1.0), 0.22);
	vec3 col = mix(irid, tint.rgb, tint_amount);
	vec3 l1 = normalize(vec3(-0.45, 0.65, 0.6));
	float spec = pow(max(dot(n, l1), 0.0), 60.0);
	// 体に押しつけられている所は、膜が少し濃く見える
	ALBEDO = col * (0.55 + fres * 0.9 + press_amount * 0.35) + vec3(spec) * 1.4;
	float film = alpha_base + tint_amount * 0.1;
	float back = FRONT_FACING ? 1.0 : 0.35;
	ALPHA = clamp((film + fres * alpha_rim * back + spec + pulse * 0.08 + press_amount * 0.12) * alpha_mul, 0.0, 0.92);
}
