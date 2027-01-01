class_name QuestManager
extends RefCounted
## 纯状态机：不依赖场景节点，可在无头测试中直接验证。
## 主线步骤：0 未接取 → 1 调查终端 → 2 沉市潜入取证 → 3 回收芯核 → 4 收集保险丝 → 5 二选一交付 → 6 完成

var main_step: int = 0
var ending: String = "" ## "" / "cen" / "luojiu"
var inventory: Dictionary = {"data_shard": 0, "old_part": 0, "core": 0, "snack": 0,
	"fuse": 0, "meal": 0, "lost_item": 0}
var side_shard: String = "not_started" ## not_started / active / done
var side_part: String = "not_started"
var side_meal: String = "not_started"
var side_lost: String = "not_started"
var evidence: Dictionary = {} ## hack 节点 id -> true
var codex_unlocked: int = 0
var credits: int = 0
var reputation: int = 0

func collect(item_id: String) -> Dictionary:
	inventory[item_id] = int(inventory.get(item_id, 0)) + 1
	var note := ""
	if item_id == "core" and main_step == 3:
		main_step = 5 if int(inventory.get("fuse", 0)) >= 3 else 4
		note = "已回收稳压芯核。还差灯塔保险丝——集齐 3 根后，交给岑姨恢复灯光，或交给洛九换取信用点。"
	elif item_id == "fuse" and main_step == 4 and int(inventory["fuse"]) >= 3 \
			and int(inventory.get("core", 0)) > 0:
		main_step = 5
		note = "保险丝集齐了。交给岑姨恢复灯光，或交给洛九换取信用点——由你决定。"
	elif item_id == "data_shard":
		codex_unlocked = mini(3, codex_unlocked + 1)
		var lore := ["图鉴·一：碎片里是旧电车的报站声，终点站叫‘栖光’。",
			"图鉴·二：雨声之下有人哼歌，是很多年前街区的夜班食堂广告。",
			"图鉴·三：最后一段是孩子们的笑声，和信号灯塔亮起时的电流声。"]
		note = lore[codex_unlocked - 1]
	return {"item": item_id, "count": int(inventory[item_id]), "note": note}

func reconcile_progress() -> void:
	## 修复乱序推进/旧卡死存档：已持有芯核或证据集齐时直接跳到正确步骤。
	if main_step >= 6:
		return
	if main_step == 2 and evidence.size() >= 3:
		main_step = 3
	if main_step == 3 and int(inventory.get("core", 0)) > 0:
		main_step = 4
	if main_step == 4 and int(inventory.get("fuse", 0)) >= 3 \
			and int(inventory.get("core", 0)) > 0:
		main_step = 5

func hack_node(node_id: String) -> Dictionary:
	if evidence.has(node_id):
		return {"changed": false, "dialogue": ["这个取证节点已经破解过了。"]}
	if main_step < 2:
		return {"changed": false, "dialogue": ["加密节点。先完成前面的调查，再来潜入取证。"]}
	evidence[node_id] = true
	if evidence.size() >= 3 and main_step == 2:
		main_step = 3
		reconcile_progress()
		if int(inventory.get("core", 0)) > 0:
			return {"changed": true, "dialogue": [
				"三处证据拼齐了。你已经提前拿到了芯核——直接进入下一步。",
				"【主线推进】集齐保险丝后做最后抉择。"]}
		return {"changed": true, "dialogue": [
			"三处证据拼齐了：拆走芯核的人把货藏在废弃站台，还雇了守卫队长看守。",
			"【主线推进】去废弃站台回收稳压芯核，小心守卫队长。"]}
	return {"changed": true, "dialogue": [
		"取证成功（%d/3）。沉市的巡逻无人机似乎察觉到了什么，尽快转移。" % evidence.size()]}

func investigate_terminal() -> Dictionary:
	if main_step == 1:
		main_step = 2
		reconcile_progress()
		return {"changed": true, "dialogue": [
			"终端日志：信号灯塔的稳压芯核被拆走，流向了沉市。",
			"记录里还有一行小字：‘别让居民区再亮起来。’",
			"直接去站台会被守卫队长拦下。先潜入沉市，破解 3 个取证节点拿到通行证据。",
			"【主线推进】沉市取证节点 0/3（地图黄圈标记，靠近按 E 开始破解）"]}
	if main_step == 0:
		return {"changed": false, "dialogue": ["信号中继终端锁着。先去栖光居民区找岑姨问问情况吧。"]}
	return {"changed": false, "dialogue": ["终端日志已经读过了。"]}

