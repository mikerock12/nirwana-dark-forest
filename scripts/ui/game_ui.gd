class_name GameUI
extends CanvasLayer

signal start_solo(character: String, rules: Dictionary)
signal host_lan(profile: String, character: String, rules: Dictionary)
signal join_lan(address: String, profile: String, character: String)
signal discover_requested
signal lobby_ready(value: bool)
signal lobby_start
signal lobby_character(value: String)
signal pause_requested
signal resume_requested
signal menu_requested
signal restart_requested
signal settings_changed(key: String, value: Variant)
signal inventory_action(action: String, item_id: String, count: int)
signal export_requested
signal clear_history_requested
signal exit_requested

var root: Control
var hud: HUDOverlay
var touch: TouchControls
var controller: SurvivorController
var game: GameSession
var local_id := ""
var settings: Dictionary = {}
var history: HistoryStore
var _character := "male"
var _rules := MatchRules.defaults()
var _mode := "solo"
var _profile: LineEdit
var _address: LineEdit
var _room_list: ItemList
var _rooms: Array = []
var _inventory_panel: PanelContainer
var _pause_panel: PanelContainer
var _return := "menu"
var _screen := "menu"
var _remap_action := ""
var _remap_button: Button
var _title_font: Font = load("res://assets/fonts/Cinzel.ttf")
var _body_font: Font = load("res://assets/fonts/Inter.ttf")
var audio: AudioDirector
var _theme: Theme
var _backdrop: MenuBackdrop


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 10
	get_viewport().size_changed.connect(_resize)


func _resize() -> void:
	if is_instance_valid(root): root.size = get_viewport().get_visible_rect().size


func _base(dark: bool = true) -> Control:
	if is_instance_valid(root):
		var previous := root
		remove_child(previous)
		previous.queue_free()
	if dark:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		if not is_instance_valid(_backdrop):
			_backdrop = MenuBackdrop.new()
			add_child(_backdrop)
			move_child(_backdrop, 0)
		_backdrop.visible = true
		if not _in_match() and _mode != "results": _music("menu")
	elif is_instance_valid(_backdrop):
		_backdrop.visible = false
	root = Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = _ui_theme()
	add_child(root)
	root.set_anchors_preset(Control.PRESET_TOP_LEFT)
	root.size = get_viewport().get_visible_rect().size
	if dark:
		var shade := ColorRect.new()
		shade.color = Color(0.0, 0.02, 0.02, 0.25)
		shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(shade)
		shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return root


func _in_match() -> bool:
	return game != null and game.started and not game.ended


func _music(track: String) -> void:
	if audio: audio.play_music(track, 2.0)


func _touch_ui() -> bool:
	return InputBindings.is_touch_device()


func _box(title: String, width: float = 660.0, _scroll: bool = false) -> VBoxContainer:
	var view := get_viewport().get_visible_rect().size
	var panel_width := minf(width, view.x - 32.0)
	var center := CenterContainer.new()
	root.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = panel_width
	panel.add_theme_stylebox_override("panel", _panel_style())
	center.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]: margin.add_theme_constant_override("margin_" + side, 22)
	panel.add_child(margin)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 10)
	margin.add_child(outer)
	var label := Label.new()
	label.text = title
	label.add_theme_font_override("font", _title_font)
	label.add_theme_font_size_override("font_size", 30)
	label.add_theme_color_override("font_color", Color("ecdcb4"))
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	label.add_theme_constant_override("shadow_offset_y", 3)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	outer.add_child(label)
	var rule := ColorRect.new()
	rule.color = Color("a4532b")
	rule.custom_minimum_size = Vector2(120, 2)
	rule.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	outer.add_child(rule)
	# Every screen scrolls when it is taller than the device, so nothing falls off small phones.
	var scroller := ScrollContainer.new()
	scroller.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroller.custom_minimum_size.x = panel_width - 44.0
	outer.add_child(scroller)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroller.add_child(box)
	_fit_scroll(scroller, box, view.y - 150.0)
	panel.modulate.a = 0.0
	var tween := panel.create_tween()
	tween.tween_property(panel, "modulate:a", 1.0, 0.22)
	return box


func _fit_scroll(scroller: ScrollContainer, box: Control, max_height: float) -> void:
	# Wrapped labels only know their height after one layout pass at the final width.
	for i in 2:
		if not is_inside_tree(): return
		await get_tree().process_frame
	if not is_instance_valid(scroller) or not is_instance_valid(box): return
	scroller.custom_minimum_size.y = minf(box.get_combined_minimum_size().y, maxf(160.0, max_height))


func _panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.025, 0.05, 0.05, 0.9)
	style.border_color = Color("6b4a32")
	style.set_border_width_all(1)
	style.border_width_top = 3
	style.set_corner_radius_all(8)
	style.shadow_color = Color(0, 0, 0, 0.6)
	style.shadow_size = 24
	return style


func _button(parent: Container, text: String, callback: Callable, disabled: bool = false) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 50 if _touch_ui() else 42
	button.disabled = disabled
	button.pressed.connect(_click_sound.bind(text))
	button.pressed.connect(callback)
	if not _touch_ui(): button.mouse_entered.connect(_hover_sound)
	parent.add_child(button)
	return button


