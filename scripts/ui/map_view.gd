class_name MapView
extends Control
## 地图界面：分区、已发现地点、任务目标、玩家、手动标记。点击或点按地图添加标记。

signal marker_added(world_pos: Vector2)

var world_size: float = 6400.0
var player_pos: Vector2 = Vector2.ZERO
var objective_positions: Array = []
var discovered: Dictionary = {}
var manual_markers: Array = []
var _pulse: float = 0.0

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_STOP

func _process(delta: float) -> void:
	if visible:
		_pulse += delta * 4.0
		queue_redraw()

func _map_rect() -> Rect2:
	var s := minf(size.x, size.y) - 90.0
	return Rect2((size - Vector2(s, s)) * 0.5 + Vector2(0, 24), Vector2(s, s))

func _to_map(p: Vector2) -> Vector2:
	var r := _map_rect()
	return r.position + (p / world_size) * r.size

func _to_world(p: Vector2) -> Vector2:
	var r := _map_rect()
	return ((p - r.position) / r.size) * world_size

func _gui_input(event: InputEvent) -> void:
	# 鼠标左键与触屏点按都可添加标记（鼠标模拟已关闭，触摸需单独处理）
	if event is InputEventMouseButton and event.pressed \
			and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		_add_marker_at((event as InputEventMouseButton).position)
	elif event is InputEventScreenTouch and event.pressed:
		_add_marker_at((event as InputEventScreenTouch).position)

func _add_marker_at(local_pos: Vector2) -> void:
	var wp := _to_world(local_pos)
	if wp.x >= 0.0 and wp.y >= 0.0 and wp.x <= world_size and wp.y <= world_size:
		marker_added.emit(wp)

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.02, 0.07, 0.94))
	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(28, 44), "霓虹街区地图（M 关闭 · 点击或点按地图添加标记）",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color(0.85, 0.97, 1.0))
	var r := _map_rect()
	for z in GameData.zones():
		var zr: Rect2 = z["rect"]
		var mr := Rect2(_to_map(zr.position), (zr.size / world_size) * r.size)
		draw_rect(mr, Color(z["color"].r, z["color"].g, z["color"].b, 0.95).lightened(0.25))
		draw_rect(mr, z["accent"], false, 2.0)
		draw_string(font, mr.position + Vector2(12, 30), str(z["name"]),
			HORIZONTAL_ALIGNMENT_LEFT, -1, 20, z["accent"])
	# 已发现地点
	for l in GameData.landmarks() + GameData.hidden_landmarks():
		if discovered.has(l["id"]):
			var p := _to_map(l["pos"])
			draw_circle(p, 5.0, Color.WHITE)
			draw_string(font, p + Vector2(9, 5), str(l["name"]),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1, 1, 1, 0.9))
	# 手动标记
	for m in manual_markers:
		var p := _to_map(m)
		draw_line(p + Vector2(-8, -8), p + Vector2(8, 8), Color(1.0, 0.85, 0.2), 3.0)
		draw_line(p + Vector2(8, -8), p + Vector2(-8, 8), Color(1.0, 0.85, 0.2), 3.0)
	# 任务目标（可多个，如抉择步同时标记两位 NPC，均指向其当前位置）
	for op in objective_positions:
		var p := _to_map(op)
		var rad := 12.0 + sin(_pulse) * 4.0
		draw_arc(p, rad, 0, TAU, 32, Color(1.0, 0.85, 0.2), 3.0)
		draw_circle(p, 5.0, Color(1.0, 0.85, 0.2))
	# 玩家
	var pp := _to_map(player_pos)
	draw_circle(pp, 8.0, Color(0.25, 0.95, 1.0))
	draw_arc(pp, 13.0, 0, TAU, 28, Color.WHITE, 2.0)
	draw_string(font, pp + Vector2(16, 5), "你", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)
