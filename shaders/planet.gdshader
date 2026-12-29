shader_type canvas_item;
// Procedural planet for the sector map. Everything is generated from noise:
// terrain, water, ice caps, clouds, city lights, atmosphere, an optional ring,
// and the Bloom spreading across the surface.

uniform float seed = 1.0;
uniform vec4 col_deep : source_color = vec4(0.08, 0.18, 0.38, 1.0);
uniform vec4 col_shallow : source_color = vec4(0.15, 0.35, 0.55, 1.0);
uniform vec4 col_low : source_color = vec4(0.25, 0.45, 0.2, 1.0);
uniform vec4 col_high : source_color = vec4(0.55, 0.5, 0.35, 1.0);
uniform vec4 col_atmo : source_color = vec4(0.45, 0.65, 1.0, 1.0);
uniform vec4 col_cloud : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float water_level : hint_range(0.0, 1.0) = 0.45;
uniform float terrain_scale = 2.4;
uniform float cloud_amount : hint_range(0.0, 1.0) = 0.4;
uniform float ice : hint_range(0.0, 1.0) = 0.15;
uniform float lights : hint_range(0.0, 1.0) = 0.0;
uniform float bloom : hint_range(0.0, 1.0) = 0.0;
uniform float spin = 0.03;
// Below 1 where things have to stand out in front of it.
uniform float brightness : hint_range(0.0, 1.0) = 1.0;
uniform float radius : hint_range(0.2, 0.8) = 0.62;
uniform bool ringed = false;
uniform vec4 col_ring : source_color = vec4(0.75, 0.7, 0.6, 1.0);

float hash(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.1, 0.2, 0.3));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(hash(i + vec3(0, 0, 0)), hash(i + vec3(1, 0, 0)), f.x),
			mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x),
			mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float fbm(vec3 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) {
		v += a * noise(p);
		p = p * 2.03 + vec3(1.7, 9.2, 3.1);
		a *= 0.5;
	}
	return v;
}

vec3 rotate_y(vec3 v, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec3(c * v.x + s * v.z, v.y, -s * v.x + c * v.z);
}

// Ring in a tilted plane; returns colour with alpha. back = true for the half behind the planet.
vec4 ring(vec2 p, bool back) {
	if (!ringed) return vec4(0.0);
	vec2 q = vec2(p.x * 0.95 + p.y * 0.3, p.y * 0.95 - p.x * 0.3);
	if ((q.y < 0.0) != back) return vec4(0.0);
	float d = length(vec2(q.x, q.y / 0.28));
	float inner = radius * 1.3;
	float outer = radius * 1.6;
	if (d < inner || d > outer) return vec4(0.0);
	float bands = 0.55 + 0.45 * noise(vec3(d * 40.0, seed, 0.0));
	return vec4(col_ring.rgb * bands, 0.85);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	p.y = -p.y;
	float r = length(p);
	// One pixel, so the edge is as crisp on a big planet as on a small one.
	float edge = fwidth(r);
	vec4 out_col = vec4(0.0);

	vec4 back_ring = ring(p, true);
	out_col = back_ring;

	vec3 light = normalize(vec3(-0.55, 0.45, 0.7));

	if (r < radius) {
		vec3 n = vec3(p, sqrt(radius * radius - r * r)) / radius;
		float diffuse = clamp(dot(n, light), 0.0, 1.0);
		vec3 sp = rotate_y(n, TIME * spin + seed * 6.28);
		vec3 sp_seeded = sp * terrain_scale + vec3(seed * 13.1, seed * 7.7, seed * 3.3);

		float h = fbm(sp_seeded);
		vec3 col;
		if (h < water_level) {
			col = mix(col_deep.rgb, col_shallow.rgb, smoothstep(water_level - 0.15, water_level, h));
		} else {
			col = mix(col_low.rgb, col_high.rgb, smoothstep(water_level, water_level + 0.3, h));
		}

		// Ice caps.
		float cap = smoothstep(1.0 - ice, 1.0 - ice + 0.05, abs(sp.y) + 0.08 * noise(sp_seeded * 3.0));
		col = mix(col, vec3(0.92, 0.95, 1.0), cap * step(0.001, ice));

		// The Bloom: sickly green growth with pale fruiting spots.
		if (bloom > 0.0) {
			float g = fbm(sp * 3.0 + vec3(seed * 5.0));
			float cover = smoothstep(1.0 - bloom - 0.05, 1.0 - bloom + 0.05, g);
			vec3 growth = mix(vec3(0.3, 0.5, 0.12), vec3(0.6, 0.8, 0.25), noise(sp * 18.0));
			float spots = step(0.82, noise(sp * 40.0 + vec3(seed)));
			growth = mix(growth, vec3(0.9, 0.95, 0.6), spots);
			col = mix(col, growth, cover);
		}

		// Clouds drift a little faster than the surface.
		float cl = fbm(rotate_y(n, TIME * spin * 1.6 + seed * 3.0) * 3.5 + vec3(seed * 2.0));
		float clouds = smoothstep(1.0 - cloud_amount, 1.0 - cloud_amount + 0.2, cl) * step(0.001, cloud_amount);

		vec3 lit = col * (0.12 + 0.88 * diffuse);
		lit = mix(lit, col_cloud.rgb * (0.15 + 0.85 * diffuse), clouds * 0.85);

		// City lights on the night side.
		if (lights > 0.0 && h > water_level) {
			float city = step(0.7, noise(sp_seeded * 22.0)) * lights;
			lit += vec3(1.0, 0.78, 0.4) * city * smoothstep(0.12, 0.0, diffuse) * (1.0 - clouds) * 0.7;
		}

		// Atmosphere at the limb.
		float fres = pow(1.0 - n.z, 2.5);
		lit = mix(lit, col_atmo.rgb, fres * 0.55 * (0.3 + 0.7 * diffuse));
		out_col = vec4(lit, smoothstep(radius, radius - edge, r));
	} else if (r < radius + 0.12) {
		// Glow beyond the edge, brighter on the lit side.
		float t = 1.0 - (r - radius) / 0.12;
		float side = clamp(dot(normalize(vec3(p, 0.0)), light) + 0.4, 0.0, 1.0);
		vec4 glow = vec4(col_atmo.rgb, t * t * 0.5 * side);
		out_col = mix(out_col, glow, glow.a);
		out_col.a = max(out_col.a, glow.a);
	}

	vec4 front_ring = ring(p, false);
	out_col = mix(out_col, front_ring, front_ring.a);
	out_col.a = max(out_col.a, front_ring.a);
	out_col.rgb *= brightness;
	COLOR = out_col;
}
