class_name TouchControls
extends Control

signal layout_saved(layout: Dictionary)

var move := Vector2.ZERO
var buttons: Dictionary = {}
var opacity := 0.65
var control_scale := 1.0
var left_handed := false
var edit_mode := false
var custom_layout: Dictionary = {}
var _move_finger := -1
var _look_finger := -1
var _move_origin := Vector2.ZERO
var _move_knob := Vector2.ZERO
var _look_origin := Vector2.ZERO
var _look_knob := Vector2.ZERO
var _look_axis := Vector2.ZERO
var _finger_actions: Dictionary = {}
var _edit_finger := -1
var _edit_action := ""


func _ready() -> void:
	set_anchors_preset(PRESET_TOP_LEFT)
	size = get_viewport().get_visible_rect().size
	get_viewport().size_changed.connect(func():
		if is_inside_tree():
			size = get_viewport().get_visible_rect().size
			queue_redraw()
	)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS


func _input(event: InputEvent) -> void:
	if not visible: return
	if event is InputEventScreenTouch:
		var p: Vector2 = event.position
		if event.pressed:
			var action := _hit_button(p)
			if edit_mode and action != "":
				_edit_finger = event.index
				_edit_action = action
				return
			if action != "":
				_finger_actions[event.index] = action
				if action in ["aim", "crouch"]:
					buttons[action] = not bool(buttons.get(action, false))
					if action == "crouch": buttons["just_" + action] = true
				else:
					buttons[action] = true
					buttons["just_" + action] = true
			elif _is_move_side(p) and _move_finger < 0:
				_move_finger = event.index
				_move_origin = p
				_move_knob = p
			elif _look_finger < 0:
				_look_finger = event.index
				_look_origin = p
				_look_knob = p
		else:
			if event.index == _move_finger:
				_move_finger = -1
				move = Vector2.ZERO
			if event.index == _look_finger:
				_look_finger = -1
				_look_axis = Vector2.ZERO
			if event.index == _edit_finger:
				_edit_finger = -1
				_edit_action = ""
			if _finger_actions.has(event.index):
				var action: String = _finger_actions[event.index]
				if action != "aim": buttons[action] = false
				_finger_actions.erase(event.index)
		queue_redraw()
	elif event is InputEventScreenDrag:
		var point: Vector2 = event.position
		if event.index == _move_finger:
			var offset: Vector2 = (point - _move_origin).limit_length(65.0 * control_scale)
			move = offset / (65.0 * control_scale)
			_move_knob = _move_origin + offset
			if move.length() > 0.93: buttons["sprint"] = true
		elif event.index == _look_finger:
			var offset: Vector2 = (point - _look_origin).limit_length(65.0 * control_scale)
			_look_axis = offset / (65.0 * control_scale)
			_look_knob = _look_origin + offset
		elif event.index == _edit_finger and _edit_action != "":
			custom_layout[_edit_action] = [point.x / maxf(size.x, 1), point.y / maxf(size.y, 1)]
			layout_saved.emit(custom_layout)
		queue_redraw()


func consume_look() -> Vector2:
	return _look_axis * 52.0


func _button_positions() -> Dictionary:
	var base := {
		"attack": Vector2(0.92, 0.57), "aim": Vector2(0.73, 0.57),
		"reload": Vector2(0.86, 0.36), "interact": Vector2(0.70, 0.35),
		"dodge": Vector2(0.94, 0.29), "sprint": Vector2(0.10, 0.43),
		"crouch": Vector2(0.25, 0.48), "heal": Vector2(0.50, 0.82),
		"inventory": Vector2(0.43, 0.91), "pause": Vector2(0.94, 0.10),
	}
	if left_handed:
		for key in base: base[key].x = 1.0 - base[key].x
	for key in custom_layout:
		if base.has(key) and custom_layout[key] is Array and custom_layout[key].size() == 2:
			base[key] = Vector2(clampf(float(custom_layout[key][0]), 0.05, 0.95), clampf(float(custom_layout[key][1]), 0.10, 0.94))
	for key in base: base[key] *= size
	return base


func _hit_button(point: Vector2) -> String:
	var positions := _button_positions()
	for action in positions:
		if point.distance_to(positions[action]) <= 39.0 * control_scale:
			return action
	return ""


func _is_move_side(point: Vector2) -> bool:
	return point.x < size.x * 0.42 if not left_handed else point.x > size.x * 0.58


func _draw_analog(center: Vector2, knob: Vector2, active: bool, border: Color, fill: Color) -> void:
	if not active:
		knob = center
	draw_circle(center, 68 * control_scale, fill)
	draw_arc(center, 68 * control_scale, 0, TAU, 48, border, 2.0, true)
	draw_arc(center, 52 * control_scale, 0, TAU, 48, Color(border, border.a * 0.3), 1.0, true)
	draw_circle(knob, 27 * control_scale, border)


func _draw() -> void:
	var fill := Color(0.65, 0.75, 0.70, opacity * 0.25)
	var border := Color(0.92, 0.93, 0.85, opacity * 0.82)
	var left := Vector2(size.x * (0.83 if left_handed else 0.14), size.y * 0.72)
	var right := Vector2(size.x * (0.17 if left_handed else 0.84), size.y * 0.72)
	_draw_analog(_move_origin if _move_finger >= 0 else left, _move_knob, _move_finger >= 0, border, fill)
	_draw_analog(_look_origin if _look_finger >= 0 else right, _look_knob, _look_finger >= 0, border, fill)
	var labels := {"attack": "ATIRAR", "aim": "MIRA", "reload": "REC", "interact": "PEGAR", "dodge": "ESQ", "sprint": "CORRER", "crouch": "ABAIXAR", "heal": "CURA", "inventory": "MOCHILA", "pause": "II"}
	var font := ThemeDB.fallback_font
	for action in _button_positions():
		var pos: Vector2 = _button_positions()[action]
		var active := bool(buttons.get(action, false))
		var radius := (39.0 if action not in ["inventory", "heal"] else 35.0) * control_scale
		draw_circle(pos, radius, Color(0.52, 0.24, 0.14, opacity) if active else Color(0.08, 0.16, 0.13, opacity * 0.74))
		draw_arc(pos, radius, 0, TAU, 32, border, 2.0, true)
		var text: String = labels[action]
		var font_size := 13 if text.length() > 5 else 15
		var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
		draw_string(font, pos - Vector2(text_size.x * 0.5, -5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(1, 1, 1, minf(1, opacity + 0.3)))
	if edit_mode:
		draw_string(font, Vector2(size.x * 0.25, 38), "ARRASTE OS BOTÕES · SALVAMENTO AUTOMÁTICO", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color.WHITE)
