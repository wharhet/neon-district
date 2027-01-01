extends Node3D
## 佣兵委托《带她回家》第一步：潜行 + 强攻（黑客/交涉第二步，架构预留能量与做法统计）。
## 全部原创名称与台词。沿用窄巷场景、过肩镜头、移动与存档。

const Enemy3D := preload("res://scenes/alley3d/enemy3d.gd")
const RUNNER := "res://assets/cc0/character/street_runner.glb"

var alley: Node3D
var stage := 0 # 0 未接单 1 潜入据点 2 护送返回 3 已结算
var money := 150
var reputation := 0
var energy := 100.0 # 黑客能量（第二步使用，先入存档）
var armor_owned := false # 第二义体：皮下护甲
var stats := {"detected": false, "kills": 0, "knockdowns": 0, "shots": 0, "damage_taken": 0.0}
var player_hp := 100.0
var ammo := 12
var mag_size := 12
var reloading := 0.0
var dash_cd := 0.0
var dash_time := 0.0
var dash_dir := Vector3.ZERO
var crouching := false
var aiming := false
var dead := false
var hurt_flash := 0.0
var last_hurt_t := -99.0
var time := 0.0
var toast_t := 0.0

var client: Node3D
var hostage: Node3D
var hostage_anim: AnimationPlayer
var hostage_freed := false
var enemies: Array = []
var drone: Node3D
var drone_hp := 40.0
var drone_state := "patrol"
var drone_cd := 0.0
var drone_detect := 0.0
var drone_fall := 0.0
var tracers: Array = []

# UI
var hud_layer: CanvasLayer
var objective_label: Label
var status_label: Label
var prompt_label: Label
var detect_label: Label
var crosshair: Label
var toast_label: Label
var dialogue_panel: PanelContainer
var dialogue_name: Label
var dialogue_text: Label
var dialogue_options: VBoxContainer
var dialogue_open := false
var current_options: Array = [] # [{text, action}]
var death_panel: PanelContainer
var touch_layer: CanvasLayer
var touch_dir := Vector2.ZERO
var _touch_state := {}
var _drag_blocked := {}

func setup(p_alley: Node3D) -> void:
	alley = p_alley
	_build_stronghold()
	_build_people()
	_build_drone()
	_build_hud()
	_build_touch()
	_update_objective()

func get_player() -> Node3D:
	return alley.player

func mission_active() -> bool:
	return stage >= 1 and not dead

func player_crouching() -> bool:
	return crouching

# ---------- 建造 ----------
func _person(pos: Vector3, yaw: float, outfit: Color, scale := 1.0,
		label_text := "") -> Dictionary:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = yaw
	add_child(root)
	var body: Node3D = load(RUNNER).instantiate()
	body.scale = Vector3.ONE * scale
	root.add_child(body)
	_tint_outfit(body, outfit)
	if label_text != "":
		var tag := Label3D.new()
		tag.text = label_text
		tag.font_size = 64
		tag.pixel_size = 0.004
		tag.position = Vector3(0, 2.15, 0)
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.modulate = Color(0.85, 0.92, 1.0)
		tag.outline_size = 12
		root.add_child(tag)
	return {"root": root, "body": body, "anim": alley._find_anim_player(body)}

func _tint_outfit(node: Node, tint: Color) -> void:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		var mi := node as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(i)
			if mat is StandardMaterial3D and "Outfit" in mat.resource_name:
				var copy := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
				copy.albedo_color = tint
				mi.set_surface_override_material(i, copy)
	for child in node.get_children():
		_tint_outfit(child, tint)

func _build_people() -> void:
	# 委托人沈亦舟：巷口等候
	var c := _person(Vector3(2.7, 0.13, 0.6), -2.2, Color(0.85, 0.68, 0.3), 1.0, "沈亦舟 · 委托人")
	client = c["root"]
	(c["anim"] as AnimationPlayer).play("Idle")
	# 人质沈蔓：巷尾据点，被绑在椅子旁
	var h := _person(Vector3(-2.6, 0.13, -48.6), 0.5, Color(0.35, 0.85, 0.8), 0.94, "沈蔓")
	hostage = h["root"]
	hostage_anim = h["anim"]
	hostage_anim.play("Idle")
	var chair_mat: Material = alley._pbr("metal_plate", Vector3.ONE, Color(0.4, 0.42, 0.48), 0.5, 0.6)
	alley._box(self, Vector3(0.5, 0.06, 0.5), Vector3(-2.6, 0.48, -49.15), chair_mat)
	alley._box(self, Vector3(0.5, 0.7, 0.06), Vector3(-2.6, 0.85, -49.38), chair_mat)
	# 4 守卫 + 1 头目（换色区分，头目略高大）
	var guard_specs := [
		[Vector3(-1.8, 0.1, -34.5), [Vector3(-1.8, 0.1, -34.5), Vector3(1.6, 0.1, -37.5)]],
		[Vector3(2.4, 0.1, -39.5), [Vector3(2.4, 0.1, -39.5), Vector3(2.4, 0.1, -44.0)]],
		[Vector3(-2.6, 0.1, -43.5), [Vector3(-2.6, 0.1, -43.5), Vector3(0.4, 0.1, -41.5)]],
		[Vector3(1.2, 0.1, -46.5), [Vector3(1.2, 0.1, -46.5), Vector3(-0.8, 0.1, -49.2)]],
	]
	for i in guard_specs.size():
		_spawn_enemy("guard", "灰鹭帮守卫", guard_specs[i][0], guard_specs[i][1],
			Color(0.32, 0.4, 0.62), 1.0)
	_spawn_enemy("boss", "老枭 · 灰鹭帮头目", Vector3(-0.6, 0.1, -47.8),
		[Vector3(-0.6, 0.1, -47.8), Vector3(1.8, 0.1, -47.8)], Color(0.62, 0.22, 0.2), 1.06)

