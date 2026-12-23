class_name HUDOverlay
extends Control

const SEASON_NAMES := {"spring": "Primavera", "summer": "Verão", "autumn": "Outono", "winter": "Inverno"}
const WEATHER_NAMES := {"clear": "Céu limpo", "partly_cloudy": "Poucas nuvens", "overcast": "Nublado", "fog": "Neblina", "light_rain": "Garoa", "heavy_rain": "Chuva forte", "storm": "Tempestade", "snow": "Neve", "blizzard": "Nevasca"}
const MOON_NAMES := {"new": "Lua nova", "waxing_crescent": "Lua crescente", "first_quarter": "Quarto crescente", "waxing_gibbous": "Crescente gibosa", "full": "Lua cheia", "waning_gibbous": "Minguante gibosa", "last_quarter": "Quarto minguante", "waning_crescent": "Lua minguante"}

var session: GameSession
var local_id := ""
var player: SurvivorController
var prompt := ""
var message := ""
var message_left := 0.0
var high_contrast := false
var show_fps := false
var _fps: Label
var _hp: ProgressBar
var _stamina: ProgressBar
var _hunger: ProgressBar
var _vitals: Label
var _weapon: Label
var _score: Label
var _world: Label
var _partner: Label
var _prompt: Label
var _message: Label
var _crosshair: Label


func build(game: GameSession, id: String, controller: SurvivorController) -> void:
	session = game
	local_id = id
	player = controller
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(PRESET_TOP_LEFT)
	size = get_viewport().get_visible_rect().size
	get_viewport().size_changed.connect(func():
		if is_inside_tree(): size = get_viewport().get_visible_rect().size
	)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hp = _bar(Color("b84d42"), Vector2(24, 58))
	_stamina = _bar(Color("c6ae62"), Vector2(24, 84))
	_hunger = _bar(Color("6e9a67"), Vector2(24, 110))
	_label(Vector2(280, 52), 14).text = "HP"
	_label(Vector2(280, 78), 14).text = "STAMINA"
	_label(Vector2(280, 104), 14).text = "FOME"
	_vitals = _label(Vector2(24, 20), 22)
	_fps = _label(Vector2(24, 138), 20)
	_fps.add_theme_color_override("font_color", Color("ffd83d"))
	_fps.add_theme_color_override("font_outline_color", Color.BLACK)
	_fps.add_theme_constant_override("outline_size", 6)
	_fps.visible = show_fps
	_weapon = _label(Vector2(24, -72), 21)
	_weapon.set_anchors_and_offsets_preset(PRESET_BOTTOM_LEFT)
	_weapon.offset_left = 24
	_weapon.offset_right = 430
	_weapon.offset_top = -72
	_weapon.offset_bottom = -24
	_score = _label(Vector2(0, 20), 24)
	_score.set_anchors_and_offsets_preset(PRESET_CENTER_TOP)
	_score.offset_left = -160
	_score.offset_right = 160
	_score.offset_top = 20
	_score.offset_bottom = 56
	_score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_world = _label(Vector2(-330, 20), 18)
	_world.set_anchors_and_offsets_preset(PRESET_TOP_RIGHT)
	_world.offset_left = -330
	_world.offset_right = -20
	_world.offset_top = 20
	_world.offset_bottom = 80
	_world.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_partner = _label(Vector2(-330, 86), 17)
	_partner.set_anchors_and_offsets_preset(PRESET_TOP_RIGHT)
	_partner.offset_left = -330
	_partner.offset_right = -20
	_partner.offset_top = 86
	_partner.offset_bottom = 140
	_partner.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_prompt = _label(Vector2(0, -130), 20)
	_prompt.set_anchors_and_offsets_preset(PRESET_CENTER_BOTTOM)
	_prompt.offset_left = -320
	_prompt.offset_right = 320
	_prompt.offset_top = -130
	_prompt.offset_bottom = -60
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message = _label(Vector2(0, 115), 22)
	_message.set_anchors_and_offsets_preset(PRESET_CENTER_TOP)
	_message.offset_left = -350
	_message.offset_right = 350
	_message.offset_top = 115
	_message.offset_bottom = 155
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_crosshair = _label(Vector2(-20, -20), 28)
	_crosshair.set_anchors_and_offsets_preset(PRESET_CENTER)
	_crosshair.offset_left = -20
	_crosshair.offset_right = 20
	_crosshair.offset_top = -20
	_crosshair.offset_bottom = 20
	_crosshair.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_crosshair.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_crosshair.text = "·"


