// Mokra nawierzchnia: kałuże z szumu, kręgi od kropli deszczu, opcjonalne płyty chodnika.
shader_type spatial;

// czas gry ustawiany przez main.gd; stoi w pauzie (wbudowany TIME biegnie dalej)
global uniform float game_time;

uniform vec3 base_color : source_color = vec3(0.05, 0.05, 0.055);
uniform sampler2D puddle_noise : repeat_enable, filter_linear_mipmap;
uniform float puddle_scale = 0.025;
uniform float puddle_threshold = 0.58;
uniform float tile_size = 0.0;
uniform float ripple_strength = 0.6;
uniform float dry_roughness = 0.5;

varying vec3 world_pos;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float ripples(vec2 uv, float t) {
	vec2 cell = floor(uv);
	float h = 0.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 c = cell + vec2(float(x), float(y));
			float r1 = hash12(c);
			float r2 = hash12(c + 17.31);
			vec2 center = c + vec2(r1, r2);
			float phase = fract(t * (0.9 + r1 * 0.7) + r2);
			float d = length(uv - center);
			float k = (d - phase * 0.85) * 16.0;
			float fadeout = (1.0 - phase) * (1.0 - phase);
			h += sin(k * 1.6) * exp(-k * k * 0.35) * fadeout;
		}
	}
	return h;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_pos.xz;
	float n = texture(puddle_noise, p * puddle_scale).r;
	float puddle = smoothstep(puddle_threshold, puddle_threshold + 0.07, n);

	vec3 col = base_color * (0.85 + 0.3 * hash12(floor(p * 24.0)));
	if (tile_size > 0.0) {
		vec2 g = fract(p / tile_size);
		float edge = max(step(g.x, 0.035), step(g.y, 0.035));
		col *= 1.0 - 0.4 * edge;
	}
	// suchsza nawierzchnia musi rozpraszać światło latarni, kałuża jest ciemna i lustrzana
	col = mix(col, col * 0.4, puddle);

	// jedna ewaluacja kręgów; nachylenie z pochodnych ekranowych (render jest
	// w niskiej rozdzielczości, więc i tak widać je jako pojedyncze piksele)
	vec2 ruv = p * 1.8;
	float h0 = ripples(ruv, game_time * 1.3);
	vec2 dpx = dFdx(ruv), dpy = dFdy(ruv);
	vec2 dh = vec2(dFdx(h0), dFdy(h0));
	float det = dpx.x * dpy.y - dpx.y * dpy.x;
	vec2 grad = abs(det) > 1e-6
		? vec2(dh.x * dpy.y - dh.y * dpx.y, dh.y * dpx.x - dh.x * dpy.x) / det
		: vec2(0.0);
	float s = 0.015 * ripple_strength * mix(0.25, 1.0, puddle);
	vec3 nw = normalize(vec3(-grad.x * s, 1.0, -grad.y * s));

	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
	ALBEDO = col;
	ROUGHNESS = mix(dry_roughness, 0.02, puddle);
	SPECULAR = mix(0.35, 0.7, puddle);
}
