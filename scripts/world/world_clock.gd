class_name WorldClock
extends RefCounted

const SEASONS := ["spring", "summer", "autumn", "winter"]
const MOON_PHASES := ["new", "waxing_crescent", "first_quarter", "waxing_gibbous", "full", "waning_gibbous", "last_quarter", "waning_crescent"]
const WEATHER := ["clear", "partly_cloudy", "overcast", "fog", "light_rain", "heavy_rain", "storm", "snow", "blizzard"]

var day_minutes := 24
var day_index := 0
var hours := 18.0
var elapsed := 0.0
var season := "autumn"
var season_cycle := true
var moon_phase := 4
var weather := "overcast"
var previous_weather := "overcast"
var weather_transition := 1.0
var transition_seconds := 35.0
var wind := 0.3
var lightning_id := 0
var ranked := true
var _weather_left := 150.0
var _rng := RandomNumberGenerator.new()


func configure(seed_value: int, rules: Dictionary) -> void:
	_rng.seed = seed_value ^ 0x4f1bbcdc
	day_minutes = clampi(int(rules.get("day_minutes", 24)), 15, 30)
	hours = clampf(float(rules.get("start_hour", 18.0)), 0.0, 23.99)
	season_cycle = bool(rules.get("season_cycle", true))
	ranked = bool(rules.get("ranked", true))
	moon_phase = clampi(int(rules.get("moon_phase", 4)), 0, 7)
	var selected := str(rules.get("season", "random"))
	season = SEASONS[_rng.randi_range(0, 3)] if selected == "random" else selected
	weather = _choose_weather()
	previous_weather = weather


func tick(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	elapsed += delta
	var previous_day := day_index
	hours += delta * 24.0 / float(day_minutes * 60)
	while hours >= 24.0:
		hours -= 24.0
		day_index += 1
		moon_phase = (moon_phase + 1) % 8
	if season_cycle:
		season = SEASONS[(int(day_index / 7) + SEASONS.find(season) - int(previous_day / 7)) % 4] if day_index != previous_day else season
	_weather_left -= delta
	if _weather_left <= 0.0 and weather_transition >= 1.0:
		_transition_weather()
	if weather_transition < 1.0:
		weather_transition = minf(1.0, weather_transition + delta / transition_seconds)
	if weather == "storm" and _rng.randf() < delta * 0.025:
		lightning_id += 1


func _transition_weather() -> void:
	previous_weather = weather
	weather = _choose_weather()
	weather_transition = 0.0
	transition_seconds = _rng.randf_range(20.0, 90.0)
	_weather_left = _rng.randf_range(150.0, 360.0)
	wind = _rng.randf_range(0.1, 1.0)


func _choose_weather() -> String:
	var roll := _rng.randf()
	if season == "winter":
		if roll < 0.22: return "snow"
		if roll < 0.30: return "blizzard"
		if roll < 0.55: return "overcast"
		if roll < 0.68: return "fog"
	if season == "spring":
		if roll < 0.20: return "light_rain"
		if roll < 0.28: return "heavy_rain"
		if roll < 0.33: return "storm"
	elif season == "summer":
		if roll < 0.10: return "heavy_rain"
		if roll < 0.18: return "storm"
	else:
		if roll < 0.23: return "fog"
		if roll < 0.35: return "light_rain"
	if roll < 0.58: return "clear"
	if roll < 0.80: return "partly_cloudy"
	return "overcast"


func is_night() -> bool:
	return hours < 6.0 or hours >= 19.0


func daylight() -> float:
	return clampf(sin((hours - 6.0) / 24.0 * TAU) * 1.35 + 0.12, 0.0, 1.0)


func visibility_multiplier() -> float:
	match weather:
		"fog": return 0.48
		"heavy_rain", "storm", "snow": return 0.72
		"blizzard": return 0.40
		"light_rain": return 0.88
	return 1.0


func force_weather_for_qa(value: String) -> bool:
	if ranked or not WEATHER.has(value):
		return false
	previous_weather = weather
	weather = value
	weather_transition = 0.0
	return true


func snapshot() -> Dictionary:
	return {
		"day_minutes": day_minutes, "day_index": day_index, "hours": hours, "elapsed": elapsed,
		"season": season, "season_cycle": season_cycle, "moon_phase": moon_phase,
		"weather": weather, "previous_weather": previous_weather, "weather_transition": weather_transition,
		"transition_seconds": transition_seconds, "wind": wind, "lightning_id": lightning_id,
	}


func restore(data: Dictionary) -> void:
	day_index = maxi(0, int(data.get("day_index", day_index)))
	hours = clampf(float(data.get("hours", hours)), 0.0, 23.999)
	elapsed = maxf(0.0, float(data.get("elapsed", elapsed)))
	moon_phase = clampi(int(data.get("moon_phase", moon_phase)), 0, 7)
	season = str(data.get("season", season)) if str(data.get("season", season)) in SEASONS else season
	weather = str(data.get("weather", weather)) if str(data.get("weather", weather)) in WEATHER else weather
	previous_weather = str(data.get("previous_weather", previous_weather)) if str(data.get("previous_weather", previous_weather)) in WEATHER else previous_weather
	weather_transition = clampf(float(data.get("weather_transition", 1.0)), 0.0, 1.0)
	transition_seconds = clampf(float(data.get("transition_seconds", 35.0)), 20.0, 90.0)
	wind = clampf(float(data.get("wind", 0.3)), 0.0, 1.0)
	lightning_id = maxi(0, int(data.get("lightning_id", 0)))
