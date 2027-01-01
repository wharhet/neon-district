class_name GameData
extends RefCounted
## 原创数据表：分区、NPC、拾取物、敌人、地标。坐标单位为像素（16 px = 1 米）。

static func zones() -> Array:
	return [
		{"id": "residential", "name": "栖光居民区", "rect": Rect2(0, 0, 2200, 6400),
			"color": Color(0.16, 0.14, 0.22), "accent": Color(1.0, 0.72, 0.25)},
		{"id": "industrial", "name": "锈带工业区", "rect": Rect2(2200, 0, 4200, 3200),
			"color": Color(0.18, 0.12, 0.14), "accent": Color(1.0, 0.38, 0.22)},
		{"id": "market", "name": "沉市与废弃站台", "rect": Rect2(2200, 3200, 4200, 3200),
			"color": Color(0.09, 0.13, 0.20), "accent": Color(0.25, 0.95, 0.90)},
	]

static func landmarks() -> Array:
	return [
		{"id": "noodle_street", "name": "栖光面馆街", "pos": Vector2(900, 2900)},
		{"id": "repair_shop", "name": "阿铆修理铺", "pos": Vector2(1300, 4200)},
		{"id": "relay", "name": "信号中继站", "pos": Vector2(5200, 1100)},
		{"id": "cooling_tower", "name": "锈带冷却塔", "pos": Vector2(3600, 900)},
		{"id": "market_gate", "name": "沉市入口", "pos": Vector2(3600, 3800)},
		{"id": "old_platform", "name": "废弃站台", "pos": Vector2(5600, 5600)},
	]

static func npcs() -> Array:
	return [
		{"id": "cen", "name": "岑姨 · 修灯人", "color": Color(1.0, 0.75, 0.30),
			"day_pos": Vector2(900, 2800), "night_pos": Vector2(720, 3650)},
		{"id": "amao", "name": "阿铆 · 机械师", "color": Color(0.45, 0.85, 1.0),
			"day_pos": Vector2(1300, 4200), "night_pos": Vector2(1300, 4200)},
		{"id": "xiaohui", "name": "小灰 · 拾荒少年", "color": Color(0.65, 1.0, 0.55),
			"day_pos": Vector2(1700, 1800), "night_pos": Vector2(1500, 2300)},
		{"id": "luojiu", "name": "洛九 · 沉市掮客", "color": Color(0.95, 0.35, 0.85),
			"day_pos": Vector2(3600, 3800), "night_pos": Vector2(5050, 5150)},
		{"id": "tang", "name": "唐姐 · 面馆老板", "color": Color(1.0, 0.55, 0.35),
			"day_pos": Vector2(7100, 850), "night_pos": Vector2(7100, 850)},
		{"id": "milo", "name": "米洛 · 涂鸦少女", "color": Color(0.55, 0.95, 0.45),
			"day_pos": Vector2(2900, 900), "night_pos": Vector2(2750, 1250)},
		{"id": "he", "name": "何叔 · 义肢师", "color": Color(0.75, 0.65, 1.0),
			"day_pos": Vector2(4300, 4100), "night_pos": Vector2(4450, 4350)},
		{"id": "aheng", "name": "阿衡 · 巡夜人", "color": Color(0.45, 0.75, 1.0),
			"day_pos": Vector2(1100, 2350), "night_pos": Vector2(1900, 3050)},
	]

static func hack_nodes() -> Array:
	return [
		{"id": "hack_1", "name": "沉市取证节点·甲", "pos": Vector2(3800, 4250),
			"sequence": ["W", "A", "S", "D", "W", "S"]},
		{"id": "hack_2", "name": "沉市取证节点·乙", "pos": Vector2(4650, 3900),
			"sequence": ["D", "S", "A", "W", "D", "A"]},
		{"id": "hack_3", "name": "沉市取证节点·丙", "pos": Vector2(5000, 4750),
			"sequence": ["S", "D", "W", "A", "S", "D"]},
	]

static func doors() -> Array:
	## 室内场景：door_pos 为世界中的门，room_center 为室内房间中心（世界东侧独立区）
	return [
		{"id": "noodle", "name": "栖光面馆", "door_pos": Vector2(440, 2820),
			"room_center": Vector2(7100, 1000), "return_pos": Vector2(440, 2920)},
		{"id": "repair", "name": "阿铆修理铺", "door_pos": Vector2(1000, 3880),
			"room_center": Vector2(7100, 2600), "return_pos": Vector2(1000, 3980)},
		{"id": "stall", "name": "沉市摊位区", "door_pos": Vector2(3520, 3620),
			"room_center": Vector2(7100, 4200), "return_pos": Vector2(3520, 3720)},
	]

