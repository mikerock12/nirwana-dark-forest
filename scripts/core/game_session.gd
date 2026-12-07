class_name GameSession
extends RefCounted

signal player_respawned(player_id: String)
signal player_died(player_id: String, cause: String)
signal finished(summary: Dictionary)
signal item_transaction(item_id: String, player_id: String, collected: bool)

var match_id := ""
var world_seed := 0
var rules: Dictionary = {}
var players: Dictionary = {}
var clock := WorldClock.new()
var score := ScoreService.new()
var items: Dictionary = {}
var weapons: Dictionary = {}
var catalog: Dictionary = {}
var started := false
var ended := false
var summary: Dictionary = {}
var _item_counter := 0
var _cooldowns: Dictionary = {}
var _reloads: Dictionary = {}


func _init() -> void:
	weapons = _read_catalog("res://data/weapons.json")
	catalog = _read_catalog("res://data/items.json")


func begin(seed_value: int, selected_rules: Dictionary, participants: Array) -> void:
	world_seed = seed_value
	rules = MatchRules.validated(selected_rules)
	match_id = "ndf-%d-%d" % [seed_value, Time.get_ticks_usec()]
	clock.configure(seed_value, rules)
	players.clear()
	score = ScoreService.new()
	items.clear()
	_cooldowns.clear()
	_reloads.clear()
	_item_counter = 0
	ended = false
	started = true
	summary.clear()
	for participant in participants:
		var id := str(participant.get("id", ""))
		if id.is_empty() or players.has(id):
			continue
		var player := PlayerState.new(id, str(participant.get("name", "Sobrevivente")), str(participant.get("character", "male")))
		player.inventory.add_item("knife", 1, catalog)
		player.inventory.add_item("bandage", 1, catalog)
		player.inventory.add_item("water", 1, catalog)
		players[id] = player
		score.register_player(id)
		_cooldowns[id] = 0.0


func tick(delta: float) -> void:
	if not started or ended or not is_finite(delta) or delta <= 0.0:
		return
	clock.tick(delta)
	var any_alive := false
	for id in players:
		var player: PlayerState = players[id]
		var event := player.tick(delta)
		if event == "respawned":
			player_respawned.emit(id)
		if player.state == "alive" and player.connected:
			any_alive = true
		_cooldowns[id] = maxf(0.0, float(_cooldowns.get(id, 0.0)) - delta)
		_tick_reload(id, delta)
	score.tick(delta, any_alive)


func apply_damage(player_id: String, amount: float, cause: String) -> bool:
	if ended or not players.has(player_id):
		return false
	var player: PlayerState = players[player_id]
	var applied := player.damage(amount, cause)
	if applied and player.hp == 0.0:
		_drop_backpack(player_id)
		player_died.emit(player_id, cause)
		if _all_eliminated():
			finish("Todos os sobreviventes esgotaram suas vidas")
	return applied


func _all_eliminated() -> bool:
	for player in players.values():
		if player.state != "eliminated":
			return false
	return not players.is_empty()


func attack(player_id: String, weapon_id: String) -> Dictionary:
	if ended or not players.has(player_id) or not weapons.has(weapon_id):
		return {}
	var player: PlayerState = players[player_id]
	if player.state != "alive" or not player.connected or float(_cooldowns.get(player_id, 0.0)) > 0.0 or _reloads.has(player_id):
		return {}
	if player.inventory.count_item(weapon_id) < 1:
		return {}
	var weapon: Dictionary = weapons[weapon_id]
	if weapon["kind"] == "firearm":
		var loaded := int(player.inventory.magazines.get(weapon_id, 0))
		if loaded <= 0:
			return {}
		player.inventory.magazines[weapon_id] = loaded - 1
		score.register_shot(player_id, false)
	_cooldowns[player_id] = float(weapon["cooldown"])
	player.cancel_spawn_protection()
	return weapon.duplicate(true)


func begin_reload(player_id: String, weapon_id: String) -> bool:
	if not players.has(player_id) or not weapons.has(weapon_id) or _reloads.has(player_id):
		return false
	var player: PlayerState = players[player_id]
	var weapon: Dictionary = weapons[weapon_id]
	if player.state != "alive" or weapon["kind"] != "firearm" or player.inventory.count_item(weapon_id) < 1:
		return false
	var ammo := str(weapon["ammo"])
	var loaded := int(player.inventory.magazines.get(weapon_id, 0))
	if loaded >= int(weapon["magazine"]) or player.inventory.count_item(ammo) < 1:
		return false
	_reloads[player_id] = {"weapon": weapon_id, "left": float(weapon["reload"])}
	return true


func _tick_reload(player_id: String, delta: float) -> void:
	if not _reloads.has(player_id):
		return
	_reloads[player_id]["left"] = float(_reloads[player_id]["left"]) - delta
	if float(_reloads[player_id]["left"]) > 0.0:
		return
	var weapon_id := str(_reloads[player_id]["weapon"])
	_reloads.erase(player_id)
	if not players.has(player_id):
		return
	var player: PlayerState = players[player_id]
	if player.state != "alive" or player.inventory.count_item(weapon_id) < 1:
		return
	var weapon: Dictionary = weapons[weapon_id]
	var loaded := int(player.inventory.magazines.get(weapon_id, 0))
	var needed := int(weapon["magazine"]) - loaded
	var available := player.inventory.count_item(str(weapon["ammo"]))
	var moved := mini(needed, available)
	if player.inventory.remove_item(str(weapon["ammo"]), moved):
		player.inventory.magazines[weapon_id] = loaded + moved