func _spawn_enemy(kind: String, display_name: String, pos: Vector3,
		points: Array, outfit: Color, scale: float) -> void:
	var e: CharacterBody3D = Enemy3D.new()
	e.position = pos
	e.rotation.y = 0.0 # 面朝 +Z（巷口方向）
	e.collision_layer = 4
	e.collision_mask = 1
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.34
	capsule.height = 1.75
	shape.shape = capsule
	shape.position.y = 0.9
	e.add_child(shape)
	var body: Node3D = load(RUNNER).instantiate()
	body.scale = Vector3.ONE * scale
	e.add_child(body)
	_tint_outfit(body, outfit)
	# 手枪模型（小盒+枪管，握在身前）
	var gun_mat: Material = alley._pbr("metal_plate", Vector3.ONE, Color(0.15, 0.16, 0.2), 0.4, 0.8)
	alley._box(body, Vector3(0.05, 0.09, 0.24), Vector3(0.28, 1.18, 0.42), gun_mat)
	e.body = body
	e.anim = alley._find_anim_player(body)
	add_child(e)
	e.setup(self, kind, display_name, points)
	enemies.append(e)

func _build_stronghold() -> void:
	# 据点掩体：混凝土路障 + 货箱堆 + 投光灯（潜行遮挡/强攻掩体）
	var concrete: Material = alley._pbr("concrete_wall_004", Vector3(1.5, 1, 1), Color(0.55, 0.58, 0.66), 0.7)
	var metal: Material = alley._pbr("metal_plate", Vector3.ONE, Color(0.42, 0.46, 0.54), 0.5, 0.65)
	for spec in [[Vector3(-1.6, 0.55, -35.8), Vector3(2.4, 1.1, 0.5)],
			[Vector3(1.9, 0.55, -40.8), Vector3(2.2, 1.1, 0.5)],
			[Vector3(-0.6, 0.55, -45.2), Vector3(2.6, 1.1, 0.5)],
			[Vector3(2.9, 0.8, -48.8), Vector3(1.4, 1.6, 1.4)]]:
		alley._box(self, spec[1], spec[0], concrete)
		alley._collider(spec[1], spec[0])
	alley._model("plastic_crate_01", Vector3(-3.4, 0.13, -38.5), 0.3)
	alley._model("plastic_crate_01", Vector3(-3.4, 0.55, -38.5), -0.15)
	alley._collider(Vector3(0.9, 1.0, 0.9), Vector3(-3.4, 0.6, -38.5))
	alley._model("cardboard_box_01", Vector3(3.5, 0.13, -44.5), 0.6, 1.3)
	alley._collider(Vector3(1.0, 0.9, 1.0), Vector3(3.5, 0.55, -44.5))
	# 据点投光灯
	alley._cyl(self, 0.05, 3.4, Vector3(3.7, 1.7, -47.2), metal)
	alley._box(self, Vector3(0.5, 0.3, 0.18), Vector3(3.55, 3.45, -47.2),
		alley._emissive(Color(1, 0.9, 0.7), 3.2))
	alley._omni(Vector3(2.8, 3.3, -47.2), Color(1, 0.88, 0.66), 2.2, 10.0)
	# 据点警戒线灯带（地面红光提示进入据点）
	alley._box(self, Vector3(7.6, 0.03, 0.14), Vector3(0, 0.03, -33.2),
		alley._emissive(Color(1, 0.22, 0.22), 1.6))

func _build_drone() -> void:
	drone = Node3D.new()
	drone.position = Vector3(0, 3.4, -42)
	add_child(drone)
	var hull_mat: Material = alley._pbr("metal_plate", Vector3.ONE, Color(0.22, 0.25, 0.32), 0.4, 0.75)
	alley._box(drone, Vector3(0.55, 0.18, 0.55), Vector3.ZERO, hull_mat)
	alley._box(drone, Vector3(0.16, 0.14, 0.16), Vector3(0, -0.16, 0.12), hull_mat)
	alley._box(drone, Vector3(0.09, 0.09, 0.05), Vector3(0, -0.16, 0.22),
		alley._emissive(Color(1, 0.2, 0.2), 4.0)) # 红眼
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			var arm: MeshInstance3D = alley._box(drone, Vector3(0.5, 0.05, 0.08),
				Vector3(0.34 * sx, 0.06, 0.34 * sz), hull_mat)
			arm.rotation.y = atan2(sz, sx) - PI / 4
			alley._cyl(drone, 0.3, 0.015, Vector3(0.48 * sx, 0.14, 0.48 * sz),
				alley._emissive(Color(0.5, 0.6, 0.75), 0.25))
	var area := Area3D.new()
	area.collision_layer = 4
	area.collision_mask = 0
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.45
	shape.shape = sphere
	area.add_child(shape)
	drone.add_child(area)
	drone.set_meta("area", area)

# ---------- HUD / 对话 / 触屏 ----------
func _label(parent: Node, text: String, pos: Vector2, size := 22,
		color := Color(0.9, 0.94, 1.0)) -> Label:
	var l := Label.new()
	l.text = text
	l.position = pos
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 2)
	parent.add_child(l)
	return l

