class_name TouchControls
extends Control
## Android touch layer.
## Left: floating analog stick (push to the edge to sprint).
## Right: free swipe camera; the ATTACK and AIM fingers also steer the camera while held.
## Action buttons sit in an arc around ATTACK, system buttons in the top-right corner.

signal layout_saved(layout: Dictionary)
signal edit_finished

## action: [radius, label]
const BUTTONS := {
	"attack": [66.0, "ATACAR"],
	"aim": [44.0, "MIRAR"],
	"reload": [37.0, "RECARREGAR"],
	"dodge": [37.0, "ESQUIVAR"],
	"crouch": [35.0, "AGACHAR"],
	"jump": [32.0, "PULAR"],
	"interact": [42.0, "PEGAR"],
	"weapon_next": [35.0, "ARMA"],
	"heal": [31.0, "CURAR"],
	"inventory": [31.0, "MOCHILA"],
	"flashlight": [29.0, "LUZ"],
	"pause": [29.0, "MENU"],
}
const TOGGLES := ["aim"]
const STEERING := ["attack", "aim"]
const STICK_RADIUS := 74.0
const SPRINT_THRESHOLD := 0.92

var move := Vector2.ZERO
var buttons: Dictionary = {}
var opacity := 0.7
var control_scale := 1.0
var left_handed := false
var edit_mode := false
var haptics := true
var custom_layout: Dictionary = {}
## Updated by GameUI every frame.
var interact_available := false
var weapon_label := ""
var weapon_is_melee := true
var sprinting := false
## Actions that stay lit from gameplay state (crouch / prone) rather than from the finger.
var latched: Dictionary = {}

var _move_finger := -1
var _move_origin := Vector2.ZERO
var _move_knob := Vector2.ZERO
var _look_fingers: Dictionary = {}
var _look_delta := Vector2.ZERO
var _finger_actions: Dictionary = {}
var _edit_finger := -1
var _edit_action := ""
var _clock := 0.0
var _font: Font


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
	_font = load("res://assets/fonts/Inter.ttf")


func _process(delta: float) -> void:
	if not visible: return
	_clock += delta
	queue_redraw()


func release_all() -> void:
	_move_finger = -1
	move = Vector2.ZERO
	sprinting = false
	_look_fingers.clear()
	_look_delta = Vector2.ZERO
	for index in _finger_actions:
		var action: String = _finger_actions[index]
		if action not in TOGGLES: buttons[action] = false
	_finger_actions.clear()


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		release_all()


func _input(event: InputEvent) -> void:
	if not visible: return
	if event is InputEventScreenTouch:
		_on_touch(event)
		queue_redraw()
	elif event is InputEventScreenDrag:
		_on_drag(event)


func _on_touch(event: InputEventScreenTouch) -> void:
	if size.x <= 1.0 or size.y <= 1.0:
		size = get_viewport().get_visible_rect().size
	var p: Vector2 = event.position
	if event.pressed:
		if event.index == _move_finger:
			_move_finger = -1
			move = Vector2.ZERO
			sprinting = false
		if edit_mode:
			if _done_rect().has_point(p):
				edit_mode = false
				edit_finished.emit()
				return
			var target := _hit_button(p)
			if target != "":
				_edit_finger = event.index
				_edit_action = target
			return
		var action := _hit_button(p)
		if action != "":
			_finger_actions[event.index] = action
			if action in TOGGLES:
				buttons[action] = not bool(buttons.get(action, false))
				buttons["just_" + action] = true
			else:
				buttons[action] = true
				buttons["just_" + action] = true
			if action in STEERING:
				_look_fingers[event.index] = p
			if haptics: Input.vibrate_handheld(18)
		elif _is_move_side(p) and _move_finger < 0:
			_move_finger = event.index
			_move_origin = _clamp_stick_origin(p)
			_move_knob = p
			_update_stick(p)
		elif not _look_fingers.has(event.index):
			_look_fingers[event.index] = p
	else:
		if event.index == _move_finger:
			_move_finger = -1
			move = Vector2.ZERO
			sprinting = false
		_look_fingers.erase(event.index)
		if event.index == _edit_finger:
			_edit_finger = -1
			_edit_action = ""
			layout_saved.emit(custom_layout)
		if _finger_actions.has(event.index):
			var action: String = _finger_actions[event.index]
			if action not in TOGGLES: buttons[action] = false
			_finger_actions.erase(event.index)


