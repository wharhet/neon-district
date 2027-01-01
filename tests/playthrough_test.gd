extends Node
## 整合通关测试：真实键盘输入事件 + 真实移动/碰撞走完整条主线与两条支线，并计时。
## 不直接调用任务函数推进流程；仅读取状态做断言。
## Engine.time_scale 加速物理，计时按游戏内秒数（delta 已含缩放）统计。
## 运行：godot --headless --path . res://tests/playthrough_scene.tscn

var _passed: int = 0
var _failed: int = 0
var main: Node
var _held: Dictionary = {}
var _elapsed: float = 0.0
var _distance: float = 0.0
var _last_pos: Vector2 = Vector2.ZERO
var _dialogue_lines: int = 0
var _timing: bool = false

const TIME_SCALE := 10.0

func _check(name: String, cond: bool) -> void:
	if cond:
		_passed += 1
		print("PASS  ", name)
	else:
		_failed += 1
		printerr("FAIL  ", name)

func _physics_process(delta: float) -> void:
	if _timing and main != null and is_instance_valid(main):
		_elapsed += delta
		var step_dist: float = main.player.position.distance_to(_last_pos)
		if step_dist < 120.0: # 忽略传送/重生跳变
			_distance += step_dist
		_last_pos = main.player.position

# ---------- 真实输入 ----------
func _key(code: int, pressed: bool) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.pressed = pressed
	Input.parse_input_event(ev)

func _tap(code: int) -> void:
	_key(code, true)
	await get_tree().process_frame
	await get_tree().process_frame
	_key(code, false)
	await get_tree().process_frame

func _set_held(codes: Array) -> void:
	for code in _held.keys():
		if not codes.has(code):
			_key(code, false)
			_held.erase(code)
	for code in codes:
		if not _held.has(code):
			_key(code, true)
			_held[code] = true

func _release_all() -> void:
	_set_held([])

func _close_dialogue() -> void:
	var guard := 0
	while main.hud.dialogue_active() and guard < 30:
		_dialogue_lines += 1
		await _tap(KEY_E)
		guard += 1

func _interact() -> void:
	await _tap(KEY_E)
	await _close_dialogue()

# ---------- 真实移动（奔跑 + 碰撞滑动 + 卡住时侧移绕行） ----------
func _walk_to(target: Vector2, arrive: float = 70.0, timeout: float = 300.0) -> bool:
	for attempt in 2:
		if await _walk_path_once(target, arrive):
			return true
		if main.hud.dialogue_active():
			await _close_dialogue()
	return false

func _walk_path_once(target: Vector2, arrive: float) -> bool:
	for wp in _path_to(target):
		var is_final: bool = wp == target
		if not await _walk_dynamic(func() -> Vector2: return wp,
				arrive if is_final else 72.0, 35.0):
			return false
	return true

func _walk_to_node(node: Node2D, arrive: float = 70.0) -> bool:
	if not await _walk_to(node.position, arrive + 30.0):
		return false
	return await _walk_dynamic(func() -> Vector2: return node.position, arrive, 60.0)

func _walk_dynamic(get_target: Callable, arrive: float, timeout: float) -> bool:
	if main.hud.dialogue_active():
		await _close_dialogue()
	var waited := 0.0
	var step := TIME_SCALE / float(Engine.physics_ticks_per_second)
	var stuck_timer := 0.0
	var stuck_ref: Vector2 = main.player.position
	var sidestep := 0.0
	var sidestep_sign := 1.0
	while waited < timeout:
		var target: Vector2 = get_target.call()
		var to_target: Vector2 = target - main.player.position
		if to_target.length() <= arrive:
			_release_all()
			return true
		var dir := to_target.normalized()
		if sidestep > 0.0:
			sidestep -= step
			dir = dir.rotated(PI / 2.0 * sidestep_sign)
		var codes: Array = [KEY_SHIFT]
		if dir.x > 0.35:
			codes.append(KEY_D)
		elif dir.x < -0.35:
			codes.append(KEY_A)
		if dir.y > 0.35:
			codes.append(KEY_S)
		elif dir.y < -0.35:
			codes.append(KEY_W)
		_set_held(codes)
		await get_tree().physics_frame
		waited += step
		stuck_timer += step
		if stuck_timer >= 2.0:
			if main.player.position.distance_to(stuck_ref) < 36.0 and sidestep <= 0.0:
				sidestep = 1.4
				sidestep_sign = -sidestep_sign
			stuck_timer = 0.0
			stuck_ref = main.player.position
	_release_all()
	printerr("walk timeout, player=", main.player.position, " target=", get_target.call())
	return false

