class_name Factions
extends RefCounted
## The powers of the Reach the order deals with, and how they feel about it.
## The Assembly is not listed here: its opinion is the order's Charter standing.

const LEVY := "levy"
const NAVY := "navy"
const GATEWRIGHTS := "gatewrights"
const TECHGUILDS := "techguilds"
const SISTERS := "sisters"
const VASHARI := "vashari"

const ORDER := [LEVY, NAVY, GATEWRIGHTS, TECHGUILDS, SISTERS, VASHARI]

const INFO := {
	LEVY: {
		"name": "Concord Levy",
		"about": "The conscript army that holds the ground your cohorts take.",
		"wants": "Threats broken before they reach Concord worlds. Hates seeing worlds lost.",
		"start": 50.0,
	},
	NAVY: {
		"name": "Concord Navy",
		"about": "The Assembly's battle fleet, and the greatest naval power in the Reach. Its battleships outweigh anything an order may build.",
		"wants": "Raiders cleared from its lanes, and orders that leave great fleets to it. More than one capital ship makes it uneasy.",
		"start": 50.0,
	},
	GATEWRIGHTS: {
		"name": "Gatewrights",
		"about": "The guild that broke from the Techguilds and runs the gates, guarded by its own cutters and anchor ships.",
		"wants": "Paying customers and an undisturbed monopoly on travel.",
		"start": 50.0,
	},
	TECHGUILDS: {
		"name": "Techguilds",
		"about": "Rival engineering houses that lease you armour and weapons.",
		"wants": "Recovered technology handed over unopened, and leases honoured.",
		"start": 50.0,
	},
	SISTERS: {
		"name": "Sister orders",
		"about": "The other Chartered Orders of the Reach: rivals for recruits and glory.",
		"wants": "An order that keeps its Charter and does not grow too strong.",
		"start": 50.0,
	},
	VASHARI: {
		"name": "Vashari",
		"about": "Tall, swift aliens who think humans are posers on stolen technology.",
		"wants": "To be left alone, and their old gates left untouched.",
		"start": 30.0,
	},
}


static func default_opinions() -> Dictionary:
	var out := {}
	for id in ORDER:
		out[id] = INFO[id]["start"]
	return out


static func attitude(opinion: float) -> String:
	if opinion < 20.0:
		return "Hostile"
	if opinion < 40.0:
		return "Wary"
	if opinion < 60.0:
		return "Neutral"
	if opinion < 80.0:
		return "Friendly"
	return "Allied"
