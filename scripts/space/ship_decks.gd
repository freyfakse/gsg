class_name ShipDecks
extends RefCounted
## Lays out the inside of a ship for a boarding. Each kind of interior is cut
## out of a solid hull: the first columns stay open, where the boarders break
## in at the stern, and the bow is at the right. Details differ from ship to
## ship, by the battle's own dice.

## Open columns at the stern, outside the hull. See add_room().
const OUTSIDE := 3
## Rows of each kind of interior.
const HEIGHTS := {
	"gangway": 7, "nave": 11, "gundecks": 11, "spinal": 13, "ring": 13, "hold": 9, "blade": 9, "hive": 11,
}


static func size_of(kind: String, length: float) -> Vector2i:
	var rows: int = HEIGHTS[kind]
	if kind == "ring" and length < 1.3:
		rows = 9
	return Vector2i(clampi(roundi(7.0 + length * 8.5), 14, 30), rows)


## Fills the battle's map with an interior.
static func lay(b: Battle, kind: String) -> void:
	for y in b.height:
		for x in b.width:
			_put(b, x, y, "open" if x < OUTSIDE else "wall")
	match kind:
		"gangway":
			_gangway(b)
		"nave":
			_nave(b)
		"gundecks":
			_gundecks(b)
		"spinal":
			_spinal(b)
		"ring":
			_ring(b)
		"hold":
			_hold(b)
		"blade":
			_blade(b)
		"hive":
			_hive(b)
	if b.rng.randf() < 0.5:
		_flip(b)
	_seal_pockets(b)


## Adds open columns behind the stern. Call before any unit is aboard.
static func add_room(b: Battle, columns: int) -> void:
	var decks := b.terrain.duplicate()
	var old_width := b.width
	b.width += columns
	b.terrain.resize(b.width * b.height)
	for y in b.height:
		for x in b.width:
			_put(b, x, y, "open" if x < columns else decks[y * old_width + x - columns])


# --- Interiors ---------------------------------------------------------------

## A small ship: one passage from end to end, with cabins off it.
static func _gangway(b: Battle) -> void:
	var last := b.width - 2
	_carve(b, Rect2i(OUTSIDE, 2, last - OUTSIDE + 1, 3))
	var x := OUTSIDE + 1
	while x < last - 2:
		var wide := b.rng.randi_range(2, 3)
		var row := 1 if b.rng.randf() < 0.5 else b.height - 2
		_carve(b, Rect2i(x, row, wide, 1))
		if b.rng.randf() < 0.6:
			_put(b, x + b.rng.randi_range(0, wide - 1), row, "machinery")
		# A half-closed bulkhead between the cabins.
		if x + wide < last - 1:
			var gap := b.rng.randi_range(2, 4)
			for y in range(2, 5):
				if y != gap and (y == 3 or b.rng.randf() < 0.5):
					_put(b, x + wide, y, "wall")
		x += wide + 2


## The Order's: a pillared hall down the middle, cells on both sides, and the
## bridge at its end.
static func _nave(b: Battle) -> void:
	var mid := b.height / 2
	var bridge := b.width - 5
	_carve(b, Rect2i(OUTSIDE, mid - 1, bridge - OUTSIDE, 3))
	_carve(b, Rect2i(bridge, 2, 4, b.height - 4))
	for y in [mid - 3, mid + 3]:
		_put(b, bridge + 2, y, "machinery")
	for x in range(OUTSIDE + 2, bridge - 1, 3):
		_put(b, x, mid, "wall")
	for above in [true, false]:
		var x := OUTSIDE + 1
		while x < bridge - 3:
			var wide := mini(b.rng.randi_range(3, 5), bridge - 1 - x)
			_carve(b, Rect2i(x, 1 if above else mid + 3, wide, 2))
			_put(b, x + b.rng.randi_range(0, wide - 1), mid - 2 if above else mid + 2, "open")
			_put(b, x + b.rng.randi_range(0, wide - 1), 1 if above else b.height - 2, "machinery")
			# Some cells open onto the next one.
			if x + wide < bridge - 3 and b.rng.randf() < 0.4:
				_put(b, x + wide, 2 if above else mid + 3, "open")
			x += wide + 1


