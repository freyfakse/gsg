class_name Cast
extends RefCounted
## Everyone outside the order who matters, how they get along, what they ask
## of the order, and who is fighting whom for the top job.
##
## A faction has no mind of its own: its opinion is that of its people,
## weighted by their influence. The cast rolls its own dice, so that what
## people do never changes what happens elsewhere in the campaign.

# --- Balance numbers ---------------------------------------------------------

const DATA_PATH := "res://data/characters.json"
const AUDIENCES_PER_MONTH := 2
const GIFT_COST := 100
const GIFT_PLEASES := 6.0
const GIFT_OFFENDS := -4.0
const PRAISE_COST := 5
const PRAISE_PLEASES := 5.0
const PRAISE_INFLUENCE := 0.5
const PRAISE_EVERY := 6
const BACK_COST := 15
const BACK_CLAIM := 3.0
const CONTEST_MONTHS := 6
const CONTEST_LUCK := 4.0
## Share of a change in someone's opinion that passes on to those tied to them.
const FRIEND_SHARE := 0.25
const RIVAL_SHARE := 0.4

const KEPT_PLEASES := 12.0
const REFUSED := -4.0
const IGNORED := -3.0
const BROKEN := -15.0
const ANSWER_WITHIN := 3
const MAX_REQUESTS := 5
const MAX_UNANSWERED := 2
const REQUEST_CHANCE := 0.25
const GARRISON_WARRIORS := 30
const GARRISON_MONTHS := 4
## Months to do what is asked, by kind of request.
const TIME_LIMIT := {
	"relieve": 12, "garrison": 14, "materiel": 8, "credits": 8, "cultures": 12, "shun": 12, "leave": 9,
}

const DRIFT_PER_MONTH := 0.15
const FEUD_CHANCE := 0.05
const CHALLENGE_CHANCE := 0.03
const VIOLENT_DEATH_CHANCE := 0.0015
## Below this opinion nobody honours a debt.
const DEBT_NEEDS_OPINION := 30.0
const LEADER_BOON := 1.5
const TRUCE_MONTHS := 24
const TRUCE_FOUND_CHANCE := 0.04

static var _data: Dictionary

var people: Array[Character] = []
## [{"id", "from", "kind", "world", "amount", "target", "text", "accepted",
## "due", "held", "shown"}]. "due" is the last month to answer, then to deliver.
var requests: Array[Dictionary] = []
## Faction -> {"left", "sides": [ids], "backed": id or 0}
var contests: Dictionary = {}
var audiences_left: int = AUDIENCES_PER_MONTH
## Last month of the secret truce with the Vashari, and whether it is out.
var truce_until: int = -1
var truce_known: bool = false
var month: int = 0
var rng := RandomNumberGenerator.new()
var _next_id: int = 1
var _next_request: int = 1


static func data() -> Dictionary:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	return _data


## The people a campaign opens with.
static func opening(dice_seed: int) -> Cast:
	var cast := Cast.new()
	cast.rng.seed = hash([dice_seed, "cast"])
	for d in data()["people"]:
		var c := Character.new()
		c.id = int(d["id"])
		c.name = d["name"]
		c.faction = d["faction"]
		c.leader = d.get("leader", false)
		c.post = data()["factions"][c.faction]["leader_post"] if c.leader else d["post"]
		c.age_months = int(d["age"]) * 12 + cast.rng.randi_range(0, 11)
		c.traits.assign(d["traits"])
		c.influence = d["influence"]
		c.beard = d.get("beard", false)
		c.opinion = 50.0 + d["lean"]
		cast.people.append(c)
		cast._next_id = maxi(cast._next_id, c.id + 1)
	for pair in data()["friends"]:
		cast._tie(int(pair[0]), int(pair[1]), "friends")
	for pair in data()["rivals"]:
		cast._tie(int(pair[0]), int(pair[1]), "rivals")
	for faction in data()["factions"]:
		cast.settle(faction, baseline(faction))
	return cast


## The opinion a faction starts from and drifts back to.
static func baseline(faction: String) -> float:
	return Factions.INFO[faction]["start"] if Factions.INFO.has(faction) else 50.0


