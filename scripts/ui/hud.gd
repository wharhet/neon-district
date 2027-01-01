class_name HUD
extends CanvasLayer
## HUD：状态、时钟、任务追踪、对话、提示、地图、基础触控按钮。

signal marker_added(world_pos: Vector2)
signal touch_move_changed(v: Vector2)
signal touch_action(action: String)
signal hack_key(letter: String)
signal hack_cancel

var map_view: MapView
var _status: Label
var _clock: Label
var _quest: Label
var _prompt: Label
var _toast: Label
var _dialogue_panel: PanelContainer
var _dialogue_text: Label
var _dialogue_lines: Array = []
var _dialogue_idx: int = 0
var _toast_timer: float = 0.0
var _touch_dirs: Dictionary = {}
var _touch_layer: Control
var touch_buttons: Dictionary = {} ## label/action -> Button（测试与触屏共用）
var _hack_panel: Control
var _hack_label: Label
var hack_buttons: Dictionary = {}

func _ready() -> void:
	_status = _make_label(Vector2(16, 12), 20, Color(0.85, 0.97, 1.0))
	_clock = _make_label(Vector2(16, 82), 18, Color(1.0, 0.85, 0.45))
	_quest = _make_label(Vector2.ZERO, 18, Color(1.0, 0.92, 0.65))
	_quest.anchor_left = 1.0
	_quest.anchor_right = 1.0
	_quest.offset_left = -440
	_quest.offset_right = -16
	_quest.offset_top = 12
	_quest.offset_bottom = 132
	_quest.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_quest.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var help := _make_label(Vector2.ZERO, 15, Color(1, 1, 1, 0.62))
	help.anchor_top = 1.0
	help.anchor_bottom = 1.0
	help.offset_left = 16
	help.offset_top = -34
	help.offset_bottom = -10
	help.text = "WASD 移动 · Shift 奔跑 · E 互动 · J/空格 攻击 · M 地图 · T 等待昼夜 · B 标记 · F5 存档 · F9 读档"
	_prompt = _make_label(Vector2.ZERO, 21, Color(1.0, 0.9, 0.5))
	_prompt.anchor_left = 0.5
	_prompt.anchor_right = 0.5
	_prompt.anchor_top = 1.0
	_prompt.anchor_bottom = 1.0
	_prompt.offset_left = -300
	_prompt.offset_right = 300
	_prompt.offset_top = -150
	_prompt.offset_bottom = -114
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast = _make_label(Vector2.ZERO, 20, Color(0.55, 1.0, 0.75))
	_toast.anchor_left = 0.5
	_toast.anchor_right = 0.5
	_toast.offset_left = -400
	_toast.offset_right = 400
	_toast.offset_top = 92
	_toast.offset_bottom = 128
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# 对话框
	_dialogue_panel = PanelContainer.new()
	_dialogue_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_dialogue_panel.offset_left = 90
	_dialogue_panel.offset_right = -90
	_dialogue_panel.offset_top = -190
	_dialogue_panel.offset_bottom = -56
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.03, 0.04, 0.10, 0.94)
	style.border_color = Color(0.25, 0.95, 0.90)
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	style.content_margin_left = 22
	style.content_margin_right = 22
	style.content_margin_top = 16
	style.content_margin_bottom = 16
	_dialogue_panel.add_theme_stylebox_override("panel", style)
	_dialogue_text = Label.new()
	_dialogue_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dialogue_text.add_theme_font_size_override("font_size", 21)
	_dialogue_text.add_theme_color_override("font_color", Color(0.94, 0.98, 1.0))
	_dialogue_panel.add_child(_dialogue_text)
	_dialogue_panel.visible = false
	add_child(_dialogue_panel)
	# 地图
	map_view = MapView.new()
	map_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	map_view.visible = false
	map_view.marker_added.connect(func(p: Vector2) -> void: marker_added.emit(p))
	add_child(map_view)
	_build_touch_controls()
	_build_hack_panel()

func _make_label(pos: Vector2, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.position = pos
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 2)
	add_child(l)
	return l

func _build_touch_controls() -> void:
	## 基础触控接口：方向键 + 互动/攻击/地图。桌面端默认隐藏，触屏设备显示。
	var layer := Control.new()
	layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.mouse_filter = Control.MOUSE_FILTER_PASS
	layer.visible = DisplayServer.is_touchscreen_available()
	_touch_layer = layer
	add_child(layer)
	var dirs := {"↑": Vector2.UP, "↓": Vector2.DOWN, "←": Vector2.LEFT, "→": Vector2.RIGHT}
	var positions := {"↑": Vector2(86, -196), "↓": Vector2(86, -92),
		"←": Vector2(18, -144), "→": Vector2(154, -144)}
	for label in dirs.keys():
		var b := _touch_button(layer, label, positions[label], true)
		touch_buttons[label] = b
		var d: Vector2 = dirs[label]
		b.button_down.connect(func() -> void:
			_touch_dirs[label] = d
			_emit_touch_move())
		b.button_up.connect(func() -> void:
			_touch_dirs.erase(label)
			_emit_touch_move())
		# emulate_mouse_from_touch 已关闭（防误触发攻击），按钮直接处理触摸事件
		var lbl: String = label
		b.gui_input.connect(func(event: InputEvent) -> void:
			if event is InputEventScreenTouch:
				if event.pressed:
					_touch_dirs[lbl] = d
				else:
					_touch_dirs.erase(lbl)
				_emit_touch_move())
	var actions := {"互动": "interact", "攻击": "attack", "地图": "toggle_map"}
	var apos := {"互动": Vector2(-110, -144), "攻击": Vector2(-196, -92), "地图": Vector2(-110, -220)}
	for label in actions.keys():
		var b := _touch_button(layer, label, apos[label], false)
		touch_buttons[actions[label]] = b
		var act: String = actions[label]
		b.pressed.connect(func() -> void: touch_action.emit(act))
		b.gui_input.connect(func(event: InputEvent) -> void:
			if event is InputEventScreenTouch and event.pressed:
				touch_action.emit(act))