static func hidden_landmarks() -> Array:
	return [
		{"id": "hidden_1", "name": "雨棚下的旧电车", "pos": Vector2(650, 950)},
		{"id": "hidden_2", "name": "天台晾衣场", "pos": Vector2(1850, 2750)},
		{"id": "hidden_3", "name": "锈带观测台", "pos": Vector2(2950, 2750)},
		{"id": "hidden_4", "name": "冷却塔回声壁", "pos": Vector2(4050, 650)},
		{"id": "hidden_5", "name": "沉市许愿机", "pos": Vector2(4750, 5250)},
		{"id": "hidden_6", "name": "站台末班车牌", "pos": Vector2(6050, 6050)},
	]

static func pickups() -> Array:
	return [
		{"id": "shard_1", "item": "data_shard", "name": "数据碎片", "pos": Vector2(1750, 1100)},
		{"id": "shard_2", "item": "data_shard", "name": "数据碎片", "pos": Vector2(3950, 2100)},
		{"id": "shard_3", "item": "data_shard", "name": "数据碎片", "pos": Vector2(4550, 4550)},
		{"id": "part_1", "item": "old_part", "name": "旧式零件", "pos": Vector2(1050, 5000)},
		{"id": "part_2", "item": "old_part", "name": "旧式零件", "pos": Vector2(3100, 1400)},
		{"id": "part_3", "item": "old_part", "name": "旧式零件", "pos": Vector2(5850, 2600)},
		{"id": "core_1", "item": "core", "name": "稳压芯核", "pos": Vector2(5600, 5600)},
		{"id": "snack_1", "item": "snack", "name": "合成能量棒（回血）", "pos": Vector2(650, 3200)},
		{"id": "snack_2", "item": "snack", "name": "合成能量棒（回血）", "pos": Vector2(3400, 3300)},
		{"id": "fuse_1", "item": "fuse", "name": "灯塔保险丝", "pos": Vector2(4350, 650)},
		{"id": "fuse_2", "item": "fuse", "name": "灯塔保险丝", "pos": Vector2(5900, 3000)},
		{"id": "fuse_3", "item": "fuse", "name": "灯塔保险丝", "pos": Vector2(4200, 5600)},
		{"id": "meal_1", "item": "meal", "name": "热食包", "pos": Vector2(700, 2550)},
		{"id": "meal_2", "item": "meal", "name": "热食包", "pos": Vector2(1900, 3400)},
		{"id": "meal_3", "item": "meal", "name": "热食包", "pos": Vector2(3300, 3600)},
		{"id": "lost_1", "item": "lost_item", "name": "米洛的喷罐", "pos": Vector2(1500, 5600)},
		{"id": "lost_2", "item": "lost_item", "name": "米洛的喷罐", "pos": Vector2(4800, 1800)},
		{"id": "lost_3", "item": "lost_item", "name": "米洛的喷罐", "pos": Vector2(2600, 2400)},
		{"id": "snack_3", "item": "snack", "name": "合成能量棒（回血）", "pos": Vector2(7100, 1150)},
		{"id": "snack_4", "item": "snack", "name": "合成能量棒（回血）", "pos": Vector2(7100, 4350)},
		{"id": "snack_5", "item": "snack", "name": "合成能量棒（回血）", "pos": Vector2(5000, 5200)},
	]

static func enemies() -> Array:
	return [
		{"id": "drone_1", "kind": "drone", "name": "巡逻无人机", "pos": Vector2(4850, 1250),
			"patrol": Vector2(4850, 850)},
		{"id": "drone_2", "kind": "drone", "name": "巡逻无人机", "pos": Vector2(5550, 900),
			"patrol": Vector2(5550, 1400)},
		{"id": "drone_3", "kind": "drone", "name": "巡逻无人机", "pos": Vector2(3300, 2600),
			"patrol": Vector2(3900, 2600)},
		{"id": "guard_1", "kind": "guard", "name": "锈甲守卫机", "pos": Vector2(4650, 4650),
			"patrol": Vector2(5050, 4650)},
		{"id": "guard_2", "kind": "guard", "name": "锈甲守卫机", "pos": Vector2(4700, 5900),
			"patrol": Vector2(4300, 5500)},
		{"id": "captain_1", "kind": "captain", "name": "站台守卫队长", "pos": Vector2(5450, 5450),
			"patrol": Vector2(5750, 5300)},
		{"id": "drone_4", "kind": "drone", "name": "巡逻无人机", "pos": Vector2(3850, 5050),
			"patrol": Vector2(4250, 5050)},
	]

static func signs() -> Array:
	return ["栖光面馆", "修灯铺", "旧书摊", "义肢保养", "合成茶饮", "锈带重工",
		"冷却塔", "零件回收", "沉市", "黑市诊所", "数据当铺", "废弃站台",
		"夜班食堂", "电路维修", "全息广告位招租", "雨棚旅店"]