func _cell_blocked(c: Vector2) -> bool:
	if c.x > 6400.0:
		return false
	for cv in main.world.chunks.values():
		for b in cv.buildings:
			if (b["rect"] as Rect2).grow(28.0).has_point(c):
				return true
	return false

func _path_to(target: Vector2) -> Array:
	## 测试用网格 A*（200px 格），避开建筑；移动本身仍是真实输入+碰撞。
	if target.x > 6400.0 or main.player.position.x > 6400.0:
		return [target]
	var n := 32
	var cell := 200.0
	var start := Vector2i(clampi(int(main.player.position.x / cell), 0, n - 1),
		clampi(int(main.player.position.y / cell), 0, n - 1))
	var goal := Vector2i(clampi(int(target.x / cell), 0, n - 1),
		clampi(int(target.y / cell), 0, n - 1))
	var open: Array = [start]
	var came: Dictionary = {}
	var gscore: Dictionary = {start: 0.0}
	var closed: Dictionary = {}
	while not open.is_empty():
		var cur: Vector2i = open[0]
		var best := INF
		for c in open:
			var f: float = float(gscore.get(c, INF)) + Vector2(c - goal).length()
			if f < best:
				best = f
				cur = c
		open.erase(cur)
		if cur == goal:
			var path: Array = []
			var node := cur
			while came.has(node):
				path.push_front(Vector2(node) * cell + Vector2(100, 100))
				node = came[node]
			path.append(target)
			return path
		closed[cur] = true
		for dx in [-1, 0, 1]:
			for dy in [-1, 0, 1]:
				if dx == 0 and dy == 0:
					continue
				var nb := cur + Vector2i(dx, dy)
				if nb.x < 0 or nb.y < 0 or nb.x >= n or nb.y >= n or closed.has(nb):
					continue
				var center := Vector2(nb) * cell + Vector2(100, 100)
				if nb != goal and _cell_blocked(center):
					continue
				var ng: float = float(gscore.get(cur, INF)) + Vector2(dx, dy).length()
				if ng < float(gscore.get(nb, INF)):
					gscore[nb] = ng
					came[nb] = cur
					if not open.has(nb):
						open.append(nb)
	return [target]

func _go_interact_node(node: Node2D) -> bool:
	if node is Pickup:
		for attempt in 3:
			if not await _walk_to_node(node, 55.0):
				return false
			await _interact()
			if (node as Pickup).taken:
				return true
		printerr("pickup retry failed: ", (node as Pickup).pickup_id,
			" player=", main.player.position, " target=", node.position)
		return false
	if not await _walk_to_node(node, 55.0):
		return false
	await _interact()
	return true

func _go_interact_pos(pos: Vector2) -> bool:
	if not await _walk_to(pos):
		return false
	await _interact()
	return true

func _go_hack(node_data: Dictionary) -> bool:
	if not await _walk_to(node_data["pos"]):
		return false
	await _tap(KEY_E)
	var codes := {"W": KEY_W, "A": KEY_A, "S": KEY_S, "D": KEY_D}
	for letter in node_data["sequence"]:
		await _tap(codes[letter])
	await _close_dialogue()
	return main.quests.evidence.has(node_data["id"])

