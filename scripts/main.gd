extends Node2D
## Main：组装各模块，处理互动分发、任务衔接、存档状态汇总。
## 模块职责见 docs/modules.md；数值见 config/game_config.gd。

var config: GameConfig
var world: WorldBuilder
var player: Player
var hud: HUD
var day_night: DayNight
var quests: QuestManager
var saver: SaveManager
var npcs: Dictionary = {}
var pickups: Dictionary = {}
var enemies: Dictionary = {}
var discovered: Dictionary = {}
var manual_markers: Array = []
var _chunk_timer: float = 0.0
var _modulate: CanvasModulate
var _hack: Dictionary = {} ## 进行中的破解小游戏 {id, sequence, index}

const SPAWN := Vector2(600, 3200)

func _ready() -> void:
	InputSetup.register()
	config = GameConfig.new()
	add_child(config)
	quests = QuestManager.new()
	saver = SaveManager.new()
	day_night = DayNight.new()
	add_child(day_night)
	day_night.setup(config)
	day_night.phase_changed.connect(_on_phase_changed)
	_modulate = CanvasModulate.new()
	add_child(_modulate)
	world = WorldBuilder.new()
	add_child(world)
	world.build(config)
	_spawn_actors()
	hud = HUD.new()
	add_child(hud)
	hud.marker_added.connect(_on_marker_added)
	hud.touch_move_changed.connect(func(v: Vector2) -> void: player.touch_move = v)
	hud.touch_action.connect(_on_touch_action)
	hud.hack_key.connect(_hack_letter)
	hud.hack_cancel.connect(_cancel_hack)
	player.health_changed.connect(func(_hp: int, _max: int) -> void: _refresh_hud())
	player.died.connect(_on_player_died)
	player.attack_requested.connect(_on_attack)
	_apply_time_to_npcs()
	_refresh_hud()
	hud.show_dialogue([
		"《霓虹街区》· 第一阶段垂直切片",
		"你是刚搬进栖光居民区的夜班信使。信号灯塔昨晚熄了——先去面馆街找修灯人岑姨。",
		"WASD 移动，Shift 奔跑，E 对话/拾取，M 打开地图。祝探索愉快。"])
	player.controls_locked = true

func _spawn_actors() -> void:
	player = Player.new()
	player.position = SPAWN
	add_child(player)
	player.setup(config)
	for data in GameData.npcs():
		var npc := NPC.new()
		add_child(npc)
		npc.setup(data)
		npcs[npc.npc_id] = npc
	for data in GameData.pickups():
		var p := Pickup.new()
		add_child(p)
		p.setup(data)
		pickups[p.pickup_id] = p
	for data in GameData.enemies():
		var e := Enemy.new()
		add_child(e)
		e.setup(data, config)
		e.target = player
		e.defeated.connect(_on_enemy_defeated)
		enemies[e.enemy_id] = e
	# 雨丝氛围（轻量粒子）
	var rain := CPUParticles2D.new()
	rain.amount = 140
	rain.lifetime = 0.7
	rain.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	rain.emission_rect_extents = Vector2(900, 520)
	rain.direction = Vector2(0.25, 1)
	rain.spread = 6.0
	rain.initial_velocity_min = 620.0
	rain.initial_velocity_max = 780.0
	rain.scale_amount_min = 1.0
	rain.scale_amount_max = 2.0
	rain.color = Color(0.65, 0.85, 1.0, 0.35)
	rain.z_index = 20
	player.add_child(rain)

func _process(delta: float) -> void:
	day_night.advance(delta)
	_modulate.color = day_night.ambient_color()
	_chunk_timer -= delta
	if _chunk_timer <= 0.0:
		_chunk_timer = 0.5
		world.update_chunks(player.position)
		_check_discovery()
	_handle_input()
	_update_prompt()
	hud.set_clock(day_night.clock_text(), world.zone_name_at(player.position))
	_refresh_hud()
	if hud.map_view.visible:
		hud.map_view.player_pos = player.position
		hud.map_view.objective_positions = objective_positions()
		hud.map_view.discovered = discovered
		hud.map_view.manual_markers = manual_markers

