// Ograniczona paleta z ditheringiem (Bayer 4x4) liczona na pikselach renderu w niskiej rozdzielczości.
// Każdy piksel tekstury dostaje najbliższy kolor z palety po dodaniu progu ditheringu,
// więc gradienty (mgła, poświata latarni) zamieniają się w regularny wzór kropek.
shader_type canvas_item;

uniform bool enabled = true;
// siła ditheringu w przestrzeni sRGB (0 = twarde progi)
uniform float dither_strength = 0.045;

const int PAL_SIZE = 37;
const vec3 PAL[37] = vec3[37](
	vec3(0.020, 0.024, 0.047),
	vec3(0.043, 0.055, 0.102),
	vec3(0.071, 0.094, 0.161),
	vec3(0.106, 0.133, 0.220),
	vec3(0.149, 0.188, 0.290),
	vec3(0.204, 0.251, 0.369),
	vec3(0.290, 0.345, 0.471),
	vec3(0.400, 0.467, 0.604),
	vec3(0.553, 0.612, 0.737),
	vec3(0.765, 0.804, 0.878),
	vec3(0.933, 0.949, 0.973),
	vec3(0.102, 0.071, 0.055),
	vec3(0.165, 0.086, 0.055),
	vec3(0.290, 0.149, 0.078),
	vec3(0.231, 0.165, 0.125),
	vec3(0.369, 0.227, 0.133),
	vec3(0.478, 0.243, 0.102),
	vec3(0.706, 0.376, 0.165),
	vec3(0.878, 0.541, 0.235),
	vec3(0.965, 0.722, 0.384),
	vec3(1.000, 0.878, 0.627),
	vec3(0.227, 0.059, 0.180),
	vec3(0.478, 0.086, 0.314),
	vec3(0.816, 0.165, 0.478),
	vec3(1.000, 0.435, 0.690),
	vec3(0.055, 0.180, 0.227),
	vec3(0.078, 0.376, 0.439),
	vec3(0.122, 0.690, 0.784),
	vec3(0.498, 0.910, 0.961),
	vec3(0.353, 0.055, 0.063),
	vec3(0.784, 0.141, 0.118),
	vec3(1.000, 0.416, 0.314),
	vec3(0.102, 0.290, 0.227),
	vec3(0.235, 0.784, 0.565),
	vec3(0.690, 1.000, 0.847),
	vec3(0.165, 0.102, 0.353),
	vec3(0.353, 0.290, 0.816)
);

float bayer4(vec2 p) {
	ivec2 q = ivec2(mod(p, 4.0));
	int i = q.x + q.y * 4;
	float m[16] = float[16](0., 8., 2., 10., 12., 4., 14., 6., 3., 11., 1., 9., 15., 7., 13., 5.);
	return (m[i] + 0.5) / 16.0;
}

void fragment() {
	vec2 tsize = vec2(textureSize(TEXTURE, 0));
	vec2 texel = floor(UV * tsize);
	vec3 c = texture(TEXTURE, (texel + 0.5) / tsize).rgb;
	if (enabled) {
		c += (bayer4(texel) - 0.5) * dither_strength;
		vec3 best = PAL[0];
		float best_d = 1e9;
		for (int i = 0; i < PAL_SIZE; i++) {
			vec3 d = c - PAL[i];
			// ważenie zbliżone do percepcji jasności (zielony najważniejszy)
			float dist = dot(d * d, vec3(0.3, 0.59, 0.11));
			if (dist < best_d) {
				best_d = dist;
				best = PAL[i];
			}
		}
		c = best;
	}
	COLOR = vec4(c, 1.0);
}
