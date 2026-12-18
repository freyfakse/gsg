class_name Sector
extends RefCounted
## The map: worlds and the lanes between them.
##
## Gate lanes take one month. Drive lanes use ships' own FTL drives and take
## longer the further apart the worlds are.

const GATE := "gate"
const DRIVE := "drive"
## Map units a ship's drive covers per month.
const DRIVE_UNITS_PER_MONTH := 120.0

var worlds: Dictionary = {}  # id -> World
var world_order: Array[String] = []
## Each lane: {"a": id, "b": id, "kind": GATE or DRIVE}
var lanes: Array[Dictionary] = []


static func load_from_file(path: String) -> Sector:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	assert(data is Dictionary, "Could not read sector data from %s" % path)
	return from_data(data)


static func from_data(data: Dictionary) -> Sector:
	var s := Sector.new()
	for wd in data["worlds"]:
		var w := World.new()
		w.id = wd["id"]
		w.name = wd["name"]
		w.culture = wd["culture"]
		w.position = Vector2(wd["x"], wd["y"])
		w.population = int(wd["population"])
		w.recruiting = bool(wd.get("recruiting", false))
		s.worlds[w.id] = w
		s.world_order.append(w.id)
	for ld in data["lanes"]:
		s.lanes.append({"a": ld[0], "b": ld[1], "kind": ld[2]})
	for td in data.get("starting_threats", []):
		var tw: World = s.worlds[td["world"]]
		tw.threat_kind = td["kind"]
		tw.threat = float(td["threat"])
	return s


func get_world(id: String) -> World:
	return worlds.get(id)


func all_worlds() -> Array[World]:
	var out: Array[World] = []
	for id in world_order:
		out.append(worlds[id])
	return out


func lane_months(lane: Dictionary) -> int:
	if lane["kind"] == GATE:
		return 1
	var a: World = worlds[lane["a"]]
	var b: World = worlds[lane["b"]]
	return maxi(2, ceili(a.position.distance_to(b.position) / DRIVE_UNITS_PER_MONTH))


func neighbours(id: String) -> Array[String]:
	var out: Array[String] = []
	for lane in lanes:
		if lane["a"] == id:
			out.append(lane["b"])
		elif lane["b"] == id:
			out.append(lane["a"])
	return out


func lane_between(a: String, b: String) -> Dictionary:
	for lane in lanes:
		if (lane["a"] == a and lane["b"] == b) or (lane["a"] == b and lane["b"] == a):
			return lane
	return {}


## Shortest travel time in months between two worlds (Dijkstra). -1 if unreachable.
func travel_months(from_id: String, to_id: String) -> int:
	if from_id == to_id:
		return 0
	var best := {from_id: 0}
	var open: Array[String] = [from_id]
	var done := {}
	while not open.is_empty():
		var current: String = open[0]
		for id in open:
			if best[id] < best[current]:
				current = id
		open.erase(current)
		if current == to_id:
			return best[current]
		done[current] = true
		for n in neighbours(current):
			if done.has(n):
				continue
			var cost: int = best[current] + lane_months(lane_between(current, n))
			if not best.has(n) or cost < best[n]:
				best[n] = cost
				if not open.has(n):
					open.append(n)
	return -1
