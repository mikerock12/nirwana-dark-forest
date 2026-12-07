class_name ScoreService
extends RefCounted

var monster_points := 0
var active_seconds := 0.0
var kills: Dictionary = {}
var statistics: Dictionary = {}
var processed_deaths: Dictionary = {}
var contributions: Dictionary = {}


func register_player(player_id: String) -> void:
	statistics[player_id] = {"kills": 0, "assists": 0, "combat_points": 0, "shots": 0, "hits": 0}


func tick(delta: float, any_alive: bool) -> void:
	if any_alive and is_finite(delta) and delta > 0.0:
		active_seconds += delta


func register_shot(player_id: String, hit: bool) -> void:
	if not statistics.has(player_id):
		register_player(player_id)
	statistics[player_id]["shots"] += 1
	if hit:
		statistics[player_id]["hits"] += 1


func register_damage(event_id: String, player_id: String, amount: float, now: float) -> void:
	if amount <= 0.0 or not is_finite(amount) or not statistics.has(player_id):
		return
	if not contributions.has(event_id):
		contributions[event_id] = {}
	var previous := float(contributions[event_id].get(player_id, {}).get("amount", 0.0))
	contributions[event_id][player_id] = {"amount": previous + amount, "time": now}


func register_monster_death(event_id: String, score: int, max_hp: float, environmental: bool = false) -> bool:
	if processed_deaths.has(event_id) or event_id.is_empty():
		return false
	processed_deaths[event_id] = true
	var recent: Dictionary = {}
	for player_id in contributions.get(event_id, {}):
		var hit: Dictionary = contributions[event_id][player_id]
		if active_seconds - float(hit["time"]) <= 10.0:
			recent[player_id] = float(hit["amount"])
	var killer := ""
	var highest := 0.0
	for player_id in recent:
		var amount: float = recent[player_id]
		if amount > highest or (amount == highest and str(player_id) < killer):
			highest = amount
			killer = str(player_id)
	if environmental and highest < max_hp * 0.25:
		contributions.erase(event_id)
		return true
	if killer != "":
		statistics[killer]["kills"] += 1
		statistics[killer]["combat_points"] += score
		monster_points += score
		for player_id in recent:
			if player_id != killer:
				statistics[player_id]["assists"] += 1
	contributions.erase(event_id)
	return true


func team_score() -> int:
	return monster_points + floori(active_seconds)


func accuracy(player_id: String) -> float:
	if not statistics.has(player_id) or int(statistics[player_id]["shots"]) == 0:
		return 0.0
	return float(statistics[player_id]["hits"]) / float(statistics[player_id]["shots"])


func serialize() -> Dictionary:
	return {"monster_points": monster_points, "active_seconds": active_seconds, "team_score": team_score(), "statistics": statistics.duplicate(true)}
