class_name ShipSquad
extends RefCounted
## A squad of real warriors aboard a ship in a battle of the campaign. Who
## stands and who has fallen is only noted here: the campaign settles what
## becomes of them afterwards, so a battle can be tried out without harm.

## The cohort they belong to.
var cohort: Cohort
## As CohortPlan.muster() sorted them.
var type: String = ""
var name: String = ""
var weapon: String = ""
var specialist: String = ""
## Those still standing.
var warriors: Array = []
var fallen: Array = []
var kills: int = 0


static func create(mustered: Dictionary, from: Cohort) -> ShipSquad:
	var q := ShipSquad.new()
	q.cohort = from
	q.type = mustered["type"]
	q.name = mustered["name"]
	q.weapon = mustered["weapon"]
	q.specialist = mustered["specialist"]
	q.warriors = mustered["warriors"].duplicate()
	return q


## Everyone in it, standing or not.
func everyone() -> Array:
	return warriors + fallen


func lose(count: int, dice: RandomNumberGenerator) -> void:
	for i in mini(count, warriors.size()):
		fallen.append(warriors.pop_at(dice.randi_range(0, warriors.size() - 1)))


## Thins out squads until this share of their warriors is left.
static func thin(squads: Array[ShipSquad], share_left: float, dice: RandomNumberGenerator) -> void:
	var standing := 0
	for q in squads:
		standing += q.warriors.size()
	for i in standing - roundi(standing * share_left):
		var some := squads.filter(func(q): return not q.warriors.is_empty())
		some[dice.randi_range(0, some.size() - 1)].lose(1, dice)
