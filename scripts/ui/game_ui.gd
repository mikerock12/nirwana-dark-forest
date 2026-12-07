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
var _remap_action := ""
var _remap_button: Button
var _title_font: Font = load("res://assets/fonts/Cinzel.ttf")
var _body_font: Font = load("res://assets/fonts/Inter.ttf")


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
	root = Control.new()
	add_child(root)
	root.set_anchors_preset(Control.PRESET_TOP_LEFT)
	root.size = get_viewport().get_visible_rect().size
	if dark:
		var background := ColorRect.new()
		background.color = Color("081310")
		root.add_child(background)
		background.set_anchors_preset(Control.PRESET_FULL_RECT)
		if ResourceLoader.exists("res://assets/ui/menu_bg.png"):
			var art := TextureRect.new()
			art.texture = load("res://assets/ui/menu_bg.png")
			art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			root.add_child(art)
			art.set_anchors_preset(Control.PRESET_FULL_RECT)
			art.modulate = Color(0.7, 0.8, 0.75, 0.55)
			var shade := ColorRect.new()
			shade.color = Color(0.02, 0.05, 0.04, 0.66)
			root.add_child(shade)
			shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	return root


func _box(title: String, width: float = 660.0, scroll: bool = false) -> VBoxContainer:
	var center := CenterContainer.new()
	root.add_child(center)
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = width
	panel.add_theme_stylebox_override("panel", _panel_style())
	center.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]: margin.add_theme_constant_override("margin_" + side, 24)
	panel.add_child(margin)
	var parent: Container = margin
	if scroll:
		var scroller := ScrollContainer.new()
		scroller.custom_minimum_size = Vector2(width - 50, 540)
		margin.add_child(scroller)
		parent = scroller
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(box)
	var label := Label.new()
	label.text = title
	label.add_theme_font_override("font", _title_font)
	label.add_theme_font_size_override("font_size", 28)
	label.add_theme_color_override("font_color", Color("e6dcc0"))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(label)
	return box


func _panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.035, 0.075, 0.063, 0.96)
	style.border_color = Color("52624a")
	style.set_border_width_all(1)
	style.set_corner_radius_all(10)
	style.shadow_color = Color(0, 0, 0, 0.5)
	style.shadow_size = 18
	return style


func _button(parent: Container, text: String, callback: Callable, disabled: bool = false) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 42
	button.add_theme_font_override("font", _body_font)
	button.add_theme_font_size_override("font_size", 17)
	button.add_theme_color_override("font_color", Color("ede7d7"))
	button.add_theme_color_override("font_hover_color", Color("fff3ce"))
	button.add_theme_stylebox_override("normal", _button_style(Color("182b24")))
	button.add_theme_stylebox_override("hover", _button_style(Color("3e5740")))
	button.add_theme_stylebox_override("pressed", _button_style(Color("6b4a32")))
	button.add_theme_stylebox_override("focus", _button_style(Color("53684d")))
	button.disabled = disabled
	button.pressed.connect(callback)
	parent.add_child(button)
	return button


