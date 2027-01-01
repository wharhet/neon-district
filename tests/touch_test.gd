extends Node
## 触屏真实输入测试：InputEventScreenTouch/Drag 驱动摇杆/按钮/转镜头。
var _passed := 0
var _failed := 0
var alley: Node3D
var mission: Node

func _check(name: String, cond: bool) -> void:
	if cond:
		_passed += 1
		print("PASS  ", name)
	else:
		_failed += 1
		printerr("FAIL  ", name)

func _touch(pos: Vector2, pressed: bool, index: int = 0) -> void:
	var ev := InputEventScreenTouch.new()
	ev.index = index
	ev.position = pos
	ev.pressed = pressed
	Input.parse_input_event(ev)

func _drag(pos: Vector2, relative: Vector2, index: int = 0) -> void:
	var ev := InputEventScreenDrag.new()
	ev.index = index
	ev.position = pos
	ev.relative = relative
	Input.parse_input_event(ev)

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame
		await get_tree().physics_frame

func _btn_center(text: String) -> Vector2:
	for c in mission.touch_layer.get_children():
		if c is Button and c.text == text:
			return c.get_global_rect().get_center()
	return Vector2(-1, -1)

func _ready() -> void:
	get_window().size = Vector2i(1920, 1080)
	alley = load("res://scenes/alley3d/alley.tscn").instantiate()
	add_child(alley)
	await _frames(5)
	mission = alley.mission
	mission.touch_layer.visible = true
	await _frames(3)
	# 1 摇杆拖动移动
	var joy_center: Vector2 = mission._joy_base.get_global_rect().get_center()
	var pos0: Vector3 = alley.player.position
	_touch(joy_center + Vector2(0, -100), true, 1)
	await _frames(3)
	_check("摇杆拖动产生方向", mission.touch_dir.y < -0.5)
	_drag(joy_center + Vector2(0, -110), Vector2(0, -10), 1)
	await _frames(30)
	_check("摇杆拖动玩家移动", alley.player.position.distance_to(pos0) > 0.5)
	_touch(joy_center + Vector2(0, -110), false, 1)
	await _frames(3)
	_check("摇杆松手归零", mission.touch_dir == Vector2.ZERO)
	# 3 冲刺按钮（先摇杆给方向）
	_touch(joy_center + Vector2(0, -100), true, 1)
	await _frames(3)
	_touch(_btn_center("冲刺"), true, 3)
	await _frames(3)
	_touch(_btn_center("冲刺"), false, 3)
	_check("冲刺按钮可点(进入冷却)", mission.dash_cd > 0.0)
	_touch(joy_center + Vector2(0, -100), false, 1)
	await _frames(3)
	# 4 互动按钮：传送到委托人旁点互动开对话，再点选项接单
	alley.player.position = mission.client.position + Vector3(0, 0, 1.2)
	await _frames(3)
	_touch(_btn_center("互动"), true, 4)
	await _frames(3)
	_touch(_btn_center("互动"), false, 4)
	await _frames(3)
	_check("互动按钮可点(打开对话)", mission.dialogue_open)
	if mission.dialogue_open and mission.dialogue_options.get_child_count() > 0:
		var opt: Button = mission.dialogue_options.get_child(0)
		_touch(opt.get_global_rect().get_center(), true, 5)
		await _frames(3)
		_check("对话选项触摸可点(已接单)", mission.stage >= 1)
	# 关对话（点"出发"）后测射击
	if mission.dialogue_open and mission.dialogue_options.get_child_count() > 0:
		var opt2: Button = mission.dialogue_options.get_child(0)
		_touch(opt2.get_global_rect().get_center(), true, 7)
		await _frames(3)
		_touch(opt2.get_global_rect().get_center(), false, 7)
		await _frames(3)
	var ammo0: int = mission.ammo
	_touch(_btn_center("射击"), true, 2)
	await _frames(3)
	_touch(_btn_center("射击"), false, 2)
	await _frames(3)
	_check("射击按钮可点(弹药减少)", mission.ammo < ammo0)
	# 5 右半屏拖动转镜头（避开按钮区：屏幕中上部）
	var yaw0: float = alley.yaw
	_touch(Vector2(1400, 300), true, 6)
	await _frames(2)
	_drag(Vector2(1250, 300), Vector2(-150, 0), 6)
	await _frames(3)
	_touch(Vector2(1250, 300), false, 6)
	_check("拖动转镜头生效", absf(alley.yaw - yaw0) > 0.2)
	# 6 多指同键只触发一次：两指同按射击，弹药只减1
	var ammo1: int = mission.ammo
	_touch(_btn_center("射击"), true, 10)
	await _frames(2)
	_touch(_btn_center("射击"), true, 11)
	await _frames(2)
	_touch(_btn_center("射击"), false, 10)
	_touch(_btn_center("射击"), false, 11)
	await _frames(2)
	_check("两指同按射击只触发一次", mission.ammo == ammo1 - 1)
	# 7 多指并行：摇杆+瞄准同时按住互不干扰
	_touch(joy_center + Vector2(0, -100), true, 12)
	_touch(_btn_center("瞄准"), true, 13)
	await _frames(3)
	_check("多指摇杆与瞄准并行", mission.touch_dir.y < -0.5 and mission.aiming)
	_touch(_btn_center("瞄准"), false, 13)
	_touch(joy_center + Vector2(0, -100), false, 12)
	await _frames(2)
	_check("多指松开各自归零", mission.touch_dir == Vector2.ZERO and not mission.aiming)
	# 8 对话选项两指同点只触发一次（不跳过下一段对话）
	mission.stage = 0 # 回到接单前状态测对话单次触发
	alley.player.position = mission.client.position + Vector3(0, 0, 1.2)
	await _frames(3)
	_touch(_btn_center("互动"), true, 14)
	await _frames(3)
	_touch(_btn_center("互动"), false, 14)
	await _frames(3)
	if mission.dialogue_open and mission.dialogue_options.get_child_count() > 0:
		var opt3: Button = mission.dialogue_options.get_child(0)
		var c3: Vector2 = opt3.get_global_rect().get_center()
		_touch(c3, true, 15)
		_touch(c3, true, 16)
		await _frames(3)
		_touch(c3, false, 15)
		_touch(c3, false, 16)
		await _frames(3)
		_check("对话选项两指同点只触发一次", mission.dialogue_open)
	else:
		_check("对话选项两指同点只触发一次", false)
	print("触屏结果：%d 通过，%d 失败" % [_passed, _failed])
	get_tree().quit(0 if _failed == 0 else 1)