func _tie(a: int, b: int, kind: String) -> void:
	for pair in [[a, b], [b, a]]:
		var ties: Array = person(pair[0]).get(kind)
		if not ties.has(pair[1]):
			ties.append(pair[1])


# --- Looking people up -------------------------------------------------------

func person(id: int) -> Character:
	for c in people:
		if c.id == id:
			return c
	return null


## A faction's people, its leader first and then by influence.
func of(faction: String) -> Array[Character]:
	var out: Array[Character] = []
	for c in people:
		if c.faction == faction:
			out.append(c)
	out.sort_custom(func(a, b): return a.weight() > b.weight() if a.weight() != b.weight() else a.id < b.id)
	return out


func leader(faction: String) -> Character:
	for c in people:
		if c.faction == faction and c.leader:
			return c
	return null


## What a faction thinks of the order.
func standing(faction: String) -> float:
	var sum := 0.0
	var weights := 0.0
	for c in people:
		if c.faction == faction:
			sum += c.opinion * c.weight()
			weights += c.weight()
	# Rounded so that a faction that is exactly at a threshold counts as there.
	return snappedf(sum / weights, 0.0001) if weights > 0.0 else baseline(faction)


## Shifts everyone in a faction alike until its opinion is the one given.
func settle(faction: String, opinion: float) -> void:
	var shift := opinion - standing(faction)
	for c in of(faction):
		c.opinion = clampf(c.opinion + shift, 0.0, 100.0)


## Something the order did that a whole faction has a view on.
func change_faction(faction: String, amount: float, reason := "") -> void:
	for c in of(faction):
		c.feel(amount, reason, month)


## Changes one person's opinion. Their friends share a little of it, and
## their rivals take it the other way.
func change_person(c: Character, amount: float, reason: String) -> void:
	c.feel(amount, reason, month)
	var word := "You pleased %s" if amount > 0.0 else "You crossed %s"
	for id in c.friends:
		if person(id):
			person(id).feel(amount * FRIEND_SHARE, word % c.name, month)
	for id in c.rivals:
		if person(id):
			person(id).feel(-amount * (RIVAL_SHARE if amount > 0.0 else FRIEND_SHARE), word % c.name, month)


# --- Audiences ---------------------------------------------------------------

func audience_problem() -> String:
	return "" if audiences_left > 0 else "You have no audiences left this month."


## What a gift would do for someone's opinion right now.
func gift_effect(c: Character) -> float:
	if c.has_trait("principled"):
		return GIFT_OFFENDS
	var recent := c.gifts.filter(func(m): return month - m < 12).size()
	return GIFT_PLEASES * (2.0 if c.has_trait("greedy") else 1.0) / pow(2.0, recent)


func gift_problem(gs: GameState) -> String:
	if gs.order.credits < GIFT_COST:
		return "Not enough credits."
	return audience_problem()


func send_gift(gs: GameState, c: Character) -> bool:
	if gift_problem(gs) != "":
		return false
	_meet(gs, c)
	gs.order.credits -= GIFT_COST
	var effect := gift_effect(c)
	c.gifts.append(month)
	if effect > 0.0:
		change_person(c, effect, "Your gifts")
	else:
		c.feel(effect, "You tried to buy them", month)
	gs.changed.emit()
	return true


func praise_problem(gs: GameState, c: Character) -> String:
	if gs.order.renown < PRAISE_COST:
		return "Not enough renown."
	if month - c.praised < PRAISE_EVERY:
		return "You praised them not long ago."
	return audience_problem()


func praise(gs: GameState, c: Character) -> bool:
	if praise_problem(gs, c) != "":
		return false
	_meet(gs, c)
	gs.order.renown -= PRAISE_COST
	c.praised = month
	c.change_influence(PRAISE_INFLUENCE)
	change_person(c, PRAISE_PLEASES, "Your public praise")
	gs.changed.emit()
	return true


## Uses up an audience. Anyone you promised to shun this person will hear.
func _meet(gs: GameState, c: Character) -> void:
	audiences_left -= 1
	_dealt_with(gs, c)


