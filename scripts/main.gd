extends Node3D
## 《霓虹佣兵》阶段1：一个封闭房间 + 摇杆移动 + 3按钮 + 对话 + FPS。
## Compatibility 渲染器、实时灯3盏、低模程序化角色（原创，无外部模型）。
const TouchUI := preload("res://scripts/touch_ui.gd")

var player: CharacterBody3D
var npc: Node3D
var camera: Camera3D
var ui: CanvasLayer
var hint: Label
var _limbs := {}
var _walk_phase := 0.0
var _attack_t := 0.0
var _dash_t := 0.0
var _dash_cd := 0.0
var _dash_dir := Vector3.FORWARD
var _facing := Vector3(0, 0, -1)
var attack_count := 0
var dash_count := 0
const SPEED := 4.2
const ROOM := Vector2(17, 13)  # x,z

func _ready() -> void:
	_build_room()
	player = _make_humanoid(Color(0.1, 0.55, 0.65), Color(1, 0.3, 0.5), true)
	player.position = Vector3(0, 0, 3.5)
	add_child(player)
	npc = _make_humanoid(Color(0.55, 0.2, 0.6), Color(0.3, 1, 0.9), false)
	npc.position = Vector3(3.5, 0, -3.5)
	npc.rotation.y = 2.6
	add_child(npc)
	camera = Camera3D.new()
	camera.fov = 50
	add_child(camera)
	ui = TouchUI.new()
	add_child(ui)
	ui.attack_pressed.connect(_on_attack)
	ui.dash_pressed.connect(_on_dash)
	ui.interact_pressed.connect(_on_interact)
	ui.dialog_option.connect(_on_dialog_option)
	hint = Label.new()
	hint.position = Vector2(430, 12)
	hint.add_theme_font_size_override("font_size", 26)
	hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.85))
	hint.text = "左摇杆移动 · 走近紫衣人按「交互」"
	ui.add_child(hint)

func _physics_process(delta: float) -> void:
	_dash_cd = maxf(0.0, _dash_cd - delta)
	var jv: Vector2 = Vector2.ZERO if ui.dialog_open else ui.joy_vector
	var dir := Vector3(jv.x, 0, jv.y)
	var speed := SPEED * (1.45 if jv.length() > 0.92 else 1.0)
	if _dash_t > 0.0:
		_dash_t -= delta
		player.velocity = _dash_dir * 13.0
	else:
		player.velocity = dir * speed
	player.velocity.y = 0.0  # 固定斜俯视角：锁 y，无重力下落
	player.move_and_slide()
	player.position.y = 0.0
	player.position.x = clampf(player.position.x, -ROOM.x / 2 + 0.6, ROOM.x / 2 - 0.6)
	player.position.z = clampf(player.position.z, -ROOM.y / 2 + 0.6, ROOM.y / 2 - 0.6)
	if dir.length() > 0.05:
		_facing = dir.normalized()
		player.rotation.y = lerp_angle(player.rotation.y, atan2(_facing.x, _facing.z), 0.25)
		_walk_phase += delta * (11.0 if jv.length() > 0.92 else 8.0)
	_animate(delta, dir.length() > 0.05)
	# 固定斜俯视角跟随
	var target := player.position + Vector3(0, 13.5, 9.5)
	camera.position = camera.position.lerp(target, 0.12) if camera.position != Vector3.ZERO else target
	camera.look_at(player.position + Vector3(0, 0.8, -0.8), Vector3.UP)
	# NPC 待机呼吸
	npc.position.y = 0.03 * sin(Time.get_ticks_msec() / 480.0)

func _animate(delta: float, moving: bool) -> void:
	var s := sin(_walk_phase) * (0.75 if moving else 0.0)
	_limbs.arm_l.rotation.x = lerpf(_limbs.arm_l.rotation.x, s, 0.4)
	_limbs.leg_r.rotation.x = lerpf(_limbs.leg_r.rotation.x, s, 0.4)
	_limbs.leg_l.rotation.x = lerpf(_limbs.leg_l.rotation.x, -s, 0.4)
	if _attack_t > 0.0:
		_attack_t -= delta
		var k := 1.0 - _attack_t / 0.28
		_limbs.arm_r.rotation.x = -2.4 * sin(k * PI)
	else:
		_limbs.arm_r.rotation.x = lerpf(_limbs.arm_r.rotation.x, -s, 0.4)

