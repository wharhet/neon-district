class_name WorldBuilder
extends Node2D
## 地图生成：分区地面、道路、建筑（视觉分块 + 碰撞常驻）、终端与地标装饰。
## 视觉按 800px 分块显隐；碰撞体数量有限常驻，避免显隐造成穿墙。

var config: GameConfig
var chunks: Dictionary = {} ## Vector2i -> ChunkView
var landmarks: Array = []
var terminal_pos: Vector2 = Vector2(5200, 1100)

const ROAD_X: Array = [1100.0, 2200.0, 4200.0, 5600.0]
const ROAD_Y: Array = [1600.0, 3200.0, 4800.0]
const ROAD_HALF: float = 88.0

func build(cfg: GameConfig) -> void:
	config = cfg
	landmarks = GameData.landmarks()
	z_index = -10
	_generate_buildings()
	queue_redraw()

func _keep_clear_points() -> Array:
	var pts: Array = [Vector2(600, 3200), terminal_pos]
	for n in GameData.npcs():
		pts.append(n["day_pos"])
		pts.append(n["night_pos"])
	for p in GameData.pickups():
		pts.append(p["pos"])
	for e in GameData.enemies():
		pts.append(e["pos"])
		pts.append(e["patrol"])
	for l in landmarks:
		pts.append(l["pos"])
	for d in GameData.doors():
		pts.append(d["door_pos"])
	for h in GameData.hack_nodes():
		pts.append(h["pos"])
	return pts

func _near_road(r: Rect2) -> bool:
	for x in ROAD_X:
		if r.position.x - ROAD_HALF < x and r.position.x + r.size.x + ROAD_HALF > x:
			# 仅当建筑纵向跨度与道路走廊重叠时才算（道路贯穿全图，故直接判定）
			return true
	for y in ROAD_Y:
		if r.position.y - ROAD_HALF < y and r.position.y + r.size.y + ROAD_HALF > y:
			return true
	return false

func _generate_buildings() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20770101 ## 固定种子：每次生成同一张地图
	var clear_pts := _keep_clear_points()
	var signs := GameData.signs()
	var sign_idx := 0
	var body := StaticBody2D.new()
	body.name = "BuildingColliders"
	add_child(body)
	var world := config.world_size_px()
	var step := 330.0
	var x := 180.0
	while x < world - 300.0:
		var y := 180.0
		while y < world - 300.0:
			var w := rng.randf_range(190.0, 300.0)
			var h := rng.randf_range(170.0, 280.0)
			var r := Rect2(x + rng.randf_range(-30.0, 30.0), y + rng.randf_range(-30.0, 30.0), w, h)
			y += step
			if _near_road(r):
				continue
			var blocked := false
			for p in clear_pts:
				if r.grow(165.0).has_point(p):
					blocked = true
					break
			if blocked:
				continue
			# 分区配色
			var zone := _zone_at(r.get_center())
			var base: Color = zone["color"].lightened(rng.randf_range(0.42, 0.68))
			var sign := ""
			if rng.randf() < 0.8:
				sign = signs[sign_idx % signs.size()]
				sign_idx += 1
			var b := {"rect": r, "color": base, "accent": zone["accent"], "sign": sign}
			var key := Vector2i(int(r.get_center().x / config.chunk_size_px),
				int(r.get_center().y / config.chunk_size_px))
			if not chunks.has(key):
				var cv := ChunkView.new()
				cv.z_as_relative = false
				cv.z_index = -5
				add_child(cv)
				chunks[key] = cv
			(chunks[key] as ChunkView).buildings.append(b)
			# 碰撞
			var shape := CollisionShape2D.new()
			var rect_shape := RectangleShape2D.new()
			rect_shape.size = r.size
			shape.shape = rect_shape
			shape.position = r.get_center()
			body.add_child(shape)
		x += step
	# 出生区手工建筑：保证开局第一屏就有街景（避开道路与 NPC 位置）
	var manual := [
		[Rect2(300, 2550, 280, 210), "栖光面馆"],
		[Rect2(1420, 2580, 300, 220), "修灯铺"],
		[Rect2(300, 3520, 280, 220), "夜班食堂"],
		[Rect2(1420, 3550, 300, 210), "雨棚旅店"],
		[Rect2(4550, 650, 320, 230), "锈带重工"],
		[Rect2(3000, 3950, 300, 220), "沉市"],
	]
	for entry in manual:
		var mr: Rect2 = entry[0]
		var mzone := _zone_at(mr.get_center())
		var mb := {"rect": mr, "color": mzone["color"].lightened(0.55),
			"accent": mzone["accent"], "sign": str(entry[1])}
		var mkey := Vector2i(int(mr.get_center().x / config.chunk_size_px),
			int(mr.get_center().y / config.chunk_size_px))
		if not chunks.has(mkey):
			var mcv := ChunkView.new()
			mcv.z_as_relative = false
			mcv.z_index = -5
			add_child(mcv)
			chunks[mkey] = mcv
		(chunks[mkey] as ChunkView).buildings.append(mb)
		var mshape := CollisionShape2D.new()
		var mrect := RectangleShape2D.new()
		mrect.size = mr.size
		mshape.shape = mrect
		mshape.position = mr.get_center()
		body.add_child(mshape)
	# 街边道具：摊位/货箱/霓虹水洼，填充街景（避开道路与关键点）
	var prop_rng := RandomNumberGenerator.new()
	prop_rng.seed = 424242
	for i in 1100:
		var pp := Vector2(prop_rng.randf_range(90.0, world - 90.0),
			prop_rng.randf_range(90.0, world - 90.0))
		var bad := false
		for rx in ROAD_X:
			if absf(pp.x - rx) < ROAD_HALF + 30.0:
				bad = true
		for ry in ROAD_Y:
			if absf(pp.y - ry) < ROAD_HALF + 30.0:
				bad = true
		for cp in clear_pts:
			if pp.distance_to(cp) < 120.0:
				bad = true
		if bad:
			continue
		var zone2 := _zone_at(pp)
		var key2 := Vector2i(int(pp.x / config.chunk_size_px), int(pp.y / config.chunk_size_px))
		if not chunks.has(key2):
			var cv2 := ChunkView.new()
			cv2.z_as_relative = false
			cv2.z_index = -5
			add_child(cv2)
			chunks[key2] = cv2
		(chunks[key2] as ChunkView).props.append(
			{"pos": pp, "kind": prop_rng.randi_range(0, 2), "color": zone2["accent"]})
	# 路灯沿主路分布，归入对应分块
	for rx in ROAD_X:
		var ly := 300.0
		while ly < world:
			_add_lamp(Vector2(rx - ROAD_HALF + 24.0, ly))
			ly += 620.0
	for ry in ROAD_Y:
		var lx := 300.0
		while lx < world:
			_add_lamp(Vector2(lx, ry - ROAD_HALF + 24.0))
			lx += 620.0
	_build_interiors(body)
	for cv in chunks.values():
		(cv as ChunkView).queue_redraw()