func _build_hud() -> void:
	hud_layer = CanvasLayer.new()
	add_child(hud_layer)
	objective_label = _label(hud_layer, "", Vector2(22, 58), 26, Color(0.55, 0.95, 1.0))
	status_label = _label(hud_layer, "", Vector2(22, -52), 26)
	status_label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	prompt_label = _label(hud_layer, "", Vector2(-400, -190), 30, Color(1, 0.9, 0.55))
	prompt_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	prompt_label.size = Vector2(800, 44)
	prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	detect_label = _label(hud_layer, "", Vector2(-60, 96), 48, Color(1, 0.85, 0.3))
	detect_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	crosshair = _label(hud_layer, "+", Vector2(-14, -24), 34, Color(0.8, 0.95, 1.0, 0.9))
	crosshair.set_anchors_preset(Control.PRESET_CENTER)
	toast_label = _label(hud_layer, "", Vector2(-500, 150), 30, Color(1, 0.95, 0.75))
	toast_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	toast_label.size = Vector2(1000, 44)
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# 对话面板
	dialogue_panel = PanelContainer.new()
	# 锚点钳制在屏幕内：左右各留 4% 边距，底部留 3%，高度最多占屏 42%
	dialogue_panel.anchor_left = 0.04
	dialogue_panel.anchor_right = 0.96
	dialogue_panel.anchor_top = 0.55
	dialogue_panel.anchor_bottom = 0.97
	dialogue_panel.offset_left = 0
	dialogue_panel.offset_right = 0
	dialogue_panel.offset_top = 0
	dialogue_panel.offset_bottom = 0
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.02, 0.04, 0.09, 0.93)
	style.border_color = Color(0.25, 0.85, 0.95)
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(22)
	dialogue_panel.add_theme_stylebox_override("panel", style)
	var scroll := ScrollContainer.new() # 内容超出面板时可滚动，不溢出屏幕
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	dialogue_panel.add_child(scroll)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(vbox)
	dialogue_name = _label(vbox, "", Vector2.ZERO, 24, Color(0.55, 0.95, 1.0))
	dialogue_text = _label(vbox, "", Vector2.ZERO, 23)
	dialogue_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dialogue_options = VBoxContainer.new()
	dialogue_options.add_theme_constant_override("separation", 6)
	vbox.add_child(dialogue_options)
	dialogue_panel.visible = false
	hud_layer.add_child(dialogue_panel)
	# 死亡面板
	death_panel = PanelContainer.new()
	death_panel.set_anchors_preset(Control.PRESET_CENTER)
	death_panel.position = Vector2(-320, -110)
	death_panel.size = Vector2(640, 220)
	death_panel.add_theme_stylebox_override("panel", style)
	var dl := _label(death_panel, "你倒在了雨里。\n按 R 重新开始委托 · F9 读取存档", Vector2.ZERO, 26,
		Color(1, 0.6, 0.55))
	dl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	death_panel.visible = false
	hud_layer.add_child(death_panel)

var _joy_base: Panel
var _joy_knob: Panel
var _joy_id := -1

func _circle_style(color: Color) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = color
	st.set_corner_radius_all(999)
	st.border_color = Color(1, 1, 1, 0.35)
	st.set_border_width_all(2)
	return st

func _build_touch() -> void:
	touch_layer = CanvasLayer.new()
	add_child(touch_layer)
	# 左下拖拽摇杆：圆形底盘+圆钮，推满奔跑
	_joy_base = Panel.new()
	_joy_base.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_joy_base.position = Vector2(60, -380)
	_joy_base.size = Vector2(300, 300)
	_joy_base.add_theme_stylebox_override("panel", _circle_style(Color(0.1, 0.15, 0.25, 0.35)))
	_joy_base.mouse_filter = Control.MOUSE_FILTER_STOP
	_joy_base.gui_input.connect(_joy_input)
	touch_layer.add_child(_joy_base)
	_joy_knob = Panel.new()
	_joy_knob.size = Vector2(130, 130)
	_joy_knob.position = Vector2(85, 85)
	_joy_knob.add_theme_stylebox_override("panel", _circle_style(Color(0.4, 0.8, 1.0, 0.55)))
	_joy_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_joy_base.add_child(_joy_knob)
	# 右下圆形动作键。注意：项目 emulate_mouse_from_touch=false，
	# Button 收不到触摸，必须用 gui_input 直接处理 ScreenTouch。
	var specs := [ # 手机按钮加大（直径≥150）
		["射击", Vector2(-220, -360), "shoot", 190],
		["互动", Vector2(-220, -580), "interact", 170],
		["瞄准", Vector2(-450, -330), "aim", 160],
		["击倒", Vector2(-450, -540), "takedown", 160],
		["冲刺", Vector2(-650, -330), "dash", 160],
		["蹲行", Vector2(-650, -540), "crouch", 160],
		["换弹", Vector2(-220, -160), "reload", 150],
	]
	for spec in specs:
		var b := Button.new()
		b.text = spec[0]
		b.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		b.position = spec[1]
		b.size = Vector2(spec[3], spec[3])
		b.add_theme_font_size_override("font_size", 38)
		b.add_theme_stylebox_override("normal", _circle_style(Color(0.08, 0.12, 0.22, 0.45)))
		b.add_theme_stylebox_override("pressed", _circle_style(Color(0.2, 0.6, 0.9, 0.65)))
		b.add_theme_stylebox_override("hover", _circle_style(Color(0.08, 0.12, 0.22, 0.45)))
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		var action: String = spec[2]
		b.gui_input.connect(func(e: InputEvent) -> void:
			_touch_button_input(action, e)
			b.accept_event())
		touch_layer.add_child(b)
	touch_layer.visible = DisplayServer.is_touchscreen_available()