func _go_door(door: Dictionary, enter: bool) -> bool:
	var target: Vector2 = door["door_pos"] if enter else door["room_center"] + Vector2(0, 300)
	if not await _walk_to(target):
		return false
	await _tap(KEY_E)
	await get_tree().physics_frame
	return true

func _fight(enemy: Node2D) -> bool:
	var guard := 0
	while enemy.alive and guard < 30:
		if main.hud.dialogue_active():
			await _close_dialogue()
		if main.player.position.distance_to(enemy.position) > 72.0:
			await _walk_to_node(enemy, 62.0)
		main.player.facing = (enemy.position - main.player.position).normalized()
		await _tap(KEY_J)
		await get_tree().create_timer(0.04).timeout
		guard += 1
	return not enemy.alive

func _spawn_main() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().physics_frame
	await get_tree().physics_frame
	await _close_dialogue()

func _free_main() -> void:
	_release_all()
	remove_child(main)
	main.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	main = null

func _ready() -> void:
	Engine.time_scale = TIME_SCALE
	await _test_restart_load_no_reward()
	await _test_marker_and_touch()
	await _test_map_touch_marker()
	await _test_hack_cancel_death_load()
	await _test_touch_mainline()
	await _test_playthrough()
	Engine.time_scale = 1.0
	print("----")
	print("整合结果：%d 通过，%d 失败" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)

## 1) 真实战斗击败敌人 → F5 存档 → 重启场景 → F9 读档，金钱不变
func _test_restart_load_no_reward() -> void:
	await _spawn_main()
	var drone: Node2D = main.enemies["drone_3"]
	var credits_before: int = main.quests.credits
	var guard := 0
	while drone.alive and guard < 12:
		await _walk_to_node(drone, 58.0)
		# 朝向敌人：朝它走一小步定方向，再按 J 攻击
		var dir: Vector2 = (drone.position - main.player.position).normalized()
		main.player.facing = dir
		await _tap(KEY_J)
		await get_tree().create_timer(0.05).timeout
		guard += 1
	_check("真实移动+J攻击击败无人机", not drone.alive)
	_check("击杀有奖励（可能含隐藏地点奖励）", main.quests.credits >= credits_before + 15)
	var saved_credits: int = main.quests.credits
	await _tap(KEY_F5)
	await _free_main()
	# 重启：全新主场景实例，再用 F9 读档
	await _spawn_main()
	_check("重启后金钱为初始值", main.quests.credits == 0)
	await _tap(KEY_F9)
	await get_tree().physics_frame
	_check("重启后读档金钱不变（不重复发奖）", main.quests.credits == saved_credits)
	_check("读档后敌人保持已击败", not main.enemies["drone_3"].alive)
	await _tap(KEY_F9)
	_check("重复读档金钱仍不变", main.quests.credits == saved_credits)
	await _free_main()

## 2) 任务标记随昼夜指向 NPC 当前位置；4) 触屏不误触发攻击，鼠标可以
func _test_marker_and_touch() -> void:
	await _spawn_main()
	_check("开局距天黑≥3分钟", main.day_night.seconds_until_dusk() >= 180.0)
	var cen: Node2D = main.npcs["cen"]
	_check("白天标记指向岑姨当前位置",
		main.objective_positions().size() == 1
		and (main.objective_positions()[0] as Vector2).distance_to(cen.position) < 1.0)
	await _tap(KEY_T) # 等待到夜晚
	await get_tree().physics_frame
	_check("夜间岑姨已移动且标记跟随",
		cen.position == cen.night_pos
		and (main.objective_positions()[0] as Vector2).distance_to(cen.position) < 1.0)
	await _tap(KEY_T) # 回到白天
	await get_tree().physics_frame
	# 触屏点按不得触发攻击
	main.player._attack_cd = 0.0
	var touch := InputEventScreenTouch.new()
	touch.position = Vector2(640, 360)
	touch.pressed = true
	Input.parse_input_event(touch)
	await get_tree().process_frame
	await get_tree().process_frame
	_check("触屏点按不触发攻击", main.player._attack_cd <= 0.0)
	# 真实鼠标左键应触发攻击
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(760, 360)
	Input.parse_input_event(motion)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = Vector2(760, 360)
	click.pressed = true
	Input.parse_input_event(click)
	await get_tree().process_frame
	await get_tree().process_frame
	_check("鼠标左键可触发攻击", main.player._attack_cd > 0.0)
	await _free_main()

