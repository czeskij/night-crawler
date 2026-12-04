// Ciało Cienia: czerń, która prawie nie odbija światła, z żarzącym się konturem (fresnel).
// Kontur lekko faluje, jakby sylwetka dymiła; `boost` rozjaśnia go przy zamachu.
shader_type spatial;
render_mode cull_disabled;

// czas gry ustawiany przez main.gd; stoi w pauzie (wbudowany TIME biegnie dalej)
global uniform float game_time;

uniform vec3 rim_color : source_color = vec3(0.7, 0.02, 0.06);
uniform float rim_strength = 0.9;
uniform float boost = 0.0;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// poły płaszcza są dwustronne: od środka normalna jest odwrócona
	vec3 n = FRONT_FACING ? NORMAL : -NORMAL;
	float facing = clamp(dot(normalize(n), normalize(VIEW)), 0.0, 1.0);
	float rim = pow(1.0 - facing, 4.5);
	float wave = 0.65 + 0.35 * sin(game_time * 4.0 + world_pos.y * 7.0 + world_pos.x * 3.0);
	ALBEDO = vec3(0.008, 0.006, 0.012);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	EMISSION = rim_color * rim * (rim_strength + boost) * wave;
}