func _on_drag(event: InputEventScreenDrag) -> void:
	var point: Vector2 = event.position
	if edit_mode:
		if event.index == _edit_finger and _edit_action != "":
			var p := point
			if left_handed: p.x = size.x - p.x
			custom_layout[_edit_action] = [p.x / maxf(size.x, 1.0), p.y / maxf(size.y, 1.0)]
			queue_redraw()
		return
	if event.index == _move_finger:
		_update_stick(point)
	elif _look_fingers.has(event.index):
		var last: Vector2 = _look_fingers[event.index]
		_look_delta += point - last
		_look_fingers[event.index] = point


func _update_stick(point: Vector2) -> void:
	var radius := STICK_RADIUS * control_scale
	var offset := (point - _move_origin).limit_length(radius)
	move = offset / radius
	# Small dead zone keeps the character still when the thumb only rests.
	if move.length() < 0.12: move = Vector2.ZERO
	sprinting = move.length() >= SPRINT_THRESHOLD
	_move_knob = _move_origin + offset


## Swipe distance (canvas pixels) accumulated since the previous call.
func consume_look() -> Vector2:
	var value := _look_delta
	_look_delta = Vector2.ZERO
	return value


func _safe_rect() -> Rect2:
	var rect := Rect2(Vector2.ZERO, size)
	if OS.has_feature("mobile"):
		var window := DisplayServer.window_get_size()
		var safe := DisplayServer.get_display_safe_area()
		if window.x > 0 and window.y > 0 and safe.size.x > 0 and safe.size.y > 0:
			var k := size / Vector2(window)
			rect = Rect2(Vector2(safe.position) * k, Vector2(safe.size) * k).intersection(rect)
	return rect.grow(-16.0)


func _rest_stick_center() -> Vector2:
	var r := _safe_rect()
	var c := Vector2(r.position.x + 150.0 * control_scale, r.end.y - 140.0 * control_scale)
	if left_handed: c.x = size.x - c.x
	return c


func _clamp_stick_origin(p: Vector2) -> Vector2:
	var r := _safe_rect()
	var radius := STICK_RADIUS * control_scale
	return Vector2(clampf(p.x, r.position.x + radius, r.end.x - radius), clampf(p.y, r.position.y + radius + 90.0, r.end.y - radius))


func button_positions() -> Dictionary:
	var r := _safe_rect()
	var s := control_scale
	var a := r.end - Vector2(104, 108) * s
	var top := r.position.y + 34.0 * s
	var right := r.end.x - 34.0 * s
	var base := {
		"attack": a,
		"aim": a + Vector2(-146, 22) * s,
		"reload": a + Vector2(-124, -96) * s,
		"dodge": a + Vector2(-10, -152) * s,
		"weapon_next": a + Vector2(-6, -252) * s,
		"interact": a + Vector2(-262, -66) * s,
		"crouch": a + Vector2(-276, 44) * s,
		"jump": a + Vector2(-360, 8) * s,
		"pause": Vector2(right, top),
		"inventory": Vector2(right - 74.0 * s, top),
		"heal": Vector2(right - 148.0 * s, top),
		"flashlight": Vector2(right - 222.0 * s, top),
	}
	for key in custom_layout:
		if base.has(key) and custom_layout[key] is Array and custom_layout[key].size() == 2:
			base[key] = Vector2(clampf(float(custom_layout[key][0]), 0.04, 0.96) * size.x, clampf(float(custom_layout[key][1]), 0.06, 0.95) * size.y)
	if left_handed:
		for key in base: base[key].x = size.x - base[key].x
	return base


func _radius(action: String) -> float:
	return float(BUTTONS[action][0]) * control_scale


func _hit_button(point: Vector2) -> String:
	var positions := button_positions()
	var best := ""
	var best_distance := INF
	for action in positions:
		var distance: float = point.distance_to(positions[action])
		if distance <= _radius(action) * 1.18 and distance < best_distance:
			best = action
			best_distance = distance
	return best