func _on_attack() -> void:
	if ui.dialog_open: return
	attack_count += 1
	_attack_t = 0.28
	hint.text = "挥砍！（阶段2接敌人与自动瞄准）"

func _on_dash() -> void:
	if ui.dialog_open or _dash_cd > 0.0: return
	dash_count += 1
	_dash_t = 0.22
	_dash_cd = 1.2
	_dash_dir = _facing

func _on_interact() -> void:
	if ui.dialog_open: return
	if player.position.distance_to(npc.position) < 2.6:
		ui.show_dialog("薇拉（中间人）：「新来的？有单活——去对面仓库把货带回来，"
			+ "潜进去还是开枪随你。报酬够你换条新义体胳膊。接不接？」",
			["接单", "先看看再说"])
	else:
		hint.text = "附近没什么可交互的，走近紫衣人试试"

var _dialog_stage := 0
func _on_dialog_option(idx: int) -> void:
	if _dialog_stage == 1:  # 「知道了」关闭
		_dialog_stage = 0
		ui.hide_dialog()
		return
	if idx == 0:
		_dialog_stage = 1
		ui.show_dialog("薇拉：「痛快。货在仓库深处，活着带回来。阶段2开放潜入与战斗。」", ["知道了"])
		hint.text = "已接单（阶段1演示到此）"
	else:
		ui.hide_dialog()
		hint.text = "薇拉耸耸肩。想好了再来找她。"