func _dealt_with(gs: GameState, c: Character) -> void:
	for r in requests.duplicate():
		if r["accepted"] and r["kind"] == "shun" and r["target"] == c.id:
			_break_promise(gs, r)


# --- Debts -------------------------------------------------------------------

## What someone can do for the order to settle a debt.
func boon_text(c: Character) -> String:
	var n := _boon(c)
	match c.faction:
		Factions.ASSEMBLY: return "A word in the chamber: +%d Charter standing" % n
		Factions.LEVY: return "Fresh regiments: every Levy garrison regains %d%% of its strength" % n
		Factions.NAVY: return "A sweep of the lanes: every raider threat falls by %d" % n
		Factions.GATEWRIGHTS: return "Clear lanes: your ships under way arrive %s sooner" % ("a month" if n == 1 else "%d months" % n)
		Factions.TECHGUILDS: return "A closed crate: +%d materiel" % n
		Factions.SISTERS: return "A gift of the line: +%d Vael cultures" % n
		_: return "A secret truce: the Vashari leave every world they threaten, and stay away for %d months" % n


func _boon(c: Character) -> int:
	var base: float = {
		Factions.ASSEMBLY: 8, Factions.LEVY: 40, Factions.NAVY: 20, Factions.GATEWRIGHTS: 1,
		Factions.TECHGUILDS: 100, Factions.SISTERS: 2, Factions.VASHARI: TRUCE_MONTHS,
	}[c.faction]
	return ceili(base * (LEADER_BOON if c.leader else 1.0))


func debt_problem(gs: GameState, c: Character) -> String:
	if c.debts <= 0:
		return "They owe you nothing."
	if c.opinion < DEBT_NEEDS_OPINION:
		return "They think too little of you to honour it (needs an opinion of %d)." % roundi(DEBT_NEEDS_OPINION)
	if c.faction == Factions.GATEWRIGHTS and not gs.order.ships.any(func(s): return s.months_to_arrive > 1):
		return "No ship of yours is more than a month from arriving."
	if c.faction == Factions.VASHARI and has_truce():
		return "There already is a truce."
	return audience_problem()


func call_in_debt(gs: GameState, c: Character) -> bool:
	if debt_problem(gs, c) != "":
		return false
	_meet(gs, c)
	c.debts -= 1
	var n := _boon(c)
	match c.faction:
		Factions.ASSEMBLY:
			gs.order.charter_standing = minf(100.0, gs.order.charter_standing + n)
		Factions.LEVY:
			for w in gs.sector.all_worlds():
				w.levy_strength = minf(1.0, w.levy_strength + n / 100.0)
		Factions.NAVY:
			for w in gs.sector.all_worlds():
				if w.threat_kind == World.THREAT_RAIDERS:
					w.threat -= n
					if w.threat <= 0.0:
						w.clear_threat()
		Factions.GATEWRIGHTS:
			for ship in gs.order.ships:
				if ship.is_travelling():
					ship.months_to_arrive = maxi(1, ship.months_to_arrive - n)
		Factions.TECHGUILDS:
			gs.order.materiel += n
		Factions.SISTERS:
			gs.order.vael_cultures += n
		Factions.VASHARI:
			truce_until = month + n
			truce_known = false
			for w in gs.sector.all_worlds():
				if w.threat_kind == World.THREAT_VASHARI:
					w.clear_threat()
	gs.log_event("%s settles a debt to the order. %s." % [c.name, boon_text(c)])
	gs.changed.emit()
	return true


func has_truce() -> bool:
	return month <= truce_until


# --- Contests for the top job ------------------------------------------------

func back_problem(gs: GameState, c: Character) -> String:
	var contest: Dictionary = contests.get(c.faction, {})
	if contest.is_empty() or not contest["sides"].has(c.id):
		return "They are not seeking the leadership."
	if contest["backed"] != 0:
		return "You have already taken a side."
	if gs.order.renown < BACK_COST:
		return "Not enough renown."
	return audience_problem()


