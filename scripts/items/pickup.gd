class_name Pickup
extends Node2D
## 可拾取物：靠近后由 Main 通过互动键拾取（能量棒走过自动拾取亦可）。

var pickup_id: String = ""
var item_id: String = ""
var display_name: String = ""
var taken: bool = false
var _phase: float = 0.0

func setup(data: Dictionary) -> void:
	pickup_id = str(data["id"])
	item_id = str(data["item"])
	display_name = str(data["name"])
	position = data["pos"]
	z_index = 8
	_phase = randf() * TAU

func mark_taken() -> void:
	taken = true
	visible = false

func restore() -> void:
	taken = false
	visible = true

func _process(delta: float) -> void:
	if taken:
		return
	_phase += delta * 3.0
	queue_redraw()

func _color() -> Color:
	match item_id:
		"data_shard":
			return Color(0.25, 0.95, 0.90)
		"old_part":
			return Color(1.0, 0.62, 0.20)
		"core":
			return Color(1.0, 0.85, 0.20)
		"fuse":
			return Color(1.0, 0.45, 0.85)
		"meal":
			return Color(1.0, 0.70, 0.40)
		"lost_item":
			return Color(0.55, 0.95, 0.45)
		_:
			return Color(0.55, 1.0, 0.45)

func _draw() -> void:
	if taken:
		return
	var bob := sin(_phase) * 4.0
	var c := _color()
	draw_circle(Vector2(0, 12), 15.0, Color(0, 0, 0, 0.3))
	draw_arc(Vector2(0, bob), 20.0 + sin(_phase) * 3.0, 0, TAU, 32,
		Color(c.r, c.g, c.b, 0.5), 2.0)
	# 菱形核心
	var pts := PackedVector2Array([Vector2(0, -16 + bob), Vector2(12, bob),
		Vector2(0, 16 + bob), Vector2(-12, bob)])
	draw_colored_polygon(pts, c)
	draw_circle(Vector2(0, bob), 4.0, Color.WHITE)
	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(-70, 40), display_name, HORIZONTAL_ALIGNMENT_CENTER, 140, 14,
		Color(1, 1, 1, 0.9))