## 地图界面触屏点按添加标记（真实触摸事件，鼠标模拟已关闭）
func _test_map_touch_marker() -> void:
	await _spawn_main()
	await _tap(KEY_M)
	await get_tree().process_frame
	_check("地图已打开", main.hud.map_view.visible)
	var before: int = main.manual_markers.size()
	var target_world := Vector2(3200, 3200)
	var local_pos: Vector2 = main.hud.map_view._to_map(target_world)
	var global_pos: Vector2 = main.hud.map_view.global_position + local_pos
	_touch_event(global_pos, true, 0)
	await get_tree().process_frame
	await get_tree().process_frame
	_touch_event(global_pos, false, 0)
	await get_tree().process_frame
	_check("触屏点按地图添加标记", main.manual_markers.size() == before + 1
		and (main.manual_markers[-1] as Vector2).distance_to(target_world) < 120.0)
	await _tap(KEY_M)
	await _free_main()

## 破解取消（Esc/手柄B）+ 手柄十字键输入 + 破解中死亡/读档清除状态
func _test_hack_cancel_death_load() -> void:
	await _spawn_main()
	main.quests.main_step = 2 # 场景 setup：已完成终端调查
	var h: Dictionary = GameData.hack_nodes()[0]
	for attempt in 3:
		await _walk_to(h["pos"], 45.0)
		await _tap(KEY_E)
		if not main._hack.is_empty():
			break
		await _close_dialogue()
	_check("破解开始显示触屏键盘", main.hud.hack_panel_visible() and not main._hack.is_empty())
	# 手柄十字键输入第一个字母
	var dpad := {"W": JOY_BUTTON_DPAD_UP, "A": JOY_BUTTON_DPAD_LEFT,
		"S": JOY_BUTTON_DPAD_DOWN, "D": JOY_BUTTON_DPAD_RIGHT}
	var ev := InputEventJoypadButton.new()
	ev.button_index = dpad[str(h["sequence"][0])]
	ev.pressed = true
	Input.parse_input_event(ev)
	await get_tree().process_frame
	await get_tree().process_frame
	_check("手柄十字键可输入破解序列", int(main._hack.get("index", 0)) == 1)
	var ev2 := InputEventJoypadButton.new()
	ev2.button_index = dpad[str(h["sequence"][0])]
	ev2.pressed = false
	Input.parse_input_event(ev2)
	# 手柄 B 取消
	var cancel_ev := InputEventJoypadButton.new()
	cancel_ev.button_index = JOY_BUTTON_B
	cancel_ev.pressed = true
	Input.parse_input_event(cancel_ev)
	await get_tree().process_frame
	await get_tree().process_frame
	_check("手柄B取消破解并解锁移动", main._hack.is_empty()
		and not main.hud.hack_panel_visible() and not main.player.controls_locked)
	var cancel_up := InputEventJoypadButton.new()
	cancel_up.button_index = JOY_BUTTON_B
	cancel_up.pressed = false
	Input.parse_input_event(cancel_up)
	# Esc 取消
	await _walk_to(h["pos"], 45.0)
	await _tap(KEY_E)
	await _tap(KEY_ESCAPE)
	_check("Esc取消破解", main._hack.is_empty() and not main.player.controls_locked)
	# 破解中读档清除
	await _tap(KEY_F5)
	await _walk_to(h["pos"], 45.0)
	await _tap(KEY_E)
	_check("读档前破解进行中", not main._hack.is_empty())
	await _tap(KEY_F9)
	await get_tree().physics_frame
	_check("读档清除破解状态", main._hack.is_empty() and not main.hud.hack_panel_visible())
	# 破解中死亡清除
	await _walk_to(h["pos"], 45.0)
	await _tap(KEY_E)
	_check("死亡前破解进行中", not main._hack.is_empty())
	main.player.take_damage(9999)
	await get_tree().process_frame
	_check("破解中死亡清除破解状态", main._hack.is_empty()
		and not main.hud.hack_panel_visible())
	await _close_dialogue()
	_check("死亡后移动解锁", not main.player.controls_locked)
	await _free_main()

