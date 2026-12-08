class_name InputBindings
extends RefCounted

const ACTIONS := ["move_left", "move_right", "move_forward", "move_back", "sprint", "crouch", "jump", "dodge", "aim", "attack", "reload", "interact", "inventory", "pause", "flashlight", "slot_1", "slot_2", "slot_3", "slot_4", "ping", "heal", "weapon_next"]


static func configure(custom: Dictionary = {}, touch_only: bool = false) -> void:
	for action in ACTIONS:
		if not InputMap.has_action(action): InputMap.add_action(action, 0.18)
		_clear(action)
	_key("move_left", KEY_A)
	_key("move_right", KEY_D)
	_key("move_forward", KEY_W)
	_key("move_back", KEY_S)
	_key("sprint", KEY_SHIFT)
	_key("crouch", KEY_CTRL)
	_key("jump", KEY_SPACE)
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
	# On touch screens Godot emulates a mouse from the first finger; binding the mouse there
	# would fire the weapon whenever the joystick is touched.
	if not touch_only:
		_mouse("attack", MOUSE_BUTTON_LEFT)
		_mouse("aim", MOUSE_BUTTON_RIGHT)
		_mouse("weapon_next", MOUSE_BUTTON_WHEEL_DOWN)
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
	_button("weapon_next", JOY_BUTTON_DPAD_RIGHT)
	_button("heal", JOY_BUTTON_DPAD_UP)
	_button("flashlight", JOY_BUTTON_DPAD_DOWN)
	_button("crouch", JOY_BUTTON_RIGHT_STICK)
	_button("jump", JOY_BUTTON_DPAD_LEFT)
	_button("sprint", JOY_BUTTON_LEFT_STICK)
	for action in custom:
		if not InputMap.has_action(action): continue
		var code := int(custom[action])
		if code > 0: _key(action, code)


static func is_touch_device() -> bool:
	return OS.has_feature("mobile") or "--touch-qa" in OS.get_cmdline_user_args()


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
