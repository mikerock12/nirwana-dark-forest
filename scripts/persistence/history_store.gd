class_name HistoryStore
extends Node

const PATH := "user://ndf_history.json"
var records: Array = []
var load_recovered := false
var path := PATH


func _ready() -> void:
	load_history()


func load_history() -> void:
	var primary_exists := FileAccess.file_exists(path)
	var raw := JsonFile.read(path, {"schema": 1, "records": []})
	load_recovered = primary_exists and raw.get("records", []).is_empty() and FileAccess.file_exists(path + ".bak")
	records = []
	for item in raw.get("records", []):
		if item is Dictionary and str(item.get("match_id", "")) != "" and str(item.get("integrity", "")) != "":
			records.append(item)
	records.sort_custom(func(a: Dictionary, b: Dictionary): return str(a.get("date_utc", "")) > str(b.get("date_utc", "")))


func append_result(summary: Dictionary) -> bool:
	var match_id := str(summary.get("match_id", ""))
	if match_id.is_empty() or summary.get("status") not in ["finished", "interrupted"]:
		return false
	for record in records:
		if str(record.get("match_id", "")) == match_id:
			return false
	records.push_front(summary.duplicate(true))
	if records.size() > 200:
		records.resize(200)
	return JsonFile.write(path, {"schema": 1, "records": records}) == OK


func best(mode: String = "", difficulty: String = "") -> int:
	var result := 0
	for record in records:
		if not bool(record.get("ranked", false)):
			continue
		if mode != "" and record.get("mode") != mode:
			continue
		if difficulty != "" and record.get("difficulty") != difficulty:
			continue
		result = maxi(result, int(record.get("team_score", 0)))
	return result


func export_json(destination: String) -> Error:
	return JsonFile.write(destination, {"schema": 1, "records": records})


func clear() -> bool:
	records.clear()
	return JsonFile.write(path, {"schema": 1, "records": []}) == OK