func _is_move_side(point: Vector2) -> bool:
	return point.x < size.x * 0.45 if not left_handed else point.x > size.x * 0.55


func _done_rect() -> Rect2:
	return Rect2(size.x * 0.5 - 110, 60, 220, 52)


# ---------------------------------------------------------------- drawing

func _ink(alpha: float = 1.0) -> Color:
	return Color(0.96, 0.93, 0.84, clampf(alpha * (opacity + 0.25), 0.0, 1.0))


func _draw() -> void:
	_draw_stick()
	var positions := button_positions()
	for action in positions:
		_draw_button(action, positions[action])
	if edit_mode:
		draw_rect(Rect2(0, 0, size.x, 46), Color(0, 0, 0, 0.55))
		_text("ARRASTE OS BOTÕES PARA REPOSICIONAR", Vector2(size.x * 0.5, 30), 18, Color.WHITE)
		var done := _done_rect()
		draw_rect(done, Color("a4532b"))
		draw_rect(done, Color("f1c27a"), false, 2.0)
		_text("CONCLUIR", done.get_center() + Vector2(0, 7), 20, Color.WHITE)


func _draw_stick() -> void:
	var active := _move_finger >= 0
	var center := _move_origin if active else _rest_stick_center()
	var knob := _move_knob if active else center
	var radius := STICK_RADIUS * control_scale
	var alpha := 1.0 if active else 0.75
	draw_circle(center, radius + 6.0, Color(0.02, 0.05, 0.04, opacity * 0.35 * alpha))
	draw_circle(center, radius, Color(0.10, 0.17, 0.14, opacity * 0.45 * alpha))
	var ring := Color("f0b45a") if sprinting else _ink(0.7 * alpha)
	draw_arc(center, radius, 0, TAU, 64, ring, 3.0, true)
	draw_arc(center, radius * SPRINT_THRESHOLD, 0, TAU, 64, Color(ring, ring.a * 0.25), 1.5, true)
	for i in 4:
		var dir := Vector2.RIGHT.rotated(i * PI * 0.5)
		var tip := center + dir * (radius - 12.0 * control_scale)
		var side := dir.orthogonal() * 7.0 * control_scale
		var back := tip - dir * 10.0 * control_scale
		draw_colored_polygon(PackedVector2Array([tip, back + side, back - side]), _ink(0.45 * alpha))
	draw_circle(knob, 30.0 * control_scale, Color("f0b45a", 0.9) if sprinting else Color(0.88, 0.86, 0.78, opacity * 0.85))
	draw_arc(knob, 30.0 * control_scale, 0, TAU, 40, Color(0, 0, 0, 0.35), 2.0, true)
	if sprinting:
		_text("CORRENDO", center + Vector2(0, -radius - 14.0), 15, Color("f7d9a0"))
	elif not active:
		_text("MOVER", center + Vector2(0, radius + 22.0), 13, _ink(0.6))


