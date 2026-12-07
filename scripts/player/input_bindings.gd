class_name InputBindings
extends RefCounted

const ACTIONS := ["move_left", "move_right", "move_forward", "move_back", "sprint", "crouch", "dodge", "aim", "attack", "reload", "interact", "inventory", "pause", "flashlight", "slot_1", "slot_2", "slot_3", "slot_4", "ping", "heal"]


static func configure(custom: Dictionary = {}) -> void:
	for action in ACTIONS:
		if not InputMap.has_action(action): InputMap.add_action(action, 0.18)
		_clear(action)
	_key("move_left", KEY_A)
	_key("move_right", KEY_D)
	_key("move_forward", KEY_W)
	_key("move_back", KEY_S)
	_key("sprint", KEY_SHIFT)
	_key("crouch", KEY_CTRL)
	_key("dodge", KEY_ALT)
	_key("reload", KEY_R)
	_key("interact", KEY_E)
	_key("inventory", KEY_TAB)
	_key("pause", KEY_ESCAPE)
	_key("flashlight", KEY_F)
	_key("slot_1", KEY_1)
	_key("slot_2", KEY_2)
	_key("slot_3", KEY_3)
	_key("slot_4", KEY_4)
	_key("ping", KEY_Q)
	_key("heal", KEY_H)
	_mouse("attack", MOUSE_BUTTON_LEFT)
	_mouse("aim", MOUSE_BUTTON_RIGHT)
	_axis("move_left", JOY_AXIS_LEFT_X, -1)
	_axis("move_right", JOY_AXIS_LEFT_X, 1)
	_axis("move_forward", JOY_AXIS_LEFT_Y, -1)
	_axis("move_back", JOY_AXIS_LEFT_Y, 1)
	_button("attack", JOY_BUTTON_RIGHT_SHOULDER)
	_button("aim", JOY_BUTTON_LEFT_SHOULDER)
	_button("dodge", JOY_BUTTON_A)
	_button("interact", JOY_BUTTON_X)
	_button("reload", JOY_BUTTON_B)
	_button("inventory", JOY_BUTTON_Y)
	_button("pause", JOY_BUTTON_START)
	for action in custom:
		if not InputMap.has_action(action): continue
		var code := int(custom[action])
		if code > 0: _key(action, code)


static func _clear(action: String) -> void:
	InputMap.action_erase_events(action)


static func _key(action: String, code: int) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	InputMap.action_add_event(action, event)


static func _mouse(action: String, button: int) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	InputMap.action_add_event(action, event)


static func _axis(action: String, axis: JoyAxis, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = value
	InputMap.action_add_event(action, event)


static func _button(action: String, button: JoyButton) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	InputMap.action_add_event(action, event)
