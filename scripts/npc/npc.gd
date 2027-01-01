class_name NPC
extends Node2D
## NPC：昼夜位置切换 + 名字牌 + 简单待机动画。

var npc_id: String = ""
var display_name: String = ""
var color: Color = Color.WHITE
var day_pos: Vector2
var night_pos: Vector2
var is_night_now: bool = false
var _phase: float = 0.0

func setup(data: Dictionary) -> void:
	npc_id = str(data["id"])
	display_name = str(data["name"])
	color = data["color"]
	day_pos = data["day_pos"]
	night_pos = data["night_pos"]
	position = day_pos
	z_index = 9
	_phase = randf() * TAU

func apply_time(is_night: bool) -> void:
	is_night_now = is_night
	position = night_pos if is_night else day_pos
	queue_redraw()

func _process(delta: float) -> void:
	_phase += delta * 2.0
	queue_redraw()

func _draw() -> void:
	var bob := sin(_phase) * 1.6
	draw_circle(Vector2(0, 15), 18.0, Color(0, 0, 0, 0.35))
	draw_circle(Vector2(0, bob * 0.4), 16.0, Color(0.10, 0.10, 0.16))
	draw_arc(Vector2(0, bob * 0.4), 16.0, 0, TAU, 32, color, 3.0)
	draw_circle(Vector2(0, -6 + bob * 0.4), 9.5, Color(0.92, 0.78, 0.66))
	# 头顶感叹标记（提示可对话）
	draw_circle(Vector2(0, -34 + bob), 7.0, Color(1.0, 0.85, 0.2, 0.95))
	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(-3, -29 + bob), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 15,
		Color(0.08, 0.06, 0.02))
	draw_string(font, Vector2(-70, 38), display_name, HORIZONTAL_ALIGNMENT_CENTER, 140, 15,
		Color(1, 1, 1, 0.92))