func _click_sound(text: String) -> void:
	if audio == null: return
	var back := text.begins_with("VOLTAR") or text.begins_with("FECHAR") or text.begins_with("SAIR") or text.begins_with("ABANDONAR")
	audio.play_ui("ui_back" if back else "ui_click", -4.0)


func _hover_sound() -> void:
	if audio: audio.play_ui("ui_hover", -14.0)


func _text(parent: Container, text: String, size_value: int = 16) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size_value)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	parent.add_child(label)
	return label


# ------------------------------------------------------------------ theme

func _ui_theme() -> Theme:
	if _theme: return _theme
	var t := Theme.new()
	t.default_font = _body_font
	t.default_font_size = 18 if _touch_ui() else 17
	t.set_color("font_color", "Label", Color("d8dccf"))
	t.set_color("font_shadow_color", "Label", Color(0, 0, 0, 0.55))
	t.set_constant("shadow_offset_y", "Label", 1)
	var normal := _style_box(Color(0.06, 0.11, 0.10, 0.92), Color("33493f"))
	var hover := _style_box(Color(0.15, 0.20, 0.16, 0.97), Color("c98a4b"))
	var pressed := _style_box(Color(0.42, 0.21, 0.11, 0.97), Color("f0b45a"))
	var disabled := _style_box(Color(0.05, 0.07, 0.07, 0.6), Color("25332d"))
	var focus := _style_box(Color(0, 0, 0, 0), Color("f0b45a"))
	focus.draw_center = false
	focus.set_border_width_all(2)
	for type in ["Button", "OptionButton", "MenuButton"]:
		t.set_stylebox("normal", type, normal)
		t.set_stylebox("hover", type, hover)
		t.set_stylebox("pressed", type, pressed)
		t.set_stylebox("disabled", type, disabled)
		t.set_stylebox("focus", type, focus)
		t.set_color("font_color", type, Color("ede7d7"))
		t.set_color("font_hover_color", type, Color("fff3ce"))
		t.set_color("font_pressed_color", type, Color.WHITE)
		t.set_color("font_focus_color", type, Color("fff3ce"))
		t.set_color("font_disabled_color", type, Color("6d7770"))
	var flat := _style_box(Color(0, 0, 0, 0), Color(0, 0, 0, 0))
	flat.content_margin_top = 10
	flat.content_margin_bottom = 10
	var flat_hover := _style_box(Color(1, 1, 1, 0.05), Color(0, 0, 0, 0))
	flat_hover.content_margin_top = 10
	flat_hover.content_margin_bottom = 10
	for type in ["CheckButton", "CheckBox"]:
		t.set_stylebox("normal", type, flat)
		t.set_stylebox("hover", type, flat_hover)
		t.set_stylebox("pressed", type, flat)
		t.set_stylebox("hover_pressed", type, flat_hover)
		t.set_stylebox("focus", type, focus)
		t.set_color("font_color", type, Color("d8dccf"))
		t.set_color("font_hover_color", type, Color("fff3ce"))
		t.set_color("font_pressed_color", type, Color("f7d9a0"))
		t.set_color("font_hover_pressed_color", type, Color("fff3ce"))
	var edit := _style_box(Color(0.02, 0.04, 0.04, 0.95), Color("3e5446"))
	edit.content_margin_top = 10
	edit.content_margin_bottom = 10
	t.set_stylebox("normal", "LineEdit", edit)
	t.set_stylebox("focus", "LineEdit", _style_box(Color(0.03, 0.06, 0.05, 0.98), Color("f0b45a")))
	t.set_color("font_color", "LineEdit", Color("f2ecd9"))
	t.set_color("font_placeholder_color", "LineEdit", Color("7e877f"))
	t.set_color("caret_color", "LineEdit", Color("f0b45a"))
	var track := StyleBoxFlat.new()
	track.bg_color = Color("1b2823")
	track.set_corner_radius_all(4)
	track.content_margin_top = 4
	track.content_margin_bottom = 4
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color("a4532b")
	fill.set_corner_radius_all(4)
	fill.content_margin_top = 4
	fill.content_margin_bottom = 4
	var fill_hi := fill.duplicate()
	fill_hi.bg_color = Color("c96a35")
	t.set_stylebox("slider", "HSlider", track)
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill_hi)
	var knob := _circle_texture(28 if _touch_ui() else 20, Color("f0d9a8"))
	t.set_icon("grabber", "HSlider", knob)
	t.set_icon("grabber_highlight", "HSlider", _circle_texture(28 if _touch_ui() else 20, Color("ffe7b8")))
	var bar := StyleBoxFlat.new()
	bar.bg_color = Color(0, 0, 0, 0.25)
	bar.set_corner_radius_all(5)
	bar.content_margin_left = 5 if _touch_ui() else 3
	bar.content_margin_right = 5 if _touch_ui() else 3
	var grab := StyleBoxFlat.new()
	grab.bg_color = Color("6b4a32")
	grab.set_corner_radius_all(5)
	var grab_hi := grab.duplicate()
	grab_hi.bg_color = Color("a4532b")
	t.set_stylebox("scroll", "VScrollBar", bar)
	t.set_stylebox("grabber", "VScrollBar", grab)
	t.set_stylebox("grabber_highlight", "VScrollBar", grab_hi)
	t.set_stylebox("grabber_pressed", "VScrollBar", grab_hi)
	var list := _style_box(Color(0.02, 0.04, 0.04, 0.9), Color("33493f"))
	t.set_stylebox("panel", "ItemList", list)
	t.set_stylebox("selected", "ItemList", _style_box(Color(0.42, 0.21, 0.11, 0.9), Color("f0b45a")))
	t.set_stylebox("selected_focus", "ItemList", _style_box(Color(0.42, 0.21, 0.11, 0.9), Color("f0b45a")))
	t.set_stylebox("hovered", "ItemList", _style_box(Color(1, 1, 1, 0.06), Color(0, 0, 0, 0)))
	t.set_color("font_color", "ItemList", Color("d8dccf"))
	t.set_constant("v_separation", "ItemList", 12 if _touch_ui() else 6)
	var popup := _style_box(Color(0.03, 0.06, 0.05, 0.98), Color("6b4a32"))
	t.set_stylebox("panel", "PopupMenu", popup)
	t.set_stylebox("hover", "PopupMenu", _style_box(Color(0.42, 0.21, 0.11, 0.9), Color(0, 0, 0, 0)))
	t.set_color("font_color", "PopupMenu", Color("e6e1d2"))
	t.set_color("font_hover_color", "PopupMenu", Color.WHITE)
	t.set_constant("v_separation", "PopupMenu", 16 if _touch_ui() else 8)
	t.set_stylebox("panel", "PopupPanel", popup)
	t.set_stylebox("panel", "AcceptDialog", popup)
	_theme = t
	return t


