shader_type canvas_item;
// The ground of a battlefield, from noise: one map texel per grid cell holds
// the terrain's index (see GROUND_KINDS in battle_view.gd). Edges between
// terrains are ragged but stay close to the grid, so cells remain readable.

uniform sampler2D cells : filter_nearest, repeat_disable;
uniform vec2 grid = vec2(22.0, 14.0);
uniform vec4 col_ground : source_color = vec4(0.23, 0.29, 0.19, 1.0);
uniform vec4 col_patch : source_color = vec4(0.33, 0.31, 0.21, 1.0);

const float ROUGH = 1.0;
const float PAVED = 2.0;
const float WATER = 3.0;
const float SPORES = 4.0;

float hash(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1130));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x * 7.13 + p.y * 3.7);
}

float noise(vec2 x) {
	vec2 i = floor(x);
	vec2 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x),
		mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * noise(p);
		p = p * 2.07 + vec2(5.3, 1.9);
		a *= 0.5;
	}
	return v;
}

float is_kind(vec2 cell, float kind) {
	vec2 c = clamp(cell, vec2(0.0), grid - 1.0);
	return 1.0 - step(0.5, abs(texture(cells, (c + 0.5) / grid).r * 255.0 - kind));
}

// How far inside this kind of terrain a point is: 0.5 on the edge.
float amount(vec2 p, float kind) {
	vec2 q = p - 0.5;
	vec2 i = floor(q);
	vec2 f = smoothstep(0.25, 0.75, fract(q));
	return mix(mix(is_kind(i, kind), is_kind(i + vec2(1, 0), kind), f.x),
		mix(is_kind(i + vec2(0, 1), kind), is_kind(i + vec2(1, 1), kind), f.x), f.y);
}

void fragment() {
	vec2 p = UV * grid;
	float broad = fbm(p * 0.35 + 7.0);
	float fine = fbm(p * 3.0);
	float grain = noise(p * 22.0);
	float ragged = (fbm(p * 2.6 + 40.0) - 0.47) * 0.7;

	vec3 col = mix(col_ground.rgb, col_patch.rgb, smoothstep(0.38, 0.62, broad + (fine - 0.5) * 0.35));
	col *= 0.78 + 0.32 * fine + 0.12 * grain;

	float rough = smoothstep(0.42, 0.58, amount(p, ROUGH) + ragged);
	vec3 rubble = mix(vec3(0.27, 0.23, 0.16), vec3(0.42, 0.36, 0.26), fine);
	rubble *= 0.8 + 0.35 * noise(p * 9.0);
	col = mix(col, rubble, rough * 0.85);

	float paved = smoothstep(0.44, 0.56, amount(p, PAVED) + ragged * 0.6);
	vec2 slab = fract(p * 2.0 + vec2(0.0, 0.5 * mod(floor(p.x * 2.0), 2.0)));
	float joint = smoothstep(0.0, 0.07, min(min(slab.x, 1.0 - slab.x), min(slab.y, 1.0 - slab.y)));
	vec3 paving = vec3(0.34, 0.33, 0.32) * (0.65 + 0.6 * fine) * mix(0.68, 1.0, joint);
	col = mix(col, paving, paved * 0.9);

	float depth = amount(p, WATER) + ragged * 0.6;
	float wave = noise(p * vec2(3.0, 7.0) + vec2(TIME * 0.35, sin(TIME * 0.3 + p.x)));
	vec3 water = mix(vec3(0.16, 0.36, 0.42), vec3(0.05, 0.14, 0.26), smoothstep(0.5, 0.95, depth));
	water += vec3(0.25, 0.32, 0.35) * smoothstep(0.78, 0.92, wave) * 0.45;
	col = mix(col, vec3(0.45, 0.4, 0.29), smoothstep(0.3, 0.42, depth) * 0.7);
	col = mix(col, water, smoothstep(0.47, 0.52, depth));

	float growth = smoothstep(0.4, 0.6, amount(p, SPORES) + ragged);
	float vein = 1.0 - smoothstep(0.0, 0.09, abs(fbm(p * 1.7 + 90.0) - 0.48));
	vec3 mat = mix(vec3(0.16, 0.22, 0.09), vec3(0.34, 0.42, 0.13), fine);
	mat = mix(mat, vec3(0.42, 0.28, 0.4), vein * 0.55);
	vec2 bulb_cell = floor(p * 3.5);
	vec2 bulb = fract(p * 3.5) - 0.3 - 0.4 * vec2(hash(bulb_cell), hash(bulb_cell + 9.0));
	float pulse = 0.65 + 0.35 * sin(TIME * 1.4 + hash(bulb_cell + 3.0) * 6.28);
	float glow = step(0.45, hash(bulb_cell + 5.0)) * smoothstep(0.22, 0.03, length(bulb));
	mat += vec3(0.5, 0.65, 0.2) * glow * pulse;
	col = mix(col, mat, growth);

	// Darker towards the edge of the field.
	vec2 v = UV * (1.0 - UV);
	col *= mix(0.72, 1.0, smoothstep(0.0, 0.06, v.x * v.y));
	COLOR = vec4(col, 1.0);
}