## The Navy's: a long gun deck down each flank, with the guns along the hull,
## and rooms and crossings between them.
static func _gundecks(b: Battle) -> void:
	var last := b.width - 2
	for y in [1, b.height - 3]:
		_carve(b, Rect2i(OUTSIDE, y, last - 3 - OUTSIDE, 2))
	for y in [1, b.height - 2]:
		for x in range(OUTSIDE + 2 + b.rng.randi_range(0, 1), last - 4, 3):
			_put(b, x, y, "machinery")
	var x := OUTSIDE + 1
	while x < last - 4:
		if b.rng.randf() < 0.3 and x > OUTSIDE + 1:
			_carve(b, Rect2i(x, 3, 1, b.height - 6))
			x += 2
			continue
		var wide := mini(b.rng.randi_range(3, 5), last - 4 - x)
		_carve(b, Rect2i(x, 4, wide, b.height - 8))
		var both := b.rng.randf() < 0.6
		var up := b.rng.randf() < 0.5
		if both or up:
			_put(b, x + b.rng.randi_range(0, wide - 1), 3, "open")
		if both or not up:
			_put(b, x + b.rng.randi_range(0, wide - 1), b.height - 4, "open")
		if b.rng.randf() < 0.6:
			_put(b, x + b.rng.randi_range(0, wide - 1), b.height / 2, "machinery")
		x += wide + 1
	_carve(b, Rect2i(last - 4, 2, 4, b.height - 4))
	_put(b, last - 2, b.height / 2, "machinery")


## A dreadnought's: the barrel of its great cannon splits the ship in two, with
## few ways across.
static func _spinal(b: Battle) -> void:
	var mid := b.height / 2
	var last := b.width - 2
	_carve(b, Rect2i(OUTSIDE, 1, 4, b.height - 2))
	_carve(b, Rect2i(OUTSIDE + 4, 1, last - 5 - OUTSIDE, mid - 2))
	_carve(b, Rect2i(OUTSIDE + 4, mid + 2, last - 5 - OUTSIDE, mid - 2))
	# Its breech, in the way of whoever comes in.
	for y in range(mid - 1, mid + 2):
		_put(b, OUTSIDE + 3, y, "machinery")
	for y in [1, mid + 2]:
		for x in range(OUTSIDE + 4 + b.rng.randi_range(1, 3), last - 2, 5):
			var door := b.rng.randi_range(0, mid - 3)
			for i in mid - 2:
				if i != door:
					_put(b, x, y + i, "wall")
			_put(b, x + 2, y + b.rng.randi_range(0, mid - 3), "machinery")
	for i in 2:
		var x := OUTSIDE + 7 + i * ((last - OUTSIDE - 6) / 2) + b.rng.randi_range(0, 3)
		_carve(b, Rect2i(x, mid - 2, 1, 5))


## The Gatewrights': a round gallery about the heart of the ship.
static func _ring(b: Battle) -> void:
	var mid := b.height / 2
	var radius := mid - 0.6
	var heart := maxf(0.5, radius - 3.1)
	var centre := Vector2(OUTSIDE + 2 + mid, mid)
	for y in b.height:
		for x in range(OUTSIDE, b.width):
			var away := centre.distance_to(Vector2(x, y))
			if away <= radius and away > radius - 2.0:
				_put(b, x, y, "open")
			elif away <= heart:
				_put(b, x, y, "open")
	_put(b, int(centre.x), mid, "machinery")
	# Ways into the heart.
	var ways := [Vector2i.UP, Vector2i.DOWN, Vector2i.RIGHT, Vector2i.LEFT]
	ways.remove_at(b.rng.randi_range(0, 3))
	for d: Vector2i in ways:
		for i in range(1, mid):
			if b.terrain_at(Vector2i(centre) + d * i) == "wall":
				_put(b, int(centre.x) + d.x * i, mid + d.y * i, "open")
	_carve(b, Rect2i(OUTSIDE, mid - 1, 3, 3))
	# And on to the bow.
	_carve(b, Rect2i(int(centre.x) + mid - 2, mid - 1, b.width - int(centre.x) - mid, 3))
	for i in 3:
		var at := Vector2(centre) + Vector2.from_angle(b.rng.randf() * TAU) * (radius - 1.0)
		if b.terrain_at(Vector2i(at.round())) == "open" and at.x > OUTSIDE + 2:
			_put(b, roundi(at.x), roundi(at.y), "machinery")