func _style_box(color: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	return style


func _circle_texture(diameter: int, color: Color) -> Texture2D:
	var image := Image.create(diameter, diameter, false, Image.FORMAT_RGBA8)
	var r := diameter * 0.5
	for y in diameter:
		for x in diameter:
			var d := Vector2(x + 0.5 - r, y + 0.5 - r).length()
			var a := clampf(r - d, 0.0, 1.0)
			var shade := color.darkened(0.25) if d > r - 3.0 else color
			image.set_pixel(x, y, Color(shade, a))
	return ImageTexture.create_from_image(image)


# ------------------------------------------------------------------ main menu

func show_menu() -> void:
	_mode = "menu"
	_screen = "menu"
	_base()
	_music("menu")
	var view := get_viewport().get_visible_rect().size
	var left := clampf(view.x * 0.07, 28.0, 140.0)
	var width := clampf(view.x * 0.34, 330.0, 480.0)
	var shade_gradient := Gradient.new()
	shade_gradient.colors = PackedColorArray([Color(0.0, 0.02, 0.03, 0.82), Color(0.0, 0.02, 0.03, 0.0)])
	var shade_texture := GradientTexture2D.new()
	shade_texture.gradient = shade_gradient
	shade_texture.width = 256
	shade_texture.height = 4
	var shade := TextureRect.new()
	shade.texture = shade_texture
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(shade)
	shade.position = Vector2.ZERO
	shade.size = Vector2(left + width + view.x * 0.18, view.y)
	var column := VBoxContainer.new()
	root.add_child(column)
	column.anchor_top = 0.0
	column.anchor_bottom = 1.0
	column.offset_left = left
	column.offset_right = left + width
	column.offset_top = 18
	column.offset_bottom = -18
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 4)
	var title := Label.new()
	title.text = "NIRWANA"
	title.add_theme_font_override("font", _title_font)
	title.add_theme_font_size_override("font_size", 66)
	title.add_theme_color_override("font_color", Color("efe3c2"))
	title.add_theme_color_override("font_shadow_color", Color(0.55, 0.12, 0.04, 0.55))
	title.add_theme_constant_override("shadow_offset_y", 0)
	title.add_theme_constant_override("shadow_outline_size", 14)
	column.add_child(title)
	var subtitle := Label.new()
	subtitle.text = "DARK FOREST"
	var spaced := FontVariation.new()
	spaced.base_font = _title_font
	spaced.spacing_glyph = 9
	subtitle.add_theme_font_override("font", spaced)
	subtitle.add_theme_font_size_override("font_size", 24)
	subtitle.add_theme_color_override("font_color", Color("c98a4b"))
	column.add_child(subtitle)
	var rule := ColorRect.new()
	rule.color = Color("a4532b")
	rule.custom_minimum_size = Vector2(220, 2)
	rule.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	column.add_child(rule)
	var tagline := Label.new()
	tagline.text = "A floresta muda. A noite observa. Sobreviva."
	tagline.add_theme_font_size_override("font_size", 16)
	tagline.add_theme_color_override("font_color", Color("aab4a8"))
	column.add_child(tagline)
	var gap := Control.new()
	gap.custom_minimum_size.y = 14
	column.add_child(gap)
	var entries := [
		["JOGAR SOLO", func(): show_setup("solo"), true],
		["CRIAR SALA LAN", func(): show_setup("host"), false],
		["ENCONTRAR / ENTRAR POR IP", func(): show_join(), false],
		["HISTÓRICO E RECORDES", show_history, false],
		["CONFIGURAÇÕES", func(): show_settings("menu"), false],
		["COMO JOGAR", show_tutorial, false],
		["CRÉDITOS", show_credits, false],
		["SAIR", func(): exit_requested.emit(), false],
	]
	var first: Button
	for entry in entries:
		var button := _menu_button(column, entry[0], entry[1], entry[2])
		if first == null: first = button
	var footer := Label.new()
	footer.text = "SMELLS LIKE TECH  ·  v%s" % str(ProjectSettings.get_setting("application/config/version"))
	footer.add_theme_font_size_override("font_size", 12)
	footer.add_theme_color_override("font_color", Color(0.75, 0.78, 0.72, 0.6))
	root.add_child(footer)
	footer.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	footer.offset_left = -320
	footer.offset_top = -34
	footer.offset_right = -20
	footer.offset_bottom = -12
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	column.modulate.a = 0.0
	column.position.x -= 26.0
	var tween := column.create_tween().set_parallel(true)
	tween.tween_property(column, "modulate:a", 1.0, 0.7).set_trans(Tween.TRANS_SINE)
	tween.tween_property(column, "position:x", column.position.x + 26.0, 0.7).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if first and not _touch_ui():
		(func(): if is_instance_valid(first) and first.is_inside_tree(): first.grab_focus()).call_deferred()