func _add_lamp(p: Vector2) -> void:
	var key := Vector2i(int(p.x / config.chunk_size_px), int(p.y / config.chunk_size_px))
	if not chunks.has(key):
		var cv := ChunkView.new()
		cv.z_as_relative = false
		cv.z_index = -5
		add_child(cv)
		chunks[key] = cv
	(chunks[key] as ChunkView).lamps.append(p)

func _zone_at(p: Vector2) -> Dictionary:
	for z in GameData.zones():
		if (z["rect"] as Rect2).has_point(p):
			return z
	return GameData.zones()[0]

func zone_name_at(p: Vector2) -> String:
	if p.x > config.world_size_px():
		for d in GameData.doors():
			if p.distance_to(d["room_center"]) < 700.0:
				return str(d["name"]) + "（室内）"
		return "室内"
	return str(_zone_at(p)["name"])

func _build_interiors(body: StaticBody2D) -> void:
	for d in GameData.doors():
		var c: Vector2 = d["room_center"]
		var w := 920.0
		var h := 680.0
		var t := 36.0
		var walls := [
			Rect2(c.x - w / 2, c.y - h / 2, w, t),
			Rect2(c.x - w / 2, c.y - h / 2, t, h),
			Rect2(c.x + w / 2 - t, c.y - h / 2, t, h),
			Rect2(c.x - w / 2, c.y + h / 2 - t, w / 2 - 70, t),
			Rect2(c.x + 70, c.y + h / 2 - t, w / 2 - 70, t),
		]
		for r in walls:
			var shape := CollisionShape2D.new()
			var rect_shape := RectangleShape2D.new()
			rect_shape.size = r.size
			shape.shape = rect_shape
			shape.position = r.get_center()
			body.add_child(shape)

func update_chunks(player_pos: Vector2) -> void:
	var center := Vector2i(int(player_pos.x / config.chunk_size_px),
		int(player_pos.y / config.chunk_size_px))
	for key in chunks.keys():
		var k: Vector2i = key
		var near := absi(k.x - center.x) <= config.chunk_view_radius \
			and absi(k.y - center.y) <= config.chunk_view_radius
		(chunks[key] as ChunkView).visible = near

