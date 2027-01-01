extends Node
## 《带她回家》第一步集成测试：真实输入事件（Input.parse_input_event）驱动两条路线。
## 运行：godot --headless --path . res://tests/mission_scene.tscn
## 长距离移动用传送辅助（同既有 playthrough 测试做法），关键动作全部走真实键盘/鼠标事件。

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

func _key(code: Key, pressed: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = pressed
	Input.parse_input_event(ev)

func _tap(code: Key) -> void:
	_key(code, true)
	await get_tree().process_frame
	await get_tree().physics_frame
	_key(code, false)
	await get_tree().process_frame
	await get_tree().physics_frame

func _click() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	Input.parse_input_event(ev)
	await get_tree().process_frame
	await get_tree().physics_frame
	ev = InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = false
	Input.parse_input_event(ev)
	await get_tree().process_frame
	await get_tree().physics_frame

func _turn_to(target_yaw: float) -> void:
	# 用真实键盘事件 [ ] 转视角（headless 下鼠标 relative 投递不可靠）
	for i in 300:
		var diff := wrapf(target_yaw - alley.yaw, -PI, PI)
		if absf(diff) < 0.05:
			break
		var code := KEY_BRACKETLEFT if diff > 0.0 else KEY_BRACKETRIGHT
		_key(code, true)
		await get_tree().physics_frame
		_key(code, false)

func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout

func _new_alley() -> void:
	if alley != null:
		alley.queue_free()
		await get_tree().physics_frame
		await get_tree().physics_frame
	alley = load("res://scenes/alley3d/alley.tscn").instantiate()
	add_child(alley)
	await get_tree().physics_frame
	await get_tree().physics_frame
	mission = alley.mission
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _accept_mission() -> void:
	alley.player.position = Vector3(1.8, 0.1, 0.6)
	await get_tree().physics_frame
	await _tap(KEY_E)
	_check("E 打开接单对话", mission.dialogue_open)
	await _tap(KEY_3) # 问目标情况
	_check("对话选项：问情况后仍可接单", mission.dialogue_open and mission.stage == 0)
	await _tap(KEY_1) # 接了
	_check("接单后进入潜入阶段", mission.stage == 1)
	await _tap(KEY_1) # 出发，关闭
	_check("对话关闭解锁移动", not mission.dialogue_open and not alley.input_locked)

func _escort_and_settle(stealth := false) -> void:
	# 转身朝巷口（+Z），按住 W+Shift 真实移动一段，验证人质跟随
	# stealth 时玩家已保持蹲行
	await _turn_to(PI)
	var hostage_start: Vector3 = mission.hostage.global_position
	_key(KEY_W, true)
	_key(KEY_SHIFT, true)
	await _wait(2.8 if stealth else 2.0)
	_key(KEY_W, false)
	_key(KEY_SHIFT, false)
	if stealth:
		await _tap(KEY_X)
	_check("护送：人质跟随移动", mission.hostage.global_position.distance_to(hostage_start) > 3.0)
	# 传送辅助跳过长距离返程（人质防卡死跟上）
	alley.player.position = Vector3(1.6, 0.1, -2.2)
	await _wait(0.6)
	alley.player.position = Vector3(1.9, 0.1, 0.4)
	await get_tree().physics_frame
	await _tap(KEY_E) # 结算对话
	_check("回到委托人触发结算对话", mission.dialogue_open)
	await _tap(KEY_1) # 结账
	_check("结算完成（阶段3）", mission.stage == 3)
	_check("结算报酬到账", mission.money >= 1150)
	_check("声望增加", mission.reputation >= 1)
	var money_before: int = mission.money
	await _tap(KEY_1) # 买皮下护甲
	_check("钱解锁第二义体（皮下护甲）", mission.armor_owned and mission.money == money_before - 700)
	await _tap(KEY_1) # 关闭
	_check("购买后对话关闭", not mission.dialogue_open)

func _ready() -> void:
	Engine.time_scale = 3.0
	get_tree().create_timer(170.0, true, false, true).timeout.connect(func() -> void:
		printerr("FAIL  测试超时看门狗")
		get_tree().quit(2))
	# ---------- 路线一：潜行 ----------
	await _new_alley()
	_check("据点敌人齐全（4守卫+1头目）", mission.enemies.size() == 5)
	_check("无人机存在", mission.drone != null)
	await _accept_mission()
	# 冲刺义体（巷口安全区测试，避免惊动无人机）
	var pos_before: Vector3 = alley.player.position
	await _turn_to(0.0)
	_key(KEY_W, true)
	await _tap(KEY_Q)
	await _wait(0.5)
	_key(KEY_W, false)
	_check("冲刺义体位移+冷却", alley.player.position.distance_to(pos_before) > 1.2 and mission.dash_cd > 0.0)
	# 蹲行
	await _tap(KEY_X)
	await get_tree().physics_frame
	_check("蹲行减速生效", mission.crouching and alley.move_speed_mult < 0.6)
	# 潜行击倒全部敌人（逐个绕到背后按 F）
	for e in mission.enemies:
		for attempt in 4:
			if e.is_down():
				break
			# 躲掩体后等警戒消退，再摸到目标背后击倒（模拟等巡逻空档）
			alley.player.position = Vector3(0, 0.1, -20.0) # 躲藏点：守卫/无人机视野外（旧点 -31.5 在守卫视野内）
			for w in 40:
				await _wait(0.25)
				var meter: float = mission.drone_detect
				for other in mission.enemies:
					meter = maxf(meter, other.detect_meter)
				if meter < 0.08:
					break
			var facing: Vector3 = e.global_transform.basis.z
			alley.player.position = e.global_position - facing * 1.15 + Vector3(0, 0.05, 0)
			await get_tree().physics_frame
			await _tap(KEY_F)
	_check("潜行击倒 5 名敌人", mission.stats["knockdowns"] == 5)
	_check("潜行路线未被发现", not mission.stats["detected"])
	_check("潜行路线零击杀", mission.stats["kills"] == 0)
	# 保持蹲行解救人质，避免无人机侦测
	# 解救人质
	alley.player.position = mission.hostage.global_position + Vector3(0.9, 0, 0.9)
	await get_tree().physics_frame
	await _tap(KEY_E)
	_check("解救人质进入护送阶段", mission.stage == 2 and mission.hostage_freed)
	await _escort_and_settle(true)
	_check("潜行结算后仍未被发现", not mission.stats["detected"])
	# 存档往返
	await _tap(KEY_F5)
	var saved_money: int = mission.money
	mission.money = 0
	await _tap(KEY_F9)
	_check("F5/F9 存档恢复金钱与义体", mission.money == saved_money and mission.armor_owned)
	# ---------- 路线二：强攻 ----------
	await _new_alley()
	await _accept_mission()
	# 正面接近守卫开枪
	var guard: CharacterBody3D = mission.enemies[0]
	alley.player.position = Vector3(guard.global_position.x, 0.1, guard.global_position.z + 7.0)
	await _turn_to(0.0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	await _click()
	_check("手枪射击命中守卫", guard.hp < guard.max_hp)
	_check("弹药消耗", mission.ammo == mission.mag_size - 1)
	await _click()
	_check("强攻击杀守卫", guard.state == "dead" and mission.stats["kills"] >= 1)
	_check("强攻被发现", mission.stats["detected"])
	# 换弹
	await _tap(KEY_R)
	await _wait(1.6)
	_check("换弹完成", mission.ammo == mission.mag_size)
	# 冲刺突进后解救（其余敌人仍在，护送段靠传送辅助脱离火力）
	await _tap(KEY_Q)
	alley.player.position = mission.hostage.global_position + Vector3(0.9, 0, 0.9)
	await get_tree().physics_frame
	await _tap(KEY_E)
	_check("强攻路线解救人质", mission.stage == 2)
	await _escort_and_settle()
	_check("强攻路线打通结算", mission.stage == 3)
	# ---------- 路线三：被发现 -> 脱离 -> 搜索 -> 回巡逻 -> 再潜行 ----------
	await _new_alley()
	await _accept_mission()
	var g3: CharacterBody3D = mission.enemies[0]
	var f3: Vector3 = g3.global_transform.basis.z
	alley.player.position = g3.global_position + f3 * 5.0 + Vector3(0, 0.05, 0)
	for w in 40:
		await _wait(0.25)
		if g3.state == "combat":
			break
	_check("被发现进入战斗", g3.state == "combat" and mission.stats["detected"])
	alley.player.position = Vector3(0, 0.1, -18.0) # 脱离视野躲藏
	await _tap(KEY_X) # 蹲行
	var saw_search := false
	for w in 80:
		await _wait(0.5)
		if g3.state == "search":
			saw_search = true
		if g3.state == "patrol":
			break
	_check("丢失视野8秒后搜索最后位置", saw_search)
	_check("搜不到回到巡逻（仇恨回落）", g3.state == "patrol" and g3.detect_meter < 0.1)
	var f3b: Vector3 = g3.global_transform.basis.z
	alley.player.position = g3.global_position - f3b * 1.15 + Vector3(0, 0.05, 0)
	await get_tree().physics_frame
	await _tap(KEY_F)
	_check("回巡逻后可重新潜行击倒", g3.state == "ko")
	await _tap(KEY_X)
	# ---------- 路线四：读档复活敌人 + 倒地不挡子弹 ----------
	await _new_alley()
	await _accept_mission()
	var g4: CharacterBody3D = mission.enemies[0]
	var g4b: CharacterBody3D = mission.enemies[1]
	var saved_pos: Vector3 = g4.global_position
	await _tap(KEY_F5) # 存档时敌人活着
	alley.player.position = Vector3(g4.global_position.x, 0.1, g4.global_position.z + 7.0)
	await _turn_to(0.0)
	await get_tree().physics_frame
	await _click()
	await _click()
	_check("读档测试前击杀守卫", g4.state == "dead")
	_check("倒地敌人碰撞层已关闭", not g4.get_collision_layer_value(3))
	# 把另一名守卫放到尸体正后方，射击应穿过尸体命中
	g4.position = Vector3(0, 0.1, -30.0) # 开阔处，避免掩体挡线
	g4b.position = Vector3(0, 0.1, -32.0)
	g4b.state = "patrol" # 原地站定，避免横移使站位不确定
	g4b.patrol_points = [Vector3(0, 0.1, -32.0)]
	g4b.detect_meter = 0.0
	alley.player.position = Vector3(0, 0.1, -25.0)
	alley.pitch = 0.0
	await _turn_to(0.0)
	await get_tree().physics_frame
	for shot in 6: # 守卫横移中，每枪前复位站位
		g4b.position = Vector3(0, 0.1, -32.0)
		g4b.velocity = Vector3.ZERO
		alley.pitch = 0.0
		await _click()
		if g4b.hp < g4b.max_hp:
			break
	_check("倒地敌人不挡子弹（命中其后守卫）", g4b.hp < g4b.max_hp)
	await _tap(KEY_F9) # 读档复活
	await get_tree().physics_frame
	_check("读档复活敌人（存活+满血）", not g4.is_down() and g4.hp == g4.max_hp)
	_check("读档恢复敌人位置", g4.global_position.distance_to(saved_pos) < 1.5)
	_check("读档恢复敌人碰撞", g4.get_collision_layer_value(3))
	_check("读档恢复无人机存活+碰撞", mission.drone_state == "patrol"
		and (mission.drone.get_meta("area") as Area3D).collision_layer == 4)
	await _tap(KEY_X) # 蹲行摸背后
	var f4: Vector3 = g4.global_transform.basis.z
	alley.player.position = g4.global_position - f4 * 1.15 + Vector3(0, 0.05, 0)
	await get_tree().physics_frame
	await _tap(KEY_F)
	_check("读档复活后可潜行击倒", g4.state == "ko")
	print("----")
	print("结果：%d 通过，%d 失败" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)
