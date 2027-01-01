extends Node
## 触摸事件自动化测试：摇杆拖动移动、多点触控边走边按、对话触摸选项。
var main: Node
var passed := 0
var failed := 0

func check(name: String, ok: bool) -> void:
	if ok: passed += 1; print("PASS ", name)
	else: failed += 1; print("FAIL ", name)

func touch(index: int, pos: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = pos
	e.pressed = pressed
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func drag(index: int, pos: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = index
	e.position = pos
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func wait_frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func _ready() -> void:
	get_window().size = Vector2i(1280, 720)
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await wait_frames(5)
	var start: Vector3 = main.player.position
	# 1 摇杆拖动向上移动（index 0）
	touch(0, Vector2(160, 540), true)
	drag(0, Vector2(160, 455))
	await wait_frames(30)
	check("摇杆拖动移动", main.player.position.z < start.z - 0.8)
	check("移动后 y 不变不下落", absf(main.player.position.y) < 0.001)
	check("摇杆向量非零", main.ui.joy_vector.length() > 0.5)
	# 2 多点触控：保持摇杆，另一指按冲刺（index 1）
	var before_dash: Vector3 = main.player.position
	touch(1, Vector2(1155, 365), true)
	await wait_frames(3)
	touch(1, Vector2(1155, 365), false)
	await wait_frames(15)
	check("边走边按冲刺生效", main.dash_count == 1 and main.player.position.z < before_dash.z - 0.8)
	# 3 边走边按攻击（index 2）
	touch(2, Vector2(1135, 545), true)
	await wait_frames(3)
	touch(2, Vector2(1135, 545), false)
	check("边走边按攻击生效", main.attack_count == 1)
	check("攻击时摇杆仍保持", main.ui.joy_vector.length() > 0.5)
	# 4 松开摇杆停下
	touch(0, Vector2(160, 455), false)
	await wait_frames(3)
	check("松开摇杆归零", main.ui.joy_vector == Vector2.ZERO)
	# 5 对话：传送到 NPC 旁（测试辅助），触摸交互开对话，触摸选项接单
	main.player.position = main.npc.position + Vector3(0, 0, 1.6)
	await wait_frames(3)
	touch(3, Vector2(985, 610), true)
	await wait_frames(3)
	touch(3, Vector2(985, 610), false)
	check("触摸交互弹出对话", main.ui.dialog_open)
	touch(4, Vector2(440, 635), true)  # 选项1「接单」
	await wait_frames(3)
	touch(4, Vector2(440, 635), false)
	check("触摸选项接单后显示回应", main.ui.dialog_open and main.hint.text.contains("已接单"))
	touch(5, Vector2(440, 635), true)  # 「知道了」
	await wait_frames(3)
	touch(5, Vector2(440, 635), false)
	check("触摸关闭对话", not main.ui.dialog_open)
	# 6 静置 2 秒角色/NPC/相机不掉
	await wait_frames(120)
	check("静置后角色 y 仍为 0", absf(main.player.position.y) < 0.001)
	check("NPC 不下落", absf(main.npc.position.y) < 0.1)
	check("相机不下落", main.camera.position.y > 10.0)
	print("触摸测试结果：%d 通过，%d 失败" % [passed, failed])
	get_tree().quit(1 if failed > 0 else 0)
