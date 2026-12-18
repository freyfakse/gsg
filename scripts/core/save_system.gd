class_name SaveSystem
extends RefCounted
## Saves campaigns as JSON files in the user folder (user://saves).

const SAVE_DIR := "user://saves"


static func save(state: GameState, save_name: String) -> String:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	var path := "%s/%s.json" % [SAVE_DIR, file_safe(save_name)]
	var data := state.to_dict()
	data["save_name"] = save_name
	data["saved_at"] = Time.get_datetime_string_from_system(false, true)
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_error("Could not write save %s" % path)
		return ""
	f.store_string(JSON.stringify(data, "\t"))
	return path


static func load_game(path: String) -> GameState:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary:
		push_error("Could not read save %s" % path)
		return null
	return GameState.from_dict(data)


## Saves, newest first: [{"path", "name", "detail", "modified"}]
static func list_saves() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var dir := DirAccess.open(SAVE_DIR)
	if dir == null:
		return out
	for file in dir.get_files():
		if not file.ends_with(".json"):
			continue
		var path := "%s/%s" % [SAVE_DIR, file]
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if not data is Dictionary:
			continue
		var month_index := int(data.get("month_index", 0))
		var detail := "%s · year %d, month %d · saved %s" % [
			data["order"]["name"],
			int(data["start_year"]) + floori(month_index / 12.0),
			month_index % 12 + 1,
			data.get("saved_at", "?"),
		]
		out.append({
			"path": path,
			"name": data.get("save_name", file.get_basename()),
			"detail": detail,
			"modified": FileAccess.get_modified_time(path),
		})
	out.sort_custom(func(a, b): return a["modified"] > b["modified"])
	return out


static func file_safe(text: String) -> String:
	var out := ""
	for ch in text.strip_edges():
		out += ch if ch.is_valid_identifier() or ch.is_valid_int() or ch == "-" else "_"
	return out if out != "" else "save"
