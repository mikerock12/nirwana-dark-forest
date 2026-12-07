class_name MatchRules
extends RefCounted

const PROTOCOL_VERSION := 1
const RULES_VERSION := "1.0.0"
const CONTENT_VERSION := "forest-1"
const DEFAULT_PORT := 24560
const DISCOVERY_PORT := 24561
const MAX_PLAYERS := 2
const MAX_HP := 100.0
const TOTAL_LIVES := 3
const RESPAWN_SECONDS := 5.0
const SPAWN_INVULNERABILITY := 3.0
const RECONNECT_GRACE_SECONDS := 45.0


static func defaults() -> Dictionary:
	return {
		"mode": "solo",
		"difficulty": "normal",
		"day_minutes": 24,
		"season": "random",
		"season_cycle": true,
		"friendly_fire": false,
		"start_hour": 17.0,
		"moon_phase": 4,
		"ranked": true,
	}


static func validated(raw: Dictionary) -> Dictionary:
	var result := defaults()
	result["mode"] = "coop" if raw.get("mode") == "coop" else "solo"
	result["difficulty"] = str(raw.get("difficulty", "normal")) if str(raw.get("difficulty", "normal")) in ["easy", "normal", "hard"] else "normal"
	result["day_minutes"] = clampi(int(raw.get("day_minutes", 24)), 15, 30)
	result["season_cycle"] = bool(raw.get("season_cycle", true))
	result["friendly_fire"] = bool(raw.get("friendly_fire", false))
	result["ranked"] = bool(raw.get("ranked", true))
	result["start_hour"] = clampf(float(raw.get("start_hour", 18.0)), 0.0, 23.99)
	result["moon_phase"] = clampi(int(raw.get("moon_phase", 4)), 0, 7)
	var season := str(raw.get("season", "random"))
	result["season"] = season if season in ["random", "spring", "summer", "autumn", "winter"] else "random"
	return result