func back(gs: GameState, c: Character) -> bool:
	if back_problem(gs, c) != "":
		return false
	_meet(gs, c)
	gs.order.renown -= BACK_COST
	contests[c.faction]["backed"] = c.id
	c.feel(5.0, "You backed them for the leadership", month)
	for id in contests[c.faction]["sides"]:
		if id != c.id and person(id):
			person(id).feel(-8.0, "You backed %s against them" % c.name, month)
	gs.log_event("The order declares for %s as %s." % [c.name, _leader_post(c.faction)])
	gs.changed.emit()
	return true


func _leader_post(faction: String) -> String:
	return data()["factions"][faction]["leader_post"]


func _start_contest(gs: GameState, faction: String, sides: Array[int]) -> void:
	contests[faction] = {"left": CONTEST_MONTHS, "sides": sides, "backed": 0}
	gs.log_event("%s contest the post of %s." % [" and ".join(sides.map(func(id): return person(id).name)), _leader_post(faction)])


func _advance_contests(gs: GameState) -> void:
	for faction in contests.keys():
		var contest: Dictionary = contests[faction]
		contest["left"] -= 1
		if contest["left"] <= 0:
			_finish_contest(gs, faction)


func _finish_contest(gs: GameState, faction: String) -> void:
	var contest: Dictionary = contests[faction]
	contests.erase(faction)
	var winner: Character = null
	var best := -1.0
	for id in contest["sides"]:
		var c := person(id)
		if c == null:
			continue
		var claim := c.influence + rng.randf() * CONTEST_LUCK + (BACK_CLAIM if contest["backed"] == id else 0.0)
		if claim > best:
			best = claim
			winner = c
	if winner == null:
		return
	for id in contest["sides"]:
		if id != winner.id and person(id):
			person(id).change_influence(-1.5)
	if contest["backed"] == winner.id:
		winner.feel(15.0, "You helped them to the leadership", month)
		winner.debts += 1
	_make_leader(gs, winner)


## Puts someone in the top job. Whoever held it takes their old post; if
## nobody did, someone new comes in.
func _make_leader(gs: GameState, c: Character) -> void:
	if c.leader:
		gs.log_event("%s holds on as %s." % [c.name, c.post])
		return
	var old := leader(c.faction)
	var post := c.post
	c.leader = true
	c.post = _leader_post(c.faction)
	c.change_influence(1.0)
	if old:
		old.leader = false
		old.post = post
	else:
		_newcomer(c.faction, post)
	gs.log_event("%s becomes %s." % [c.name, c.post])


# --- Requests ----------------------------------------------------------------

func request(id: int) -> Dictionary:
	for r in requests:
		if r["id"] == id:
			return r
	return {}


func unanswered() -> Array[Dictionary]:
	return requests.filter(func(r): return not r["accepted"])


## A letter the player hasn't been shown yet, or {}.
func next_letter() -> Dictionary:
	for r in requests:
		if not r["shown"]:
			return r
	return {}


## What a request comes down to, in one line.
func request_summary(gs: GameState, r: Dictionary) -> String:
	var world := gs.sector.get_world(r["world"])
	match r["kind"]:
		"relieve": return "Break the threat at %s" % world.name
		"garrison":
			var text := "Keep %d fit warriors on the ground at %s for %d months" % [GARRISON_WARRIORS, world.name, GARRISON_MONTHS]
			return text + (" (%d done)" % r["held"] if r["held"] > 0 else "")
		"materiel": return "Send %d materiel" % r["amount"]
		"credits": return "Send %d credits" % r["amount"]
		"cultures": return "Send %d Vael culture%s" % [r["amount"], "" if r["amount"] == 1 else "s"]
		"shun": return "No gifts, praise, deals or promises for %s" % person(r["target"]).name
		_: return "Leave the Vashari at %s alone" % world.name


func months_left(r: Dictionary) -> int:
	return maxi(0, r["due"] - month)