func _draw_button(action: String, pos: Vector2) -> void:
	var radius := _radius(action)
	var active := bool(buttons.get(action, false)) or bool(latched.get(action, false))
	var dim := 1.0
	if action == "interact" and not interact_available and not edit_mode: dim = 0.42
	var fill := Color(0.06, 0.11, 0.09, opacity * 0.72 * dim)
	if active: fill = Color(0.64, 0.30, 0.14, minf(1.0, opacity + 0.15))
	if action == "attack" and not active: fill = Color(0.35, 0.10, 0.08, opacity * 0.82)
	draw_circle(pos, radius, fill)
	var border := _ink(0.85 * dim)
	if action == "interact" and interact_available:
		var glow := 0.5 + 0.5 * sin(_clock * 6.0)
		draw_arc(pos, radius + 5.0 + glow * 4.0, 0, TAU, 48, Color(1.0, 0.82, 0.38, 0.35 + glow * 0.45), 3.0, true)
		border = Color("ffd479")
	draw_arc(pos, radius, 0, TAU, 48, border, 2.5 if action == "attack" else 2.0, true)
	var icon_color := Color(1, 1, 1, clampf((opacity + 0.3) * dim, 0.0, 1.0))
	var k := radius * (0.42 if action == "attack" else 0.5)
	var icon_center := pos + Vector2(0, -radius * 0.12)
	match action:
		"attack":
			if weapon_is_melee: _icon_blade(icon_center, k, icon_color)
			else: _icon_crosshair(icon_center, k, icon_color, true)
		"aim": _icon_crosshair(icon_center, k, icon_color, false)
		"reload": _icon_reload(icon_center, k, icon_color)
		"dodge": _icon_dodge(icon_center, k, icon_color)
		"crouch": _icon_crouch(icon_center, k, icon_color)
		"jump": _icon_jump(icon_center, k, icon_color)
		"interact": _icon_hand(icon_center, k, icon_color)
		"weapon_next": _icon_swap(icon_center, k, icon_color)
		"heal": _icon_cross(icon_center, k, icon_color)
		"inventory": _icon_bag(icon_center, k, icon_color)
		"flashlight": _icon_light(icon_center, k, icon_color)
		"pause": _icon_pause(icon_center, k, icon_color)
	var label: String = BUTTONS[action][1]
	if action == "weapon_next" and weapon_label != "": label = weapon_label
	var label_size := 11 if radius < 40 else 12
	var label_y := radius * 0.62 if action != "attack" else radius * 0.58
	_text(label, pos + Vector2(0, label_y), label_size, Color(1, 1, 1, icon_color.a))


