class_name BattlePresets
extends RefCounted
## Ready-made sandbox scenarios, siege battlefields for the campaign, and a
## random terrain generator.

const NAMES := ["Raider defence", "Bloom purge", "Vashari strike", "Air raid", "Empty field"]


static func build(preset: String, rng_seed: int = 0) -> Battle:
	var b := Battle.create(22, 14)
	if rng_seed != 0:
		b.rng.seed = rng_seed
	else:
		b.rng.randomize()
	match preset:
		"Raider defence":
			scatter_terrain(b, 0.10, 0.06)
			_rect(b, Rect2i(3, 4, 1, 6), "wall")
			_rect(b, Rect2i(2, 3, 3, 1), "ruins")
			_rect(b, Rect2i(2, 10, 3, 1), "ruins")
			_place(b, ["levy_artillery"], Rect2i(0, 6, 2, 2))
			_place(b, ["line", "heavy", "line+strainkeeper"], Rect2i(1, 3, 2, 8))
			_place(b, ["levy_tank", "levy_trooper", "levy_trooper", "levy_trooper"], Rect2i(4, 2, 3, 10))
			_place(b, ["levy_gunship"], Rect2i(1, 0, 6, 14))
			_place(b, ["raider", "raider", "raider", "raider", "raider", "raider", "raider", "raider", "raider", "raider_gunner", "raider_gunner", "raider_gunner", "raider_gunner"], Rect2i(16, 1, 5, 12))
		"Bloom purge":
			scatter_terrain(b, 0.08, 0.04)
			_rect(b, Rect2i(14, 3, 6, 8), "spores")
			_place(b, ["captain", "line", "line", "line+strainkeeper", "line", "assault", "heavy", "scout"], Rect2i(1, 2, 3, 10))
			_place(b, ["stormcraft"], Rect2i(4, 2, 3, 10))
			_place(b, ["spore_node", "spore_node"], Rect2i(17, 5, 2, 4))
			_place(b, ["bloomborn", "bloomborn", "bloomborn", "bloomborn", "bloomborn", "bloom_brute", "bloom_brute", "bloom_spitter", "bloom_spitter"], Rect2i(12, 1, 8, 12))
			_place(b, ["bloom_cannon"], Rect2i(18, 1, 3, 12))
			_place(b, ["bloom_drifter", "bloom_drifter"], Rect2i(11, 1, 6, 12))
		"Vashari strike":
			scatter_terrain(b, 0.06, 0.12)
			_rect(b, Rect2i(10, 0, 2, 4), "water")
			_rect(b, Rect2i(10, 10, 2, 4), "water")
			_place(b, ["captain", "line", "line", "line+strainkeeper", "line", "heavy", "heavy", "scout"], Rect2i(1, 2, 3, 10))
			_place(b, ["vashari_blade", "vashari_blade", "vashari_lancer", "vashari_lancer", "vashari_lancer", "vashari_skimmer", "vashari_skimmer"], Rect2i(18, 2, 3, 10))
		"Air raid":
			scatter_terrain(b, 0.08, 0.10)
			_place(b, ["levy_flak", "stormcraft"], Rect2i(1, 2, 5, 10))
			_place(b, ["levy_trooper", "levy_trooper", "line", "line", "assault"], Rect2i(1, 2, 5, 10))
			_place(b, ["vashari_skimmer", "vashari_skimmer", "vashari_skimmer", "vashari_skimmer", "vashari_skimmer", "vashari_lancer", "vashari_lancer", "vashari_blade", "vashari_blade"], Rect2i(17, 1, 4, 12))
		_:
			pass
	return b


# --- Sieges ------------------------------------------------------------------

const SIEGE_SIZE := Vector2i(24, 14)
## Where the player may deploy.
const SIEGE_DEPLOY_ZONE := Rect2i(0, 0, 4, 14)
const SIEGE_LEVY_ZONE := Rect2i(5, 1, 4, 12)
const SIEGE_ENEMY_ZONE := Rect2i(16, 1, 7, 12)
## Share of ruins on the field, by the world's culture.
const SIEGE_RUINS := {
	"hive": 0.16, "industrial": 0.14, "void": 0.12, "ocean": 0.06, "agri": 0.05, "frontier": 0.06,
}