func accept(gs: GameState, r: Dictionary) -> void:
	if r["accepted"]:
		return
	r["accepted"] = true
	r["shown"] = true
	r["due"] = month + TIME_LIMIT[r["kind"]]
	_dealt_with(gs, person(r["from"]))
	gs.log_event("The order gives %s its word: %s." % [person(r["from"]).name, _lower_first(request_summary(gs, r))])
	gs.changed.emit()


func refuse(gs: GameState, r: Dictionary) -> void:
	requests.erase(r)
	_let_down(person(r["from"]), REFUSED, "You refused a request")
	gs.changed.emit()


## Goods a request asks for: the order's store they come from, or "".
func goods(r: Dictionary) -> String:
	return {"materiel": "materiel", "credits": "credits", "cultures": "vael_cultures"}.get(r["kind"], "")


func deliver_problem(gs: GameState, r: Dictionary) -> String:
	return "" if gs.order.get(goods(r)) >= r["amount"] else "You don't have that much."


func deliver(gs: GameState, r: Dictionary) -> bool:
	if goods(r) == "" or not r["accepted"] or deliver_problem(gs, r) != "":
		return false
	gs.order.set(goods(r), gs.order.get(goods(r)) - r["amount"])
	_keep_promise(gs, r)
	gs.changed.emit()
	return true


func _keep_promise(gs: GameState, r: Dictionary) -> void:
	requests.erase(r)
	var c := person(r["from"])
	c.debts += 1
	change_person(c, KEPT_PLEASES * (1.5 if c.has_trait("loyal") else 1.0), "You kept your word")
	gs.log_event("The order keeps its word to %s, who now owes it a debt." % c.name)


func _break_promise(gs: GameState, r: Dictionary) -> void:
	requests.erase(r)
	var c := person(r["from"])
	_let_down(c, BROKEN, "You broke your word")
	gs.log_event("The order breaks its word to %s." % c.name)


func _let_down(c: Character, amount: float, reason: String) -> void:
	change_person(c, amount * (2.0 if c.has_trait("proud") else 1.0), reason)


func _lower_first(text: String) -> String:
	return text.left(1).to_lower() + text.substr(1)


## The order has broken a threat to a world.
func threat_broken(gs: GameState, world: World, kind: String) -> void:
	for c in people:
		if c.has_trait("hawkish"):
			c.feel(2.0, "Threats you broke", month)
	for r in requests.duplicate():
		if not r["accepted"] or r["world"] != world.id:
			continue
		if r["kind"] == "relieve":
			_keep_promise(gs, r)
		elif r["kind"] == "leave" and kind == World.THREAT_VASHARI:
			_break_promise(gs, r)


## The order has fought at a world, in orbit or on the ground, and won or not.
func fought_at(gs: GameState, world: World) -> void:
	for r in requests.duplicate():
		if r["accepted"] and r["kind"] == "leave" and r["world"] == world.id:
			_break_promise(gs, r)


func _advance_requests(gs: GameState) -> void:
	for r in requests.duplicate():
		if not requests.has(r):
			continue
		var c := person(r["from"])
		if not r["accepted"]:
			if not _still_makes_sense(gs, r):
				requests.erase(r)
			elif month > r["due"]:
				requests.erase(r)
				_let_down(c, IGNORED, "You never answered a letter")
			continue
		if not _still_makes_sense(gs, r):
			requests.erase(r)
			gs.log_event("What the order promised %s no longer matters." % c.name)
			continue
		if r["kind"] == "garrison":
			var fit := 0
			for cohort in gs.cohorts_on_ground(r["world"]):
				fit += cohort.fit_strength()
			if fit >= GARRISON_WARRIORS:
				r["held"] += 1
			if r["held"] >= GARRISON_MONTHS:
				_keep_promise(gs, r)
				continue
		if month >= r["due"]:
			# Promises to hold back are kept by getting to the end.
			if r["kind"] in ["shun", "leave"]:
				_keep_promise(gs, r)
			else:
				_break_promise(gs, r)


func _still_makes_sense(gs: GameState, r: Dictionary) -> bool:
	var world := gs.sector.get_world(r["world"])
	match r["kind"]:
		# A world lost to the Bloom before help came is a promise broken.
		"relieve": return world.has_threat() and (r["accepted"] or not world.in_bloom)
		"garrison": return not world.in_bloom
		"leave": return world.threat_kind == World.THREAT_VASHARI
		"shun": return person(r["target"]) != null
	return true