## A raider hulk's: great holds full of loot, with holes torn between them.
static func _hold(b: Battle) -> void:
	var last := b.width - 2
	var x := OUTSIDE
	while x < last - 1:
		var wide := b.rng.randi_range(5, 7)
		if last - x - wide < 4:
			wide = last - x + 1
		var top := b.rng.randi_range(1, 2)
		var bottom := b.height - 1 - b.rng.randi_range(1, 2)
		_carve(b, Rect2i(x, top, wide, bottom - top + 1))
		for i in wide / 2 + 1:
			# Stacks of crates.
			var at := Vector2i(x + b.rng.randi_range(1, wide - 1), b.rng.randi_range(top, bottom))
			_put(b, at.x, at.y, "machinery")
			if at.y < bottom and b.rng.randf() < 0.5:
				_put(b, at.x, at.y + 1, "machinery")
		for i in 3:
			_put(b, x + b.rng.randi_range(0, wide - 1), b.rng.randi_range(top, bottom), "rough")
		if x + wide <= last:
			var hole := b.rng.randi_range(2, b.height - 5)
			_carve(b, Rect2i(x + wide, hole, 1, 3))
			_put(b, x + wide, hole + b.rng.randi_range(0, 2), "rough")
		x += wide + 1


## A Vashari ship's: one flowing space without a door in it, narrowing to a
## point, with curved screens to slip around.
static func _blade(b: Battle) -> void:
	var mid := (b.height - 1) / 2.0
	var inside := float(b.width - 1 - OUTSIDE)
	for x in range(OUTSIDE, b.width - 1):
		var along := (x - OUTSIDE) / inside
		var half := 1.0 + (mid - 1.6) * sin(clampf(0.35 + along * 0.65, 0.0, 1.0) * PI)
		for y in range(1, b.height - 1):
			if absf(y - mid) <= half:
				_put(b, x, y, "open")
	var phase := b.rng.randf() * TAU
	var bend := b.rng.randf_range(0.55, 0.95)
	var gap := b.rng.randi_range(0, 4)
	for x in range(OUTSIDE + 2, b.width - 4):
		if (x + gap) % 5 == 0:
			continue
		var y := roundi(mid + sin(x * bend + phase) * (mid - 2.4))
		if b.terrain_at(Vector2i(x, y)) == "open":
			_put(b, x, y, "wall")


## A Bloom ship's: chambers grown into one another, thick with spores.
static func _hive(b: Battle) -> void:
	var at := Vector2(OUTSIDE, b.height / 2)
	while at.x < b.width - 3:
		_hollow(b, at, b.rng.randf_range(1.5, 2.6))
		if b.rng.randf() < 0.55:
			_hollow(b, at + Vector2(b.rng.randf_range(-1, 1), 3.2 if at.y < b.height / 2.0 else -3.2), b.rng.randf_range(1.3, 2.0))
		at += Vector2(2, b.rng.randi_range(-2, 2))
		at.y = clampf(at.y, 3, b.height - 4)
	for y in range(1, b.height - 1):
		for x in range(OUTSIDE + 2, b.width - 1):
			if b.terrain_at(Vector2i(x, y)) == "open" and b.rng.randf() < 0.3:
				_put(b, x, y, "spores")


static func _hollow(b: Battle, at: Vector2, radius: float) -> void:
	for y in range(1, b.height - 1):
		for x in range(OUTSIDE, b.width - 1):
			if at.distance_to(Vector2(x, y)) <= radius:
				_put(b, x, y, "open")


# --- Tools -------------------------------------------------------------------

static func _put(b: Battle, x: int, y: int, id: String) -> void:
	if b.in_bounds(Vector2i(x, y)):
		b.terrain[y * b.width + x] = id


static func _carve(b: Battle, r: Rect2i) -> void:
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			if x < b.width - 1 and y > 0 and y < b.height - 1:
				_put(b, x, y, "open")


static func _flip(b: Battle) -> void:
	var rows := b.terrain.duplicate()
	for y in b.height:
		for x in b.width:
			b.terrain[y * b.width + x] = rows[(b.height - 1 - y) * b.width + x]


## Walls up whatever can't be reached from the stern.
static func _seal_pockets(b: Battle) -> void:
	var reached := b.path_distances([Vector2i.ZERO] as Array[Vector2i])
	for y in b.height:
		for x in b.width:
			if b.is_passable(Vector2i(x, y)) and not reached.has(Vector2i(x, y)):
				_put(b, x, y, "wall")
