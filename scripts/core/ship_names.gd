class_name ShipNames
extends RefCounted
## Names for ships, from data/ship_names.json. Each type of ship has a list of
## its own, in its owners' style. In a list, {world} stands for any world of the
## sector and {vashari} for a made-up Vashari name.

const PATH := "res://data/ship_names.json"
const SECTOR_PATH := "res://data/sector.json"
const NUMERALS := ["II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X"]

static var _names: Dictionary = {}
## Placeholder -> what it can stand for.
static var _words: Dictionary = {}


## A name for a ship of this type (or "oathbreakers") that isn't taken, or "" if
## ships of the type go without. Once a list runs out, names are used again
## with a numeral.
static func pick(type: String, taken: Array, dice: RandomNumberGenerator) -> String:
	_load()
	var pool: Array = _names.get(type, []).duplicate()
	if pool.is_empty():
		return ""
	var spent := ""
	while not pool.is_empty():
		var at := dice.randi_range(0, pool.size() - 1)
		var options := _readings(pool[at])
		var free := options.filter(func(n): return not taken.has(n))
		if not free.is_empty():
			return free[dice.randi_range(0, free.size() - 1)]
		spent = options[dice.randi_range(0, options.size() - 1)]
		pool.remove_at(at)
	for numeral in NUMERALS:
		if not taken.has("%s %s" % [spent, numeral]):
			return "%s %s" % [spent, numeral]
	return spent


## Every name an entry of a list can stand for.
static func _readings(entry: String) -> Array:
	for word in _words:
		if entry.contains(word):
			return _words[word].map(func(w): return entry.replace(word, w))
	return [entry]


static func _load() -> void:
	if not _names.is_empty():
		return
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	var sector: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SECTOR_PATH))
	var vashari := []
	for start in d["vashari_starts"]:
		for end in d["vashari_ends"]:
			vashari.append(start + end)
	_words = {"{world}": sector["worlds"].map(func(w): return w["name"]), "{vashari}": vashari}
	_names = d["names"]