func _maybe_ask(gs: GameState) -> void:
	if requests.size() >= MAX_REQUESTS or unanswered().size() >= MAX_UNANSWERED:
		return
	# The first letter comes quickly, so that the player meets the cast.
	if _next_request > 1 and rng.randf() >= REQUEST_CHANCE:
		return
	var askers := people.filter(func(c): return not requests.any(func(r): return r["from"] == c.id))
	var total := 0.0
	for c in askers:
		total += c.influence
	var pick := rng.randf() * total
	for c in askers:
		pick -= c.influence
		if pick <= 0.0:
			make_request(gs, c)
			return


## Has someone write to the order. Tries the kinds of things their faction
## wants until one makes sense; returns {} if none does.
func make_request(gs: GameState, c: Character, kind := "") -> Dictionary:
	var kinds: Array = [kind] if kind != "" else data()["factions"][c.faction]["wants"].duplicate()
	while not kinds.is_empty():
		var k: String = kinds.pop_at(rng.randi_range(0, kinds.size() - 1))
		var r := {
			"id": _next_request, "from": c.id, "kind": k, "world": "", "amount": 0, "target": 0,
			"text": "", "accepted": false, "due": month + ANSWER_WITHIN, "held": 0, "shown": false,
		}
		match k:
			"relieve", "garrison", "leave":
				var worlds := _worlds_for(gs, c, k)
				if worlds.is_empty():
					continue
				r["world"] = worlds[rng.randi_range(0, worlds.size() - 1)].id
			"materiel": r["amount"] = rng.randi_range(5, 10) * 10
			"credits": r["amount"] = rng.randi_range(5, 9) * 50
			"cultures":
				if gs.order.vael_cultures < 2:
					continue
				r["amount"] = rng.randi_range(1, 2)
			"shun":
				# Nobody asks you to avoid someone you are bound to deal with.
				var targets := c.rivals.filter(func(id): return person(id) != null and not requests.any(func(o): return o["from"] == id))
				if targets.is_empty():
					continue
				r["target"] = targets[rng.randi_range(0, targets.size() - 1)]
		var letters: Array = data()["letters"][k]
		var world := gs.sector.get_world(r["world"])
		r["text"] = String(letters[rng.randi_range(0, letters.size() - 1)]).format({
			"world": world.name if world else "", "amount": r["amount"], "months": TIME_LIMIT[k],
			"held": GARRISON_MONTHS, "target": person(r["target"]).name if r["target"] else "",
		})
		_next_request += 1
		requests.append(r)
		return r
	return {}


func _worlds_for(gs: GameState, c: Character, kind: String) -> Array[World]:
	var out: Array[World] = []
	for w in gs.sector.all_worlds():
		if w.in_bloom or requests.any(func(r): return r["world"] == w.id):
			continue
		match kind:
			"relieve":
				if w.has_threat() and (c.faction != Factions.NAVY or w.threat_kind == World.THREAT_RAIDERS):
					out.append(w)
			"garrison":
				if not w.has_threat():
					out.append(w)
			"leave":
				if w.threat_kind == World.THREAT_VASHARI:
					out.append(w)
	return out


# --- The monthly turn --------------------------------------------------------

func advance(gs: GameState) -> void:
	month = gs.month_index
	audiences_left = AUDIENCES_PER_MONTH
	_age_and_drift(gs)
	_advance_requests(gs)
	_advance_contests(gs)
	_feud(gs)
	_challenge_leaders(gs)
	_deaths(gs)
	_risk_the_truce(gs)
	_maybe_ask(gs)


## What the Assembly's people add to or take from Charter standing each month.
func standing_drift() -> float:
	var opinion := standing(Factions.ASSEMBLY)
	if opinion > 60.0:
		return (opinion - 60.0) / 100.0
	if opinion < 40.0:
		return (opinion - 40.0) / 100.0
	return 0.0