func _joy_input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		if e.pressed:
			_joy_id = e.index
			_joy_update(e.position)
		elif e.index == _joy_id:
			_joy_id = -1
			touch_dir = Vector2.ZERO
			_joy_knob.position = Vector2(85, 85)
	elif e is InputEventScreenDrag and e.index == _joy_id:
		_joy_update(e.position)

func _joy_update(global_pos: Vector2) -> void:
	var center := _joy_base.global_position + Vector2(150, 150)
	var v := (global_pos - center) / 110.0
	if v.length() > 1.0:
		v = v.normalized()
	touch_dir = v if v.length() > 0.15 else Vector2.ZERO
	_joy_knob.position = Vector2(85, 85) + v * 80.0

var _touch_ids := {} # action -> 触摸 index，防重复触发、多指独立
func _touch_button_input(action: String, e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		if e.pressed:
			if _touch_ids.has(action):
				return # 同一按钮已被一指按住，点一次只触发一次
			_touch_ids[action] = e.index
			_touch_press(action, true)
		elif _touch_ids.get(action, -99) == e.index:
			_touch_ids.erase(action)
			_touch_press(action, false)
	elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed and not _touch_ids.has(action):
			_touch_ids[action] = -1
			_touch_press(action, true)
		elif not e.pressed and _touch_ids.get(action, -99) == -1:
			_touch_ids.erase(action)
			_touch_press(action, false)

func _touch_press(action: String, pressed: bool) -> void:
	_touch_state[action] = pressed
	if pressed and action == "shoot":
		_shoot()
	if pressed and action == "interact":
		_interact()
	if pressed and action == "dash":
		_try_dash()
	if action == "crouch":
		crouching = pressed
	if action == "aim":
		aiming = pressed
	if pressed and action == "takedown":
		var target := _takedown_target()
		if target != null:
			target.knockout()
	if pressed and action == "reload":
		_start_reload()

func _toast(text: String) -> void:
	toast_label.text = text
	toast_t = 3.2

func _update_objective() -> void:
	match stage:
		0: objective_label.text = "委托《带她回家》：去巷口找沈亦舟谈谈" + ("" if DisplayServer.is_touchscreen_available() else "（E 对话）")
		1: objective_label.text = "委托《带她回家》：潜入巷尾据点，救出沈蔓（潜行或强攻）"
		2: objective_label.text = "委托《带她回家》：护送沈蔓回到巷口沈亦舟处"
		3: objective_label.text = "委托《带她回家》：已结算（可找沈亦舟装义体）"

var _dialogue_gen := 0
var _dialogue_chosen := false
func _open_dialogue(speaker: String, text: String, options: Array) -> void:
	_dialogue_gen += 1
	_dialogue_chosen = false
	dialogue_open = true
	current_options = options
	dialogue_name.text = speaker
	dialogue_text.text = text
	for child in dialogue_options.get_children():
		child.queue_free()
	for i in options.size():
		var b := Button.new()
		b.text = "%d. %s" % [i + 1, options[i]["text"]]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", 30)
		b.custom_minimum_size = Vector2(0, 84) # 手机选项加大好点
		var idx := i
		var gen := _dialogue_gen
		b.gui_input.connect(func(e: InputEvent) -> void:
			var hit: bool = (e is InputEventScreenTouch and e.pressed) \
				or (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT)
			if hit and gen == _dialogue_gen and not _dialogue_chosen:
				_dialogue_chosen = true # 点一次只触发一次
				_choose_option(idx)
			b.accept_event())
		dialogue_options.add_child(b)
	dialogue_panel.visible = true
	alley.input_locked = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _close_dialogue() -> void:
	dialogue_open = false
	dialogue_panel.visible = false
	alley.input_locked = false
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _choose_option(idx: int) -> void:
	if idx < 0 or idx >= current_options.size():
		return
	var action: String = current_options[idx]["action"]
	match action:
		"accept":
			stage = 1
			_update_objective()
			_open_dialogue("沈亦舟",
				"……谢谢。巷尾红线后就是灰鹭帮的据点，四名守卫、头目老枭，还有一架巡逻无人机。\n" + ("蹲行贴掩体能摸过去，背后点击倒放倒他们；想硬打就掏枪。" if DisplayServer.is_touchscreen_available() else "蹲行（Ctrl）贴掩体能摸过去，背后按 F 放倒他们；想硬打就掏枪。") + "把她带回来，我在巷口等。",
				[{"text": "出发", "action": "close"}])
		"ask_pay":
			_open_dialogue("沈亦舟",
				"一千信用点打底。没惊动人、没见血，我再加四百；你要是毫发无损回来，再加两百。\n声望也记在你名下——这条街认这个。",
				[{"text": "接了", "action": "accept"}, {"text": "再想想", "action": "close"}])
		"ask_target":
			_open_dialogue("沈亦舟",
				"我妹妹沈蔓，修义体的手艺人。灰鹭帮绑她去给老枭的胳膊做黑活，她不肯，就被扣在巷尾。\n她没装战斗义体，你护着她点。无人机眼睛毒，听见枪声整窝都会醒。",
				[{"text": "接了", "action": "accept"}, {"text": "再想想", "action": "close"}])
		"refuse":
			_open_dialogue("沈亦舟", "……我就在这儿等。雨停之前，你改主意了随时回来。",
				[{"text": "离开", "action": "close"}])
		"settle":
			_do_settle()
		"buy_armor":
			if armor_owned:
				_open_dialogue("沈亦舟", "皮下护甲已经装好了，子弹打上去能卸三成力。",
					[{"text": "知道了", "action": "close"}])
			elif money >= 700:
				money -= 700
				armor_owned = true
				_toast("已解锁第二义体：皮下护甲（受击伤害 -30%）")
				_open_dialogue("沈亦舟",
					"沈蔓亲手调的皮下护甲，七百信用点。她说算谢礼价。装好了，挨打轻三成。",
					[{"text": "多谢", "action": "close"}])
			else:
				_open_dialogue("沈亦舟",
					"皮下护甲要七百信用点，你现在只有 %d。攒够了再来。" % money,
					[{"text": "知道了", "action": "close"}])
		"close":
			_close_dialogue()

func _do_settle() -> void:
	stage = 3
	var style := "mixed"
	if not stats["detected"] and stats["kills"] == 0:
		style = "stealth"
	elif stats["kills"] >= 3:
		style = "assault"
	var reward := 1000
	var rep_gain := 2
	var lines := ""
	if style == "stealth":
		reward += 400
		rep_gain = 3
		lines = "沈蔓说，她听见的只有雨声——你像影子一样把她带出来了。灰鹭帮到现在还不知道人没了。\n这份手艺，这条街会记住。"
	elif style == "assault":
		rep_gain = 1
		lines = "巷尾的枪声整条街都听见了。老枭的人躺了一地，沈蔓吓得不轻，但她活着回来了。\n以后灰鹭帮见你，怕是会绕道。"
	else:
		reward += 200
		lines = "有惊无险。沈蔓说你一会儿像影子一会儿像炮仗——但人带回来了，这就够了。"
	if stats["damage_taken"] <= 0.0:
		reward += 200
		lines += "\n而且你毫发无损。加两百，说到做到。"
	money += reward
	reputation += rep_gain
	_update_objective()
	_open_dialogue("沈亦舟 · 结算",
		lines + "\n\n报酬 +%d 信用点（现有 %d）· 声望 +%d（现有 %d）\n击杀 %d · 击倒 %d · %s" % [
			reward, money, rep_gain, reputation, stats["kills"], stats["knockdowns"],
			"未被发现" if not stats["detected"] else "曾被发现"],
		[{"text": "装第二义体：皮下护甲（700 信用点）", "action": "buy_armor"},
			{"text": "收工", "action": "close"}])

# ---------- 互动 ----------
func _nearest_interact() -> String:
	var p: Vector3 = alley.player.global_position
	if stage == 0 and p.distance_to(client.global_position) < 2.6:
		return "client"
	if stage == 3 and p.distance_to(client.global_position) < 2.6:
		return "client_done"
	if stage == 2 and p.distance_to(client.global_position) < 3.2:
		return "settle"
	if stage == 1 and not hostage_freed and p.distance_to(hostage.global_position) < 2.2:
		return "hostage"
	return ""

func _interact() -> void:
	if dialogue_open or dead:
		return
	match _nearest_interact():
		"client":
			_open_dialogue("沈亦舟",
				"你就是接活的？我妹妹沈蔓被灰鹭帮扣在巷尾据点，他们要她给头目老枭做黑活义体。\n把她活着带回巷口，价钱好说。",
				[{"text": "接了", "action": "accept"},
					{"text": "报酬怎么算？", "action": "ask_pay"},
					{"text": "说说据点和你妹妹的情况", "action": "ask_target"},
					{"text": "这活我不接", "action": "refuse"}])
		"client_done":
			_open_dialogue("沈亦舟", "沈蔓在屋里睡下了。有什么需要？",
				[{"text": "装第二义体：皮下护甲（700 信用点）", "action": "buy_armor"},
					{"text": "没事，路过", "action": "close"}])
		"settle":
			_open_dialogue("沈蔓", "哥——！……谢谢你，真的。刚才那一路，我腿都是软的。",
				[{"text": "人带到了，结账吧", "action": "settle"}])
		"hostage":
			hostage_freed = true
			stage = 2
			_update_objective()
			_toast("沈蔓：绳子解开了！跟紧你，带我回巷口！")
			for e in enemies:
				if not e.is_down() and e.global_position.distance_to(hostage.global_position) < 9.0:
					e.hear_noise(hostage.global_position, 9.0)

func _takedown_target() -> CharacterBody3D:
	var p: Vector3 = alley.player.global_position
	var best: CharacterBody3D = null
	var best_dist := 2.0
	for e in enemies:
		if e.is_down() or e.state == "combat":
			continue
		var d := p.distance_to(e.global_position)
		if d < best_dist:
			var facing: Vector3 = e.global_transform.basis.z
			var to_player: Vector3 = (p - e.global_position).normalized()
			if facing.dot(to_player) < 0.25: # 在其侧后方
				best = e
				best_dist = d
	return best

# ---------- 战斗 ----------
func _shoot() -> void:
	if dialogue_open or dead or stage < 1 or reloading > 0.0:
		return
	if ammo <= 0:
		_toast("没子弹了，按 R 换弹")
		_start_reload()
		return
	ammo -= 1
	stats["shots"] += 1
	var cam: Camera3D = alley.camera
	var from := cam.global_position
	var dir := -cam.global_transform.basis.z
	var query := PhysicsRayQueryParameters3D.create(from, from + dir * 60.0, 1 | 4,
		[alley.player.get_rid()])
	query.collide_with_areas = true
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var end := from + dir * 60.0
	# 相机射线未命中敌人时，用眼位平行射线判定（收敛射线会擦胶囊边缘导致命中不稳定）
	if hit.is_empty() or not (hit["collider"] is CharacterBody3D):
		var eye: Vector3 = alley.player.global_position + Vector3(0, 1.4, 0)
		var q2 := PhysicsRayQueryParameters3D.create(eye, eye + dir * 60.0, 4, [alley.player.get_rid()])
		q2.collide_with_areas = true
		var hit2 := get_world_3d().direct_space_state.intersect_ray(q2)
		if not hit2.is_empty():
			hit = hit2
	if not hit.is_empty():
		end = hit["position"]
		var collider: Object = hit["collider"]
		if collider is CharacterBody3D and collider in enemies:
			collider.take_damage(34.0)
			_toast("命中%s" % collider.display_name)
		elif drone != null and collider == drone.get_meta("area") and drone_state != "down":
			drone_hp -= 34.0
			if drone_hp <= 0.0:
				drone_state = "down"
				(drone.get_meta("area") as Area3D).collision_layer = 0
				stats["kills"] += 1
				_toast("无人机坠毁")
			else:
				drone_state = "combat"
				on_detected(null)
				_toast("命中无人机")
	_spawn_tracer(from + dir * 1.2 + Vector3(0, -0.12, 0), end, Color(1, 0.85, 0.45))
	alley.pitch = clampf(alley.pitch + 0.008, -0.62, 0.5) # 后坐
	# 枪声惊动附近敌人
	for e in enemies:
		e.hear_noise(alley.player.global_position, 19.0)
	if drone_state == "patrol" and drone.position.distance_to(alley.player.global_position) < 19.0:
		drone_state = "alert"

func _start_reload() -> void:
	if reloading <= 0.0 and ammo < mag_size:
		reloading = 1.2
		_toast("换弹中…")

func _try_dash() -> void:
	if dialogue_open or dead or dash_cd > 0.0:
		return
	var input_dir := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if touch_dir != Vector2.ZERO:
		input_dir = touch_dir
	var basis_yaw := Basis(Vector3.UP, alley.yaw)
	var dir := basis_yaw * Vector3(input_dir.x, 0, input_dir.y)
	if dir.length() < 0.1:
		dir = basis_yaw * Vector3(0, 0, -1)
	dash_dir = dir.normalized()
	dash_time = 0.22
	dash_cd = 3.0

func enemy_shoot(enemy: CharacterBody3D, player: Node3D) -> void:
	var from := enemy.global_position + Vector3(0, 1.35, 0)
	var target := player.global_position + Vector3(0, 1.05, 0)
	_spawn_tracer(from, target + Vector3(randf_range(-0.5, 0.5), randf_range(-0.3, 0.3), 0),
		Color(1, 0.45, 0.35))
	if randf() < enemy.hit_chance:
		damage_player(enemy.damage)

func damage_player(amount: float) -> void:
	if dead:
		return
	var final := amount * (0.7 if armor_owned else 1.0)
	player_hp -= final
	stats["damage_taken"] += final
	hurt_flash = 0.35
	last_hurt_t = time
	if player_hp <= 0.0:
		player_hp = 0.0
		dead = true
		alley.input_locked = true
		death_panel.visible = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func on_detected(_enemy: Variant) -> void:
	if not stats["detected"]:
		stats["detected"] = true
		_toast("被发现了！")

func on_enemy_down(enemy: CharacterBody3D, ko: bool) -> void:
	if ko:
		stats["knockdowns"] += 1
		_toast("潜行击倒%s" % enemy.display_name)
	else:
		stats["kills"] += 1
		_toast("击杀%s" % enemy.display_name)

func _spawn_tracer(from: Vector3, to: Vector3, color: Color) -> void:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	var length := from.distance_to(to)
	mesh.size = Vector3(0.02, 0.02, length)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mesh.material = mat
	mi.mesh = mesh
	add_child(mi)
	mi.global_position = (from + to) / 2
	mi.look_at(to, Vector3.UP)
	tracers.append({"node": mi, "t": 0.09})

func _reset_mission() -> void:
	dead = false
	death_panel.visible = false
	alley.input_locked = false
	player_hp = 100.0
	ammo = mag_size
	alley.player.position = Vector3(0.4, 0.1, -1.5)
	alley.yaw = 0.0
	stats = {"detected": false, "kills": 0, "knockdowns": 0, "shots": 0, "damage_taken": 0.0}
	hostage_freed = false
	hostage.position = Vector3(-2.6, 0.13, -48.6)
	if stage >= 2:
		stage = 1
	_update_objective()
	for e in enemies:
		e.reset_enemy()
	drone_hp = 40.0
	drone_state = "patrol"
	drone_detect = 0.0
	drone_fall = 0.0
	drone.position = Vector3(0, 3.4, -42)
	drone.rotation = Vector3.ZERO
	(drone.get_meta("area") as Area3D).collision_layer = 4
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

# ---------- 输入 ----------
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		touch_layer.visible = true
		if event.pressed:
			var vp := get_viewport().get_visible_rect().size
			var on_button := false
			for c in touch_layer.get_children():
				if c is Button and (c as Button).get_global_rect().has_point(event.position):
					on_button = true
			_drag_blocked[event.index] = on_button or event.position.x < vp.x * 0.35
		else:
			_drag_blocked.erase(event.index)
	if event is InputEventScreenDrag and not dialogue_open and not dead \
			and not _drag_blocked.get(event.index, false):
		alley.yaw -= event.relative.x * 0.0042
		alley.pitch = clampf(alley.pitch - event.relative.y * 0.0036, -0.62, 0.5)
	if dialogue_open:
		if event is InputEventKey and event.pressed and not event.echo:
			var n: int = event.keycode - KEY_1
			if n >= 0 and n < current_options.size():
				_choose_option(n)
		return
	if dead:
		if event is InputEventKey and event.pressed and event.keycode == KEY_R:
			_reset_mission()
		return
	if event.is_action_pressed("interact"):
		_interact()
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_F:
				var target := _takedown_target()
				if target != null:
					target.knockout()
			KEY_R:
				_start_reload()
			KEY_Q:
				_try_dash()
			KEY_X:
				_x_toggled = not _x_toggled
				crouching = _x_toggled
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT and event.pressed \
				and (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or DisplayServer.get_name() == "headless"):
			_shoot()
		if event.button_index == MOUSE_BUTTON_RIGHT:
			aiming = event.pressed

func _physics_process(delta: float) -> void:
	time += delta
	# 蹲行：Ctrl 按住或 X 切换
	if Input.is_key_pressed(KEY_CTRL):
		crouching = true
	elif not _touch_state.get("crouch", false) and crouching and not _x_toggled:
		crouching = false
	alley.move_speed_mult = 0.45 if crouching else (0.55 if aiming else 1.0)
	alley.crouching = crouching
	alley.touch_dir = touch_dir
	# 冲刺义体
	dash_cd = maxf(0.0, dash_cd - delta)
	if dash_time > 0.0:
		dash_time -= delta
		alley.dash_velocity = dash_dir * 11.0
	else:
		alley.dash_velocity = Vector3.ZERO
	# 换弹 / 回血 / 受击闪烁
	if reloading > 0.0:
		reloading -= delta
		if reloading <= 0.0:
			ammo = mag_size
	if not dead and time - last_hurt_t > 5.0 and player_hp > 0.0:
		player_hp = minf(100.0, player_hp + delta * 6.0)
	hurt_flash = maxf(0.0, hurt_flash - delta)
	# 瞄准缩放
	var target_fov := 42.0 if aiming else 55.0
	alley.camera.fov = lerpf(alley.camera.fov, target_fov, delta * 10.0)
	# 弹道曳光消退
	for i in range(tracers.size() - 1, -1, -1):
		tracers[i]["t"] -= delta
		if tracers[i]["t"] <= 0.0:
			(tracers[i]["node"] as Node).queue_free()
			tracers.remove_at(i)
	_update_drone(delta)
	_update_hostage(delta)
	_update_hud(delta)

var _x_toggled := false

func _update_drone(delta: float) -> void:
	if drone == null:
		return
	if drone_state == "down":
		drone_fall = minf(drone_fall + delta * 1.6, 1.0)
		drone.position.y = lerpf(drone.position.y, 0.35, delta * 3.0)
		drone.rotation.z = drone_fall * 0.7
		return
	var player: Node3D = alley.player
	var dist := drone.position.distance_to(player.global_position)
	if stage >= 1 and not dead:
		# 侦测：距离+蹲行
		var sight := 12.0 if not crouching else 6.0
		if dist < sight and drone_state != "combat" and _drone_los(player):
			drone_detect += delta * lerpf(0.55, 0.15, dist / sight) * (0.15 if crouching else 1.0)
			if drone_detect >= 1.0:
				drone_state = "combat"
				on_detected(null)
				for e in enemies:
					e.hear_noise(player.global_position, 30.0)
		else:
			drone_detect = maxf(0.0, drone_detect - delta * 0.6)
	drone_cd -= delta
	match drone_state:
		"patrol", "alert":
			var t := time * 0.22
			var target := Vector3(sin(t) * 2.6, 3.4 + sin(time * 1.7) * 0.25, -42.0 + cos(t * 0.8) * 4.5)
			drone.position = drone.position.lerp(target, delta * 1.2)
			drone.rotation.y = sin(t) * 0.8
		"combat":
			var target := player.global_position + Vector3(0, 3.2, 0)
			if dist > 6.0:
				drone.position = drone.position.lerp(target, delta * 0.9)
			drone.look_at(player.global_position + Vector3(0, 1, 0), Vector3.UP)
			if drone_cd <= 0.0 and dist < 15.0:
				drone_cd = 1.5
				_spawn_tracer(drone.position, player.global_position + Vector3(0, 1, 0),
					Color(1, 0.4, 0.35))
				if randf() < 0.35:
					damage_player(6.0)

func _drone_los(player: Node3D) -> bool:
	var query := PhysicsRayQueryParameters3D.create(drone.position,
		player.global_position + Vector3(0, 0.9, 0), 1 | 2, [alley.player.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit.is_empty() or hit["collider"] == player

func _update_hostage(delta: float) -> void:
	if not hostage_freed or stage != 2:
		return
	var player: Node3D = alley.player
	var to := player.global_position - hostage.global_position
	to.y = 0
	var dist := to.length()
	if dist > 14.0:
		hostage.global_position = player.global_position + Vector3(1.2, 0, 1.2) # 防卡死跟上
		return
	var speed := 0.0
	if dist > 1.6:
		# 速度随距离自适应且高于玩家奔跑 4.6，避免越落越远/跟随判定偶发失败
		speed = clampf(dist * 1.4, 2.8, 5.4)
		hostage.global_position += to.normalized() * speed * delta
		hostage.rotation.y = lerp_angle(hostage.rotation.y, atan2(to.x, to.z), delta * 8.0)
	var want := "Idle"
	if speed > 3.2:
		want = "Run"
	elif speed > 0.2:
		want = "Walk"
	for anim_name in hostage_anim.get_animation_list():
		if want in anim_name and hostage_anim.current_animation != anim_name:
			hostage_anim.play(anim_name, 0.2)

func _update_hud(delta: float) -> void:
	toast_t -= delta
	if toast_t <= 0.0:
		toast_label.text = ""
	var dash_text := "冲刺 Q 就绪" if dash_cd <= 0.0 else "冲刺冷却 %.1fs" % dash_cd
	status_label.text = "生命 %d · 弹药 %d/%d%s · %s%s\n信用点 %d · 声望 %d%s" % [
		int(player_hp), ammo, mag_size, "（换弹中）" if reloading > 0.0 else "",
		dash_text, " · 蹲行中" if crouching else "", money, reputation,
		" · 皮下护甲" if armor_owned else ""]
	status_label.add_theme_color_override("font_color",
		Color(1, 0.45, 0.4) if hurt_flash > 0.0 or player_hp < 35.0 else Color(0.9, 0.94, 1.0))
	# 互动/击倒提示
	var prompt := ""
	if not dialogue_open and not dead:
		match _nearest_interact():
			"client": prompt = "与沈亦舟对话" if DisplayServer.is_touchscreen_available() else "E 与沈亦舟对话"
			"client_done": prompt = "与沈亦舟对话" if DisplayServer.is_touchscreen_available() else "E 与沈亦舟对话"
			"settle": prompt = "结算委托" if DisplayServer.is_touchscreen_available() else "E 结算委托"
			"hostage": prompt = "解开沈蔓的绳子" if DisplayServer.is_touchscreen_available() else "E 解开沈蔓的绳子"
		if prompt == "" and _takedown_target() != null:
			prompt = "F 潜行击倒"
	prompt_label.text = prompt
	# 被发现指示：最高侦测值
	var meter := drone_detect
	var any_combat := drone_state == "combat"
	for e in enemies:
		meter = maxf(meter, e.detect_meter)
		any_combat = any_combat or e.state == "combat"
	if any_combat:
		detect_label.text = "!"
		detect_label.add_theme_color_override("font_color", Color(1, 0.3, 0.25))
	elif meter > 0.08:
		detect_label.text = "?"
		detect_label.add_theme_color_override("font_color", Color(1, 0.85, 0.3))
	else:
		detect_label.text = ""
	crosshair.visible = stage >= 1 and not dialogue_open

# ---------- 存档 ----------
func to_dict() -> Dictionary:
	return {"stage": stage, "money": money, "reputation": reputation, "energy": energy,
		"armor_owned": armor_owned, "hostage_freed": hostage_freed,
		"hostage_pos": [hostage.global_position.x, hostage.global_position.y, hostage.global_position.z],
		"player_hp": player_hp, "ammo": ammo, "stats": stats.duplicate(),
		"enemies": enemies.map(func(e: Variant) -> Dictionary: return e.to_dict()),
		"drone": {"state": drone_state, "hp": drone_hp,
			"pos": [drone.position.x, drone.position.y, drone.position.z],
			"detect": drone_detect, "fall": drone_fall,
			"rot": [drone.rotation.x, drone.rotation.y, drone.rotation.z]}}

func _vec3(v: Variant, fallback: Vector3) -> Vector3:
	if v is Vector3:
		return v
	if v is Array and v.size() == 3:
		return Vector3(float(v[0]), float(v[1]), float(v[2]))
	return fallback

func from_dict(d: Dictionary) -> void:
	stage = int(d.get("stage", 0))
	money = int(d.get("money", 150))
	reputation = int(d.get("reputation", 0))
	energy = float(d.get("energy", 100.0))
	armor_owned = bool(d.get("armor_owned", false))
	hostage_freed = bool(d.get("hostage_freed", false))
	player_hp = float(d.get("player_hp", 100.0))
	ammo = int(d.get("ammo", 12))
	if d.get("stats") is Dictionary:
		stats = (d["stats"] as Dictionary).duplicate()
	# 敌人完整恢复（兼容旧存档 enemies_down）
	var saved: Array = d.get("enemies", [])
	if saved.is_empty() and d.has("enemies_down"):
		saved = (d["enemies_down"] as Array).map(
			func(st: Variant) -> Dictionary: return {"state": str(st)})
	for i in enemies.size():
		if i < saved.size() and saved[i] is Dictionary:
			enemies[i].apply_state(saved[i])
		else:
			enemies[i].reset_enemy()
	# 无人机完整恢复（兼容旧存档字段）
	var dr: Dictionary = d.get("drone", {"state": d.get("drone_state", "patrol"),
		"hp": d.get("drone_hp", 40.0)})
	drone_state = str(dr.get("state", "patrol"))
	if drone_state == "combat" or drone_state == "alert":
		drone_state = "patrol" # 读档不保留仇恨
	drone_hp = float(dr.get("hp", 40.0))
	drone_detect = 0.0
	drone_fall = float(dr.get("fall", 1.0 if drone_state == "down" else 0.0))
	drone.position = _vec3(dr.get("pos"), Vector3(0, 3.4, -42))
	drone.rotation = _vec3(dr.get("rot"), Vector3.ZERO)
	if drone_state != "down":
		drone_hp = maxf(drone_hp, 1.0)
		drone_fall = 0.0
		drone.rotation = Vector3.ZERO
	(drone.get_meta("area") as Area3D).collision_layer = 0 if drone_state == "down" else 4
	if d.has("hostage_pos"):
		hostage.global_position = _vec3(d["hostage_pos"], hostage.global_position)
	elif hostage_freed:
		hostage.global_position = alley.player.global_position + Vector3(1.5, 0, 1.5)
	dead = false
	death_panel.visible = false
	_update_objective()
