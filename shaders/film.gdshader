shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, unshaded;

// 石けん膜 (虹の膜の扉 / 石けん床)
uniform float alpha = 0.5;
uniform float scale = 0.6;
uniform float brightness = 1.0;
uniform float speed = 0.25;

void fragment() {
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 p = vec2(wp.x + wp.z * 0.9, wp.y + wp.z * 0.45) * scale;
	float t = TIME * speed;
	float a = sin(p.x * 2.1 + t) + sin(p.y * 2.7 - t * 1.3) + sin((p.x + p.y) * 1.6 + t * 0.7);
	float b = sin(p.x * 1.3 - p.y * 1.9 + t * 0.9 + a);
	vec3 irid = 0.5 + 0.5 * cos(6.2831 * (a * 0.18 + b * 0.2 + vec3(0.0, 0.33, 0.67)));
	ALBEDO = irid * brightness;
	ALPHA = alpha;
}