func _menu_button(parent: Container, text: String, callback: Callable, primary: bool) -> Button:
	var button := Button.new()
	button.text = text
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.custom_minimum_size.y = 50 if _touch_ui() else 44
	button.add_theme_font_size_override("font_size", 20 if primary else 18)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.64, 0.30, 0.14, 0.30) if primary else Color(0, 0, 0, 0.0)
	normal.border_color = Color("f0b45a") if primary else Color(0, 0, 0, 0)
	normal.border_width_left = 3
	normal.content_margin_left = 18
	var hover := StyleBoxFlat.new()
	hover.bg_color = Color(0.64, 0.30, 0.14, 0.38)
	hover.border_color = Color("f0b45a")
	hover.border_width_left = 4
	hover.content_margin_left = 24
	var pressed := hover.duplicate()
	pressed.bg_color = Color(0.64, 0.30, 0.14, 0.6)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("focus", hover)
	button.add_theme_color_override("font_color", Color("f2e6c8") if primary else Color("d7d9cf"))
	button.add_theme_color_override("font_hover_color", Color("fff3ce"))
	button.add_theme_color_override("font_focus_color", Color("fff3ce"))
	button.pressed.connect(_click_sound.bind(text))
	button.pressed.connect(callback)
	if not _touch_ui(): button.mouse_entered.connect(_hover_sound)
	parent.add_child(button)
	return button


func show_setup(mode: String) -> void:
	_mode = mode
	_screen = "setup"
	_rules = MatchRules.defaults()
	_rules["mode"] = "coop" if mode == "host" else "solo"
	_character = "male"
	_base()
	var box := _box("PREPARAR SOBREVIVÊNCIA")
	_text(box, "Perfil local")
	_profile = _edit(box, str(settings.get("profile_name", "Sobrevivente")), "Seu nome")
	_text(box, "Personagem · capacidades equivalentes")
	var characters := HBoxContainer.new()
	characters.add_theme_constant_override("separation", 10)
	box.add_child(characters)
	var group := ButtonGroup.new()
	for option in [["male", "HOMEM · BÁRBARO"], ["female", "MULHER · ROGUE"]]:
		var choice := _button(characters, option[1], func(): _character = option[0])
		choice.toggle_mode = true
		choice.button_group = group
		choice.button_pressed = _character == option[0]
		choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_text(box, "Dificuldade")
	var difficulty := OptionButton.new()
	for item in ["Fácil", "Normal", "Difícil"]: difficulty.add_item(item)
	difficulty.selected = 1
	difficulty.item_selected.connect(func(index: int): _rules["difficulty"] = ["easy", "normal", "hard"][index])
	box.add_child(difficulty)
	_text(box, "Duração do dia virtual: 15–30 minutos reais")
	var day := HSlider.new()
	day.min_value = 15
	day.max_value = 30
	day.step = 1
	day.value = 24
	var day_value := _text(box, "24 minutos")
	day.value_changed.connect(func(value: float): _rules["day_minutes"] = int(value); day_value.text = "%d minutos" % int(value))
	box.add_child(day)
	_text(box, "Estação inicial")
	var season := OptionButton.new()
	for item in ["Aleatória", "Primavera", "Verão", "Outono", "Inverno"]: season.add_item(item)
	season.item_selected.connect(func(index: int): _rules["season"] = ["random", "spring", "summer", "autumn", "winter"][index])
	box.add_child(season)
	if mode == "host":
		var friendly := CheckButton.new()
		friendly.text = "Fogo amigo (desligado por padrão)"
		friendly.toggled.connect(func(value: bool): _rules["friendly_fire"] = value)
		box.add_child(friendly)
	_button(box, "INICIAR SOLO" if mode == "solo" else "CRIAR SALA", func():
		if mode == "solo": start_solo.emit(_character, _rules)
		else: host_lan.emit(_profile.text, _character, _rules)
	)
	_button(box, "VOLTAR", show_menu)