func _touch_button(parent: Control, text: String, pos: Vector2, bottom_left: bool) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(64, 48)
	b.modulate = Color(1, 1, 1, 0.75)
	if bottom_left:
		b.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	else:
		b.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	b.position = pos
	parent.add_child(b)
	return b

func set_touch_controls_visible(v: bool) -> void:
	if _touch_layer != null:
		_touch_layer.visible = v

func _build_hack_panel() -> void:
	## 破解小游戏触屏键盘：W/A/S/D + 取消，桌面端也可鼠标点击。
	_hack_panel = Control.new()
	_hack_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_hack_panel.visible = false
	add_child(_hack_panel)
	_hack_label = Label.new()
	_hack_label.position = Vector2(-260, -240)
	_hack_label.custom_minimum_size = Vector2(520, 36)
	_hack_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hack_label.add_theme_font_size_override("font_size", 24)
	_hack_panel.add_child(_hack_label)
	var layout := {"W": Vector2(-36, -196), "A": Vector2(-116, -124),
		"S": Vector2(-36, -124), "D": Vector2(44, -124)}
	for letter in layout.keys():
		var b := Button.new()
		b.text = letter
		b.custom_minimum_size = Vector2(72, 60)
		b.position = layout[letter]
		b.modulate = Color(1, 1, 1, 0.92)
		var l: String = letter
		b.pressed.connect(func() -> void: hack_key.emit(l))
		b.gui_input.connect(func(event: InputEvent) -> void:
			if event is InputEventScreenTouch and event.pressed:
				hack_key.emit(l))

		_hack_panel.add_child(b)
		hack_buttons[letter] = b
	var cancel := Button.new()
	cancel.text = "取消"
	cancel.custom_minimum_size = Vector2(88, 60)
	cancel.position = Vector2(132, -124)
	cancel.pressed.connect(func() -> void: hack_cancel.emit())
	cancel.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventScreenTouch and event.pressed:
			hack_cancel.emit())

	_hack_panel.add_child(cancel)
	hack_buttons["cancel"] = cancel

func show_hack_panel(sequence: Array, index: int) -> void:
	var parts: Array = []
	for i in sequence.size():
		parts.append("[%s]" % str(sequence[i]) if i < index else str(sequence[i]))
	_hack_label.text = "破解：" + " → ".join(parts)
	_hack_panel.visible = true

func hide_hack_panel() -> void:
	if _hack_panel != null:
		_hack_panel.visible = false

func hack_panel_visible() -> bool:
	return _hack_panel != null and _hack_panel.visible

func _emit_touch_move() -> void:
	var v := Vector2.ZERO
	for d in _touch_dirs.values():
		v += d
	touch_move_changed.emit(v)

func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			_toast.text = ""

func set_status(hp: int, max_hp: int, credits: int, reputation: int, inv: Dictionary, stamina: float = 100.0) -> void:
	_status.text = "生命 %d/%d   体力 %d   信用点 %d   声望 %d\n数据碎片 %d · 旧式零件 %d · 稳压芯核 %d · 保险丝 %d" % [
		hp, max_hp, int(stamina), credits, reputation,
		int(inv.get("data_shard", 0)), int(inv.get("old_part", 0)),
		int(inv.get("core", 0)), int(inv.get("fuse", 0))]

func set_clock(text: String, zone: String) -> void:
	_clock.text = "%s · %s" % [text, zone]

func set_quest(text: String) -> void:
	_quest.text = text

func set_prompt(text: String) -> void:
	_prompt.text = text

func toast(text: String) -> void:
	_toast.text = text
	_toast_timer = 3.2

func show_dialogue(lines: Array) -> void:
	_dialogue_lines = lines.duplicate()
	_dialogue_idx = 0
	_dialogue_panel.visible = true
	_refresh_dialogue()

func dialogue_active() -> bool:
	return _dialogue_panel.visible

func advance_dialogue() -> bool:
	## 返回 true 表示对话已结束。
	_dialogue_idx += 1
	if _dialogue_idx >= _dialogue_lines.size():
		_dialogue_panel.visible = false
		return true
	_refresh_dialogue()
	return false

func _refresh_dialogue() -> void:
	if _dialogue_idx < _dialogue_lines.size():
		_dialogue_text.text = str(_dialogue_lines[_dialogue_idx]) + "\n\n（按 E 继续）"

func toggle_map() -> bool:
	map_view.visible = not map_view.visible
	return map_view.visible
