class_name PlayerState
extends RefCounted

var player_id := ""
var display_name := "Sobrevivente"
var character := "male"
var hp := MatchRules.MAX_HP
var lives := MatchRules.TOTAL_LIVES
var stamina := 100.0
var hunger := 100.0
var state := "alive"
var respawn_left := 0.0
var invulnerable_left := 0.0
var connected := true
var abandoned := false
var deaths := 0
var damage_received := 0.0
var supplies_used := 0
var last_death_cause := ""
var inventory := InventoryModel.new()


func _init(id: String = "", profile_name: String = "Sobrevivente", model: String = "male") -> void:
	player_id = id
	display_name = profile_name
	character = model


func tick(delta: float) -> String:
	if state == "respawning":
		respawn_left = maxf(0.0, respawn_left - delta)
		if respawn_left == 0.0:
			respawn()
			return "respawned"
	if state != "alive":
		return ""
	invulnerable_left = maxf(0.0, invulnerable_left - delta)
	hunger = maxf(0.0, hunger - delta * 0.055)
	return ""


func damage(amount: float, cause: String) -> bool:
	if state != "alive" or not connected or invulnerable_left > 0.0 or not is_finite(amount) or amount <= 0.0:
		return false
	hp = maxf(0.0, hp - amount)
	damage_received += amount
	last_death_cause = cause
	if hp == 0.0:
		die(cause)
	return true


func die(cause: String) -> bool:
	if state != "alive" or lives <= 0:
		return false
	hp = 0.0
	lives -= 1
	deaths += 1
	last_death_cause = cause
	state = "respawning" if lives > 0 else "eliminated"
	respawn_left = MatchRules.RESPAWN_SECONDS if lives > 0 else 0.0
	return true


func respawn() -> bool:
	if state != "respawning" or lives <= 0:
		return false
	hp = MatchRules.MAX_HP
	stamina = 100.0
	state = "alive"
	respawn_left = 0.0
	invulnerable_left = MatchRules.SPAWN_INVULNERABILITY
	return true


func heal(amount: float, food: float = 0.0) -> bool:
	if state != "alive" or amount < 0.0 or food < 0.0:
		return false
	var changed := hp < MatchRules.MAX_HP or hunger < 100.0
	hp = minf(MatchRules.MAX_HP, hp + amount)
	hunger = minf(100.0, hunger + food)
	if changed:
		supplies_used += 1
	return changed


func cancel_spawn_protection() -> void:
	invulnerable_left = 0.0


func serialize() -> Dictionary:
	return {
		"player_id": player_id, "display_name": display_name, "character": character,
		"hp": hp, "lives": lives, "stamina": stamina, "hunger": hunger,
		"state": state, "respawn_left": respawn_left, "invulnerable_left": invulnerable_left,
		"connected": connected, "abandoned": abandoned, "deaths": deaths,
		"damage_received": damage_received, "supplies_used": supplies_used,
		"last_death_cause": last_death_cause, "inventory": inventory.serialize(),
	}