func _edit(parent: Container, value: String, placeholder: String) -> LineEdit:
	var edit := LineEdit.new()
	edit.text = value
	edit.placeholder_text = placeholder
	edit.max_length = 64
	edit.custom_minimum_size.y = 38
	parent.add_child(edit)
	return edit


func show_join() -> void:
	_mode = "join"
	_screen = "join"
	_character = "female"
	_base()
	var box := _box("COOP LOCAL VIA WI-FI")
	_text(box, "Dois dispositivos na mesma rede ou hotspot. Sem conta, internet ou port forwarding.")
	_profile = _edit(box, str(settings.get("profile_name", "Sobrevivente")), "Seu nome")
	_address = _edit(box, "", "IPv4 do host · ex.: 192.168.0.10")
	_button(box, "ENTRAR POR IP", func(): join_lan.emit(_address.text, _profile.text, _character))
	_button(box, "PROCURAR SALAS NA LAN", func(): discover_requested.emit())
	_room_list = ItemList.new()
	_room_list.custom_minimum_size.y = 190
	_room_list.item_activated.connect(func(index: int): if index < _rooms.size(): join_lan.emit(str(_rooms[index].get("ip", "")) + ":" + str(_rooms[index].get("port", 24560)), _profile.text, _character))
	box.add_child(_room_list)
	_text(box, "Se o broadcast estiver bloqueado, a entrada por IP continua disponível. Isolamento de clientes no roteador pode impedir a conexão.", 14)
	_button(box, "VOLTAR", show_menu)


func update_rooms(rooms: Array) -> void:
	_rooms = rooms
	if not is_instance_valid(_room_list): return
	_room_list.clear()
	for room in rooms:
		_room_list.add_item("%s · %s:%d · %d/2" % [room.get("name", "Sala"), room.get("ip", "?"), int(room.get("port", 24560)), int(room.get("capacity", 0))])


func show_lobby(lobby: Dictionary, is_host: bool, message: String = "") -> void:
	_screen = "lobby"
	_base()
	var box := _box("LOBBY LAN · UDP %d" % int(lobby.get("port", 24560)))
	_text(box, "IP do host: %s · Protocolo %d" % [lobby.get("ip", "?"), MatchRules.PROTOCOL_VERSION])
	var participants: Array = lobby.get("participants", [])
	for participant in participants:
		var id := str(participant.get("id", ""))
		var ready: bool = bool(lobby.get("ready", {}).get(id, false))
		_text(box, "%s · %s · %s · %s" % [participant.get("name", "Jogador"), participant.get("character", "male"), "PRONTO" if ready else "ESCOLHENDO", "online" if participant.get("connected", true) else "reconectando"])
	_text(box, "%d / 2 jogadores" % participants.size())
	_text(box, message, 14)
	_button(box, "ALTERNAR PERSONAGEM", func(): lobby_character.emit("female" if _character == "male" else "male"))
	_button(box, "PRONTO / CANCELAR PRONTO", func(): lobby_ready.emit(true))
	_button(box, "INICIAR PARTIDA", func(): lobby_start.emit(), not is_host or participants.size() != 2)
	_text(box, "O host precisa permanecer ativo. Não há migração automática de host nesta versão.", 13)
	_button(box, "SAIR DA SALA", func(): menu_requested.emit())


func show_game(game: GameSession, local_id: String, local_controller: SurvivorController) -> void:
	_screen = "game"
	_return = ""
	self.game = game
	self.local_id = local_id
	_base(false)
	hud = HUDOverlay.new()
	root.add_child(hud)
	hud.show_fps = bool(settings.get("show_fps", false))
	hud.build(game, local_id, local_controller)
	hud.high_contrast = bool(settings.get("high_contrast", false))
	hud.scale = Vector2.ONE * float(settings.get("hud_scale", 1.0))
	controller = local_controller
	touch = TouchControls.new()
	root.add_child(touch)
	touch.visible = OS.has_feature("mobile") or "--touch-qa" in OS.get_cmdline_user_args()
	touch.opacity = float(settings.get("touch_opacity", 0.65))
	touch.control_scale = float(settings.get("touch_size", 1.0))
	touch.left_handed = bool(settings.get("left_handed", false))
	touch.custom_layout = settings.get("touch_layout", {}).duplicate(true)
	touch.haptics = bool(settings.get("haptics", true))
	touch.layout_saved.connect(func(layout: Dictionary): settings_changed.emit("touch_layout", layout))
	touch.edit_finished.connect(func(): resume_requested.emit())
	hud.set_touch_mode(touch.visible)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if not touch.visible else Input.MOUSE_MODE_VISIBLE


func _process(_delta: float) -> void:
	if not is_instance_valid(controller) or not is_instance_valid(touch): return
	controller.touch_move = touch.move
	controller.touch_look += touch.consume_look()
	controller.touch_buttons = touch.buttons
	touch.latched = {"crouch": controller.crouched or controller.prone}
	if game != null:
		var weapon: Dictionary = game.weapons.get(controller.equipped, {})
		touch.weapon_label = str(weapon.get("name", "ARMA")).to_upper()
		touch.weapon_is_melee = str(weapon.get("kind", "melee")) == "melee"
	if touch.buttons.get("just_inventory", false):
		touch.buttons["just_inventory"] = false
		toggle_inventory()
	if touch.buttons.get("just_pause", false):
		touch.buttons["just_pause"] = false
		pause_requested.emit()


