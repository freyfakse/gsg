class_name Character
extends RefCounted
## Someone outside the order who matters: a delegate, an admiral, a guild
## master. They have an opinion of the order, and reasons for it.

## How many reasons for their opinion a person keeps.
const MEMORY_LIMIT := 8
const MAX_INFLUENCE := 10.0

var id: int = 0
var name: String = ""
var faction: String = ""
var post: String = ""
var leader: bool = false
var age_months: int = 0
var beard: bool = false
var traits: Array[String] = []
## What they think of the order, 0 to 100.
var opinion: float = 50.0
## How much they count within their faction, up to 10.
var influence: float = 5.0
var friends: Array[int] = []
var rivals: Array[int] = []
## Favours they owe the order.
var debts: int = 0
## Why they think what they do, newest last: [{"month", "text", "amount"}]
var memories: Array[Dictionary] = []
## Months they last had gifts from the order, and praise.
var gifts: Array[int] = []
var praised: int = -1000


func has_trait(trait_id: String) -> bool:
	return traits.has(trait_id)


func age_years() -> int:
	return floori(age_months / 12.0)


## How much their word weighs in their faction's opinion.
func weight() -> float:
	return influence * (2.0 if leader else 1.0)


## Changes their opinion and has them remember why. The same reason again adds
## to the old memory instead of crowding out the others.
func feel(amount: float, reason: String, month: int) -> void:
	opinion = clampf(opinion + amount, 0.0, 100.0)
	if reason == "":
		return
	var total := amount
	for m in memories:
		if m["text"] == reason:
			total += m["amount"]
			memories.erase(m)
			break
	memories.append({"month": month, "text": reason, "amount": total})
	if memories.size() > MEMORY_LIMIT:
		memories.pop_front()


func change_influence(amount: float) -> void:
	influence = clampf(influence + amount, 1.0, MAX_INFLUENCE)


func to_dict() -> Dictionary:
	return {
		"id": id, "name": name, "faction": faction, "post": post, "leader": leader, "beard": beard,
		"age_months": age_months, "traits": traits, "opinion": opinion, "influence": influence,
		"friends": friends, "rivals": rivals, "debts": debts, "memories": memories,
		"gifts": gifts, "praised": praised,
	}


static func from_dict(d: Dictionary) -> Character:
	var c := Character.new()
	c.id = int(d["id"])
	c.name = d["name"]
	c.faction = d["faction"]
	c.post = d["post"]
	c.leader = bool(d["leader"])
	c.beard = bool(d["beard"])
	c.age_months = int(d["age_months"])
	c.traits.assign(d["traits"])
	c.opinion = float(d["opinion"])
	c.influence = float(d["influence"])
	for i in d["friends"]:
		c.friends.append(int(i))
	for i in d["rivals"]:
		c.rivals.append(int(i))
	c.debts = int(d["debts"])
	for m in d["memories"]:
		c.memories.append({"month": int(m["month"]), "text": m["text"], "amount": float(m["amount"])})
	for m in d["gifts"]:
		c.gifts.append(int(m))
	c.praised = int(d["praised"])
	return c