## Touch layout: the bottom-left corner belongs to the analog stick and the top-right
## corner to the system buttons, so the weapon and clock labels move out of the way.
func set_touch_mode(enabled: bool) -> void:
	if not enabled: return
	_weapon.set_anchors_preset(PRESET_TOP_LEFT)
	_weapon.position = Vector2(24, 170 if show_fps else 134)
	_weapon.size = Vector2(420, 32)
	_weapon.add_theme_font_size_override("font_size", 18)
	_world.offset_top = 84
	_world.offset_bottom = 140
	_partner.offset_top = 144
	_partner.offset_bottom = 196
	_prompt.offset_top = -190
	_prompt.offset_bottom = -150


func _label(pos: Vector2, font_size: int) -> Label:
	var label := Label.new()
	label.position = pos
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", Color("f2ecd9") if not high_contrast else Color.WHITE)
	label.add_theme_color_override("font_shadow_color", Color("07100d"))
	label.add_theme_constant_override("shadow_offset_x", 2)
	label.add_theme_constant_override("shadow_offset_y", 2)
	add_child(label)
	return label


func _bar(color: Color, pos: Vector2) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.position = pos
	bar.size = Vector2(245, 16)
	bar.max_value = 100
	bar.show_percentage = false
	bar.add_theme_stylebox_override("background", _style(Color("17211e")))
	bar.add_theme_stylebox_override("fill", _style(color))
	add_child(bar)
	return bar


func _style(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.corner_radius_top_left = 3
	style.corner_radius_top_right = 3
	style.corner_radius_bottom_left = 3
	style.corner_radius_bottom_right = 3
	return style


func _process(delta: float) -> void:
	if session == null or not session.players.has(local_id) or not is_instance_valid(player): return
	var state: PlayerState = session.players[local_id]
	_hp.value = state.hp
	_stamina.value = state.stamina
	_hunger.value = state.hunger
	_vitals.text = "%s  ·  HP %d  ·  Vidas %s" % [state.display_name, ceili(state.hp), "◆".repeat(state.lives) + "◇".repeat(3 - state.lives)]
	if state.state == "respawning": _vitals.text += " · Retorno em %d s" % ceili(state.respawn_left)
	if state.state == "eliminated": _vitals.text = "ELIMINADO · Modo espectador"
	var magazine: int = int(state.inventory.magazines.get(player.equipped, 0))
	_weapon.text = "%s · %s" % [session.weapons.get(player.equipped, {}).get("name", player.equipped), ("%d cartuchos" % magazine) if session.weapons.get(player.equipped, {}).get("kind") == "firearm" else "Corpo a corpo"]
	_score.text = "SCORE  %06d" % session.score.team_score()
	var phase: String = WorldClock.MOON_PHASES[session.clock.moon_phase]
	_world.text = "%02d:%02d · Dia %d\n%s · %s · %s" % [floori(session.clock.hours), floori(fposmod(session.clock.hours, 1.0) * 60), session.clock.day_index + 1, SEASON_NAMES.get(session.clock.season, session.clock.season), WEATHER_NAMES.get(session.clock.weather, session.clock.weather), MOON_NAMES.get(phase, phase)]
	_partner.text = ""
	for id in session.players:
		if id == local_id: continue
		var other: PlayerState = session.players[id]
		_partner.text = "%s · HP %d · %s · %s" % [other.display_name, ceili(other.hp), "◆".repeat(other.lives), other.state]
	_prompt.text = prompt
	var firearm: bool = session.weapons.get(player.equipped, {}).get("kind") == "firearm"
	_crosshair.visible = player.aiming or (firearm and InputBindings.is_touch_device())
	_crosshair.text = "+" if player.aiming else "·"
	_crosshair.offset_left = player.aim_offset.x - 20
	_crosshair.offset_right = player.aim_offset.x + 20
	_crosshair.offset_top = player.aim_offset.y - 20
	_crosshair.offset_bottom = player.aim_offset.y + 20
	_fps.visible = show_fps
	_fps.text = "%d FPS" % Engine.get_frames_per_second()
	message_left = maxf(0.0, message_left - delta)
	_message.text = message if message_left > 0.0 else ""


func notify(text: String) -> void:
	message = text
	message_left = 3.5
