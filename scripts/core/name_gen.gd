class_name NameGen
extends RefCounted
## Generates names for warriors. Lists are original and easy to extend.

const FIRST := [
	"Aren", "Bram", "Caius", "Dorran", "Edrik", "Fennick", "Galen", "Hesk",
	"Ivo", "Jorund", "Kael", "Lucan", "Marek", "Nils", "Orrin", "Pell",
	"Quill", "Roan", "Soren", "Tavik", "Ulric", "Varn", "Wystan", "Yorick",
	"Ansel", "Brecc", "Corvin", "Dace", "Emeric", "Hollis", "Idris", "Joss",
]
const SURNAME_START := [
	"Ash", "Bright", "Cold", "Dun", "Ember", "Fell", "Grey", "Hal",
	"Kest", "Long", "Mor", "North", "Red", "Stone", "Thorn", "Vale", "West",
]
const SURNAME_END := [
	"ward", "ford", "mere", "wick", "holt", "by", "stead", "ridge",
	"more", "well", "croft", "den",
]


static func warrior_name(rng: RandomNumberGenerator) -> String:
	var first: String = FIRST[rng.randi_range(0, FIRST.size() - 1)]
	var a: String = SURNAME_START[rng.randi_range(0, SURNAME_START.size() - 1)]
	var b: String = SURNAME_END[rng.randi_range(0, SURNAME_END.size() - 1)]
	return "%s %s%s" % [first, a, b]