func show_pause() -> void:
	if is_instance_valid(_pause_panel): return
	if is_instance_valid(touch):
		touch.release_all()
		touch.visible = false
	_pause_panel = PanelContainer.new()
	_pause_panel.set_anchors_preset(Control.PRESET_CENTER)
	_pause_panel.offset_left = -210
	_pause_panel.offset_top = -180
	_pause_panel.offset_right = 210
	_pause_panel.offset_bottom = 180
	_pause_panel.custom_minimum_size = Vector2(420, 360)
	_pause_panel.add_theme_stylebox_override("panel", _panel_style())
	root.add_child(_pause_panel)
	var box := VBoxContainer.new()
	_pause_panel.add_child(box)
	_text(box, "MENU DE PARTIDA", 28)
	_text(box, "Solo: simulação pausada. Co-op: a simulação continua.", 14)
	_button(box, "CONTINUAR", func(): close_pause(); resume_requested.emit())
	_button(box, "CONFIGURAÇÕES", func(): show_settings("game"))
	if is_instance_valid(touch) and _touch_ui():
		_button(box, "PERSONALIZAR TOQUE", func():
			close_pause()
			touch.release_all()
			touch.visible = true
			touch.edit_mode = true
			touch.queue_redraw()
		)
	_button(box, "COMO JOGAR / CONTROLES", show_tutorial)
	_button(box, "ABANDONAR PARTIDA", func(): menu_requested.emit())
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close_pause() -> void:
	if is_instance_valid(_pause_panel):
		_pause_panel.hide()
		_pause_panel.queue_free()
	_pause_panel = null
	if is_instance_valid(touch):
		touch.visible = _touch_ui() and not is_instance_valid(_inventory_panel)
		if not touch.visible and not is_instance_valid(_inventory_panel):
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func toggle_inventory() -> void:
	if is_instance_valid(_inventory_panel):
		close_inventory()
		return
	if not is_instance_valid(hud) or hud.session == null: return
	if is_instance_valid(touch):
		touch.release_all()
		touch.visible = false
	_inventory_panel = PanelContainer.new()
	_inventory_panel.set_anchors_preset(Control.PRESET_CENTER)
	_inventory_panel.offset_left = -330
	_inventory_panel.offset_top = -245
	_inventory_panel.offset_right = 330
	_inventory_panel.offset_bottom = 245
	_inventory_panel.custom_minimum_size = Vector2(660, 490)
	_inventory_panel.add_theme_stylebox_override("panel", _panel_style())
	root.add_child(_inventory_panel)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_inventory_panel.add_child(box)
	_text(box, "INVENTÁRIO · 8 SLOTS", 24)
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(scroll)
	var items := VBoxContainer.new()
	items.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(items)
	var player: PlayerState = hud.session.players[hud.local_id]
	for slot in player.inventory.slots:
		if slot.is_empty(): continue
		var item_id := str(slot["id"])
		var row := HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		items.add_child(row)
		var item_label := _text(row, "%s ×%d" % [hud.session.catalog[item_id]["name"], int(slot["count"])])
		item_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		item_label.custom_minimum_size = Vector2(160, 42)
		item_label.autowrap_mode = TextServer.AUTOWRAP_OFF
		item_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		item_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		item_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		item_label.clip_text = true
		_button(row, "USAR", func(): inventory_action.emit("consume", item_id, 1))
		_button(row, "DIVIDIR 1", func(): inventory_action.emit("drop", item_id, 1))
		_button(row, "DESCARTAR", func(): inventory_action.emit("drop", item_id, int(slot["count"])))
	_button(box, "PREPARAR CARNE (perto de fogueira · usa madeira)", func(): inventory_action.emit("cook", "raw_meat", 1))
	_button(box, "FECHAR", toggle_inventory)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close_inventory() -> void:
	if is_instance_valid(_inventory_panel):
		_inventory_panel.hide()
		_inventory_panel.queue_free()
	_inventory_panel = null
	if is_instance_valid(touch):
		touch.visible = _touch_ui() and not is_instance_valid(_pause_panel)
	if _in_match() and not _touch_ui() and not is_instance_valid(_pause_panel):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func show_results(summary: Dictionary, record: int) -> void:
	_mode = "results"
	_screen = "results"
	_base()
	var box := _box("RESULTADO DA SESSÃO")
	_text(box, "SCORE DA EQUIPE  %d" % int(summary.get("team_score", 0)), 34)
	_text(box, "Recorde neste modo: %d · %s" % [record, summary.get("reason", "")])
	_text(box, "%s · %s · %02d:%02d" % [summary.get("mode", ""), summary.get("difficulty", ""), floori(float(summary.get("duration", 0)) / 60), floori(fposmod(float(summary.get("duration", 0)), 60))])
	for id in summary.get("players", {}):
		var player: Dictionary = summary["players"][id]
		var stats: Dictionary = player.get("statistics", {})
		_text(box, "%s · %d abates · %d assistências · %d mortes · precisão %d%%" % [player.get("name", id), int(stats.get("kills", 0)), int(stats.get("assists", 0)), int(player.get("deaths", 0)), roundi(float(player.get("accuracy", 0)) * 100)])
	_button(box, "JOGAR NOVAMENTE", func(): restart_requested.emit())
	_button(box, "MENU PRINCIPAL", func(): menu_requested.emit())


