shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back, unshaded;

// たくさんのシャボン玉がつながって壁になった模様。立体の細胞の模様なので、どの面でも泡がつながって見える。
//  明るい筋 = 泡と泡のあいだの膜。まん中はうすい虹色で、少し向こうが透ける。
uniform vec4 tint : source_color = vec4(0.82, 0.9, 1.0, 1.0);
uniform float cells = 1.75;          // 1m あたりの泡の数
uniform vec3 shift = vec3(0.0);      // 模様の基準 (壁の面といっしょに動かすと、根元から押し出されてくるように見える)
uniform float phase = 0.0;

varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec3 rand3(vec3 c) {
	vec3 q = vec3(dot(c, vec3(127.1, 311.7, 74.7)), dot(c, vec3(269.5, 183.3, 246.1)), dot(c, vec3(113.5, 271.9, 124.6)));
	return fract(sin(q) * 43758.5453);
}

void fragment() {
	vec3 p = (wp - shift) * cells;
	vec3 base = floor(p);
	float f1 = 8.0;
	float f2 = 8.0;
	vec3 near_off = vec3(0.0);
	vec3 near_id = vec3(0.0);
	for (int z = -1; z <= 1; z++) {
		for (int y = -1; y <= 1; y++) {
			for (int x = -1; x <= 1; x++) {
				vec3 c = base + vec3(float(x), float(y), float(z));
				vec3 r = rand3(c);
				vec3 pt = c + 0.5 + 0.36 * sin(TIME * 0.5 + phase + 6.2831 * r);
				vec3 d = pt - p;
				float dist = length(d);
				if (dist < f1) {
					f2 = f1;
					f1 = dist;
					near_off = d;
					near_id = r;
				} else if (dist < f2) {
					f2 = dist;
				}
			}
		}
	}
	float film = 1.0 - smoothstep(0.02, 0.17, f2 - f1);
	vec3 v = normalize(VIEW);
	float fres = pow(1.0 - clamp(dot(normalize(NORMAL), v), 0.0, 1.0), 2.0);
	vec3 irid = 0.5 + 0.5 * cos(6.2831 * (f1 * 0.9 + near_id.x + fres * 0.6 + TIME * 0.04 + vec3(0.0, 0.33, 0.67)));
	vec3 body = mix(tint.rgb, irid, 0.34) * (0.62 + 0.3 * (1.0 - f1));
	// 泡の 1 つ 1 つに、同じ向きのつやを入れる
	vec3 light_dir = normalize(vec3(-0.35, 0.62, 0.2));
	float spot = 1.0 - smoothstep(0.07, 0.19, length(near_off - light_dir * 0.3));
	vec3 col = mix(body, vec3(1.0), film * 0.75);
	col += vec3(spot) * 0.85;
	ALBEDO = col;
	ALPHA = clamp(0.8 + film * 0.18 + spot * 0.15 + fres * 0.1, 0.0, 0.98);
}
