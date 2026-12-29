class_name SettingsStore
extends Node

const PATH := "user://ndf_settings.json"
var values: Dictionary = {}
var save_error := ""


func _ready() -> void:
	load_settings()


func defaults() -> Dictionary:
	return {
		"schema": 2, "profile_name": "Sobrevivente", "language": "pt_BR",
		"master": 0.9, "music": 0.65, "sfx": 0.9, "ambience": 0.8, "voice": 0.9,
		"fullscreen": false, "resolution": "1280x720", "quality": "medium",
		"fps_limit": 60, "render_scale": 1.0, "vsync": true, "show_fps": false,
		"bloom_enabled": false, "color_grading_enabled": true,
		"foliage_wind_enabled": true, "impostors_enabled": true,
		"volumetric_beam_enabled": true, "dynamic_resolution": false,
		"mouse_sensitivity": 0.0022, "pad_sensitivity": 2.2, "fov": 68.0,
		"camera_smoothing": 12.0, "shoulder": 1, "deadzone": 0.18,
		"hud_scale": 1.0, "high_contrast": false, "reduce_flashes": false,
		"reduce_shake": false, "reduced_blood": false, "aim_assist": true,
		"haptics": true, "touch_size": 1.0, "touch_look": 1.0, "touch_opacity": 0.65,
		"left_handed": false, "touch_layout": {}, "key_bindings": {}, "tutorial_seen": false,
	}


func load_settings() -> void:
	values = _sanitized(JsonFile.read(PATH, defaults()))


func _sanitized(raw: Dictionary) -> Dictionary:
	var result := defaults()
	for key in result:
		if raw.has(key) and typeof(raw[key]) == typeof(result[key]):
			result[key] = raw[key]
	for key in ["master", "music", "sfx", "ambience", "voice", "render_scale", "touch_opacity"]:
		result[key] = clampf(float(result[key]), 0.0 if key != "render_scale" else 0.5, 1.0)
	result["mouse_sensitivity"] = clampf(float(result["mouse_sensitivity"]), 0.0003, 0.008)
	result["pad_sensitivity"] = clampf(float(result["pad_sensitivity"]), 0.4, 5.0)
	result["fov"] = clampf(float(result["fov"]), 55.0, 95.0)
	result["fps_limit"] = clampi(int(result["fps_limit"]), 0, 240)
	result["deadzone"] = clampf(float(result["deadzone"]), 0.05, 0.5)
	result["touch_size"] = clampf(float(result["touch_size"]), 0.7, 1.5)
	result["touch_look"] = clampf(float(result["touch_look"]), 0.3, 2.5)
	result["hud_scale"] = clampf(float(result["hud_scale"]), 0.75, 1.5)
	result["profile_name"] = str(result["profile_name"]).strip_edges().left(24)
	if result["profile_name"].is_empty(): result["profile_name"] = "Sobrevivente"
	if result["quality"] not in ["low", "medium", "high"]: result["quality"] = "medium"
	return result


func set_value(key: String, value: Variant) -> bool:
	if not defaults().has(key):
		return false
	values[key] = value
	values = _sanitized(values)
	save_error = ""
	var result := JsonFile.write(PATH, values)
	if result != OK:
		save_error = error_string(result)
	return result == OK


func save() -> bool:
	values = _sanitized(values)
	return JsonFile.write(PATH, values) == OK


func apply() -> void:
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if values["fullscreen"] else DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if bool(values.get("vsync", true)) else DisplayServer.VSYNC_DISABLED)
		if is_inside_tree() and get_viewport() != null:
			get_viewport().scaling_3d_scale = clampf(float(values.get("render_scale", 1.0)), 0.5, 1.0)
	Engine.max_fps = int(values["fps_limit"])
	Engine.physics_ticks_per_second = 60
	for i in AudioServer.bus_count:
		var bus := AudioServer.get_bus_name(i)
		var key := bus.to_lower()
		if values.has(key):
			AudioServer.set_bus_volume_db(i, linear_to_db(maxf(0.0001, float(values[key]))))