# ---------- 纯触屏输入 ----------
var _touch_held: Dictionary = {}

func _touch_event(pos: Vector2, pressed: bool, index: int) -> void:
	var ev := InputEventScreenTouch.new()
	ev.position = get_viewport().get_screen_transform() * pos
	ev.pressed = pressed
	ev.index = index
	Input.parse_input_event(ev)

func _touch_tap_button(btn: Button) -> void:
	var center := btn.get_global_rect().get_center()
	_touch_event(center, true, 3)
	await get_tree().process_frame
	await get_tree().process_frame
	_touch_event(center, false, 3)
	await get_tree().process_frame

func _touch_close_dialogue() -> void:
	var guard := 0
	while main.hud.dialogue_active() and guard < 30:
		await _touch_tap_button(main.hud.touch_buttons["interact"])
		guard += 1

func _touch_set_dirs(labels: Array) -> void:
	for label in _touch_held.keys():
		if not labels.has(label):
			_touch_event(main.hud.touch_buttons[label].get_global_rect().get_center(),
				false, int(_touch_held[label]))
			_touch_held.erase(label)
	for label in labels:
		if not _touch_held.has(label):
			var idx := 1 if label in ["←", "→"] else 2
			_touch_held[label] = idx
			_touch_event(main.hud.touch_buttons[label].get_global_rect().get_center(),
				true, idx)

func _touch_walk_to(target: Vector2, arrive: float = 62.0) -> bool:
	for attempt in 2:
		var ok := true
		for wp in _path_to(target):
			if not await _touch_walk_dynamic(wp, arrive if wp == target else 72.0):
				ok = false
				break
		if ok:
			return true
		await _touch_close_dialogue()
	return false

func _touch_walk_dynamic(target: Vector2, arrive: float) -> bool:
	if main.hud.dialogue_active():
		await _touch_close_dialogue()
	var waited := 0.0
	var step := TIME_SCALE / float(Engine.physics_ticks_per_second)
	var stuck_timer := 0.0
	var stuck_ref: Vector2 = main.player.position
	var sidestep := 0.0
	var sidestep_sign := 1.0
	while waited < 60.0:
		var to_target: Vector2 = target - main.player.position
		if to_target.length() <= arrive:
			_touch_set_dirs([])
			return true
		var dir := to_target.normalized()
		if sidestep > 0.0:
			sidestep -= step
			dir = dir.rotated(PI / 2.0 * sidestep_sign)
		var labels: Array = []
		if dir.x > 0.35:
			labels.append("→")
		elif dir.x < -0.35:
			labels.append("←")
		if dir.y > 0.35:
			labels.append("↓")
		elif dir.y < -0.35:
			labels.append("↑")
		_touch_set_dirs(labels)
		await get_tree().physics_frame
		waited += step
		stuck_timer += step
		if stuck_timer >= 2.0:
			if main.player.position.distance_to(stuck_ref) < 30.0 and sidestep <= 0.0:
				sidestep = 1.4
				sidestep_sign = -sidestep_sign
			stuck_timer = 0.0
			stuck_ref = main.player.position
	_touch_set_dirs([])
	return false

func _touch_interact_at(target: Vector2) -> bool:
	if not await _touch_walk_to(target):
		return false
	await _touch_tap_button(main.hud.touch_buttons["interact"])
	await _touch_close_dialogue()
	return true