func talk_to(npc_id: String) -> Dictionary:
	match npc_id:
		"cen":
			if main_step == 0:
				main_step = 1
				return {"changed": true, "dialogue": [
					"岑姨：街区的信号灯塔昨晚熄了，孩子们回家的路都看不清。",
					"岑姨：你去锈带工业区的信号中继站查查终端，看看芯核去哪了。",
					"【主线《熄灯的信号》已接取】"]}
			if main_step == 5:
				return _finish_main("cen")
			if main_step == 6:
				return {"changed": false, "dialogue": [_ending_line()]}
			return {"changed": false, "dialogue": ["岑姨：中继站在工业区东边，小心巡逻无人机，能绕就绕。"]}
		"luojiu":
			if main_step == 5:
				return _finish_main("luojiu")
			if main_step == 6:
				return {"changed": false, "dialogue": [_ending_line()]}
			return {"changed": false, "dialogue": [
				"洛九：沉市什么都收，什么都卖。芯核、碎片、旧零件——有货再来谈。",
				"洛九：对了，我白天在沉市入口，夜里才去废弃站台那边。"]}
		"xiaohui":
			if side_shard == "not_started":
				side_shard = "active"
				return {"changed": true, "dialogue": [
					"小灰：我捡到过会唱歌的数据碎片，可惜散落在街区各处。",
					"小灰：帮我找齐 3 枚，我把攒的信用点分你一半！",
					"【支线《散落的回声》已接取】当前碎片：%d/3" % int(inventory["data_shard"])]}
			if side_shard == "active" and int(inventory["data_shard"]) >= 3:
				side_shard = "done"
				inventory["data_shard"] = int(inventory["data_shard"]) - 3
				credits += 60
				reputation += 1
				return {"changed": true, "dialogue": [
					"小灰：三枚都齐了！你听——是雨声，还有老电车的声音。",
					"【支线完成】获得 60 信用点，街区声望 +1。"]}
			if side_shard == "done":
				return {"changed": false, "dialogue": ["小灰：碎片里的雨声，我每天睡前都听一遍。"]}
			return {"changed": false, "dialogue": ["小灰：数据碎片还差 %d 枚，闪着青光的就是。" % (3 - int(inventory["data_shard"]))]}
		"amao":
			if side_part == "not_started":
				side_part = "active"
				return {"changed": true, "dialogue": [
					"阿铆：修理铺缺 3 件旧式零件，新款的接口对不上老街区的电路。",
					"阿铆：工业区和站台附近常能捡到，橙色标记的就是。",
					"【支线《阿铆的零件单》已接取】当前零件：%d/3" % int(inventory["old_part"])]}
			if side_part == "active" and int(inventory["old_part"]) >= 3:
				side_part = "done"
				inventory["old_part"] = int(inventory["old_part"]) - 3
				credits += 80
				reputation += 1
				return {"changed": true, "dialogue": [
					"阿铆：接口严丝合缝。老机器就得用老零件，谢了。",
					"【支线完成】获得 80 信用点，街区声望 +1。"]}
			if side_part == "done":
				return {"changed": false, "dialogue": ["阿铆：铺子里的灯都修好了，晚上路过进来喝茶。"]}
			return {"changed": false, "dialogue": ["阿铆：零件还差 %d 件，不急，安全第一。" % (3 - int(inventory["old_part"]))]}
		"tang":
			if side_meal == "not_started":
				side_meal = "active"
				return {"changed": true, "dialogue": [
					"唐姐：夜班食堂的热食包散落在送餐路上，3 包，凉了就不好吃了。",
					"唐姐：找齐带回来，我请你吃面，再给你打包一份。",
					"【支线《夜班食堂的订单》已接取】当前热食包：%d/3" % int(inventory["meal"])]}
			if side_meal == "active" and int(inventory["meal"]) >= 3:
				side_meal = "done"
				inventory["meal"] = int(inventory["meal"]) - 3
				credits += 70
				reputation += 1
				return {"changed": true, "dialogue": [
					"唐姐：还热乎着！坐下，面马上好。街区有你这样的信使，真好。",
					"【支线完成】获得 70 信用点，街区声望 +1。"]}
			if side_meal == "done":
				return {"changed": false, "dialogue": ["唐姐：今天的汤底熬了六个小时，尝尝？"]}
			return {"changed": false, "dialogue": ["唐姐：热食包还差 %d 包，橙色的保温袋就是。" % (3 - int(inventory["meal"]))]}
		"milo":
			if side_lost == "not_started":
				side_lost = "active"
				return {"changed": true, "dialogue": [
					"米洛：我的喷罐被巡逻机吓掉了，3 罐，散落在街区各处。",
					"米洛：找齐的话，我在冷却塔上给你画一幅大的。",
					"【支线《丢失的喷罐》已接取】当前喷罐：%d/3" % int(inventory["lost_item"])]}
			if side_lost == "active" and int(inventory["lost_item"]) >= 3:
				side_lost = "done"
				inventory["lost_item"] = int(inventory["lost_item"]) - 3
				credits += 90
				reputation += 1
				return {"changed": true, "dialogue": [
					"米洛：颜色都还在！等灯塔亮起来，我要把整面墙涂成日出。",
					"【支线完成】获得 90 信用点，街区声望 +1。"]}
			if side_lost == "done":
				return {"changed": false, "dialogue": ["米洛：新作在冷却塔东面，夜里看最漂亮。"]}
			return {"changed": false, "dialogue": ["米洛：喷罐还差 %d 罐，绿色的，别摇太用力。" % (3 - int(inventory["lost_item"]))]}
		"he":
			return {"changed": false, "dialogue": [
				"何叔：义肢保养、电路检修，都能做。沉市取证节点？破解时按屏幕提示的顺序按键就行。",
				"何叔：守卫队长那身锈甲，近战敲它三五下就散架，别跟它硬耗。"]}
		"aheng":
			return {"changed": false, "dialogue": [
				"阿衡：巡夜人的规矩——看见隐藏地点就记下来，街区会记得你。",
				"阿衡：夜里沉市更热闹，洛九也会挪到废弃站台那边。"]}
	return {"changed": false, "dialogue": ["对方点了点头。"]}

