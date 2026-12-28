class_name Sector
extends RefCounted
## The map: worlds and the lanes between them.
##
## The gates form a tree. Its root is the world with the dead gate that once led
## out of the Reach; from there they branch to the hub of each sub-sector, and
## from the hubs to the key worlds. Lesser worlds have no gate and hang off the
## tree by drive lanes, a few of which also link neighbouring sub-sectors.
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
## Each sub-sector: {"id", "name", "hub": world id, "position": of its name}
var subsectors: Array[Dictionary] = []
## The dead gate out of the Reach: {"world": id, "position", "name", "note"}
var dead_gate: Dictionary = {}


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
		w.subsector = wd.get("subsector", "")
		w.culture = wd["culture"]
		w.position = Vector2(wd["x"], wd["y"])
		w.population = int(wd["population"])
		w.recruiting = bool(wd.get("recruiting", false))
		s.worlds[w.id] = w
		s.world_order.append(w.id)
	for ld in data["lanes"]:
		s.lanes.append({"a": ld[0], "b": ld[1], "kind": ld[2]})
	for sd in data.get("subsectors", []):
		s.subsectors.append({"id": sd["id"], "name": sd["name"], "hub": sd["hub"], "position": Vector2(sd["x"], sd["y"])})
	if data.has("root"):
		var rd: Dictionary = data["root"]
		s.dead_gate = {"world": rd["world"], "position": Vector2(rd["x"], rd["y"]), "name": rd["name"], "note": rd["note"]}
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


## The sub-sector a world is in, or {} for the root.
func subsector_of(world: World) -> Dictionary:
	for sub in subsectors:
		if sub["id"] == world.subsector:
			return sub
	return {}


## How long a ship takes over a lane. Its speed only counts where it uses its
## own drive.
func lane_months(lane: Dictionary, speed := 1.0) -> int:
	if lane["kind"] == GATE:
		return 1
	var a: World = worlds[lane["a"]]
	var b: World = worlds[lane["b"]]
	var months := maxi(2, ceili(a.position.distance_to(b.position) / DRIVE_UNITS_PER_MONTH))
	return maxi(1, ceili(months / speed))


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


## The quickest way between two worlds, both ends included. Empty if there is none.
func route(from_id: String, to_id: String, speed := 1.0) -> Array[String]:
	var best := {from_id: 0}
	var came_from := {}
	var open: Array[String] = [from_id]
	var done := {}
	while not open.is_empty():
		var current: String = open[0]
		for id in open:
			if best[id] < best[current]:
				current = id
		open.erase(current)
		if current == to_id:
			var path: Array[String] = [to_id]
			while path[0] != from_id:
				path.push_front(came_from[path[0]])
			return path
		done[current] = true
		for n in neighbours(current):
			if done.has(n):
				continue
			var cost: int = best[current] + lane_months(lane_between(current, n), speed)
			if not best.has(n) or cost < best[n]:
				best[n] = cost
				came_from[n] = current
				if not open.has(n):
					open.append(n)
	return []


## Shortest travel time in months between two worlds. -1 if unreachable.
func travel_months(from_id: String, to_id: String) -> int:
	var path := route(from_id, to_id)
	return -1 if path.is_empty() else route_months(path)


func route_months(path: Array[String], speed := 1.0) -> int:
	var months := 0
	for i in path.size() - 1:
		months += lane_months(lane_between(path[i], path[i + 1]), speed)
	return months


## Where something is after so many months on a route: {"from", "to", "done",
## "months"}, being the lane's two ends, the months spent on it and its length.
func place_on_route(path: Array[String], months: float, speed := 1.0) -> Dictionary:
	for i in path.size() - 1:
		var length := lane_months(lane_between(path[i], path[i + 1]), speed)
		if months < length or i == path.size() - 2:
			return {"from": path[i], "to": path[i + 1], "done": minf(months, length), "months": length}
		months -= length
	return {}
