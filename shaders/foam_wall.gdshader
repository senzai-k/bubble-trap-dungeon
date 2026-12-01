shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, unshaded;

// たくさんのシャボン玉がつながって壁になった模様 (軽い作り)。
//  面の向きに合わせた平面の細胞の模様なので、調べるマスは 9 個だけ。うすい色で、向こうがうっすら透ける。
//  明るい筋 = 泡と泡のあいだの膜。まん中はうすい虹色。
uniform vec4 tint : source_color = vec4(0.82, 0.9, 1.0, 1.0);
uniform float cells = 1.45;          // 1m あたりの泡の数
uniform vec3 shift = vec3(0.0);      // 模様の基準 (壁の面といっしょに動かすと、根元から押し出されてくるように見える)
uniform float phase = 0.0;

varying vec3 wp;
varying vec3 wn;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

vec2 rand2(vec2 c) {
	vec2 q = vec2(dot(c, vec2(127.1, 311.7)), dot(c, vec2(269.5, 183.3)));
	return fract(sin(q) * 43758.5453);
}

void fragment() {
	vec3 rel = wp - shift;
	vec3 an = abs(wn);
	vec2 uv = an.y > an.x && an.y > an.z ? rel.xz : (an.x > an.z ? rel.zy : rel.xy);
	vec2 p = uv * cells + phase;
	vec2 base = floor(p);
	float f1 = 8.0;
	float f2 = 8.0;
	vec2 near_off = vec2(0.0);
	float near_id = 0.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 c = base + vec2(float(x), float(y));
			vec2 r = rand2(c);
			vec2 pt = c + 0.5 + 0.34 * sin(TIME * 0.5 + 6.2831 * r);
			vec2 d = pt - p;
			float dist = dot(d, d);
			if (dist < f1) {
				f2 = f1;
				f1 = dist;
				near_off = d;
				near_id = r.x;
			} else if (dist < f2) {
				f2 = dist;
			}
		}
	}
	float d1 = sqrt(f1);
	float film = 1.0 - smoothstep(0.02, 0.12, sqrt(f2) - d1);
	vec3 irid = 0.5 + 0.5 * cos(6.2831 * (d1 * 0.8 + near_id + TIME * 0.04 + vec3(0.0, 0.33, 0.67)));
	vec3 body = mix(tint.rgb, irid, 0.3) * (0.66 + 0.22 * (1.0 - d1));
	// 泡の 1 つ 1 つに、同じ向きのつやを入れる
	float spot = 1.0 - smoothstep(0.07, 0.17, length(near_off - vec2(-0.2, 0.24)));
	ALBEDO = mix(body, vec3(1.0), film * 0.55) + vec3(spot) * 0.6;
	ALPHA = clamp(0.46 + film * 0.24 + spot * 0.25, 0.0, 0.85);
}
