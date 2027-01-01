extends CanvasLayer
## 触摸 UI：左摇杆 + 右侧3大按钮 + 对话框。全部真实触摸事件，多点触控独立 index。
signal attack_pressed
signal interact_pressed
signal dash_pressed
signal dialog_option(idx: int)

var joy_vector := Vector2.ZERO
var dialog_open := false

var _joy_center := Vector2(160, 540)
var _joy_radius := 95.0
var _knob_radius := 42.0
var _knob_pos := Vector2(160, 540)
var _joy_index := -1
var _btn_index := {}  # index -> action name
var _pressed := {}    # action -> bool
var _buttons := [
	{"action": "attack", "label": "攻击", "pos": Vector2(1135, 545), "r": 78.0, "color": Color(1, 0.25, 0.45)},
	{"action": "interact", "label": "交互", "pos": Vector2(985, 610), "r": 60.0, "color": Color(0.2, 0.9, 1)},
	{"action": "dash", "label": "冲刺", "pos": Vector2(1155, 365), "r": 60.0, "color": Color(1, 0.75, 0.2)},
]
var _draw: Control
var _fps_label: Label
var _dialog_panel: PanelContainer
var _dialog_text: Label
var _option_rects: Array[Rect2] = []
var _options: Array = []

func _ready() -> void:
	_draw = Control.new()
	_draw.set_anchors_preset(Control.PRESET_FULL_RECT)
	_draw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_draw.draw.connect(_on_draw)
	add_child(_draw)
	_fps_label = Label.new()
	_fps_label.position = Vector2(16, 10)
	_fps_label.add_theme_font_size_override("font_size", 30)
	_fps_label.add_theme_color_override("font_color", Color(0.4, 1, 0.6))
	add_child(_fps_label)
	_dialog_panel = PanelContainer.new()
	_dialog_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_dialog_panel.position = Vector2(-420, -250)
	_dialog_panel.size = Vector2(840, 230)
	_dialog_panel.visible = false
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.05, 0.1, 0.92)
	sb.border_color = Color(0.2, 0.9, 1)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(14)
	sb.set_content_margin_all(20)
	_dialog_panel.add_theme_stylebox_override("panel", sb)
	_dialog_text = Label.new()
	_dialog_text.add_theme_font_size_override("font_size", 28)
	_dialog_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dialog_panel.add_child(_dialog_text)
	add_child(_dialog_panel)

func _process(_d: float) -> void:
	_fps_label.text = "FPS %d" % Engine.get_frames_per_second()
	_draw.queue_redraw()

func show_dialog(text: String, options: Array) -> void:
	dialog_open = true
	_options = options
	_dialog_text.text = text
	_dialog_panel.visible = true
	# 选项按钮画在对话框下半部（触摸命中矩形，坐标按 1280x720 设计分辨率，
	# expand 拉伸时以视口实际尺寸换算）
	_option_rects.clear()
	var vp := get_viewport().get_visible_rect().size
	var base := Vector2(vp.x * 0.5 - 400, vp.y - 130)
	for i in options.size():
		_option_rects.append(Rect2(base + Vector2(i * 410, 0), Vector2(390, 90)))

func hide_dialog() -> void:
	dialog_open = false
	_dialog_panel.visible = false
	_option_rects.clear()

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			_on_press(t.index, t.position)
		else:
			_on_release(t.index)
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if d.index == _joy_index:
			_update_joy(d.position)

func _on_press(index: int, pos: Vector2) -> void:
	if dialog_open:
		for i in _option_rects.size():
			if _option_rects[i].has_point(pos):
				dialog_option.emit(i)
				return
		return
	# 摇杆：左半屏下部区域按下即捕获（浮动摇杆，中心移到按下点）
	var vp := get_viewport().get_visible_rect().size
	if _joy_index == -1 and pos.x < vp.x * 0.45 and pos.y > vp.y * 0.35:
		_joy_index = index
		_joy_center = pos
		_update_joy(pos)
		return
	for b in _buttons:
		if pos.distance_to(b.pos) <= b.r + 14.0:
			_btn_index[index] = b.action
			_pressed[b.action] = true
			match b.action:
				"attack": attack_pressed.emit()
				"interact": interact_pressed.emit()
				"dash": dash_pressed.emit()
			return

func _on_release(index: int) -> void:
	if index == _joy_index:
		_joy_index = -1
		joy_vector = Vector2.ZERO
		_knob_pos = _joy_center
	if _btn_index.has(index):
		_pressed[_btn_index[index]] = false
		_btn_index.erase(index)

func _update_joy(pos: Vector2) -> void:
	var off := pos - _joy_center
	if off.length() > _joy_radius:
		off = off.normalized() * _joy_radius
	_knob_pos = _joy_center + off
	joy_vector = off / _joy_radius
	if joy_vector.length() < 0.12:
		joy_vector = Vector2.ZERO

func _on_draw() -> void:
	if not dialog_open:
		_draw.draw_circle(_joy_center, _joy_radius, Color(1, 1, 1, 0.10))
		_draw.draw_arc(_joy_center, _joy_radius, 0, TAU, 48, Color(0.2, 0.9, 1, 0.55), 3.0)
		_draw.draw_circle(_knob_pos, _knob_radius, Color(0.2, 0.9, 1, 0.45))
		for b in _buttons:
			var c: Color = b.color
			var a := 0.65 if _pressed.get(b.action, false) else 0.32
			_draw.draw_circle(b.pos, b.r, Color(c.r, c.g, c.b, a))
			_draw.draw_arc(b.pos, b.r, 0, TAU, 48, Color(c.r, c.g, c.b, 0.9), 3.0)
			var font := ThemeDB.fallback_font
			_draw.draw_string(font, b.pos + Vector2(-30, 10), b.label,
				HORIZONTAL_ALIGNMENT_LEFT, -1, 32, Color.WHITE)
	else:
		var font := ThemeDB.fallback_font
		for i in _option_rects.size():
			var r := _option_rects[i]
			_draw.draw_rect(r, Color(0.1, 0.25, 0.4, 0.9))
			_draw.draw_rect(r, Color(0.2, 0.9, 1), false, 2.0)
			_draw.draw_string(font, r.position + Vector2(24, 56), _options[i],
				HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color.WHITE)