func show_history() -> void:
	_screen = "history"
	_base()
	var box := _box("HISTÓRICO E RECORDES", 720, true)
	_text(box, "Solo: %d · Co-op: %d" % [history.best("solo"), history.best("coop")])
	if history.records.is_empty(): _text(box, "Nenhuma sessão registrada.")
	for record in history.records:
		_text(box, "%s · %s/%s · %d pontos · %s" % [record.get("date_utc", ""), record.get("mode", ""), record.get("difficulty", ""), int(record.get("team_score", 0)), record.get("status", "")])
	_button(box, "EXPORTAR JSON", func(): export_requested.emit())
	_button(box, "LIMPAR HISTÓRICO (confirmação)", func():
		var confirm := ConfirmationDialog.new()
		confirm.dialog_text = "Apagar todo o histórico local? Esta ação não pode ser desfeita."
		confirm.confirmed.connect(func(): clear_history_requested.emit(); show_history())
		root.add_child(confirm)
		confirm.popup_centered()
	)
	_button(box, "VOLTAR", show_menu)


func show_settings(return_to: String = "menu") -> void:
	_screen = "settings"
	_return = return_to
	_base()
	var box := _box("CONFIGURAÇÕES", 740, true)
	_slider(box, "Volume geral", "master", 0, 1, 0.05)
	_slider(box, "Música", "music", 0, 1, 0.05)
	_slider(box, "Efeitos", "sfx", 0, 1, 0.05)
	_slider(box, "Ambiente", "ambience", 0, 1, 0.05)
	_slider(box, "Campo de visão", "fov", 55, 95, 1)
	_slider(box, "Sensibilidade do mouse ×10000", "mouse_sensitivity", 3, 80, 1, 10000)
	_slider(box, "Escala do HUD", "hud_scale", 0.75, 1.5, 0.05)
	_slider(box, "Tamanho dos controles touch", "touch_size", 0.75, 1.5, 0.05)
	_slider(box, "Sensibilidade da câmera no toque", "touch_look", 0.3, 2.5, 0.05)
	_slider(box, "Opacidade touch", "touch_opacity", 0.2, 1, 0.05)
	_choice(box, "Qualidade gráfica", "quality", ["low", "medium", "high"], ["Baixo", "Médio", "Alto"])
	_slider(box, "Escala de renderização 3D", "render_scale", 0.5, 1.0, 0.05)
	_toggle(box, "Resolução dinâmica 3D", "dynamic_resolution")
	_toggle(box, "Bloom controlado", "bloom_enabled")
	_toggle(box, "Color grading cinematográfico", "color_grading_enabled")
	_toggle(box, "Vento na vegetação", "foliage_wind_enabled")
	_toggle(box, "Impostors de árvores distantes", "impostors_enabled")
	_toggle(box, "Feixe volumétrico simulado na lanterna", "volumetric_beam_enabled")
	_toggle(box, "Mostrar FPS em tempo real", "show_fps")
	_choice(box, "Limite de FPS", "fps_limit", [30, 60, 120], ["30", "60", "120"])
	_toggle(box, "Tela cheia", "fullscreen")
	_toggle(box, "VSync", "vsync")
	_toggle(box, "Alto contraste", "high_contrast")
	_toggle(box, "Reduzir flashes", "reduce_flashes")
	_toggle(box, "Reduzir tremor de câmera", "reduce_shake")
	_toggle(box, "Reduzir sangue", "reduced_blood")
	_toggle(box, "Assistência leve de mira touch", "aim_assist")
	_toggle(box, "Vibração", "haptics")
	_toggle(box, "Modo canhoto", "left_handed")
	_text(box, "TECLADO REMAPEÁVEL")
	for action in ["attack", "reload", "interact", "dodge", "jump", "inventory", "pause"]:
		_button(box, "%s · alterar tecla" % action, func():
			_remap_action = action
			_text(box, "Pressione uma tecla para %s" % action)
		)
	_button(box, "RESTAURAR CONTROLES TOQUE", func(): settings_changed.emit("touch_layout", {}))
	_button(box, "VOLTAR", func():
		if _return == "game":
			resume_requested.emit()
			show_game(game, local_id, controller)
		else: show_menu()
	)


func _input(event: InputEvent) -> void:
	if not _remap_action.is_empty():
		if not event is InputEventKey or not event.pressed or event.echo: return
		if event.physical_keycode != KEY_ESCAPE:
			var bindings: Dictionary = settings.get("key_bindings", {}).duplicate(true)
			bindings[_remap_action] = event.physical_keycode
			settings_changed.emit("key_bindings", bindings)
		_remap_action = ""
		get_viewport().set_input_as_handled()
		return
	if event.is_echo(): return
	if event.is_action_pressed("pause"):
		_escape()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("inventory") and _screen == "game" and not is_instance_valid(_pause_panel):
		toggle_inventory()
		get_viewport().set_input_as_handled()


