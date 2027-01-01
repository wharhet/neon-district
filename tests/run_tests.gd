extends SceneTree
## 无头自动测试：godot --headless --path . --script tests/run_tests.gd
## 覆盖：主线两种结局、支线收集计数、昼夜切换、存档序列化往返、数据完整性。

var _passed: int = 0
var _failed: int = 0

func _check(name: String, cond: bool) -> void:
	if cond:
		_passed += 1
		print("PASS  ", name)
	else:
		_failed += 1
		printerr("FAIL  ", name)

func _init() -> void:
	_test_main_ending_a()
	_test_main_ending_b()
	_test_side_quests()
	_test_shuffled_order()
	_test_day_night()
	_test_save_roundtrip()
	_test_data_integrity()
	print("----")
	print("结果：%d 通过，%d 失败" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)

func _play_main_to_choice() -> QuestManager:
	var q := QuestManager.new()
	q.talk_to("cen")
	q.investigate_terminal()
	q.hack_node("hack_1")
	q.hack_node("hack_2")
	q.hack_node("hack_3")
	q.collect("core")
	q.collect("fuse")
	q.collect("fuse")
	q.collect("fuse")
	return q

func _test_main_ending_a() -> void:
	var q := _play_main_to_choice()
	_check("主线推进到抉择步", q.main_step == 5)
	var r := q.talk_to("cen")
	_check("结局A完成主线", q.main_step == 6 and q.ending == "cen" and bool(r["changed"]))
	_check("结局A声望奖励", q.reputation == 3)
	_check("结局A消耗芯核", int(q.inventory["core"]) == 0)

func _test_main_ending_b() -> void:
	var q := _play_main_to_choice()
	var r := q.talk_to("luojiu")
	_check("结局B完成主线", q.main_step == 6 and q.ending == "luojiu" and bool(r["changed"]))
	_check("结局B信用点奖励", q.credits == 300)
	# 潜入取证步：3 个节点集齐才推进
	var q2 := QuestManager.new()
	q2.talk_to("cen")
	q2.investigate_terminal()
	_check("终端后进入潜入取证步", q2.main_step == 2)
	q2.hack_node("hack_1")
	q2.hack_node("hack_1")
	_check("重复破解同一节点不计数", q2.evidence.size() == 1 and q2.main_step == 2)
	q2.hack_node("hack_2")
	q2.hack_node("hack_3")
	_check("取证集齐推进到回收芯核", q2.main_step == 3)

func _test_side_quests() -> void:
	var q := QuestManager.new()
	q.talk_to("xiaohui")
	q.collect("data_shard")
	q.collect("data_shard")
	var early := q.talk_to("xiaohui")
	_check("碎片不足不能交付", q.side_shard == "active" and not bool(early["changed"]))
	q.collect("data_shard")
	q.talk_to("xiaohui")
	_check("支线《散落的回声》完成并计数", q.side_shard == "done" and int(q.inventory["data_shard"]) == 0)
	q.talk_to("amao")
	for i in 3:
		q.collect("old_part")
	q.talk_to("amao")
	_check("支线《阿铆的零件单》完成并计数", q.side_part == "done" and int(q.inventory["old_part"]) == 0)
	_check("数据碎片解锁图鉴", q.codex_unlocked == 3)
	q.talk_to("tang")
	for i in 3:
		q.collect("meal")
	q.talk_to("tang")
	_check("支线《夜班食堂的订单》完成", q.side_meal == "done" and int(q.inventory["meal"]) == 0)
	q.talk_to("milo")
	for i in 3:
		q.collect("lost_item")
	q.talk_to("milo")
	_check("支线《丢失的喷罐》完成", q.side_lost == "done" and int(q.inventory["lost_item"]) == 0)

func _test_day_night() -> void:
	var cfg := GameConfig.new()
	var dn := DayNight.new()
	dn.setup(cfg)
	_check("开局距天黑至少3分钟", dn.seconds_until_dusk() >= 180.0)
	dn.hour = 12.0
	_check("正午为昼", not dn.is_night())
	dn.hour = 22.0
	_check("深夜为夜", dn.is_night())
	dn.toggle_wait()
	_check("等待切换到白天", not dn.is_night())
	dn.toggle_wait()
	_check("等待切换到夜晚", dn.is_night())
	# NPC 夜间位置确实变化
	var luojiu_data: Dictionary = {}
	for n in GameData.npcs():
		if n["id"] == "luojiu":
			luojiu_data = n
	var npc := NPC.new()
	npc.setup(luojiu_data)
	npc.apply_time(false)
	var day_pos := npc.position
	npc.apply_time(true)
	_check("洛九夜间位置变化", npc.position != day_pos)
	dn.free()
	cfg.free()
	npc.free()

