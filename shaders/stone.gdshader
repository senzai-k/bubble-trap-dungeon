shader_type spatial;

// ワールド座標ベースの石畳・レンガ。テクスチャ不要。
uniform vec3 base_color : source_color = vec3(0.35, 0.33, 0.42);
uniform vec3 accent_color : source_color = vec3(0.5, 0.4, 0.6);
uniform float tile = 2.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec3 wpos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 an = abs(wn);
	vec2 uv;
	bool is_wall = an.y <= 0.5;
	if (!is_wall) {
		uv = wpos.xz;
	} else if (an.x > an.z) {
		uv = wpos.zy;
	} else {
		uv = wpos.xy;
	}
	vec2 g = uv / tile;
	if (is_wall) {
		g.y *= 2.0;
		g.x += step(1.0, mod(g.y, 2.0)) * 0.5;
	}
	vec2 id = floor(g);
	vec2 f = fract(g);
	float ex = min(f.x, 1.0 - f.x);
	float ey = min(f.y, 1.0 - f.y) * (is_wall ? 0.5 : 1.0);
	float edge = min(ex, ey);
	float mortar = smoothstep(0.0, 0.035, edge);
	float h = hash(id);
	vec3 col = mix(base_color, accent_color, h * 0.55);
	col *= 0.75 + 0.25 * hash(id + 7.3);
	col *= 0.92 + 0.08 * hash(floor(uv * 12.0));
	col *= mix(0.3, 1.0, mortar);
	ALBEDO = col;
	ROUGHNESS = mix(0.95, 0.55 + 0.3 * h, mortar);
	SPECULAR = 0.35;
}