func _escape() -> void:
	if is_instance_valid(touch) and touch.edit_mode:
		touch.edit_mode = false
		touch.release_all()
		touch.edit_finished.emit()
		return
	if is_instance_valid(_inventory_panel):
		close_inventory()
	elif is_instance_valid(_pause_panel):
		resume_requested.emit()
	elif _screen in ["settings", "tutorial"] and _in_match():
		resume_requested.emit()
		show_game(game, local_id, controller)
	elif _screen == "game" and _in_match():
		pause_requested.emit()
	elif _screen == "lobby":
		menu_requested.emit()
	elif _screen != "menu":
		show_menu()


func _slider(parent: Container, label: String, key: String, minimum: float, maximum: float, step: float, multiplier: float = 1.0) -> void:
	_text(parent, label)
	var slider := HSlider.new()
	slider.min_value = minimum
	slider.max_value = maximum
	slider.step = step
	slider.value = float(settings.get(key, minimum)) * multiplier
	slider.value_changed.connect(func(value: float): settings_changed.emit(key, value / multiplier))
	parent.add_child(slider)


func _choice(parent: Container, label: String, key: String, values: Array, labels: Array) -> void:
	_text(parent, label)
	var choice := OptionButton.new()
	for text in labels: choice.add_item(text)
	choice.selected = maxi(0, values.find(settings.get(key, values[0])))
	choice.item_selected.connect(func(index: int): settings_changed.emit(key, values[index]))
	parent.add_child(choice)


func _toggle(parent: Container, label: String, key: String) -> void:
	var toggle := CheckButton.new()
	toggle.text = label
	toggle.button_pressed = bool(settings.get(key, false))
	toggle.toggled.connect(func(value: bool): settings_changed.emit(key, value))
	parent.add_child(toggle)


func show_tutorial() -> void:
	_screen = "tutorial"
	_base()
	var box := _box("COMO SOBREVIVER", 790, true)
	_text(box, "WINDOWS", 22)
	_text(box, "WASD move · mouse gira a câmera · Shift corre · Ctrl agacha · Alt esquiva · botão esquerdo ataca/atira · botão direito mira · R recarrega · E coleta · H usa cura/alimento · 1–4 ou roda do mouse troca armas · F lanterna · Tab mochila · Esc menu.")
	_text(box, "ANDROID", 22)
	_text(box, "Toque e arraste na metade esquerda para mover; empurre até a borda para correr. Arraste na metade direita para girar a câmera — o dedo em ATACAR ou MIRAR também gira. ATACAR pode ser segurado e MIRAR é alternável. MIRAR, RECARREGAR, ESQUIVAR, TROCAR ARMA, PEGAR e AGACHAR ficam em arco ao redor de ATACAR; LUZ, CURAR, MOCHILA e MENU ficam no topo. Em Pausa → Personalizar toque, arraste os botões. Tamanho, opacidade, sensibilidade e modo canhoto ficam em Configurações.")
	_text(box, "TRÊS VIDAS, NÃO TRÊS MEDKIT", 20)
	_text(box, "Cada morte consome uma vida. Comida e medicina recuperam HP/fome, nunca vidas. Ao morrer, parte dos itens fica em uma mochila no chão. Você retorna após 5 s se ainda tiver vidas; na terceira morte, vira espectador no co-op.")
	_text(box, "Explore cabanas, prepare carne crua com madeira perto de fogueiras, ouça os carros antes de atravessar e compartilhe recursos deixando itens no chão. Noite, lua, clima e estação alteram as ameaças. A sessão termina quando todos esgotam as vidas.")
	_button(box, "ENTENDI", func():
		settings_changed.emit("tutorial_seen", true)
		get_tree().paused = false
		if game != null and game.started and not game.ended: show_game(game, local_id, controller)
		else: show_menu()
	)


func show_credits() -> void:
	_screen = "credits"
	_base()
	var box := _box("CRÉDITOS E LICENÇAS", 730, true)
	_text(box, "Nirwana: Dark Forest · Smells Like Tech")
	_text(box, "Kay Lousberg / KayKit — Adventurers Character Pack 1.0 · CC0 1.0")
	_text(box, "Kenney — Graveyard Kit 5.0 · CC0 1.0")
	_text(box, "Rosswet Mobile — Thin Zombie · CC BY 3.0")
	_text(box, "byzmod3d — Low Poly Werewolf · CC0")
	_text(box, "CDmir / TinyWorlds — cervos · CC0 1.0; coelho · CC0 1.0")
	_text(box, "Teh_Bucket / Saltflower / bloons — javali · CC0")
	_text(box, "Cinzel e Inter · SIL Open Font License 1.1")
	_text(box, "Godot Engine · MIT. Cenário procedural, código, UI e áudio original: Smells Like Tech.")
	_text(box, "Licenças completas e URLs de origem acompanham o jogo em assets/ e docs/. Nenhuma música da banda Nirvana ou asset de Resident Evil é utilizado.", 14)
	_button(box, "VOLTAR", show_menu)