func _handle_input() -> void:
	if not _hack.is_empty():
		_handle_hack_input()
		return
	if Input.is_action_just_pressed("interact"):
		_on_interact_pressed()
	if Input.is_action_just_pressed("attack"):
		player.try_attack()
	if Input.is_action_just_pressed("toggle_map"):
		var open := hud.toggle_map()
		player.controls_locked = open or hud.dialogue_active()
	if Input.is_action_just_pressed("close_ui") and hud.map_view.visible:
		hud.toggle_map()
		player.controls_locked = hud.dialogue_active()
	if Input.is_action_just_pressed("wait_time"):
		day_night.toggle_wait()
		hud.toast("时间流逝……现在是 %s" % day_night.clock_text())
	if Input.is_action_just_pressed("add_marker"):
		_on_marker_added(player.position)
	if Input.is_action_just_pressed("save_game"):
		save_now()
	if Input.is_action_just_pressed("load_game"):
		load_now()
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		hud.set_touch_controls_visible(true)
	# 仅真实鼠标左键攻击：触摸模拟出的鼠标事件 device=-2，直接忽略，
	# 这样触屏按钮可正常工作（靠鼠标模拟），点屏幕也不会误触发攻击；
	# HUD 按钮的点击还会被 UI 消费，不会进入 _unhandled_input。
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and mb.device != -2 \
				and not hud.map_view.visible and not hud.dialogue_active():
			player.facing = (get_global_mouse_position() - player.position).normalized()
			player.try_attack()

func _handle_hack_input() -> void:
	if Input.is_action_just_pressed("load_game"):
		load_now() # load_now 会清除破解状态
		return
	if Input.is_action_just_pressed("hack_cancel") or Input.is_action_just_pressed("close_ui"):
		_cancel_hack()
		return
	var pressed := ""
	if Input.is_action_just_pressed("move_up"):
		pressed = "W"
	elif Input.is_action_just_pressed("move_left"):
		pressed = "A"
	elif Input.is_action_just_pressed("move_down"):
		pressed = "S"
	elif Input.is_action_just_pressed("move_right"):
		pressed = "D"
	if pressed != "":
		_hack_letter(pressed)

func _cancel_hack() -> void:
	if _hack.is_empty():
		return
	clear_hack()
	hud.toast("已取消破解")

func _hack_letter(pressed: String) -> void:
	if _hack.is_empty():
		return
	var seq: Array = _hack["sequence"]
	if pressed == str(seq[int(_hack["index"])]):
		_hack["index"] = int(_hack["index"]) + 1
		if int(_hack["index"]) >= seq.size():
			var node_id := str(_hack["id"])
			clear_hack()
			_show_dialogue(quests.hack_node(node_id)["dialogue"])
			_refresh_hud()
		else:
			hud.show_hack_panel(seq, int(_hack["index"]))
			hud.toast("破解进度 %d/%d" % [int(_hack["index"]), seq.size()])
	else:
		_hack["index"] = 0
		hud.show_hack_panel(seq, 0)
		hud.toast("输入错误，序列重置")

func _on_touch_action(action: String) -> void:
	match action:
		"interact":
			_on_interact_pressed()
		"attack":
			player.try_attack()
		"toggle_map":
			var open := hud.toggle_map()
			player.controls_locked = open or hud.dialogue_active()

func _nearest_interactable() -> Dictionary:
	var best: Dictionary = {}
	var best_dist := config.interact_radius
	for npc in npcs.values():
		var d := player.position.distance_to((npc as NPC).position)
		if d < best_dist:
			best_dist = d
			best = {"kind": "npc", "node": npc, "label": "E 与%s对话" % (npc as NPC).display_name}
	for p in pickups.values():
		if (p as Pickup).taken:
			continue
		var d := player.position.distance_to((p as Pickup).position)
		if d < best_dist:
			best_dist = d
			best = {"kind": "pickup", "node": p, "label": "E 拾取%s" % (p as Pickup).display_name}
	var td := player.position.distance_to(world.terminal_pos)
	if td < best_dist:
		best_dist = td
		best = {"kind": "terminal", "node": null, "label": "E 调查信号中继终端"}
	for h in GameData.hack_nodes():
		var d := player.position.distance_to(h["pos"])
		if d < best_dist:
			best_dist = d
			var done: bool = quests.evidence.has(h["id"])
			best = {"kind": "hack", "node": h,
				"label": "E 查看%s" % str(h["name"]) if done else "E 破解%s" % str(h["name"])}
	for door in GameData.doors():
		var d := player.position.distance_to(door["door_pos"]) + 45.0 # 门优先级低于 NPC/拾取物
		if d < best_dist:
			best_dist = d
			best = {"kind": "door_enter", "node": door, "label": "E 进入%s" % str(door["name"])}
		var exit_pos: Vector2 = door["room_center"] + Vector2(0, 300)
		var ed := player.position.distance_to(exit_pos) + 45.0
		if ed < best_dist:
			best_dist = ed
			best = {"kind": "door_exit", "node": door, "label": "E 离开%s" % str(door["name"])}
	return best