func _text(value: String, center: Vector2, font_size: int, color: Color) -> void:
	var font: Font = _font if _font else ThemeDB.fallback_font
	var width := font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_string_outline(font, center - Vector2(width * 0.5, 0), value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 4, Color(0, 0, 0, color.a * 0.75))
	draw_string(font, center - Vector2(width * 0.5, 0), value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


func _icon_crosshair(c: Vector2, k: float, color: Color, filled_center: bool) -> void:
	draw_arc(c, k * 0.72, 0, TAU, 32, color, 2.5, true)
	for i in 4:
		var dir := Vector2.UP.rotated(i * PI * 0.5)
		draw_line(c + dir * k * 0.42, c + dir * k * 1.08, color, 2.5, true)
	if filled_center: draw_circle(c, k * 0.18, color)


func _icon_blade(c: Vector2, k: float, color: Color) -> void:
	var tip := c + Vector2(k * 0.85, -k * 0.85)
	var hilt := c + Vector2(-k * 0.35, k * 0.35)
	draw_colored_polygon(PackedVector2Array([tip, hilt + Vector2(-k * 0.18, -k * 0.02), hilt + Vector2(k * 0.02, k * 0.18)]), color)
	draw_line(hilt + Vector2(-k * 0.38, -k * 0.05), hilt + Vector2(k * 0.05, k * 0.38), color, 3.0, true)
	draw_line(hilt, c + Vector2(-k * 0.85, k * 0.85), color, 4.0, true)


func _icon_reload(c: Vector2, k: float, color: Color) -> void:
	draw_arc(c, k * 0.7, -PI * 0.35, PI * 1.45, 32, color, 3.0, true)
	var end := c + Vector2(cos(-PI * 0.35), sin(-PI * 0.35)) * k * 0.7
	draw_colored_polygon(PackedVector2Array([end + Vector2(k * 0.38, -k * 0.05), end + Vector2(-k * 0.1, -k * 0.35), end + Vector2(-k * 0.02, k * 0.25)]), color)


func _icon_dodge(c: Vector2, k: float, color: Color) -> void:
	for offset in [-0.35, 0.25]:
		var x: float = c.x + offset * k
		draw_polyline(PackedVector2Array([Vector2(x - k * 0.3, c.y - k * 0.6), Vector2(x + k * 0.3, c.y), Vector2(x - k * 0.3, c.y + k * 0.6)]), color, 3.5, true)


func _icon_jump(c: Vector2, k: float, color: Color) -> void:
	draw_polyline(PackedVector2Array([c + Vector2(-k * 0.45, k * 0.15), c + Vector2(0, -k * 0.55), c + Vector2(k * 0.45, k * 0.15)]), color, 3.0, true)
	draw_line(c + Vector2(0, -k * 0.15), c + Vector2(0, k * 0.7), color, 3.0, true)


func _icon_crouch(c: Vector2, k: float, color: Color) -> void:
	draw_line(c + Vector2(0, -k * 0.75), c + Vector2(0, k * 0.2), color, 3.0, true)
	draw_polyline(PackedVector2Array([c + Vector2(-k * 0.42, -k * 0.15), c + Vector2(0, k * 0.28), c + Vector2(k * 0.42, -k * 0.15)]), color, 3.0, true)
	draw_line(c + Vector2(-k * 0.7, k * 0.68), c + Vector2(k * 0.7, k * 0.68), color, 3.0, true)


func _icon_hand(c: Vector2, k: float, color: Color) -> void:
	# Arrow going down into an open box: "pick up".
	draw_polyline(PackedVector2Array([c + Vector2(-k * 0.75, k * 0.05), c + Vector2(-k * 0.75, k * 0.75), c + Vector2(k * 0.75, k * 0.75), c + Vector2(k * 0.75, k * 0.05)]), color, 3.0, true)
	draw_line(c + Vector2(0, -k * 0.85), c + Vector2(0, k * 0.3), color, 3.0, true)
	draw_polyline(PackedVector2Array([c + Vector2(-k * 0.35, 0), c + Vector2(0, k * 0.38), c + Vector2(k * 0.35, 0)]), color, 3.0, true)


func _icon_swap(c: Vector2, k: float, color: Color) -> void:
	draw_line(c + Vector2(-k * 0.75, -k * 0.3), c + Vector2(k * 0.7, -k * 0.3), color, 3.0, true)
	draw_colored_polygon(PackedVector2Array([c + Vector2(k * 0.85, -k * 0.3), c + Vector2(k * 0.45, -k * 0.62), c + Vector2(k * 0.45, k * 0.02)]), color)
	draw_line(c + Vector2(k * 0.75, k * 0.38), c + Vector2(-k * 0.7, k * 0.38), color, 3.0, true)
	draw_colored_polygon(PackedVector2Array([c + Vector2(-k * 0.85, k * 0.38), c + Vector2(-k * 0.45, k * 0.06), c + Vector2(-k * 0.45, k * 0.7)]), color)


func _icon_cross(c: Vector2, k: float, color: Color) -> void:
	var red := Color(0.86, 0.25, 0.22, color.a)
	draw_rect(Rect2(c - Vector2(k * 0.22, k * 0.7), Vector2(k * 0.44, k * 1.4)), red)
	draw_rect(Rect2(c - Vector2(k * 0.7, k * 0.22), Vector2(k * 1.4, k * 0.44)), red)


func _icon_bag(c: Vector2, k: float, color: Color) -> void:
	draw_rect(Rect2(c + Vector2(-k * 0.65, -k * 0.35), Vector2(k * 1.3, k * 1.1)), color, false, 3.0)
	draw_arc(c + Vector2(0, -k * 0.35), k * 0.35, PI, TAU, 16, color, 3.0, true)
	draw_line(c + Vector2(-k * 0.65, k * 0.15), c + Vector2(k * 0.65, k * 0.15), color, 2.0, true)


func _icon_light(c: Vector2, k: float, color: Color) -> void:
	draw_rect(Rect2(c + Vector2(-k * 0.8, -k * 0.2), Vector2(k * 0.6, k * 0.4)), color)
	draw_colored_polygon(PackedVector2Array([c + Vector2(-k * 0.2, -k * 0.3), c + Vector2(k * 0.85, -k * 0.7), c + Vector2(k * 0.85, k * 0.7), c + Vector2(-k * 0.2, k * 0.3)]), Color(1.0, 0.92, 0.6, color.a * 0.8))


func _icon_pause(c: Vector2, k: float, color: Color) -> void:
	draw_rect(Rect2(c + Vector2(-k * 0.5, -k * 0.6), Vector2(k * 0.32, k * 1.2)), color)
	draw_rect(Rect2(c + Vector2(k * 0.18, -k * 0.6), Vector2(k * 0.32, k * 1.2)), color)