func _touch_interact_node(node: Node2D) -> bool:
	if node is Pickup:
		for attempt in 3:
			if not await _touch_walk_to(node.position, 55.0):
				return false
			await _touch_tap_button(main.hud.touch_buttons["interact"])
			await _touch_close_dialogue()
			if (node as Pickup).taken:
				return true
		return false
	return await _touch_interact_at(node.position)

## 纯触屏完成主线：方向按钮移动、互动/攻击按钮、触屏键盘破解，全程无键盘事件
func _test_touch_mainline() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().physics_frame
	await get_tree().physics_frame
	main.hud.set_touch_controls_visible(true)
	await _touch_close_dialogue()
	var ok := true
	ok = await _touch_interact_node(main.npcs["cen"]) and ok
	ok = await _touch_interact_node(main.pickups["fuse_1"]) and ok
	ok = await _touch_interact_at(main.world.terminal_pos) and ok
	ok = await _touch_interact_node(main.pickups["fuse_2"]) and ok
	for h in GameData.hack_nodes():
		ok = await _touch_walk_to(h["pos"]) and ok
		await _touch_tap_button(main.hud.touch_buttons["interact"])
		for letter in h["sequence"]:
			await _touch_tap_button(main.hud.hack_buttons[letter])
		await _touch_close_dialogue()
		ok = main.quests.evidence.has(h["id"]) and ok
	ok = await _touch_interact_node(main.pickups["fuse_3"]) and ok
	ok = await _touch_interact_node(main.pickups["snack_5"]) and ok
	# 触屏攻击击败守卫队长
	var captain: Node2D = main.enemies["captain_1"]
	var guard := 0
	while captain.alive and guard < 24:
		await _touch_close_dialogue()
		if main.player.position.distance_to(captain.position) > 72.0:
			await _touch_walk_to(captain.position, 62.0)
		main.player.facing = (captain.position - main.player.position).normalized()
		await _touch_tap_button(main.hud.touch_buttons["attack"])
		await get_tree().create_timer(0.04).timeout
		guard += 1
	ok = not captain.alive and ok
	ok = await _touch_interact_node(main.pickups["core_1"]) and ok
	ok = await _touch_interact_node(main.npcs["luojiu"]) and ok
	_check("纯触屏走完主线路线", ok)
	_check("纯触屏完成主线（结局B）", main.quests.main_step == 6 and main.quests.ending == "luojiu")
	await _free_main()