# ---------- 场景搭建 ----------
func _mat(c: Color, emission := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.85
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = emission
	return m

func _box(parent: Node, pos: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = mat
	mi.mesh = bm
	mi.position = pos
	parent.add_child(mi)
	return mi

func _build_room() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.02, 0.02, 0.06)
	e.ambient_light_color = Color(0.35, 0.45, 0.7)
	e.ambient_light_energy = 0.55
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.glow_enabled = true
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()  # 实时灯1
	sun.rotation_degrees = Vector3(-55, -30, 0)
	sun.light_energy = 0.7
	sun.shadow_enabled = true
	add_child(sun)
	var pink := OmniLight3D.new()  # 实时灯2
	pink.position = Vector3(-6, 3.2, -5)
	pink.light_color = Color(1, 0.3, 0.6)
	pink.omni_range = 11
	add_child(pink)
	var cyan := OmniLight3D.new()  # 实时灯3
	cyan.position = Vector3(6, 3.2, 4)
	cyan.light_color = Color(0.2, 0.8, 1)
	cyan.omni_range = 11
	add_child(cyan)
	var floor_m := _mat(Color(0.09, 0.1, 0.16))
	_box(self, Vector3(0, -0.25, 0), Vector3(ROOM.x, 0.5, ROOM.y), floor_m)
	var floor_body := StaticBody3D.new()  # 地板碰撞，顶面 y=0
	var floor_col := CollisionShape3D.new()
	var floor_shape := BoxShape3D.new()
	floor_shape.size = Vector3(ROOM.x, 0.5, ROOM.y)
	floor_col.shape = floor_shape
	floor_col.position = Vector3(0, -0.25, 0)
	floor_body.add_child(floor_col)
	add_child(floor_body)
	# 地面霓虹条（自发光，烘焙感）
	for i in range(-3, 4):
		_box(self, Vector3(i * 2.4, 0.02, 0), Vector3(0.08, 0.04, ROOM.y - 1),
			_mat(Color(0.1, 0.7, 0.9), 1.6))
	var wall_m := _mat(Color(0.16, 0.15, 0.24))
	var h := 3.6
	_box(self, Vector3(0, h / 2, -ROOM.y / 2), Vector3(ROOM.x, h, 0.4), wall_m)
	_box(self, Vector3(0, h / 2, ROOM.y / 2), Vector3(ROOM.x, h, 0.4), wall_m)
	_box(self, Vector3(-ROOM.x / 2, h / 2, 0), Vector3(0.4, h, ROOM.y), wall_m)
	_box(self, Vector3(ROOM.x / 2, h / 2, 0), Vector3(0.4, h, ROOM.y), wall_m)
	# 霓虹招牌（自发光文字）
	var sign := Label3D.new()
	sign.text = "霓 虹 酒 吧"
	sign.font_size = 160
	sign.modulate = Color(1, 0.35, 0.65)
	sign.outline_size = 12
	sign.position = Vector3(-3.5, 2.6, -ROOM.y / 2 + 0.35)
	add_child(sign)
	var sign2 := Label3D.new()
	sign2.text = "义体维修"
	sign2.font_size = 110
	sign2.modulate = Color(0.3, 0.95, 1)
	sign2.outline_size = 10
	sign2.position = Vector3(ROOM.x / 2 - 0.35, 2.5, -1)
	sign2.rotation.y = -PI / 2
	add_child(sign2)
	# 门（发光门框）
	_box(self, Vector3(5.5, 1.3, -ROOM.y / 2 + 0.25), Vector3(1.6, 2.6, 0.15), _mat(Color(0.05, 0.08, 0.12)))
	_box(self, Vector3(5.5, 2.68, -ROOM.y / 2 + 0.3), Vector3(1.8, 0.12, 0.1), _mat(Color(0.2, 1, 0.6), 2.0))
	# 低模道具：箱子、吧台、柱子
	var crate := _mat(Color(0.35, 0.25, 0.15))
	var crate2 := _mat(Color(0.2, 0.3, 0.35))
	for p in [Vector3(-6.5, 0.5, -4.5), Vector3(-6.5, 1.5, -4.5), Vector3(-5.4, 0.5, -4.6),
			Vector3(7, 0.5, 4.5), Vector3(6, 0.5, 5), Vector3(-7, 0.5, 4.8)]:
		_box(self, p, Vector3.ONE, crate if int(p.x) % 2 == 0 else crate2)
	_box(self, Vector3(-4.5, 0.55, 5.2), Vector3(5, 1.1, 1.1), _mat(Color(0.25, 0.12, 0.2)))
	_box(self, Vector3(-4.5, 1.16, 5.2), Vector3(5.2, 0.1, 1.3), _mat(Color(1, 0.4, 0.2), 0.9))
	for p in [Vector3(-4, 1.8, -2), Vector3(4, 1.8, 2.5)]:
		_box(self, p, Vector3(0.7, 3.6, 0.7), wall_m)
		_box(self, p + Vector3(0, 0.4, 0.38), Vector3(0.16, 2.4, 0.06), _mat(Color(0.9, 0.2, 0.8), 1.8))

func _make_humanoid(cloth: Color, glow: Color, is_player: bool) -> CharacterBody3D:
	var root := CharacterBody3D.new()
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.34
	cap.height = 1.7
	col.shape = cap
	col.position.y = 0.85
	root.add_child(col)
	var skin := _mat(Color(0.85, 0.65, 0.5))
	var cloth_m := _mat(cloth)
	var dark := _mat(Color(0.1, 0.1, 0.14))
	_box(root, Vector3(0, 1.15, 0), Vector3(0.52, 0.68, 0.3), cloth_m)          # 躯干
	_box(root, Vector3(0, 1.72, 0), Vector3(0.34, 0.36, 0.34), skin)           # 头
	_box(root, Vector3(0, 1.78, 0.18), Vector3(0.36, 0.09, 0.04), _mat(glow, 2.2))  # 义眼光带
	_box(root, Vector3(0, 1.32, 0.17), Vector3(0.4, 0.08, 0.04), _mat(glow, 1.6))   # 胸口灯条
	var limbs := {}
	for side in ["l", "r"]:
		var sx := -0.36 if side == "l" else 0.36
		var arm := Node3D.new()
		arm.position = Vector3(sx, 1.42, 0)
		root.add_child(arm)
		_box(arm, Vector3(0, -0.3, 0), Vector3(0.17, 0.62, 0.19), cloth_m)
		_box(arm, Vector3(0, -0.66, 0), Vector3(0.15, 0.14, 0.16), skin)
		limbs["arm_" + side] = arm
		var leg := Node3D.new()
		leg.position = Vector3(sx * 0.45, 0.82, 0)
		root.add_child(leg)
		_box(leg, Vector3(0, -0.4, 0), Vector3(0.2, 0.8, 0.22), dark)
		_box(leg, Vector3(0, -0.8, 0.05), Vector3(0.2, 0.1, 0.32), _mat(glow, 0.7))
		limbs["leg_" + side] = leg
	if is_player:
		_limbs = limbs
	return root
