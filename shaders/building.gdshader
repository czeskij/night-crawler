// Fasada budynku: proceduralne okna (część zapalona), witryny na parterze,
// mokre ściany oraz "wycięcie" budynku, gdy zasłania gracza.
// Shader zakłada, że mesh to jednostkowy BoxMesh skalowany transformacją.
shader_type spatial;

global uniform vec3 player_position;
// czas gry ustawiany przez main.gd; stoi w pauzie (wbudowany TIME biegnie dalej)
global uniform float game_time;

uniform float cutaway_radius = 4.5;
uniform vec2 window_spacing = vec2(2.6, 3.3);
uniform float lit_ratio = 0.32;
uniform float window_glow = 1.5;

instance uniform float seed = 0.0;
instance uniform vec3 wall_tint = vec3(0.12, 0.12, 0.13);
// wysokość, od której zaczyna się ten segment (dla nadbudówek bez witryn)
instance uniform float base_height = 0.0;

varying vec3 world_pos;
varying vec3 local_pos;
varying vec3 local_normal;
varying vec3 size;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float bayer4(vec2 fc) {
	ivec2 p = ivec2(mod(fc, 4.0));
	int i = p.x + p.y * 4;
	float m[16] = float[16](0., 8., 2., 10., 12., 4., 14., 6., 3., 11., 1., 9., 15., 7., 13., 5.);
	return (m[i] + 0.5) / 16.0;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	local_pos = VERTEX;
	local_normal = NORMAL;
	size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
}

void fragment() {
	// --- wycięcie między kamerą a graczem (dithering zamiast przezroczystości) ---
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	vec3 seg = player_position - cam;
	float t = dot(world_pos - cam, seg) / dot(seg, seg);
	if (t > 0.0 && t < 0.97) {
		float d = length(world_pos - (cam + seg * t));
		float fade = 1.0 - smoothstep(cutaway_radius * 0.5, cutaway_radius, d);
		if (fade > bayer4(FRAGCOORD.xy)) {
			discard;
		}
	}

	vec3 n = local_normal;
	float wall_var = 0.75 + 0.5 * hash12(vec2(seed, 3.7));
	vec3 wall = wall_tint * wall_var;

	if (abs(n.y) > 0.5) {
		// dach: papa z kałużami i jaśniejszym obrzeżem (attyka)
		vec2 rp = (local_pos.xz + 0.5) * size.xz;
		float edge = min(min(rp.x, size.x - rp.x), min(rp.y, size.z - rp.y));
		float rim = 1.0 - smoothstep(0.35, 0.45, edge);
		float tar = hash12(floor(world_pos.xz * 1.5) + seed);
		ALBEDO = mix(vec3(0.07, 0.07, 0.075) * (0.8 + 0.4 * tar), wall * 1.4, rim);
		ROUGHNESS = mix(0.25 + 0.4 * tar, 0.6, rim);
	} else {
		bool side_x = abs(n.x) > 0.5;
		float face_id = side_x ? (n.x > 0.0 ? 1.0 : 2.0) : (n.z > 0.0 ? 3.0 : 4.0);
		float width = side_x ? size.z : size.x;
		float u = (side_x ? local_pos.z : local_pos.x) + 0.5;
		u *= width;
		float v = (local_pos.y + 0.5) * size.y + base_height;

		// zacieki deszczu na ścianie
		float streak = hash12(vec2(floor(u * 4.0), seed));
		wall *= 0.85 + 0.25 * streak;
		vec3 albedo = wall;
		float rough = 0.42 + 0.2 * streak;
		float metal = 0.0;
		vec3 emission = vec3(0.0);

		if (v < 3.6) {
			// parter: witryny sklepów co ~4.2 m
			float seg_w = 4.2;
			float n_seg = max(floor(width / seg_w), 1.0);
			float off = (width - n_seg * seg_w) * 0.5;
			float cu = (u - off) / seg_w;
			float ci = floor(cu);
			float fu = fract(cu);
			if (ci >= 0.0 && ci < n_seg && fu > 0.08 && fu < 0.92 && v > 0.45 && v < 3.0) {
				float h = hash12(vec2(ci + face_id * 31.0, seed * 5.1));
				albedo = vec3(0.02);
				rough = 0.05;
				metal = 0.2;
				if (h < 0.55) {
					float hc = hash12(vec2(ci, seed + face_id));
					vec3 c = hc < 0.5 ? vec3(1.0, 0.78, 0.5) : (hc < 0.8 ? vec3(0.85, 0.95, 1.0) : vec3(0.6, 1.0, 0.85));
					float shelf = 0.75 + 0.25 * step(0.5, fract(v * 1.6));
					float bright = 0.25 + 0.3 * hash12(vec2(ci * 7.0, seed + 3.0));
					float wx = (fu - 0.08) / 0.84;
					float frame = step(0.02, abs(fract(wx * 2.0) - 0.5) - 0.47);
					emission = c * window_glow * bright * shelf * (1.0 - frame);
				}
			}
			if (v > 3.0) {
				albedo = wall * 0.5; // pas nad witrynami
			}
		} else if (v < size.y + base_height - 1.2) {
			// okna na piętrach
			float n_cols = max(floor(width / window_spacing.x), 1.0);
			float off = (width - n_cols * window_spacing.x) * 0.5;
			float cu = (u - off) / window_spacing.x;
			float ci = floor(cu);
			float fu = fract(cu);
			float cv = (v - 3.6) / window_spacing.y;
			float row = floor(cv);
			float fv = fract(cv);
			bool in_window = ci >= 0.0 && ci < n_cols && fu > 0.22 && fu < 0.78 && fv > 0.25 && fv < 0.8;
			bool frame = abs(fu - 0.5) < 0.012 || abs(fv - 0.62) < 0.012;
			if (in_window && frame) {
				albedo = wall * 0.6;
			} else if (in_window) {
				float h = hash12(vec2(ci + face_id * 97.0 + seed * 13.0, row + seed * 7.0));
				albedo = vec3(0.015, 0.018, 0.025);
				rough = 0.06;
				metal = 0.4;
				if (h < lit_ratio) {
					float hc = hash12(vec2(row * 3.1 + seed, ci + face_id));
					vec3 c;
					if (hc < 0.55) {
						c = vec3(1.0, 0.72, 0.4);          // ciepłe żarówki
					} else if (hc < 0.85) {
						c = vec3(0.8, 0.88, 1.0);          // świetlówki
					} else {
						float flick = 0.6 + 0.4 * sin(game_time * (5.0 + hc * 9.0) + h * 40.0) * sin(game_time * 1.7 + hc * 10.0);
						c = vec3(0.35, 0.55, 1.0) * flick; // telewizor
					}
					float curtain = 0.35 + 0.65 * hash12(vec2(h * 91.0, seed));
					// lokalne współrzędne w obrębie szyby 0..1
					float wx = (fu - 0.22) / 0.56;
					float wy = (fv - 0.25) / 0.55;
					float glow = mix(0.45, 1.0, wy) * (1.0 - 0.5 * pow(abs(wx - 0.5) * 2.0, 3.0));
					// zasłona po jednej stronie w części okien
					if (hash12(vec2(h, row)) < 0.4 && wx < 0.35) {
						glow *= 0.35;
					}
					emission = c * window_glow * curtain * glow;
				}
			}
		}
		ALBEDO = albedo;
		ROUGHNESS = rough;
		METALLIC = metal;
		EMISSION = emission;
	}
}