func _age_and_drift(gs: GameState) -> void:
	var oversized := gs.order.cohorts.size() > GameState.SIZE_CAP_COHORTS
	for c in people:
		c.age_months += 1
		var home := baseline(c.faction)
		var pace := DRIFT_PER_MONTH
		if c.opinion < home:
			pace *= 0.0 if c.has_trait("grudging") else (3.0 if c.has_trait("forgiving") else 1.0)
		c.opinion = move_toward(c.opinion, home, pace)
		if c.has_trait("ambitious"):
			c.change_influence(0.03)
		if oversized and c.has_trait("lawful"):
			c.feel(-0.5, "Your order exceeds its Charter", month)
	if not gs.order.oathbreaker:
		gs.order.charter_standing = clampf(gs.order.charter_standing + standing_drift(), 0.0, 100.0)


## Two rivals clash, and one comes out ahead.
func _feud(gs: GameState) -> void:
	if rng.randf() >= FEUD_CHANCE:
		return
	var pairs := []
	for c in people:
		for id in c.rivals:
			if id > c.id and person(id):
				pairs.append([c, person(id)])
	if pairs.is_empty():
		return
	var pair: Array = pairs[rng.randi_range(0, pairs.size() - 1)]
	var first_wins: bool = rng.randf() * (pair[0].influence + pair[1].influence) < pair[0].influence
	var winner: Character = pair[0] if first_wins else pair[1]
	var loser: Character = pair[1] if first_wins else pair[0]
	winner.change_influence(0.5)
	loser.change_influence(-0.5)
	gs.log_event([
		"%s humiliates %s before half the Reach.", "%s gets the better of %s in a quarrel over money.",
		"%s has an ally of %s dismissed.",
	][rng.randi_range(0, 2)] % [winner.name, loser.name])


func _challenge_leaders(gs: GameState) -> void:
	for faction in data()["factions"]:
		var top := leader(faction)
		if not data()["factions"][faction]["contested"] or contests.has(faction) or top == null:
			continue
		for c in of(faction):
			if not c.leader and c.has_trait("ambitious") and c.influence >= top.influence - 2.0 and rng.randf() < CHALLENGE_CHANCE:
				var sides: Array[int] = [top.id, c.id]
				_start_contest(gs, faction, sides)
				break


## The age people start to die of, in years. The bonded and the Vashari last.
func _old_age(faction: String) -> int:
	return {Factions.SISTERS: 220, Factions.VASHARI: 420}.get(faction, 65)


func _deaths(gs: GameState) -> void:
	for c: Character in people.duplicate():
		var years := c.age_years() - _old_age(c.faction)
		var chance := 0.0
		if years >= 0:
			chance = minf(0.5, 0.02 * pow(1.1, years)) / 12.0
		var soldier: bool = c.faction in [Factions.LEVY, Factions.NAVY, Factions.SISTERS]
		var in_battle := soldier and rng.randf() < VIOLENT_DEATH_CHANCE
		if in_battle or rng.randf() < chance:
			kill(gs, c, "falls in battle" if in_battle else "dies")


## Removes someone for good, and sees to who comes after them.
func kill(gs: GameState, c: Character, how := "dies") -> void:
	people.erase(c)
	gs.log_event("%s, %s, %s at the age of %d." % [c.name, c.post, how, c.age_years()])
	requests = requests.filter(func(r): return r["from"] != c.id and r["target"] != c.id)
	for other in people:
		other.friends.erase(c.id)
		other.rivals.erase(c.id)
	if not c.leader:
		var heir := _newcomer(c.faction, c.post)
		heir.feel((c.opinion - heir.opinion) / 2.0, "What %s said of you" % c.name, month)
		gs.log_event("%s takes over as %s." % [heir.name, heir.post])
		if contests.has(c.faction) and contests[c.faction]["sides"].has(c.id):
			_finish_contest(gs, c.faction)
		return
	contests.erase(c.faction)
	var others := of(c.faction)
	if data()["factions"][c.faction]["contested"]:
		var sides: Array[int] = []
		for o in others:
			sides.append(o.id)
		_start_contest(gs, c.faction, sides)
	else:
		_make_leader(gs, others[0])


