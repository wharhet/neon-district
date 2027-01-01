class_name InputSetup
extends RefCounted
## 代码注册输入映射：键鼠 + 手柄。触控由 HUD 的虚拟摇杆/按钮提供。

static func register() -> void:
	_key("move_left", [KEY_A, KEY_LEFT])
	_key("move_right", [KEY_D, KEY_RIGHT])
	_key("move_up", [KEY_W, KEY_UP])
	_key("move_down", [KEY_S, KEY_DOWN])
	_key("run", [KEY_SHIFT])
	_key("interact", [KEY_E, KEY_ENTER])
	_key("attack", [KEY_J, KEY_SPACE])
	_key("toggle_map", [KEY_M, KEY_TAB])
	_key("save_game", [KEY_F5])
	_key("load_game", [KEY_F9])
	_key("wait_time", [KEY_T])
	_key("add_marker", [KEY_B])
	_key("close_ui", [KEY_ESCAPE])
	# 手柄：左摇杆移动、A 互动、X 攻击、B 奔跑、Y 地图、Start 存档
	_joy_axis("move_left", JOY_AXIS_LEFT_X, -1.0)
	_joy_axis("move_right", JOY_AXIS_LEFT_X, 1.0)
	_joy_axis("move_up", JOY_AXIS_LEFT_Y, -1.0)
	_joy_axis("move_down", JOY_AXIS_LEFT_Y, 1.0)
	_joy_button("interact", JOY_BUTTON_A)
	_joy_button("attack", JOY_BUTTON_X)
	_joy_button("run", JOY_BUTTON_B)
	_joy_button("toggle_map", JOY_BUTTON_Y)
	_joy_button("save_game", JOY_BUTTON_START)
	# 手柄十字键：移动与破解小游戏共用 move_* 动作
	_joy_button("move_up", JOY_BUTTON_DPAD_UP)
	_joy_button("move_down", JOY_BUTTON_DPAD_DOWN)
	_joy_button("move_left", JOY_BUTTON_DPAD_LEFT)
	_joy_button("move_right", JOY_BUTTON_DPAD_RIGHT)
	# 破解取消：Esc 或手柄 B；关闭界面同样支持 B
	_key("hack_cancel", [KEY_ESCAPE])
	_joy_button("hack_cancel", JOY_BUTTON_B)
	_joy_button("close_ui", JOY_BUTTON_B)

static func _ensure(action: String) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.2)

static func _key(action: String, keys: Array) -> void:
	_ensure(action)
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		if not InputMap.action_has_event(action, ev):
			InputMap.action_add_event(action, ev)

static func _joy_axis(action: String, axis: int, value: float) -> void:
	_ensure(action)
	var ev := InputEventJoypadMotion.new()
	ev.axis = axis
	ev.axis_value = value
	InputMap.action_add_event(action, ev)

static func _joy_button(action: String, button: int) -> void:
	_ensure(action)
	var ev := InputEventJoypadButton.new()
	ev.button_index = button
	InputMap.action_add_event(action, ev)