func _test_shuffled_order() -> void:
	# 打乱顺序：先集保险丝、提前持有芯核，再走终端+取证，应直接跳步不卡死
	var q := QuestManager.new()
	for i in 3:
		q.collect("fuse")
	q.collect("core")
	q.talk_to("cen")
	q.investigate_terminal()
	_check("乱序：终端后进入取证步", q.main_step == 2)
	q.hack_node("hack_1")
	q.hack_node("hack_2")
	q.hack_node("hack_3")
	_check("乱序：已持有芯核+保险丝取证后直达抉择", q.main_step == 5)
	# 旧卡死存档：step=3 已持有芯核
	var old := QuestManager.new()
	old.from_dict({"main_step": 3, "inventory": {"core": 1, "fuse": 0}})
	_check("旧卡死存档读档跳到保险丝步", old.main_step == 4)
	var old2 := QuestManager.new()
	old2.from_dict({"main_step": 3, "inventory": {"core": 1, "fuse": 3}})
	_check("旧卡死存档读档直达抉择", old2.main_step == 5)
	var old3 := QuestManager.new()
	old3.from_dict({"main_step": 2, "evidence": ["hack_1", "hack_2", "hack_3"],
		"inventory": {"core": 1, "fuse": 1}})
	_check("旧存档证据集齐+持有芯核跳步", old3.main_step == 4)

func _test_save_roundtrip() -> void:
	var q := _play_main_to_choice()
	q.collect("data_shard")
	q.collect("old_part")
	var state := {"quests": q.to_dict(), "player_pos": [1234.0, 5678.0],
		"player_health": 73, "day_night": {"hour": 21.5}}
	var saver := SaveManager.new()
	saver.save_path = "user://neon_district_test_save.json"
	_check("存档写入成功", saver.save_game(state))
	var loaded := saver.load_game()
	_check("存档可读回", not loaded.is_empty())
	var q2 := QuestManager.new()
	q2.from_dict(loaded.get("quests", {}))
	_check("读档任务进度一致", q2.main_step == q.main_step)
	_check("读档物品栏一致", int(q2.inventory["data_shard"]) == 1
		and int(q2.inventory["old_part"]) == 1 and int(q2.inventory["core"]) == 1
		and int(q2.inventory["fuse"]) == 3 and q2.evidence.size() == 3)
	var pos: Array = loaded.get("player_pos", [])
	_check("读档位置一致", pos.size() == 2 and float(pos[0]) == 1234.0 and float(pos[1]) == 5678.0)
	_check("读档生命一致", int(loaded.get("player_health", 0)) == 73)

func _test_data_integrity() -> void:
	_check("三个分区", GameData.zones().size() == 3)
	var shards := 0
	var parts := 0
	for p in GameData.pickups():
		if p["item"] == "data_shard":
			shards += 1
		if p["item"] == "old_part":
			parts += 1
	_check("数据碎片共3枚", shards == 3)
	_check("旧式零件共3件", parts == 3)
	var kinds := {}
	for e in GameData.enemies():
		kinds[e["kind"]] = true
	_check("敌对单位含无人机/守卫机/队长", kinds.has("drone") and kinds.has("guard") and kinds.has("captain"))
	_check("NPC共8位", GameData.npcs().size() == 8)
	_check("取证节点3个", GameData.hack_nodes().size() == 3)
	_check("室内场景3个", GameData.doors().size() == 3)
	_check("隐藏地点6处", GameData.hidden_landmarks().size() == 6)
	var cfg := GameConfig.new()
	_check("地图为400x400米", cfg.world_size_meters == 400.0 and cfg.world_size_px() == 6400.0)
	_check("移速已下调160/250", cfg.player_speed == 160.0 and cfg.player_run_speed == 250.0)
	cfg.free()
