class_name ChunkView
extends Node2D
## 一个地图分块的视觉层：建筑、霓虹招牌、路灯。由 WorldBuilder 按距离显隐。

var buildings: Array = [] ## [{rect:Rect2, color:Color, sign:String, accent:Color}]
var lamps: Array = [] ## [Vector2]
var props: Array = [] ## [{pos, kind, color}] 街边摊位/货箱/霓虹水洼

func _draw() -> void:
	for b in buildings:
		var r: Rect2 = b["rect"]
		# 建筑主体与屋顶
		draw_rect(r.grow(6.0), Color(0, 0, 0, 0.45))
		draw_rect(r, b["color"])
		draw_rect(r, b["accent"], false, 2.0)
		var roof := r.grow(-14.0)
		if roof.size.x > 10.0 and roof.size.y > 10.0:
			draw_rect(roof, Color(0, 0, 0, 0.25))
		# 窗户光点（确定性伪随机，避免闪烁）
		var seed_v := int(r.position.x * 7.0 + r.position.y * 13.0)
		for i in 14:
			seed_v = (seed_v * 1103515245 + 12345) % 2147483648
			var wx := r.position.x + 16.0 + float(seed_v % maxi(1, int(r.size.x - 32.0)))
			seed_v = (seed_v * 1103515245 + 12345) % 2147483648
			var wy := r.position.y + 16.0 + float(seed_v % maxi(1, int(r.size.y - 32.0)))
			var warm := Color(1.0, 0.80, 0.45, 0.75) if i % 3 != 0 else Color(0.4, 0.9, 1.0, 0.75)
			draw_rect(Rect2(wx, wy, 9, 6), warm)
		# 霓虹招牌
		if str(b["sign"]) != "":
			var font := ThemeDB.fallback_font
			var pos := r.position + Vector2(12, r.size.y - 14)
			draw_string(font, pos + Vector2(2, 2), str(b["sign"]),
				HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 20, 22, Color(0, 0, 0, 0.8))
			draw_string(font, pos, str(b["sign"]),
				HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 20, 22, b["accent"])
	for prop in props:
		var pp: Vector2 = prop["pos"]
		var pc: Color = prop["color"]
		match int(prop["kind"]):
			0: # 摊位
				draw_rect(Rect2(pp - Vector2(34, 22), Vector2(68, 44)), Color(0.10, 0.10, 0.16))
				draw_rect(Rect2(pp - Vector2(38, 28), Vector2(76, 14)), pc)
				draw_rect(Rect2(pp - Vector2(34, 22), Vector2(68, 44)), pc, false, 2.0)
			1: # 货箱
				draw_rect(Rect2(pp - Vector2(18, 18), Vector2(36, 36)), Color(0.16, 0.13, 0.10))
				draw_rect(Rect2(pp - Vector2(18, 18), Vector2(36, 36)), pc, false, 2.0)
				draw_line(pp - Vector2(18, 18), pp + Vector2(18, 18), pc, 2.0)
			_: # 霓虹水洼
				draw_circle(pp, 30.0, Color(pc.r, pc.g, pc.b, 0.13))
				draw_arc(pp, 30.0, 0, TAU, 28, Color(pc.r, pc.g, pc.b, 0.35), 2.0)
	for p in lamps:
		draw_circle(p, 46.0, Color(1.0, 0.80, 0.45, 0.07))
		draw_circle(p, 5.0, Color(1.0, 0.85, 0.50))