func _finish_main(choice: String) -> Dictionary:
	main_step = 6
	ending = choice
	inventory["core"] = maxi(0, int(inventory["core"]) - 1)
	if choice == "cen":
		reputation += 3
		return {"changed": true, "dialogue": [
			"你把稳压芯核交给了岑姨。她爬上灯塔，街区的灯一盏盏重新亮起。",
			"岑姨：这下孩子们能看清回家的路了。街区欠你一个人情。",
			"【主线完成 · 结局 A：灯火重明】街区声望 +3。"]}
	credits += 300
	return {"changed": true, "dialogue": [
		"你把稳压芯核交给了洛九。他吹了声口哨，信用点立刻到账。",
		"洛九：明智。沉市的大门，以后为你留一条缝。",
		"【主线完成 · 结局 B：沉市人情】获得 300 信用点。居民区的灯，今晚依然熄着。"]}

func _ending_line() -> String:
	if ending == "cen":
		return "信号灯塔重新亮着，栖光居民区的夜晚安稳了许多。"
	return "沉市的人开始对你点头致意，居民区的灯塔还暗着。"

func objective() -> Dictionary:
	match main_step:
		0:
			return {"text": "主线：去栖光居民区找岑姨", "pos": Vector2(900, 2800)}
		1:
			return {"text": "主线：调查锈带工业区的信号中继终端", "pos": Vector2(5200, 1100)}
		2:
			return {"text": "主线：潜入沉市破解取证节点 %d/3" % evidence.size(), "pos": Vector2(3800, 4250)}
		3:
			return {"text": "主线：在沉市废弃站台回收稳压芯核", "pos": Vector2(5600, 5600)}
		4:
			return {"text": "主线：收集灯塔保险丝 %d/3" % int(inventory["fuse"]), "pos": Vector2(4600, 700)}
		5:
			return {"text": "主线抉择：芯核与保险丝交给岑姨（居民区）或洛九（沉市）", "pos": Vector2(900, 2800)}
		_:
			var extra := side_objectives_text()
			if extra == "":
				extra = "自由探索霓虹街区，或找居民聊聊接支线。"
			return {"text": "主线已完成。" + extra, "pos": Vector2(-1, -1)}

func side_objectives_text() -> String:
	var lines: Array[String] = []
	if side_shard == "active":
		lines.append("支线《散落的回声》：数据碎片 %d/3，找齐后回小灰处" % int(inventory["data_shard"]))
	if side_part == "active":
		lines.append("支线《阿铆的零件单》：旧式零件 %d/3，找齐后回阿铆处" % int(inventory["old_part"]))
	if side_meal == "active":
		lines.append("支线《夜班食堂的订单》：热食包 %d/3，找齐后回面馆唐姐处" % int(inventory["meal"]))
	if side_lost == "active":
		lines.append("支线《丢失的喷罐》：喷罐 %d/3，找齐后回米洛处" % int(inventory["lost_item"]))
	return "\n".join(lines)

func to_dict() -> Dictionary:
	return {"main_step": main_step, "ending": ending, "inventory": inventory.duplicate(),
		"side_shard": side_shard, "side_part": side_part,
		"side_meal": side_meal, "side_lost": side_lost,
		"evidence": evidence.keys(), "codex_unlocked": codex_unlocked,
		"credits": credits, "reputation": reputation}

func from_dict(d: Dictionary) -> void:
	main_step = int(d.get("main_step", 0))
	ending = str(d.get("ending", ""))
	var inv: Dictionary = d.get("inventory", {})
	for k in inventory.keys():
		inventory[k] = int(inv.get(k, 0))
	side_shard = str(d.get("side_shard", "not_started"))
	side_part = str(d.get("side_part", "not_started"))
	side_meal = str(d.get("side_meal", "not_started"))
	side_lost = str(d.get("side_lost", "not_started"))
	evidence.clear()
	for id in d.get("evidence", []):
		evidence[id] = true
	codex_unlocked = int(d.get("codex_unlocked", 0))
	credits = int(d.get("credits", 0))
	reconcile_progress()
	reputation = int(d.get("reputation", 0))