func _update_prompt() -> void:
	if not _hack.is_empty():
		var seq: Array = _hack["sequence"]
		hud.set_prompt("破解：WASD/十字键/触屏按钮按顺序输入 %s（%d/%d，Esc/B 取消）" % [
			" → ".join(seq), int(_hack["index"]), seq.size()])
		return
	if hud.dialogue_active() or hud.map_view.visible:
		hud.set_prompt("")
		return
	var near := _nearest_interactable()
	hud.set_prompt(str(near.get("label", "")))

func _on_interact_pressed() -> void:
	if hud.dialogue_active():
		if hud.advance_dialogue():
			player.controls_locked = hud.map_view.visible
		return
	var near := _nearest_interactable()
	if near.is_empty():
		return
	match str(near["kind"]):
		"npc":
			var npc: NPC = near["node"]
			var result := quests.talk_to(npc.npc_id)
			if npc.npc_id == "he":
				player.heal(config.player_max_health)
				result["dialogue"].append("何叔顺手帮你检修了义体，生命已恢复。")
			_show_dialogue(result["dialogue"])
		"pickup":
			var p: Pickup = near["node"]
			if p.item_id == "core" and quests.main_step < 3:
				_show_dialogue(["芯核被证据锁扣着。先完成沉市潜入取证（3 个节点），才能回收它。"])
				_refresh_hud()
				return
			if p.item_id == "core" and enemies.has("captain_1") \
					and (enemies["captain_1"] as Enemy).alive:
				_show_dialogue(["守卫队长挡在芯核前。先击败它，才能回收芯核。"])
				_refresh_hud()
				return
			p.mark_taken()
			var result := quests.collect(p.item_id)
			if p.item_id == "snack":
				player.heal(35)
				hud.toast("吃下合成能量棒，生命 +35")
			else:
				hud.toast("获得%s（共 %d）" % [p.display_name, int(result["count"])])
			if str(result["note"]) != "":
				_show_dialogue([str(result["note"])])
		"terminal":
			var result := quests.investigate_terminal()
			_show_dialogue(result["dialogue"])
		"hack":
			var h: Dictionary = near["node"]
			if quests.main_step < 2 or quests.evidence.has(h["id"]):
				_show_dialogue(quests.hack_node(str(h["id"]))["dialogue"])
			else:
				_hack = {"id": str(h["id"]), "sequence": h["sequence"], "index": 0}
				player.controls_locked = true
				hud.show_hack_panel(h["sequence"], 0)
				hud.toast("破解中：按顺序输入 %s（Esc/B/取消按钮退出）" % " → ".join(h["sequence"]))
		"door_enter":
			var door: Dictionary = near["node"]
			player.position = door["room_center"] + Vector2(0, 220)
			hud.toast("进入%s" % str(door["name"]))
		"door_exit":
			var door2: Dictionary = near["node"]
			player.position = door2["return_pos"]
			hud.toast("回到街区")
	_refresh_hud()

func _show_dialogue(lines: Array) -> void:
	hud.show_dialogue(lines)
	player.controls_locked = true

func _on_attack(from_pos: Vector2, facing: Vector2) -> void:
	for e in enemies.values():
		var enemy: Enemy = e
		if not enemy.alive:
			continue
		var to_enemy := enemy.position - from_pos
		if to_enemy.length() <= config.player_attack_range \
				and to_enemy.normalized().dot(facing) > 0.25:
			enemy.take_hit(config.player_attack_damage, from_pos)

func _on_enemy_defeated(enemy: Enemy) -> void:
	hud.toast("击败了%s" % enemy.display_name)
	quests.credits += 15
	_refresh_hud()

func clear_hack() -> void:
	_hack = {}
	hud.hide_hack_panel()
	if not hud.dialogue_active() and not hud.map_view.visible:
		player.controls_locked = false

func _on_player_died() -> void:
	clear_hack()
	_show_dialogue(["你被击倒了……街区的巡逻灯把你送回了栖光居民区。", "生命已恢复，任务进度保留。"])
	player.position = SPAWN
	player.heal(config.player_max_health)
	_refresh_hud()

func _on_phase_changed(is_night: bool) -> void:
	_apply_time_to_npcs()
	hud.toast("夜幕降临，沉市热闹起来了。" if is_night else "天亮了，居民区开始苏醒。")

