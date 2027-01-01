extends Node
## 场景冒烟测试：实例化主场景，模拟穿行三区、对话、拾取、主线、存读档、地图与战斗。
## 运行：godot --headless --path . res://tests/smoke_scene.tscn

var _passed: int = 0
var _failed: int = 0
var main: Node

func _check(name: String, cond: bool) -> void:
	if cond:
		_passed += 1
		print("PASS  ", name)
	else:
		_failed += 1
		printerr("FAIL  ", name)

func _close_dialogue() -> void:
	var guard := 0
	while main.hud.dialogue_active() and guard < 20:
		main._on_interact_pressed()
		guard += 1

func _ready() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_check("主场景启动且开场对话出现", main.hud.dialogue_active())
	_close_dialogue()
	_check("开场对话可关闭且解锁移动", not main.player.controls_locked)
	# 三区连续穿行（传送模拟长距离移动后的分区判定 + 物理帧无报错）
	for entry in [[Vector2(900, 2800), "栖光居民区"], [Vector2(4200, 1600), "锈带工业区"],
			[Vector2(4200, 4800), "沉市与废弃站台"]]:
		main.player.position = entry[0]
		await get_tree().physics_frame
		_check("可达分区：" + str(entry[1]), main.world.zone_name_at(main.player.position) == entry[1])
	# 主线：岑姨 → 终端 → 芯核 → 洛九结局B
	main.player.position = main.npcs["cen"].position + Vector2(40, 0)
	main._on_interact_pressed()
	_close_dialogue()
	_check("与岑姨对话接取主线", main.quests.main_step == 1)
	main.player.position = main.world.terminal_pos + Vector2(40, 0)
	main._on_interact_pressed()
	_close_dialogue()
	_check("调查终端进入潜入取证步", main.quests.main_step == 2)
	main.player.position = main.pickups["core_1"].position + Vector2(30, 0)
	main._on_interact_pressed()
	_close_dialogue()
	_check("取证完成前芯核不可拾取", int(main.quests.inventory["core"]) == 0
		and not main.pickups["core_1"].taken)
	for hid in ["hack_1", "hack_2", "hack_3"]:
		main.quests.hack_node(hid)
	_check("取证集齐推进主线", main.quests.main_step == 3)
	main.player.position = main.pickups["core_1"].position + Vector2(30, 0)
	main._on_interact_pressed()
	_close_dialogue()
	_check("守卫队长未击败时芯核不可拾取", int(main.quests.inventory["core"]) == 0)
	main.enemies["captain_1"].take_hit(9999, main.player.position)
	main._on_interact_pressed()
	_close_dialogue()
	_check("击败队长后拾取芯核进入保险丝步", main.quests.main_step == 4 and int(main.quests.inventory["core"]) == 1)
	for fid in ["fuse_1", "fuse_2", "fuse_3"]:
		main.player.position = main.pickups[fid].position + Vector2(30, 0)
		main._on_interact_pressed()
		_close_dialogue()
	_check("保险丝集齐进入抉择", main.quests.main_step == 5)
	# 昼夜：切到夜晚，洛九应在夜间位置
	main.day_night.hour = 21.0
	main._apply_time_to_npcs()
	_check("夜间洛九位置变化", main.npcs["luojiu"].position == main.npcs["luojiu"].night_pos)
	main.player.position = main.npcs["luojiu"].position + Vector2(40, 0)
	main._on_interact_pressed()
	_close_dialogue()
	_check("主线结局B在场景中完成", main.quests.main_step == 6 and main.quests.ending == "luojiu")
	# 支线收集
	main.player.position = main.npcs["xiaohui"].position + Vector2(40, 0)
	main._on_interact_pressed()
	_close_dialogue()
	for id in ["shard_1", "shard_2", "shard_3"]:
		main.player.position = main.pickups[id].position + Vector2(30, 0)
		main._on_interact_pressed()
		_close_dialogue()
	_check("场景中收集3枚碎片", int(main.quests.inventory["data_shard"]) == 3)
	main.player.position = main.npcs["xiaohui"].position + Vector2(40, 0)
	main._on_interact_pressed()
	_close_dialogue()
	_check("场景中支线交付完成", main.quests.side_shard == "done")
	# 战斗：攻击无人机
	var drone = main.enemies["drone_1"]
	main.player.position = drone.position + Vector2(-50, 0)
	main.player.facing = Vector2.RIGHT
	var hp_before: int = drone.health
	main.player._attack_cd = 0.0
	main.player.try_attack()
	_check("近战可命中敌人", drone.health < hp_before)
	# 地图与标记
	var open: bool = main.hud.toggle_map()
	main._on_marker_added(Vector2(2000, 2000))
	_check("地图可打开且可加标记", open and main.manual_markers.size() == 1)
	main.hud.toggle_map()
	main.player.controls_locked = false
	# 室内场景进出
	main.player.position = Vector2(440, 2820)
	main._on_interact_pressed()
	_check("可进入面馆室内", main.player.position.x > 6400.0)
	main.player.position = Vector2(7100, 1300)
	main._on_interact_pressed()
	_check("可离开室内回到街区", main.player.position.x < 6400.0)
	# 存档/读档往返
	main.player.position = Vector2(2345, 3456)
	main.player.health = 66
	main.save_now()
	main.player.position = Vector2(600, 3200)
	main.player.health = 100
	main.load_now()
	_check("存读档位置一致", main.player.position.distance_to(Vector2(2345, 3456)) < 1.0)
	_check("存读档生命一致", main.player.health == 66)
	_check("存读档任务一致", main.quests.main_step == 6 and main.quests.side_shard == "done")
	print("----")
	print("冒烟结果：%d 通过，%d 失败" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)