## 5) 真实移动走完主线+四条支线并计时（全程奔跑、已知路线）
func _test_playthrough() -> void:
	await _spawn_main()
	_elapsed = 0.0
	_distance = 0.0
	_dialogue_lines = 0
	_last_pos = main.player.position
	_timing = true
	var ok := true
	var noodle_door: Dictionary = GameData.doors()[0]
	# 接主线 + 支线（唐姐在面馆室内）
	ok = await _go_interact_node(main.npcs["cen"]) and ok
	ok = await _go_interact_node(main.pickups["meal_1"]) and ok
	ok = await _go_door(noodle_door, true) and ok
	ok = await _go_interact_node(main.npcs["tang"]) and ok
	ok = await _go_door(noodle_door, false) and ok
	ok = await _go_interact_node(main.npcs["amao"]) and ok
	ok = await _go_interact_node(main.pickups["part_1"]) and ok
	ok = await _go_interact_node(main.pickups["lost_1"]) and ok
	ok = await _go_interact_node(main.pickups["meal_2"]) and ok
	ok = await _go_interact_node(main.npcs["xiaohui"]) and ok
	ok = await _go_interact_node(main.pickups["shard_1"]) and ok
	ok = await _go_interact_node(main.npcs["milo"]) and ok
	ok = await _go_interact_node(main.pickups["part_2"]) and ok
	ok = await _go_interact_node(main.pickups["fuse_1"]) and ok
	ok = await _go_interact_node(main.pickups["lost_2"]) and ok
	# 主线：终端 → 顺路收集 → 潜入取证 → 芯核
	for attempt in 3:
		ok = await _go_interact_pos(main.world.terminal_pos) and ok
		if main.quests.main_step >= 2:
			break
	ok = await _go_interact_node(main.pickups["part_3"]) and ok
	ok = await _go_interact_node(main.pickups["fuse_2"]) and ok
	ok = await _go_interact_node(main.pickups["shard_2"]) and ok
	ok = await _go_interact_node(main.pickups["lost_3"]) and ok
	ok = await _go_interact_node(main.pickups["snack_2"]) and ok
	ok = await _go_interact_node(main.pickups["meal_3"]) and ok
	ok = await _go_interact_node(main.npcs["he"]) and ok
	for h in GameData.hack_nodes():
		ok = await _go_hack(h) and ok
	ok = await _go_interact_node(main.pickups["shard_3"]) and ok
	ok = await _go_interact_node(main.pickups["fuse_3"]) and ok
	ok = await _go_interact_node(main.npcs["he"]) and ok
	ok = await _go_interact_node(main.pickups["snack_5"]) and ok
	ok = await _fight(main.enemies["captain_1"]) and ok
	ok = await _go_interact_node(main.pickups["core_1"]) and ok
	_check("通关途中主线到达抉择步", main.quests.main_step == 5)
	# 结局 B：交洛九（位置随昼夜，动态追踪 NPC）
	for attempt in 3:
		ok = await _go_interact_node(main.npcs["luojiu"]) and ok
		if main.quests.main_step == 6:
			break
	# 交付四条支线（未交付成功则重试对话）
	for attempt in 3:
		ok = await _go_interact_node(main.npcs["xiaohui"]) and ok
		if main.quests.side_shard == "done":
			break
	for attempt in 3:
		ok = await _go_interact_node(main.npcs["amao"]) and ok
		if main.quests.side_part == "done":
			break
	ok = await _go_door(noodle_door, true) and ok
	for attempt in 3:
		ok = await _go_interact_node(main.npcs["tang"]) and ok
		if main.quests.side_meal == "done":
			break
	ok = await _go_door(noodle_door, false) and ok
	for attempt in 3:
		ok = await _go_interact_node(main.npcs["milo"]) and ok
		if main.quests.side_lost == "done":
			break
	_timing = false
	_release_all()
	print("FINAL_STATE step=", main.quests.main_step, " inv=", main.quests.inventory,
		" sides=", main.quests.side_shard, "/", main.quests.side_part, "/",
		main.quests.side_meal, "/", main.quests.side_lost,
		" hp=", main.player.health, " pos=", main.player.position)
	_check("真实移动走完全部路线（任务全部完成）", main.quests.main_step == 6
		and main.quests.side_shard == "done" and main.quests.side_part == "done"
		and main.quests.side_meal == "done" and main.quests.side_lost == "done")
	_check("主线完成", main.quests.main_step == 6)
	_check("支线《散落的回声》完成", main.quests.side_shard == "done")
	_check("支线《阿铆的零件单》完成", main.quests.side_part == "done")
	_check("支线《夜班食堂的订单》完成", main.quests.side_meal == "done")
	_check("支线《丢失的喷罐》完成", main.quests.side_lost == "done")
	var reading_allowance := float(_dialogue_lines) * 2.5
	print("PLAYTHROUGH_GAME_SECONDS=%.1f" % _elapsed)
	print("PLAYTHROUGH_DISTANCE_PX=%.0f (%.0f 米)" % [_distance, _distance / 16.0])
	print("DIALOGUE_LINES=%d 阅读预留=%.0f秒" % [_dialogue_lines, reading_allowance])
	print("SKILLED_ROUTE_PLUS_READING_SECONDS=%.1f（自动化熟练路线+对话阅读预留，非真人时长）"
		% (_elapsed + reading_allowance))
	await _free_main()