func _draw() -> void:
	var world := config.world_size_px() if config else 6400.0
	# 分区地面
	for z in GameData.zones():
		draw_rect(z["rect"], z["color"])
		draw_rect(z["rect"], Color(z["accent"].r, z["accent"].g, z["accent"].b, 0.35), false, 4.0)
	# 细网格街道
	var grid_col := Color(1, 1, 1, 0.045)
	var g := 0.0
	while g <= world:
		draw_line(Vector2(g, 0), Vector2(g, world), grid_col, 2.0)
		draw_line(Vector2(0, g), Vector2(world, g), grid_col, 2.0)
		g += 330.0
	# 主路
	for rx in ROAD_X:
		draw_rect(Rect2(rx - ROAD_HALF, 0, ROAD_HALF * 2, world), Color(0.07, 0.07, 0.11))
		draw_line(Vector2(rx, 0), Vector2(rx, world), Color(1.0, 0.85, 0.3, 0.35), 4.0)
	for ry in ROAD_Y:
		draw_rect(Rect2(0, ry - ROAD_HALF, world, ROAD_HALF * 2), Color(0.07, 0.07, 0.11))
		draw_line(Vector2(0, ry), Vector2(world, ry), Color(1.0, 0.85, 0.3, 0.35), 4.0)
	# 分区大字
	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(240, 420), "栖光居民区", HORIZONTAL_ALIGNMENT_LEFT, -1, 72,
		Color(1.0, 0.72, 0.25, 0.5))
	draw_string(font, Vector2(2550, 420), "锈带工业区", HORIZONTAL_ALIGNMENT_LEFT, -1, 72,
		Color(1.0, 0.42, 0.25, 0.5))
	draw_string(font, Vector2(2550, 3620), "沉市与废弃站台", HORIZONTAL_ALIGNMENT_LEFT, -1, 72,
		Color(0.3, 0.95, 0.9, 0.5))
	# 信号中继终端
	draw_circle(terminal_pos, 54.0, Color(0.10, 0.14, 0.20))
	draw_arc(terminal_pos, 54.0, 0, TAU, 40, Color(0.3, 0.95, 1.0), 4.0)
	draw_arc(terminal_pos, 34.0, 0, TAU, 32, Color(1.0, 0.85, 0.25), 3.0)
	draw_string(font, terminal_pos + Vector2(-90, 92), "信号中继终端",
		HORIZONTAL_ALIGNMENT_CENTER, 180, 20, Color(0.7, 0.97, 1.0))
	# 地标小标记
	for l in landmarks:
		draw_circle(l["pos"], 7.0, Color(1, 1, 1, 0.55))
	# 室内场景（世界东侧独立房间）
	for d in GameData.doors():
		var c: Vector2 = d["room_center"]
		var room := Rect2(c - Vector2(460, 340), Vector2(920, 680))
		draw_rect(room, Color(0.13, 0.11, 0.17))
		draw_rect(room, Color(1.0, 0.72, 0.30), false, 5.0)
		# 地板格纹与家具
		for i in 6:
			draw_line(room.position + Vector2(0, 110 * (i + 1)),
				room.position + Vector2(920, 110 * (i + 1)), Color(1, 1, 1, 0.05), 2.0)
		for i in 4:
			var table := Rect2(c + Vector2(-330 + i * 210, -60), Vector2(120, 70))
			draw_rect(table, Color(0.20, 0.15, 0.12))
			draw_rect(table, Color(1.0, 0.72, 0.30, 0.7), false, 2.0)
		draw_string(font, c + Vector2(-200, -260), str(d["name"]),
			HORIZONTAL_ALIGNMENT_CENTER, 400, 40, Color(1.0, 0.85, 0.45))
		# 出口门
		var exit_pos := c + Vector2(0, 300)
		draw_rect(Rect2(exit_pos - Vector2(55, 30), Vector2(110, 60)), Color(0.10, 0.25, 0.22))
		draw_rect(Rect2(exit_pos - Vector2(55, 30), Vector2(110, 60)), Color(0.3, 0.95, 0.8), false, 3.0)
		draw_string(font, exit_pos + Vector2(-55, 8), "出口",
			HORIZONTAL_ALIGNMENT_CENTER, 110, 20, Color(0.7, 1.0, 0.92))
		# 世界中的入口门
		var dp: Vector2 = d["door_pos"]
		draw_rect(Rect2(dp - Vector2(46, 58), Vector2(92, 116)), Color(0.12, 0.10, 0.18))
		draw_rect(Rect2(dp - Vector2(46, 58), Vector2(92, 116)), Color(1.0, 0.72, 0.30), false, 3.0)
		draw_string(font, dp + Vector2(-90, -72), str(d["name"]),
			HORIZONTAL_ALIGNMENT_CENTER, 180, 20, Color(1.0, 0.85, 0.45))
	# 取证节点
	for hnode in GameData.hack_nodes():
		var hp: Vector2 = hnode["pos"]
		draw_circle(hp, 40.0, Color(0.08, 0.12, 0.18))
		draw_arc(hp, 40.0, 0, TAU, 36, Color(0.95, 0.35, 0.85), 4.0)
		draw_circle(hp, 10.0, Color(0.95, 0.35, 0.85))
		draw_string(font, hp + Vector2(-100, 72), str(hnode["name"]),
			HORIZONTAL_ALIGNMENT_CENTER, 200, 17, Color(1.0, 0.75, 0.95))