## Someone nobody has met, with a friend and a rival somewhere in the Reach.
func _newcomer(faction: String, post: String) -> Character:
	var c := Character.new()
	c.id = _next_id
	_next_id += 1
	c.faction = faction
	c.post = post
	var alien := faction == Factions.VASHARI
	var names: Dictionary = data()["names"]["vashari" if alien else "human"]
	while c.name == "" or people.any(func(p): return p.name == c.name):
		c.name = "%s %s" % [_any(names["first"]), _any(names["last"])]
	var years := rng.randi_range(32, 52)
	if faction == Factions.SISTERS:
		years = rng.randi_range(80, 160)
	elif alien:
		years = rng.randi_range(120, 300)
	c.age_months = years * 12 + rng.randi_range(0, 11)
	var traits: Array = data()["traits"].keys()
	c.traits.append(_any(traits))
	# Greedy people of principle, and forgiving ones with grudges, don't exist.
	traits = traits.filter(func(t): return t != c.traits[0] and not [["greedy", "principled"], ["grudging", "forgiving"]].any(
		func(pair): return pair.has(t) and pair.has(c.traits[0])))
	c.traits.append(_any(traits))
	c.influence = rng.randf_range(3.0, 6.0)
	c.beard = not alien and rng.randf() < 0.25
	c.opinion = baseline(faction) + rng.randf_range(-8.0, 8.0)
	var others := people.map(func(p): return p.id)
	people.append(c)
	var friend: int = _any(others)
	others.erase(friend)
	_tie(c.id, friend, "friends")
	_tie(c.id, _any(others), "rivals")
	return c


func _any(from: Array) -> Variant:
	return from[rng.randi_range(0, from.size() - 1)]


func _risk_the_truce(gs: GameState) -> void:
	if month == truce_until + 1 and truce_until > 0:
		gs.log_event("The truce with the Vashari runs out.")
	if not has_truce() or truce_known or rng.randf() >= TRUCE_FOUND_CHANCE:
		return
	truce_known = true
	gs.order.charter_standing = maxf(0.0, gs.order.charter_standing - 10.0)
	for faction in [Factions.ASSEMBLY, Factions.GATEWRIGHTS, Factions.TECHGUILDS, Factions.NAVY]:
		change_faction(faction, -8.0, "Your secret truce with the Vashari")
	gs.log_event("The order's secret truce with the Vashari comes out. The Assembly is outraged.")


# --- Saving ------------------------------------------------------------------

func to_dict() -> Dictionary:
	return {
		"people": people.map(func(c): return c.to_dict()), "requests": requests, "contests": contests,
		"audiences_left": audiences_left, "truce_until": truce_until, "truce_known": truce_known,
		"month": month, "next_id": _next_id, "next_request": _next_request,
		"rng_seed": str(rng.seed), "rng_state": str(rng.state),
	}


static func from_dict(d: Dictionary) -> Cast:
	var cast := Cast.new()
	for c in d["people"]:
		cast.people.append(Character.from_dict(c))
	for saved in d["requests"]:
		var r: Dictionary = saved.duplicate()
		for key in ["id", "from", "amount", "target", "due", "held"]:
			r[key] = int(r[key])
		cast.requests.append(r)
	for faction in d["contests"]:
		var saved: Dictionary = d["contests"][faction]
		var sides: Array[int] = []
		for id in saved["sides"]:
			sides.append(int(id))
		cast.contests[faction] = {"left": int(saved["left"]), "sides": sides, "backed": int(saved["backed"])}
	cast.audiences_left = int(d["audiences_left"])
	cast.truce_until = int(d["truce_until"])
	cast.truce_known = bool(d["truce_known"])
	cast.month = int(d["month"])
	cast._next_id = int(d["next_id"])
	cast._next_request = int(d["next_request"])
	cast.rng.seed = String(d["rng_seed"]).to_int()
	cast.rng.state = String(d["rng_state"]).to_int()
	return cast