## The enemy force a threat of this kind and size (0 to 100) puts in the field.
static func siege_enemies(kind: String, threat: float) -> Array[String]:
	var out: Array[String] = []
	match kind:
		World.THREAT_RAIDERS:
			for i in 2 + roundi(threat / 7.0):
				out.append("raider_gunner" if i % 3 == 2 else "raider")
		World.THREAT_BLOOM:
			for i in 1 + floori(threat / 40.0):
				out.append("spore_node")
			for i in floori(threat / 40.0):
				out.append("bloom_cannon")
			for i in roundi(threat / 50.0):
				out.append("bloom_drifter")
			# Every third squad shoots; shock troops come with a grown infestation.
			for i in 2 + roundi(threat / 8.0):
				if i % 3 == 2:
					out.append("bloom_spitter")
				elif i % 5 == 4:
					out.append("bloom_brute")
				else:
					out.append("bloomborn")
		World.THREAT_VASHARI:
			for i in 2 + roundi(threat / 9.0):
				if i % 4 == 3:
					out.append("vashari_skimmer")
				else:
					out.append("vashari_lancer" if i % 2 == 1 else "vashari_blade")
	return out


## A besieged world's battlefield: the enemy on the right, the Levy garrison
## dug in left of the middle, and an empty landing zone on the left edge.
static func build_siege(kind: String, threat: float, levy: Array[String], culture: String, rng_seed: int) -> Battle:
	var b := Battle.create(SIEGE_SIZE.x, SIEGE_SIZE.y)
	b.rng.seed = rng_seed
	scatter_terrain(b, 0.10, SIEGE_RUINS.get(culture, 0.08))
	if kind == World.THREAT_BLOOM:
		_rect(b, Rect2i(17, 3, 5, 8), "spores")
	# Vehicles first: they need the most room.
	var ordered := levy.duplicate()
	ordered.sort_custom(func(a, c): return int(b.data.units[a].get("size", 1)) > int(b.data.units[c].get("size", 1)))
	_place(b, ordered, SIEGE_LEVY_ZONE)
	_place(b, siege_enemies(kind, threat), SIEGE_ENEMY_ZONE)
	return b


## Sprinkles clumps of rough ground and ruins over open ground.
static func scatter_terrain(b: Battle, rough_share: float, ruins_share: float) -> void:
	var cells := b.width * b.height
	for i in roundi(cells * rough_share / 3.0):
		_clump(b, "rough", 3)
	for i in roundi(cells * ruins_share / 3.0):
		_clump(b, "ruins", 3)


static func random_map(b: Battle) -> void:
	b.terrain.fill("open")
	scatter_terrain(b, 0.12, 0.08)
	if b.rng.randf() < 0.6:
		var x := b.rng.randi_range(4, b.width - 6)
		var y := b.rng.randi_range(1, b.height - 6)
		_rect(b, Rect2i(x, y, b.rng.randi_range(2, 4), b.rng.randi_range(2, 4)), "water")
	for i in b.rng.randi_range(1, 3):
		var x := b.rng.randi_range(3, b.width - 4)
		var y := b.rng.randi_range(0, b.height - 5)
		if b.rng.randf() < 0.5:
			_rect(b, Rect2i(x, y, 1, b.rng.randi_range(3, 5)), "wall")
		else:
			_rect(b, Rect2i(x, y, b.rng.randi_range(3, 5), 1), "wall")
	# Drop anyone now standing in a wall or water.
	for u in b.units.duplicate():
		if not b.fits(u, u.cell):
			b.units.erase(u)
	b.changed.emit()


static func _clump(b: Battle, id: String, size: int) -> void:
	var c := Vector2i(b.rng.randi_range(0, b.width - 1), b.rng.randi_range(0, b.height - 1))
	for i in size:
		if b.in_bounds(c):
			b.terrain[c.y * b.width + c.x] = id
		c += Battle.DIRS[b.rng.randi_range(0, 3)]


static func _rect(b: Battle, r: Rect2i, id: String) -> void:
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			if b.in_bounds(Vector2i(x, y)):
				b.terrain[y * b.width + x] = id


## Places units on random free, passable cells inside the area. "line+warden"
## is a line squad with a Warden attached.
static func _place(b: Battle, types: Array, area: Rect2i) -> void:
	var free: Array[Vector2i] = []
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var c := Vector2i(x, y)
			if not b.in_bounds(c):
				continue
			if not b.is_passable(c):
				b.terrain[y * b.width + x] = "open"
			free.append(c)
	for t in types:
		# Shuffle with the battle's own generator so seeded layouts repeat.
		for i in range(free.size() - 1, 0, -1):
			var j := b.rng.randi_range(0, i)
			var tmp := free[i]
			free[i] = free[j]
			free[j] = tmp
		for i in free.size():
			if b.add_unit(t.get_slice("+", 0), free[i], t.get_slice("+", 1) if "+" in t else "") != null:
				free.remove_at(i)
				break