func _button_style(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(5)
	style.content_margin_left = 12
	style.content_margin_right = 12
	return style


func _text(parent: Container, text: String, size_value: int = 16) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_override("font", _body_font)
	label.add_theme_font_size_override("font_size", size_value)
	label.add_theme_color_override("font_color", Color("d1d5c8"))
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	parent.add_child(label)
	return label


func show_menu() -> void:
	_mode = "menu"
	_base()
	var center := CenterContainer.new()
	root.add_child(center)
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 460
	box.add_theme_constant_override("separation", 10)
	center.add_child(box)
	var title := Label.new()
	title.text = "NIRWANA\nDARK FOREST"
	title.add_theme_font_override("font", _title_font)
	title.add_theme_font_size_override("font_size", 46)
	title.add_theme_color_override("font_color", Color("ece2c4"))
	title.add_theme_color_override("font_shadow_color", Color("000000"))
	title.add_theme_constant_override("shadow_offset_y", 4)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	_text(box, "A floresta muda. A noite observa. Sobreviva.", 18)
	_text(box, "SMELLS LIKE TECH  ·  v" + str(ProjectSettings.get_setting("application/config/version")), 12)
	_button(box, "JOGAR SOLO", func(): show_setup("solo"))
	_button(box, "CRIAR SALA LAN", func(): show_setup("host"))
	_button(box, "ENCONTRAR / ENTRAR POR IP", func(): show_join())
	_button(box, "HISTÓRICO E RECORDES", show_history)
	_button(box, "CONFIGURAÇÕES", func(): show_settings("menu"))
	_button(box, "CRÉDITOS", show_credits)
	_button(box, "SAIR", func(): exit_requested.emit())


func show_setup(mode: String) -> void:
	_mode = mode
	_rules = MatchRules.defaults()
	_rules["mode"] = "coop" if mode == "host" else "solo"
	_character = "male"
	_base()
	var box := _box("PREPARAR SOBREVIVÊNCIA")
	_text(box, "Perfil local")
	_profile = _edit(box, str(settings.get("profile_name", "Sobrevivente")), "Seu nome")
	_text(box, "Personagem · capacidades equivalentes")
	var characters := HBoxContainer.new()
	box.add_child(characters)
	_button(characters, "HOMEM · BÁRBARO", func(): _character = "male")
	_button(characters, "MULHER · ROGUE", func(): _character = "female")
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
	self.game = game
	self.local_id = local_id
	_base(false)
	hud = HUDOverlay.new()
	root.add_child(hud)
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
	touch.layout_saved.connect(func(layout: Dictionary): settings_changed.emit("touch_layout", layout))
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if not touch.visible else Input.MOUSE_MODE_VISIBLE


func _process(_delta: float) -> void:
	if not is_instance_valid(controller) or not is_instance_valid(touch): return
	controller.touch_move = touch.move
	controller.touch_look += touch.consume_look()
	controller.touch_buttons = touch.buttons
	if touch.buttons.get("just_inventory", false):
		touch.buttons["just_inventory"] = false
		toggle_inventory()
	if touch.buttons.get("just_pause", false):
		touch.buttons["just_pause"] = false
		pause_requested.emit()
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func show_pause() -> void:
	if is_instance_valid(_pause_panel): return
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
	_button(box, "PERSONALIZAR TOQUE", func(): if is_instance_valid(touch): touch.edit_mode = not touch.edit_mode; touch.queue_redraw())
	_button(box, "COMO JOGAR / CONTROLES", show_tutorial)
	_button(box, "ABANDONAR PARTIDA", func(): menu_requested.emit())
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close_pause() -> void:
	if is_instance_valid(_pause_panel):
		_pause_panel.hide()
		_pause_panel.queue_free()
	if is_instance_valid(touch) and not touch.visible: Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func toggle_inventory() -> void:
	if is_instance_valid(_inventory_panel):
		_inventory_panel.hide()
		_inventory_panel.queue_free()
		return
	if not is_instance_valid(hud) or hud.session == null: return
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


func show_results(summary: Dictionary, record: int) -> void:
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
	_slider(box, "Opacidade touch", "touch_opacity", 0.2, 1, 0.05)
	_choice(box, "Qualidade gráfica", "quality", ["low", "medium", "high"], ["Baixo", "Médio", "Alto"])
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
	for action in ["attack", "reload", "interact", "dodge", "inventory", "pause"]:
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
	if _remap_action.is_empty() or not event is InputEventKey or not event.pressed or event.echo: return
	var bindings: Dictionary = settings.get("key_bindings", {}).duplicate(true)
	bindings[_remap_action] = event.physical_keycode
	settings_changed.emit("key_bindings", bindings)
	_remap_action = ""
	get_viewport().set_input_as_handled()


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
	_base()
	var box := _box("COMO SOBREVIVER", 790, true)
	_text(box, "WINDOWS", 22)
	_text(box, "WASD move · mouse gira a câmera · Shift corre · Ctrl agacha · Alt esquiva · botão esquerdo ataca/atira · botão direito mira · R recarrega · E coleta · H usa cura/alimento · 1–4 troca armas · F lanterna · Tab mochila · Esc menu.")
	_text(box, "ANDROID", 22)
	_text(box, "Analógico esquerdo move; empurre até a borda para correr. Analógico direito gira a câmera. MIRA é alternável; ATIRAR pode ser segurado. Use AGACHAR, ESQUIVA, PEGAR, RECARGA, CURA e MOCHILA ao redor dos analógicos. Em Pausa → Personalizar toque, arraste os botões. Tamanho, opacidade e modo canhoto ficam em Configurações.")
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
