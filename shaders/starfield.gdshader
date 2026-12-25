shader_type canvas_item;
// Deep space behind the sector map: two faint nebulae and three layers of
// stars, the nearest of which twinkle. Kept dark so that text stays readable.

uniform vec3 col_space : source_color = vec3(0.035, 0.043, 0.07);
uniform vec3 col_cold : source_color = vec3(0.13, 0.25, 0.42);
uniform vec3 col_warm : source_color = vec3(0.40, 0.15, 0.22);
uniform float nebula = 0.62;

varying vec2 px;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	float sum = 0.0;
	float amp = 0.5;
	for (int i = 0; i < 5; i++) {
		sum += noise(p) * amp;
		p = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p * 2.03 + 17.0;
		amp *= 0.5;
	}
	return sum;
}

// One star at most in every `cell` pixels; `share` of the cells have one.
vec3 stars(vec2 p, float cell, float share, float radius, float twinkle) {
	vec2 id = floor(p / cell);
	float seed = hash(id + cell);
	if (seed > share) {
		return vec3(0.0);
	}
	vec2 at = (id + 0.2 + 0.6 * vec2(hash(id + 3.1), hash(id + 7.7))) * cell;
	float d = length(p - at);
	float power = 0.35 + 0.65 * hash(id + 11.3);
	float glow = smoothstep(radius, 0.0, d) + 0.18 * smoothstep(radius * 3.5, 0.0, d);
	glow *= 1.0 - twinkle * (0.5 + 0.5 * sin(TIME * (0.6 + 1.6 * hash(id + 5.5)) + seed * 400.0));
	vec3 tint = mix(vec3(0.7, 0.82, 1.0), vec3(1.0, 0.86, 0.68), hash(id + 19.0));
	return tint * glow * power;
}

void vertex() {
	px = VERTEX;
}

void fragment() {
	vec2 p = px / 520.0;
	vec2 warp = vec2(fbm(p + 3.0), fbm(p + 9.0));
	float cold = smoothstep(0.42, 0.95, fbm(p * 1.1 + warp * 1.3));
	float warm = smoothstep(0.50, 0.95, fbm(p * 1.3 + warp * 1.1 + 31.0));
	float dust = smoothstep(0.35, 0.75, fbm(p * 2.6 + warp + 60.0));
	vec3 c = col_space;
	c += (col_cold * cold + col_warm * warm) * nebula * (0.45 + 0.55 * dust);
	c += stars(px, 13.0, 0.22, 0.9, 0.0) * 0.45;
	c += stars(px, 37.0, 0.30, 1.3, 0.25) * 0.8;
	c += stars(px, 120.0, 0.35, 2.0, 0.45);
	COLOR = vec4(c, 1.0);
}