func register_hit(enemy_id: String, player_id: String, damage: float, max_hp: float) -> void:
	if ended or not players.has(player_id):
		return
	score.register_damage(enemy_id, player_id, damage, score.active_seconds)


func register_monster_death(enemy_id: String, enemy_type: String, max_hp: float, environmental: bool = false) -> bool:
	if ended:
		return false
	var points := 100
	if enemy_type.contains("vampire"): points = 250
	elif enemy_type.contains("witch"): points = 300
	elif enemy_type.contains("werewolf"): points = 350
	elif enemy_type.contains("brute"): points = 150
	return score.register_monster_death(enemy_id, points, max_hp, environmental)


func spawn_item(item_id: String, count: int, position: Vector3 = Vector3.ZERO) -> String:
	if not catalog.has(item_id) or count <= 0:
		return ""
	_item_counter += 1
	var instance_id := "item-%s-%d" % [match_id, _item_counter]
	items[instance_id] = {"item_id": item_id, "count": count, "position": position, "expires": 900.0}
	return instance_id


func collect_item(instance_id: String, player_id: String) -> bool:
	if ended or not items.has(instance_id) or not players.has(player_id):
		return false
	var player: PlayerState = players[player_id]
	if player.state != "alive" or not player.connected:
		return false
	var drop: Dictionary = items[instance_id]
	var before := int(drop["count"])
	var remaining := player.inventory.add_item(str(drop["item_id"]), before, catalog)
	if remaining == before:
		return false
	if remaining == 0:
		items.erase(instance_id)
	else:
		drop["count"] = remaining
	var weapon_id := str(drop["item_id"])
	if weapons.has(weapon_id) and weapons[weapon_id]["kind"] == "firearm" and not player.inventory.magazines.has(weapon_id):
		player.inventory.magazines[weapon_id] = int(weapons[weapon_id]["magazine"])
	item_transaction.emit(instance_id, player_id, true)
	return true


func drop_item(player_id: String, item_id: String, count: int, position: Vector3) -> String:
	if not players.has(player_id):
		return ""
	var dropped: Dictionary = players[player_id].inventory.drop(item_id, count)
	if dropped.is_empty():
		return ""
	return spawn_item(item_id, count, position)


func consume_item(player_id: String, item_id: String) -> bool:
	if not players.has(player_id):
		return false
	var player: PlayerState = players[player_id]
	var effect := player.inventory.consume(item_id, catalog)
	if effect.is_empty():
		return false
	return player.heal(float(effect["hp"]), float(effect["hunger"]))


func cook(player_id: String, near_fire: bool) -> bool:
	return players.has(player_id) and players[player_id].inventory.cook_meat(catalog, near_fire)


func give_item(player_id: String, item_id: String, count: int) -> bool:
	if not players.has(player_id):
		return false
	var added: int = players[player_id].inventory.add_item(item_id, count, catalog)
	if added < count and weapons.has(item_id) and weapons[item_id]["kind"] == "firearm":
		players[player_id].inventory.magazines[item_id] = int(weapons[item_id]["magazine"])
	return added < count


func _drop_backpack(player_id: String) -> void:
	var player: PlayerState = players[player_id]
	for slot in player.inventory.slots:
		if slot.is_empty() or slot.get("id") == "knife":
			continue
		var item_id := str(slot["id"])
		var count := int(slot["count"])
		if weapons.has(item_id):
			continue
		if catalog[item_id].get("type") == "ammo":
			count = int(count / 2)
		if count > 0:
			spawn_item(item_id, count)
			player.inventory.remove_item(item_id, count)


func finish(reason: String, completed: bool = true) -> bool:
	if ended or not started:
		return false
	ended = true
	var player_results: Dictionary = {}
	for id in players:
		var player: PlayerState = players[id]
		player_results[id] = {
			"name": player.display_name, "character": player.character, "lives": player.lives,
			"deaths": player.deaths, "damage_received": player.damage_received,
			"supplies_used": player.supplies_used, "last_death_cause": player.last_death_cause,
			"accuracy": score.accuracy(id), "statistics": score.statistics.get(id, {}),
		}
	summary = {
		"match_id": match_id, "seed": world_seed, "rules_version": MatchRules.RULES_VERSION,
		"date_utc": Time.get_datetime_string_from_system(true), "mode": rules["mode"],
		"difficulty": rules["difficulty"], "day_minutes": rules["day_minutes"],
		"duration": clock.elapsed, "team_score": score.team_score(),
		"players": player_results, "reason": reason, "status": "finished" if completed else "interrupted",
		"ranked": rules["ranked"] and completed,
	}
	var canonical := JSON.stringify(summary, "", true)
	summary["integrity"] = canonical.sha256_text()
	finished.emit(summary)
	return true


func _read_catalog(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}
