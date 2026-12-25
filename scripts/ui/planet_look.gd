class_name PlanetLook
extends RefCounted
## Picks shader settings for a world from its culture and its id, so every
## world looks different but always the same between sessions.

const SHADER := preload("res://shaders/planet.gdshader")


static func make_material(world: World) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER
	var world_seed := _seed_of(world)
	m.set_shader_parameter("seed", world_seed)
	m.set_shader_parameter("spin", 0.02 + fmod(world_seed, 0.03))
	var p := _palette(world.culture, world_seed)
	for key in p:
		m.set_shader_parameter(key, p[key])
	return m


## The world's land colours, muted so figures stand out on them: ground for
## battles there, main colour first.
static func ground_colours(world: World) -> Array[Color]:
	var p := _palette(world.culture, _seed_of(world))
	var out: Array[Color] = []
	for key in ["col_low", "col_high"]:
		var c: Color = p.get(key, Color(0.4, 0.4, 0.36))
		c.s *= 0.75
		c.v = 0.27 + c.v * 0.2
		out.append(c)
	return out


## How much of its surface the Bloom has covered, 0 to 1.
static func bloom_cover(world: World) -> float:
	if world.in_bloom:
		return 0.95
	return world.threat / 100.0 * 0.6 if world.threat_kind == World.THREAT_BLOOM else 0.0


static func _seed_of(world: World) -> float:
	return float(abs(world.id.hash()) % 1000) / 37.0


## Bigger worlds for bigger populations, within reason.
static func size_factor(world: World) -> float:
	return clampf(0.75 + log(maxf(world.population, 10)) / log(10.0) * 0.12, 0.8, 1.25)


static func _palette(culture: String, world_seed: float) -> Dictionary:
	match culture:
		"hive":
			return {
				"col_deep": Color(0.12, 0.1, 0.09), "col_shallow": Color(0.2, 0.17, 0.14),
				"col_low": Color(0.38, 0.35, 0.32), "col_high": Color(0.58, 0.55, 0.5),
				"col_atmo": Color(0.85, 0.7, 0.45), "col_cloud": Color(0.75, 0.68, 0.5),
				"water_level": 0.32, "cloud_amount": 0.35, "ice": 0.0, "lights": 1.0,
				"terrain_scale": 4.0,
			}
		"agri":
			return {
				"col_deep": Color(0.06, 0.16, 0.36), "col_shallow": Color(0.12, 0.35, 0.5),
				"col_low": Color(0.3, 0.5, 0.18), "col_high": Color(0.62, 0.58, 0.3),
				"col_atmo": Color(0.5, 0.7, 1.0), "col_cloud": Color(1, 1, 1),
				"water_level": 0.42, "cloud_amount": 0.45, "ice": 0.12, "lights": 0.25,
				"terrain_scale": 2.4,
			}
		"industrial":
			return {
				"col_deep": Color(0.15, 0.08, 0.06), "col_shallow": Color(0.3, 0.15, 0.08),
				"col_low": Color(0.5, 0.28, 0.15), "col_high": Color(0.72, 0.5, 0.3),
				"col_atmo": Color(0.95, 0.55, 0.3), "col_cloud": Color(0.55, 0.45, 0.4),
				"water_level": 0.25, "cloud_amount": 0.3, "ice": 0.0, "lights": 0.8,
				"terrain_scale": 3.2,
			}
		"void":
			return {
				"col_deep": Color(0.2, 0.2, 0.22), "col_shallow": Color(0.28, 0.27, 0.28),
				"col_low": Color(0.4, 0.38, 0.37), "col_high": Color(0.6, 0.58, 0.55),
				"col_atmo": Color(0.6, 0.7, 0.8), "col_cloud": Color(1, 1, 1),
				"water_level": 0.0, "cloud_amount": 0.0, "ice": 0.0, "lights": 0.6,
				"terrain_scale": 5.0, "ringed": true, "radius": 0.42,
				"col_ring": Color(0.7, 0.68, 0.62),
			}
		"ocean":
			return {
				"col_deep": Color(0.03, 0.12, 0.32), "col_shallow": Color(0.08, 0.42, 0.55),
				"col_low": Color(0.75, 0.7, 0.5), "col_high": Color(0.35, 0.55, 0.3),
				"col_atmo": Color(0.45, 0.75, 1.0), "col_cloud": Color(1, 1, 1),
				"water_level": 0.62, "cloud_amount": 0.55, "ice": 0.08, "lights": 0.1,
				"terrain_scale": 2.0,
			}
		"frontier":
			# Some frontier worlds are cold, some are deserts.
			if fmod(world_seed, 2.0) < 1.0:
				return {
					"col_deep": Color(0.25, 0.35, 0.45), "col_shallow": Color(0.45, 0.6, 0.7),
					"col_low": Color(0.65, 0.7, 0.72), "col_high": Color(0.9, 0.92, 0.95),
					"col_atmo": Color(0.7, 0.85, 1.0), "col_cloud": Color(1, 1, 1),
					"water_level": 0.38, "cloud_amount": 0.3, "ice": 0.45, "lights": 0.0,
					"terrain_scale": 2.8,
				}
			return {
				"col_deep": Color(0.45, 0.3, 0.18), "col_shallow": Color(0.55, 0.38, 0.22),
				"col_low": Color(0.78, 0.6, 0.38), "col_high": Color(0.9, 0.78, 0.55),
				"col_atmo": Color(1.0, 0.8, 0.55), "col_cloud": Color(1, 0.95, 0.85),
				"water_level": 0.2, "cloud_amount": 0.15, "ice": 0.05, "lights": 0.0,
				"terrain_scale": 2.6,
			}
	return {}
