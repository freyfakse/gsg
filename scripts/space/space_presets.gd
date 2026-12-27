class_name SpacePresets
extends RefCounted
## Ready-made battles for the fleet sandbox.

const NAMES: Array[String] = ["Raider ambush", "Vashari strike", "Bloom swarm", "Line of battle", "Gate defence", "Oathbreakers", "Empty space"]


static func build(preset: String) -> SpaceBattle:
	var b := SpaceBattle.create()
	var tubes: Array[String] = [Ship.TORPEDO_TUBES, Ship.TORPEDO_TUBES]
	var craft: Array[String] = [Ship.STORMCRAFT_BAY]
	match preset:
		"Raider ambush":
			scatter(b, 7)
			b.add_ship("cruiser", Vector2i(3, 7), 0, "Long Watch", tubes)
			b.add_ship("corvette", Vector2i(4, 4), 0, "Ashen Vow")
			b.add_ship("corvette", Vector2i(4, 10), 0, "Steadfast")
			for y in [3, 5, 8, 11, 13]:
				b.add_ship("raider_cutter", Vector2i(17, y))
			b.add_ship("raider_hulk", Vector2i(18, 8))
		"Vashari strike":
			scatter(b, 11)
			b.add_ship("cruiser", Vector2i(3, 6), 0, "Unbowed", craft)
			b.add_ship("cruiser", Vector2i(3, 10), 0, "Ember Tide", tubes)
			b.add_ship("corvette", Vector2i(5, 8), 0, "Grey Wake")
			b.add_ship("corvette", Vector2i(4, 3), 0, "Quiet Blade")
			b.add_ship("vashari_glaive", Vector2i(17, 8))
			for y in [2, 4, 6, 11, 13]:
				b.add_ship("vashari_dart", Vector2i(16, y))
		"Bloom swarm":
			scatter(b, 23)
			b.add_ship("cruiser", Vector2i(3, 8), 0, "Last Light", tubes)
			for y in [5, 11]:
				b.add_ship("levy_frigate", Vector2i(3, y))
			b.add_ship("levy_monitor", Vector2i(1, 7))
			for y in [3, 5, 11, 13]:
				b.add_ship("bloom_seed", Vector2i(15, y))
			for y in [6, 10]:
				b.add_ship("bloom_sporeship", Vector2i(18, y))
		"Line of battle":
			scatter(b, 5)
			var both: Array[String] = [Ship.TORPEDO_TUBES, Ship.TORPEDO_TUBES, Ship.STORMCRAFT_BAY]
			b.add_ship("capital", Vector2i(3, 8), 0, "Iron Answer", both)
			b.add_ship("cruiser", Vector2i(3, 5), 0, "Patience")
			for y in [3, 12]:
				b.add_ship("levy_frigate", Vector2i(4, y))
			for y in [4, 6, 10, 12]:
				b.add_ship("raider_hulk", Vector2i(17, y))
			for y in [2, 8, 14]:
				b.add_ship("raider_cutter", Vector2i(17, y))
		"Gate defence":
			scatter(b, 31)
			b.add_ship("gate_anchor", Vector2i(4, 8))
			for y in [5, 11]:
				b.add_ship("gate_cutter", Vector2i(5, y))
			b.add_ship("cruiser", Vector2i(2, 6), 0, "Far Herald", tubes)
			b.add_ship("corvette", Vector2i(3, 13), 0, "Patience")
			for y in [6, 10]:
				b.add_ship("vashari_glaive", Vector2i(17, y))
			for y in [3, 8, 13]:
				b.add_ship("vashari_dart", Vector2i(16, y))
		"Oathbreakers":
			# The whole of a strong order's fleet, against one Navy squadron.
			scatter(b, 13)
			b.add_ship("capital", Vector2i(2, 8), 0, "Iron Answer", [Ship.TORPEDO_TUBES, Ship.TORPEDO_TUBES, Ship.STORMCRAFT_BAY, Ship.STORMCRAFT_BAY] as Array[String])
			b.add_ship("cruiser", Vector2i(3, 5), 0, "Cold Mercy", tubes)
			b.add_ship("cruiser", Vector2i(3, 11), 0, "Old Promise", craft)
			for y in [3, 13]:
				b.add_ship("corvette", Vector2i(4, y), 0, "Lantern" if y == 3 else "Seventh Dawn")
			b.add_ship("navy_battleship", Vector2i(18, 8), 4, "", [] as Array[String], Battle.TEAM_ENEMY)
			b.add_ship("navy_cruiser", Vector2i(17, 5), 4, "", [] as Array[String], Battle.TEAM_ENEMY)
			for y in [3, 12]:
				b.add_ship("navy_destroyer", Vector2i(16, y), 4, "", [] as Array[String], Battle.TEAM_ENEMY)
	return b


## Lays random asteroid fields, nebulae and planetoids between the fleets.
static func scatter(b: SpaceBattle, map_seed: int) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = map_seed
	b.terrain.clear()
	for patch in 7:
		var id: String = ["asteroids", "nebula", "asteroids", "planetoid"][patch % 4]
		var at := Vector2i(r.randi_range(6, b.width - 7), r.randi_range(1, b.height - 2))
		for i in 1 if id == "planetoid" else r.randi_range(4, 8):
			if b.in_bounds(at) and b.ship_at(at) == null:
				b.terrain[at] = id
			at += SpaceShip.DIRECTIONS[r.randi_range(0, 7)]
	b.changed.emit()