func _apply_time_to_npcs() -> void:
	for npc in npcs.values():
		(npc as NPC).apply_time(day_night.is_night())

func _check_discovery() -> void:
	for l in GameData.hidden_landmarks():
		if not discovered.has(l["id"]) \
				and player.position.distance_to(l["pos"]) < config.discover_radius:
			discovered[l["id"]] = true
			quests.credits += 25
			hud.toast("发现隐藏地点：%s（+25 信用点）" % str(l["name"]))
			_refresh_hud()
	for l in GameData.landmarks():
		if not discovered.has(l["id"]) \
				and player.position.distance_to(l["pos"]) < config.discover_radius:
			discovered[l["id"]] = true
			hud.toast("发现地点：%s" % str(l["name"]))

func _on_marker_added(world_pos: Vector2) -> void:
	manual_markers.append(world_pos)
	hud.toast("已添加地图标记（共 %d 个）" % manual_markers.size())

func objective_positions() -> Array:
	## 任务标记指向目标当前位置（NPC 随昼夜移动），抉择步同时标记两位 NPC。
	match quests.main_step:
		0:
			return [npcs["cen"].position]
		1:
			return [world.terminal_pos]
		2:
			var pts: Array = []
			for h in GameData.hack_nodes():
				if not quests.evidence.has(h["id"]):
					pts.append(h["pos"])
			return pts
		3:
			return [pickups["core_1"].position]
		4:
			var fpts: Array = []
			for id in ["fuse_1", "fuse_2", "fuse_3"]:
				if not (pickups[id] as Pickup).taken:
					fpts.append((pickups[id] as Pickup).position)
			return fpts
		5:
			return [npcs["cen"].position, npcs["luojiu"].position]
		_:
			var pts: Array = []
			if quests.side_shard == "active":
				pts.append(npcs["xiaohui"].position)
			if quests.side_part == "active":
				pts.append(npcs["amao"].position)
			if quests.side_meal == "active":
				pts.append(npcs["tang"].position)
			if quests.side_lost == "active":
				pts.append(npcs["milo"].position)
			return pts

func _refresh_hud() -> void:
	hud.set_status(player.health, config.player_max_health, quests.credits,
		quests.reputation, quests.inventory, player.stamina)
	var obj := quests.objective()
	var text := str(obj["text"])
	var side := quests.side_objectives_text()
	if side != "" and quests.main_step < 6:
		text += "\n" + side
	hud.set_quest(text)

func save_now() -> void:
	var taken: Array = []
	for p in pickups.values():
		if (p as Pickup).taken:
			taken.append((p as Pickup).pickup_id)
	var defeated: Array = []
	for e in enemies.values():
		if not (e as Enemy).alive:
			defeated.append((e as Enemy).enemy_id)
	var markers: Array = []
	for m in manual_markers:
		markers.append([m.x, m.y])
	var state := {
		"version": 1,
		"player_pos": [player.position.x, player.position.y],
		"player_health": player.health,
		"quests": quests.to_dict(),
		"day_night": day_night.to_dict(),
		"taken_pickups": taken,
		"defeated_enemies": defeated,
		"discovered": discovered.keys(),
		"manual_markers": markers,
	}
	hud.toast("存档成功（F9 读档）" if saver.save_game(state) else "存档失败")

func load_now() -> void:
	clear_hack()
	var state := saver.load_game()
	if state.is_empty():
		hud.toast("没有找到存档")
		return
	var pos: Array = state.get("player_pos", [SPAWN.x, SPAWN.y])
	player.position = Vector2(float(pos[0]), float(pos[1]))
	player.health = int(state.get("player_health", config.player_max_health))
	quests.from_dict(state.get("quests", {}))
	day_night.from_dict(state.get("day_night", {}))
	var taken: Array = state.get("taken_pickups", [])
	for p in pickups.values():
		if taken.has((p as Pickup).pickup_id):
			(p as Pickup).mark_taken()
		else:
			(p as Pickup).restore()
	var defeated: Array = state.get("defeated_enemies", [])
	for e in enemies.values():
		if defeated.has((e as Enemy).enemy_id):
			(e as Enemy).mark_defeated_silent()
		else:
			(e as Enemy).revive()
	discovered.clear()
	for id in state.get("discovered", []):
		discovered[id] = true
	manual_markers.clear()
	for m in state.get("manual_markers", []):
		manual_markers.append(Vector2(float(m[0]), float(m[1])))
	_apply_time_to_npcs()
	_refresh_hud()
	hud.toast("读档成功")
