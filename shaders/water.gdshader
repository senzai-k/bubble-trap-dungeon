shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

// 水の泡の中身: 球の「水面より下」だけを描く。水面は slosh の分だけ波打つ
uniform vec4 water_color : source_color = vec4(0.25, 0.66, 1.0, 1.0);
uniform float level = -0.2;   // 水面の高さ (球の中心が 0、半径が 1)
uniform float slosh = 0.0;    // 波の大きさ (もがくと大きくなる)
uniform float alpha_mul = 1.0;

varying vec3 local_pos;

float wave(vec2 p) {
	float t = TIME;
	return (sin(p.x * 5.0 + t * 2.4) * 0.5 + sin(p.y * 6.5 - t * 1.9) * 0.35 + sin((p.x + p.y) * 9.0 + t * 3.7) * 0.15)
		* (0.035 + slosh * 0.07);
}

void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	float top = level + wave(local_pos.xz);
	if (local_pos.y > top) {
		discard;
	}
	float depth = clamp((top - local_pos.y) * 1.4, 0.0, 1.0);
	// 水面ぎわの明るい線と、ゆらめく光の筋
	float line = 1.0 - smoothstep(0.0, 0.045, top - local_pos.y);
	float caustic = pow(max(sin(local_pos.x * 11.0 + TIME * 1.3) * sin(local_pos.y * 13.0 - TIME * 1.1) * sin(local_pos.z * 10.0 + TIME), 0.0), 2.0);
	ALBEDO = mix(water_color.rgb * 1.15, water_color.rgb * 0.7, depth) + vec3(line * 0.7 + caustic * 0.8);
	ALPHA = clamp((0.16 + depth * 0.06 + line * 0.45 + caustic * 0.25) * alpha_mul, 0.0, 1.0);
}
