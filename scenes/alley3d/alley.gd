extends Node3D
## 《霓虹街区》写实 3D 雨夜窄巷（约 50 米）：第三人称过肩视角，可直接走动。
## Godot 4.3 Forward+：PBR 材质（Poly Haven CC0）、SDFGI/SSAO/SSR/Glow/体积雾/ACES。
## 角色：vinish.dev "Street Runner"（CC BY 4.0，57k 三角面、贴图、65 骨骼、Idle/Walk/Run）。
## 任务/存档逻辑复用现有 QuestManager / SaveManager（F5 存位置+任务，F9 读）。
## 玩法：佣兵委托《带她回家》第一步（潜行+强攻），见 mission.gd。

const CC0 := "res://assets/cc0/"
## 版本号由打包脚本 tools/build_apk.sh 从 git 提交号自动写入 version.txt，禁止手写。
var BUILD_VERSION := "dev"
var is_android := OS.get_name() == "Android"
var _mobile_light_count := 0
var rng := RandomNumberGenerator.new()
var player: CharacterBody3D
var camera_rig: Node3D
var camera: Camera3D
var anim_player: AnimationPlayer
var yaw := 0.0
var pitch := -0.12
var bob_t := 0.0
var flicker_lights: Array = []
var vehicle: Node3D
var quests := QuestManager.new()
var saver := SaveManager.new()
var auto_walk := false ## 录屏/截图用：自动向前走
var auto_tour := false ## 录屏用：走→跑→转向走回的分段脚本
var credits_panel: PanelContainer
var _time := 0.0
var mission: Node3D # 《带她回家》委托系统
var input_locked := false # 对话/死亡时锁定移动
var move_speed_mult := 1.0 # 蹲行/瞄准减速
var crouching := false
var dash_velocity := Vector3.ZERO # 冲刺义体
var touch_dir := Vector2.ZERO
var fps_label: Label
var quality_btn: Button
var quality_high := false # 默认流畅：0.75缩放+动态分辨率；高=原生1080p全开(手机卡)
var dyn_scale := 0.75
var _dyn_t := 0.0

func _ready() -> void:
	rng.seed = 20270101
	if FileAccess.file_exists("res://version.txt"):
		BUILD_VERSION = FileAccess.get_file_as_string("res://version.txt").strip_edges()
	Engine.max_fps = 60
	InputSetup.register()
	_build_environment()
	_build_alley()
	_build_player()
	_build_atmosphere()
	if "--auto-walk" in OS.get_cmdline_user_args():
		auto_walk = true
	if "--auto-tour" in OS.get_cmdline_user_args():
		auto_tour = true
	_build_credits()
	mission = load("res://scenes/alley3d/mission.gd").new()
	add_child(mission)
	mission.setup(self)
	if is_android:
		_optimize_mobile()
	if OS.has_feature("editor") or DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

# ---------- 材质 ----------
func _pbr(slug: String, uv := Vector3.ONE, tint := Color.WHITE,
		rough_mult := 1.0, metallic := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	var base := CC0 + "textures/" + slug + "/" + slug
	m.albedo_texture = load(base + "_diff_1k.jpg")
	m.albedo_color = tint
	m.normal_enabled = true
	m.normal_texture = load(base + "_nor_gl_1k.jpg")
	m.roughness_texture = load(base + "_rough_1k.jpg")
	m.roughness = rough_mult
	# Compatibility 无反射探针：高金属度材质会变纯黑，安卓压低金属度靠漫反射显色
	m.metallic = metallic * 0.2 if is_android else metallic
	m.ao_enabled = true
	m.ao_texture = load(base + "_arm_1k.jpg")
	m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.uv1_scale = uv
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m

func _emissive(color: Color, energy := 3.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	m.roughness = 0.4
	return m

func _box(parent: Node, size: Vector3, pos: Vector3, mat: Material,
		rot_y := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	mi.mesh = mesh
	mi.position = pos
	mi.rotation.y = rot_y
	parent.add_child(mi)
	return mi

func _cyl(parent: Node, radius: float, height: float, pos: Vector3,
		mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 10 if is_android else 20 # 安卓圆柱减面一半
	mesh.material = mat
	mi.mesh = mesh
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

func _model(slug: String, pos: Vector3, rot_y := 0.0, scale := 1.0) -> Node3D:
	var scene: PackedScene = load(CC0 + "models/" + slug + "/" + slug + "_1k.gltf")
	var node: Node3D = scene.instantiate()
	node.position = pos
	node.rotation.y = rot_y
	node.scale = Vector3.ONE * scale
	add_child(node)
	return node

func _collider(size: Vector3, pos: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.position = pos
	body.add_child(shape)
	add_child(body)

func _cable(points: Array, radius: float, mat: Material) -> void:
	## 沿给定路径的电缆：分段圆柱贴合走向（沿墙垂落 / 贴地走线），不用直棍和圆环。
	for i in range(points.size() - 1):
		var a: Vector3 = points[i]
		var b: Vector3 = points[i + 1]
		var mid := (a + b) / 2
		var seg := _cyl(self, radius, a.distance_to(b) + radius, mid, mat)
		seg.look_at_from_position(mid, b, Vector3.UP)
		seg.rotate_object_local(Vector3.RIGHT, PI / 2)

func _darken_metal(node: Node, mat: Material) -> void:
	## 把道具模型整体覆盖为暗色做旧金属（变电箱用，只有指示灯发光）。
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			mi.set_surface_override_material(i, mat)
	for child in node.get_children():
		_darken_metal(child, mat)


func _window_at(pos: Vector3, rot_y: float, w := 0.92, h := 1.38) -> void:
	## 窗户：窗框 + 十字窗棂 + 窗帘 + 室内明暗/色温差异，不再是同亮度发光矩形。
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = rot_y
	add_child(root)
	var frame_mat := _pbr("metal_plate", Vector3.ONE, Color(0.2, 0.22, 0.28), 0.55, 0.55)
	_box(root, Vector3(w + 0.18, h + 0.18, 0.1), Vector3.ZERO, frame_mat)
	var roll := rng.randf()
	var glass: Material
	if roll < 0.34: # 亮窗：色温与亮度各异
		var temps := [Color(1, 0.6, 0.28), Color(1, 0.76, 0.42), Color(0.78, 0.86, 1.0), Color(1, 0.85, 0.6)]
		glass = _emissive(temps[rng.randi() % temps.size()], rng.randf_range(0.4, 1.25))
	elif roll < 0.55: # 半暗室内：弱光
		glass = _emissive(Color(0.55, 0.42, 0.3), rng.randf_range(0.1, 0.28))
	else: # 暗窗：玻璃反射
		glass = _pbr("metal_plate", Vector3.ONE, Color(0.13, 0.19, 0.32), 0.1, 0.85)
	_box(root, Vector3(w, h, 0.05), Vector3(0, 0, 0.035), glass)
	_box(root, Vector3(0.055, h, 0.04), Vector3(0, 0, 0.07), frame_mat) # 竖窗棂
	_box(root, Vector3(w, 0.055, 0.04), Vector3(0, h * 0.12, 0.07), frame_mat) # 横窗棂
	if rng.randf() < 0.48: # 窗帘：遮住一部分玻璃
		var curtain_cols := [Color(0.62, 0.5, 0.42), Color(0.45, 0.3, 0.3), Color(0.3, 0.42, 0.48), Color(0.58, 0.56, 0.5)]
		var cmat := _pbr("blue_plaster_weathered", Vector3(3, 1, 1),
			curtain_cols[rng.randi() % curtain_cols.size()], 0.95)
		var cw := w * rng.randf_range(0.35, 0.62)
		var cx := (w / 2 - cw / 2) * (1.0 if rng.randf() < 0.5 else -1.0)
		_box(root, Vector3(cw, h * 0.96, 0.03), Vector3(cx, 0, 0.075), cmat)
	_box(root, Vector3(w + 0.26, 0.07, 0.2), Vector3(0, -h / 2 - 0.1, 0.05), frame_mat) # 窗台

func _bottle(pos: Vector3, tint: Color, lying := false) -> void:
	## 玻璃瓶：瓶身+瓶颈+瓶盖，PBR 材质，真实比例（约 26cm）。
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = rng.randf() * TAU
	if lying:
		root.rotation.z = PI / 2
		root.position.y = pos.y + 0.037
	add_child(root)
	var glass := _pbr("metal_plate", Vector3.ONE, tint, 0.12, 0.15)
	_cyl(root, 0.037, 0.19, Vector3(0, 0.095, 0), glass)
	_cyl(root, 0.014, 0.075, Vector3(0, 0.225, 0), glass)
	_cyl(root, 0.016, 0.025, Vector3(0, 0.27, 0),
		_pbr("metal_plate", Vector3.ONE, Color(0.75, 0.72, 0.7), 0.35, 0.85))

func _can(pos: Vector3, tint: Color, lying := false) -> void:
	## 易拉罐：金属 PBR，真实比例（约 11.5cm）。
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = rng.randf() * TAU
	if lying:
		root.rotation.z = PI / 2
		root.position.y = pos.y + 0.033
	add_child(root)
	_cyl(root, 0.033, 0.115, Vector3(0, 0.058, 0),
		_pbr("metal_plate", Vector3.ONE, tint, 0.32, 0.85))


func _tint_model(node: Node, tint: Color, metallic: float, rough: float) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(i)
			if src is StandardMaterial3D:
				var m := (src as StandardMaterial3D).duplicate() as StandardMaterial3D
				m.albedo_color = tint
				m.metallic = metallic
				m.roughness = rough
				mi.set_surface_override_material(i, m)
	for child in node.get_children():
		_tint_model(child, tint, metallic, rough)

func _fix_trash_can(node: Node) -> void:
	## 垃圾桶修复：原模型金属度过高+环境反射弱导致发白发紫；
	## 保留其锈蚀贴图，压暗反照率、降金属度、提粗糙度，呈做旧镀锌铁皮感。
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(i)
			if src is StandardMaterial3D:
				var m := (src as StandardMaterial3D).duplicate() as StandardMaterial3D
				m.albedo_color = Color(0.42, 0.46, 0.52)
				m.metallic = 0.45
				m.roughness = 0.58
				mi.set_surface_override_material(i, m)
	for child in node.get_children():
		_fix_trash_can(child)

# ---------- 环境与光照 ----------
func _build_environment() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.004, 0.006, 0.016) # 深色背景，任何角度不露蓝虚空
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.32, 0.42, 0.66) if is_android else Color(0.16, 0.22, 0.38)
	env.ambient_light_energy = 1.35 if is_android else 0.72 # 安卓实时灯≤4，环境光补偿防大片纯黑
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.05
	env.glow_enabled = not is_android # 安卓关 Glow 后处理，霓虹靠自发光材质本身
	env.glow_intensity = 0.55
	env.glow_strength = 1.1
	env.glow_bloom = 0.08
	var fwd: bool = not is_android # Android 走 Compatibility 渲染器，关贵效果
	env.ssao_enabled = fwd
	env.ssao_radius = 1.4
	env.ssao_intensity = 1.6
	env.ssr_enabled = fwd
	env.ssr_max_steps = 64
	env.sdfgi_enabled = fwd
	env.sdfgi_use_occlusion = true
	env.volumetric_fog_enabled = fwd
	env.volumetric_fog_density = 0.035
	env.volumetric_fog_albedo = Color(0.45, 0.58, 0.85)
	env.volumetric_fog_emission = Color(0.05, 0.08, 0.16)
	env.fog_enabled = true
	env.fog_light_color = Color(0.10, 0.15, 0.28) if is_android else Color(0.05, 0.08, 0.16)
	env.fog_density = 0.012
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	env.adjustment_contrast = 1.06
	we.environment = env
	add_child(we)
	var moon := DirectionalLight3D.new()
	moon.light_color = Color(0.45, 0.6, 0.95)
	moon.light_energy = 0.35
	moon.shadow_enabled = not is_android # 安卓关阴影pass：省一整遍绘制，夜景靠环境光/自发光
	moon.rotation_degrees = Vector3(-52, -28, 0)
	add_child(moon)
	if is_android:
		return # Compatibility 无反射探针收益，省性能
	var probe := ReflectionProbe.new()
	probe.position = Vector3(0, 3.0, -25)
	probe.size = Vector3(14, 10, 54)
	probe.intensity = 0.7
	add_child(probe)

func _omni(pos: Vector3, color: Color, energy: float, range_: float,
		flicker := false, key := false) -> OmniLight3D:
	# 安卓实时灯预算：主光(方向光)+最多3盏关键灯，其余靠自发光材质
	if is_android and (not key or _mobile_light_count >= 3):
		return OmniLight3D.new() # 不入场景的占位，不产生光照开销
	_mobile_light_count += 1
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = color
	l.light_energy = energy
	l.omni_range = range_
	l.shadow_enabled = false # 性能：仅方向光投射阴影
	add_child(l)
	if flicker:
		flicker_lights.append({"light": l, "base": energy, "seed": rng.randf() * 100.0})
	return l

# ---------- 窄巷（约50米，沿 -Z 延伸） ----------
func _build_alley() -> void:
	var asphalt := _pbr("asphalt_02", Vector3(3, 18, 1), Color(0.55, 0.6, 0.75), 0.32, 0.08)
	var pavement := _pbr("concrete_pavement_02", Vector3(2, 20, 1), Color(0.7, 0.72, 0.8), 0.45)
	# 地面：车行道 + 两侧人行道
	_box(self, Vector3(5.4, 0.1, 52), Vector3(0, -0.05, -25), asphalt)
	_box(self, Vector3(1.6, 0.22, 52), Vector3(-3.5, 0.02, -25), pavement)
	_box(self, Vector3(1.6, 0.22, 52), Vector3(3.5, 0.02, -25), pavement)
	_collider(Vector3(9, 0.2, 54), Vector3(0, -0.1, -25))
	# 积水（低粗糙度金属面，SSR 反射霓虹）
	var puddle_mat := StandardMaterial3D.new()
	puddle_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	puddle_mat.albedo_color = Color(0.18, 0.27, 0.44, 0.88)
	puddle_mat.albedo_texture = load("res://assets/alley/puddle_mask.png")
	puddle_mat.roughness = 0.05
	puddle_mat.metallic = 0.15
	for spec in [[Vector3(-0.9, 0.015, -8), 3.4], [Vector3(1.1, 0.015, -18), 4.2],
			[Vector3(-1.3, 0.015, -30), 3.8], [Vector3(0.6, 0.015, -42), 4.8]]:
		var mi := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2(spec[1], spec[1] * 0.78)
		plane.material = puddle_mat
		mi.mesh = plane
		mi.position = spec[0]
		mi.rotation.y = spec[1]
		add_child(mi)
	# 两侧建筑：模块化立面段
	var wall_mats := [
		_pbr("brick_wall_02", Vector3(2.2, 2.2, 1), Color(0.62, 0.55, 0.58)),
		_pbr("concrete_wall_004", Vector3(2.2, 2.2, 1), Color(0.58, 0.62, 0.72)),
		_pbr("blue_plaster_weathered", Vector3(2.2, 2.2, 1), Color(0.55, 0.62, 0.78)),
		_pbr("brick_wall_02", Vector3(2.2, 2.2, 1), Color(0.5, 0.48, 0.55)),
	]
	var shutter := _pbr("rusty_metal_shutter", Vector3(1.4, 1.4, 1), Color(0.8, 0.78, 0.8), 0.8, 0.35)
	var corrugated := _pbr("corrugated_iron", Vector3(2, 1, 1), Color(0.6, 0.66, 0.78), 0.6, 0.5)
	var metal := _pbr("metal_plate", Vector3(1, 1, 1), Color(0.7, 0.74, 0.82), 0.45, 0.7)
	var neon_colors := [Color(1, 0.25, 0.75), Color(0.15, 0.9, 1), Color(1, 0.55, 0.15),
		Color(0.4, 1, 0.6), Color(1, 0.3, 0.35)]
	for side in [-1, 1]:
		var x: float = 5.6 * side
		for i in 7:
			var z: float = -2.0 - i * 7.4
			var h: float = rng.randf_range(11.0, 17.0)
			var mat: Material = wall_mats[(i + (1 if side > 0 else 0)) % wall_mats.size()]
			_box(self, Vector3(2.6, h, 7.4), Vector3(x, h / 2, z - 3.7), mat)
			_collider(Vector3(2.6, h, 7.4), Vector3(x, h / 2, z - 3.7))
			var face_x: float = x - 1.32 * side
			# 窗户：亮/暗混合，带窗框
			for floor_i in range(1, int(h / 2.9)):
				for wcol in [-1.8, 0.0, 1.8]:
					if rng.randf() < 0.24:
						continue
					var wy: float = 1.6 + floor_i * 2.9
					var wz: float = z - 3.7 + wcol
					_window_at(Vector3(face_x - 0.02 * side, wy, wz),
						-PI / 2 if side > 0 else PI / 2)
			# 一层：卷帘门 / 店门 / 摊位雨棚
			var kind := i % 3
			if kind == 0:
				_box(self, Vector3(0.1, 2.7, 3.4), Vector3(face_x, 1.35, z - 3.7), shutter)
			elif kind == 1:
				_box(self, Vector3(0.1, 2.5, 1.3), Vector3(face_x, 1.25, z - 5.2), metal)
				_box(self, Vector3(0.06, 1.1, 0.8), Vector3(face_x - 0.04 * side, 1.7, z - 5.2),
					_emissive(Color(1, 0.8, 0.5), 1.2))
				var awning := _box(self, Vector3(1.5, 0.06, 3.6),
					Vector3(face_x - 0.75 * side, 2.75, z - 3.2), corrugated)
				awning.rotation.z = 0.32 * side
			else:
				# 有门框、把手、材质的店门（自发光不过曝）
				_box(self, Vector3(0.14, 2.75, 1.55), Vector3(face_x, 1.38, z - 3.7), metal)
				_box(self, Vector3(0.09, 2.55, 1.32),
					Vector3(face_x - 0.05 * side, 1.28, z - 3.7),
					_pbr("rusty_metal_shutter", Vector3(0.8, 0.8, 1), Color(0.42, 0.55, 0.62), 0.55, 0.45))
				_box(self, Vector3(0.05, 0.85, 0.95),
					Vector3(face_x - 0.11 * side, 1.78, z - 3.7),
					_emissive(Color(0.38, 0.55, 0.75), 0.32))
				_box(self, Vector3(0.05, 0.07, 0.95),
					Vector3(face_x - 0.13 * side, 1.78, z - 3.7), metal)
				_cyl(self, 0.028, 0.42, Vector3(face_x - 0.16 * side, 1.05, z - 3.18), metal)
				_box(self, Vector3(0.5, 0.09, 1.7), Vector3(face_x - 0.25 * side, 0.05, z - 3.7), pavement)
			# 霓虹招牌（竖牌 + 灯管）
			var sign_files := ["sign_noodle.png", "sign_repair.png", "sign_power.png", "sign_bar.png"]
			var nc: Color = neon_colors[(i + (2 if side > 0 else 0)) % neon_colors.size()]
			var sign_pos := Vector3(face_x - 0.45 * side, 4.5, z - 1.6)
			_box(self, Vector3(0.16, 3.3, 0.85), sign_pos,
				_pbr("metal_plate", Vector3.ONE, Color(0.12, 0.13, 0.2), 0.5, 0.6))
			var sign_mat := StandardMaterial3D.new()
			sign_mat.albedo_texture = load("res://assets/alley/" +
				sign_files[(i + (1 if side > 0 else 0)) % sign_files.size()])
			sign_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			sign_mat.albedo_color = Color(1.6, 1.6, 1.6)
			for face in [-1, 1]:
				var quad := MeshInstance3D.new()
				var qm := QuadMesh.new()
				qm.size = Vector2(0.78, 3.15)
				qm.material = sign_mat
				quad.mesh = qm
				quad.position = sign_pos + Vector3(0, 0, 0.44 * face)
				quad.rotation.y = 0.0 if face > 0 else PI
				add_child(quad)
			_omni(sign_pos + Vector3(-0.8 * side, 0, 0), nc, 2.4, 8.5, i == 2)
			# 空调外机、管道、电缆
			if rng.randf() < 0.85:
				_model("exterior_aircon_unit",
					Vector3(face_x - 0.35 * side, rng.randf_range(2.8, 5.2), z - rng.randf_range(1.5, 5.5)),
					PI / 2 if side < 0 else -PI / 2, 1.0)
			_cyl(self, 0.07, h, Vector3(face_x - 0.12 * side, h / 2, z - 0.4), metal)
			_cyl(self, 0.045, h * 0.8, Vector3(face_x - 0.22 * side, h * 0.4, z - 6.9), metal)
	# 横跨电缆（垂线分段圆柱）
	for spec in [[-7.0, 6.4], [-16.0, 7.2], [-27.0, 6.0], [-39.0, 7.6]]:
		var prev := Vector3(-4.3, spec[1], spec[0])
		for s in range(1, 9):
			var t := s / 8.0
			var p := Vector3(lerpf(-4.3, 4.3, t), spec[1] - sin(t * PI) * 0.85, spec[0])
			var mid := (prev + p) / 2
			var seg := _cyl(self, 0.022, prev.distance_to(p), mid,
				_pbr("metal_plate", Vector3.ONE, Color(0.08, 0.09, 0.12), 0.7, 0.3))
			seg.look_at_from_position(mid, p, Vector3.UP)
			seg.rotate_object_local(Vector3.RIGHT, PI / 2)
			prev = p
	# 路灯与暖光
	for spec in [[-3.6, -10.0], [3.6, -24.0], [-3.6, -38.0]]:
		var lamp_side := signf(spec[0])
		_cyl(self, 0.07, 5.2, Vector3(spec[0], 2.6, spec[1]), metal)
		var arm := _cyl(self, 0.045, 1.5, Vector3(spec[0] - 0.7 * lamp_side, 5.15, spec[1]),
			metal, Vector3(0, 0, PI / 2))
		_box(self, Vector3(0.85, 0.09, 0.3), Vector3(spec[0] - 1.35 * lamp_side, 5.08, spec[1]), metal)
		_box(self, Vector3(0.72, 0.04, 0.22), Vector3(spec[0] - 1.35 * lamp_side, 5.02, spec[1]),
			_emissive(Color(1, 0.72, 0.4), 4.5))
		_omni(Vector3(spec[0] - 1.35 * lamp_side, 4.8, spec[1]), Color(1, 0.66, 0.32), 3.2, 11.0, false, spec[1] == -24.0)
	# 地面杂物：纸箱/货箱真实模型 + 瓶罐，贴地摆放（删除无材质小方块）
	for spec in [[-3.55, -9.5, 0.4, 1.0], [3.6, -16.5, -0.3, 0.85], [-3.6, -26.5, 0.9, 1.15],
			[3.55, -34.5, 0.2, 0.9], [-3.5, -41.0, -0.5, 1.0], [3.6, -47.5, 0.7, 0.8]]:
		_tint_model(_model("cardboard_box_01", Vector3(spec[0], 0.13, spec[1]), spec[2], spec[3]), Color(0.52, 0.44, 0.36), 0.0, 0.92)
	_model("plastic_crate_01", Vector3(-3.6, 0.13, -15.0), 0.25)
	_model("plastic_crate_01", Vector3(3.65, 0.13, -28.5), -0.4)
	var bottle_cols := [Color(0.16, 0.4, 0.22), Color(0.42, 0.24, 0.1), Color(0.2, 0.3, 0.45)]
	var can_cols := [Color(0.78, 0.78, 0.8), Color(0.7, 0.22, 0.2), Color(0.2, 0.4, 0.72)]
	for i in 26:
		var near_wall := (3.55 if i % 2 == 0 else -3.55) + rng.randf_range(-0.35, 0.35)
		var pz2 := rng.randf_range(-49, -1.5)
		var on_pavement := absf(near_wall) > 2.7
		var base_y := 0.13 if on_pavement else 0.0
		if i % 2 == 0:
			_bottle(Vector3(near_wall, base_y, pz2), bottle_cols[i % 3], i % 5 == 0)
		else:
			_can(Vector3(near_wall, base_y, pz2), can_cols[i % 3], i % 5 == 1)
	# 少量湿纸片（薄片贴地）
	var paper := _pbr("concrete_wall_004", Vector3.ONE, Color(0.6, 0.58, 0.54), 0.95)
	for i in 10:
		_box(self, Vector3(0.3, 0.008, 0.22),
			Vector3(rng.randf_range(-2.4, 2.4), 0.012, rng.randf_range(-48, -2)), paper, rng.randf() * 3)
	# 道具：垃圾袋、箱子、桶、变电箱、摊位
	_model("trashbag", Vector3(-3.7, 0, -6), 0.4)
	_model("trashbag", Vector3(-3.3, 0, -6.7), 2.1, 0.85)
	_model("trashbag", Vector3(3.8, 0, -31), 1.2)
	_model("plastic_crate_01", Vector3(3.6, 0, -13.5), 0.3)
	_model("plastic_crate_01", Vector3(3.6, 0.42, -13.5), -0.2)
	_tint_model(_model("cardboard_box_01", Vector3(-3.6, 0.13, -20), 0.5), Color(0.52, 0.44, 0.36), 0.0, 0.92)
	_fix_trash_can(_model("metal_trash_can", Vector3(3.75, 0.13, -4.5), 0.5, 0.92))
	_fix_trash_can(_model("metal_trash_can", Vector3(-3.75, 0.13, -34), -0.8, 0.92))
	var dark_metal := StandardMaterial3D.new() # 暗色做旧金属：不用花纹板贴图，避免噪点
	dark_metal.albedo_color = Color(0.23, 0.26, 0.32)
	dark_metal.roughness = 0.52
	dark_metal.metallic = 0.62
	dark_metal.roughness_texture = load(CC0 + "textures/metal_plate/metal_plate_rough_1k.jpg")
	dark_metal.normal_enabled = true
	dark_metal.normal_texture = load(CC0 + "textures/metal_plate/metal_plate_nor_gl_1k.jpg")
	dark_metal.normal_scale = 0.25
	_darken_metal(_model("power_box_01", Vector3(3.9, 0, -45), -PI / 2), dark_metal)
	_darken_metal(_model("utility_box_01", Vector3(-3.9, 0, -27), PI / 2), dark_metal)
	_model("modular_pipes", Vector3(-3.9, 0, -44), 0.0, 0.45)
	# 摊位：台面 + 货箱 + 暖灯串
	var stall_mat := _pbr("corrugated_iron", Vector3(2, 1, 1), Color(0.75, 0.5, 0.45), 0.55, 0.4)
	_box(self, Vector3(1.1, 0.08, 3.2), Vector3(3.5, 1.02, -20), stall_mat)
	_box(self, Vector3(1.0, 1.0, 3.0), Vector3(3.55, 0.5, -20),
		_pbr("concrete_wall_004", Vector3.ONE, Color(0.5, 0.5, 0.55)))
	var canopy := _box(self, Vector3(1.7, 0.05, 3.6), Vector3(3.35, 2.5, -20), stall_mat)
	canopy.rotation.z = -0.22
	for i in 6:
		_cyl(self, 0.045, 0.07, Vector3(2.75, 2.28 - abs(i - 2.5) * 0.05, -21.4 + i * 0.56),
			_emissive(Color(1, 0.7, 0.35), 3.4))
	_omni(Vector3(2.9, 2.1, -20), Color(1, 0.68, 0.36), 2.4, 7.5, false, true)
	# 摊位焦点：大锅、蒸笼、食物串、帘布
	_cyl(self, 0.42, 0.34, Vector3(3.35, 1.24, -20.9), metal)
	_cyl(self, 0.38, 0.05, Vector3(3.35, 1.43, -20.9), _emissive(Color(0.95, 0.62, 0.3), 0.7))
	for level in 3:
		_cyl(self, 0.3, 0.13, Vector3(3.45, 1.14 + level * 0.14, -19.2),
			_pbr("corrugated_iron", Vector3.ONE, Color(0.78, 0.66, 0.5), 0.9))
	for i in 8:
		var skewer := _cyl(self, 0.012, 0.42, Vector3(3.15, 1.28, -20.5 + i * 0.14),
			metal, Vector3(0.5, 0, 0.25))
		_cyl(self, 0.045, 0.09, Vector3(3.12, 1.36, -20.5 + i * 0.14),
			_emissive(Color(0.9, 0.42, 0.2), 0.55), Vector3(0.5, 0, 0.25))
	var curtain_mat := _pbr("blue_plaster_weathered", Vector3(2, 1, 1), Color(0.72, 0.3, 0.28), 0.95)
	for i in 5:
		_box(self, Vector3(0.03, 0.62, 0.52), Vector3(2.72, 1.95, -21.25 + i * 0.62), curtain_mat)
	# 变电箱焦点：指示灯、电缆、警示牌
	_darken_metal(_model("utility_box_01", Vector3(3.35, 0, -42.8), -PI / 2, 1.6), dark_metal)
	_darken_metal(_model("power_box_01", Vector3(4.05, 1.85, -42.8), -PI / 2, 2.2), dark_metal)
	for i in 3:
		var lamp_color: Color = [Color(0.3, 1, 0.45), Color(1, 0.75, 0.25), Color(1, 0.3, 0.3)][i]
		_cyl(self, 0.045, 0.05, Vector3(3.78, 2.05 - i * 0.26, -42.8),
			_emissive(lamp_color, 2.2), Vector3(0, 0, PI / 2))
	_omni(Vector3(2.4, 1.6, -42.8), Color(0.45, 1, 0.6), 1.1, 5.0, true, not is_android)
	# 变电箱侧面补光：克制的暖白聚光，看清金属磨损/线缆/面板，不打成亮白
	var fill := SpotLight3D.new()
	fill.position = Vector3(0.1, 2.5, -39.6)
	fill.light_color = Color(1.0, 0.88, 0.72)
	fill.light_energy = 14.0
	fill.spot_range = 10.0
	fill.spot_angle = 34.0
	fill.spot_attenuation = 1.1
	fill.shadow_enabled = false
	add_child(fill)
	fill.look_at(Vector3(3.5, 1.0, -42.8), Vector3.UP)
	# 面板细节：检修门板、散热格栅、把手、警示牌
	_box(self, Vector3(0.045, 0.85, 0.62), Vector3(2.8, 0.98, -42.8),
		_pbr("metal_plate", Vector3.ONE, Color(0.3, 0.34, 0.4), 0.48, 0.62))
	for v in 5:
		_box(self, Vector3(0.03, 0.045, 0.5), Vector3(2.77, 0.68 + v * 0.11, -42.8),
			_pbr("metal_plate", Vector3.ONE, Color(0.08, 0.09, 0.12), 0.7, 0.4))
	_cyl(self, 0.022, 0.3, Vector3(2.74, 1.12, -42.56),
		_pbr("metal_plate", Vector3.ONE, Color(0.55, 0.58, 0.62), 0.35, 0.8))
	var warn_mat := StandardMaterial3D.new()
	warn_mat.albedo_texture = load("res://assets/alley/sign_power.png")
	warn_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	warn_mat.albedo_color = Color(0.85, 0.85, 0.85)
	var warn := MeshInstance3D.new()
	var wqm := QuadMesh.new()
	wqm.size = Vector2(0.3, 0.42)
	wqm.material = warn_mat
	warn.mesh = wqm
	warn.position = Vector3(2.76, 1.32, -43.02)
	warn.rotation.y = -PI / 2
	add_child(warn)
	var cable_mat := _pbr("metal_plate", Vector3.ONE, Color(0.07, 0.08, 0.11), 0.72, 0.25)
	# 墙面电缆：从壁挂电箱沿墙垂落、贴墙根走线到地面变电箱
	for i in 3:
		var off := i * 0.14
		_cable([Vector3(4.12, 1.62 - off, -42.55 - off * 0.6),
			Vector3(4.18, 1.05 - off, -42.5 - off * 0.6),
			Vector3(4.16, 0.42, -42.62 - off * 0.6),
			Vector3(3.95, 0.16, -42.75 - off * 0.6),
			Vector3(3.62, 0.34, -42.8 - off * 0.6)], 0.028, cable_mat)
	# 贴地电缆：沿墙根地面自然弯曲延伸向巷尾
	_cable([Vector3(3.7, 0.05, -43.3), Vector3(3.95, 0.045, -44.6),
		Vector3(4.05, 0.045, -46.2), Vector3(3.9, 0.045, -47.9),
		Vector3(4.02, 0.045, -49.6)], 0.032, cable_mat)
	_cable([Vector3(3.55, 0.05, -42.2), Vector3(3.85, 0.045, -40.9),
		Vector3(4.0, 0.045, -39.4), Vector3(3.92, 0.045, -37.8)], 0.026, cable_mat)
	# 巷口远景：高楼剪影 + 亮窗
	for i in 14:
		var bx := rng.randf_range(-46, 46)
		if abs(bx) < 7:
			continue
		var bh := rng.randf_range(22, 48)
		var bz := rng.randf_range(-95, -68)
		_box(self, Vector3(rng.randf_range(8, 15), bh, 8), Vector3(bx, bh / 2, bz),
			_pbr("concrete_wall_004", Vector3(3, 6, 1), Color(0.24, 0.28, 0.4)))
		for w in 26:
			if rng.randf() < 0.45:
				_box(self, Vector3(0.7, 0.95, 0.1),
					Vector3(bx + rng.randf_range(-4.5, 4.5), rng.randf_range(3, bh - 2), bz + 4.06),
					_emissive(Color(1, 0.78, 0.45) if rng.randf() < 0.7 else Color(0.5, 0.9, 1), 1.5))
	# 巷尾纵深街口：横向街道 + 对街建筑/招牌/亮窗 + 两侧高楼 + 雾
	var cross_asphalt := _pbr("asphalt_02", Vector3(16, 5, 1), Color(0.5, 0.55, 0.7), 0.3, 0.08)
	_box(self, Vector3(64, 0.1, 11), Vector3(0, -0.05, -57.5), cross_asphalt)
	_box(self, Vector3(64, 0.22, 1.8), Vector3(0, 0.02, -52.6), pavement)
	_box(self, Vector3(64, 0.22, 1.8), Vector3(0, 0.02, -62.4), pavement)
	# 对街建筑群（带亮窗与招牌灯箱）
	var end_signs := ["sign_bar.png", "sign_noodle.png", "sign_power.png", "sign_repair.png"]
	for i in 7:
		var bx := -27.0 + i * 9.0
		var bh: float = [15.0, 22.0, 13.0, 26.0, 17.0, 24.0, 14.0][i]
		_box(self, Vector3(8.6, bh, 6), Vector3(bx, bh / 2, -66.5),
			wall_mats[i % wall_mats.size()])
		for floor_i in range(1, int(bh / 2.9)):
			for wcol in [-3.0, -1.0, 1.0, 3.0]:
				if rng.randf() < 0.3:
					continue
				_window_at(Vector3(bx + wcol, 1.6 + floor_i * 2.9, -63.45), 0.0, 1.0, 1.45)
		# 对街一层店面与招牌
		_box(self, Vector3(3.6, 2.7, 0.1), Vector3(bx - 1.6, 1.35, -63.45), shutter)
		var esign_mat := StandardMaterial3D.new()
		esign_mat.albedo_texture = load("res://assets/alley/" + end_signs[i % end_signs.size()])
		esign_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		esign_mat.albedo_color = Color(1.35, 1.35, 1.35)
		var equad := MeshInstance3D.new()
		var eqm := QuadMesh.new()
		eqm.size = Vector2(0.95, 3.8)
		eqm.material = esign_mat
		equad.mesh = eqm
		equad.position = Vector3(bx + 2.6, 4.6, -63.3)
		add_child(equad)
		_omni(Vector3(bx + 2.6, 4.2, -61.8), neon_colors[i % neon_colors.size()], 2.0, 10.0)
	# 横街路灯
	for lx in [-14.0, -5.0, 5.0, 14.0]:
		_cyl(self, 0.07, 5.4, Vector3(lx, 2.7, -61.6), metal)
		_box(self, Vector3(0.85, 0.09, 0.3), Vector3(lx, 5.35, -61.0), metal)
		_box(self, Vector3(0.72, 0.04, 0.22), Vector3(lx, 5.29, -61.0),
			_emissive(Color(1, 0.72, 0.4), 4.0))
		_omni(Vector3(lx, 5.0, -60.8), Color(1, 0.66, 0.32), 2.6, 12.0)
	# 街口两侧延续建筑（框住纵深）
	for side2 in [-1, 1]:
		var sh := rng.randf_range(15.0, 20.0)
		_box(self, Vector3(7, sh, 12), Vector3(9.5 * side2, sh / 2, -57),
			wall_mats[1 if side2 > 0 else 2])
		for floor_i in range(1, int(sh / 2.9)):
			for wcol in [-4.0, -1.4, 1.4, 4.0]:
				if rng.randf() < 0.35:
					continue
				_window_at(Vector3(5.95 * side2, 1.6 + floor_i * 2.9, -57 + wcol),
					-PI / 2 if side2 > 0 else PI / 2, 1.0, 1.45)
	# 天桥/管架（中景层次）：横跨横街，桥面+桁架栏杆+桥下灯带+管道
	var bridge_mat := _pbr("metal_plate", Vector3(4, 1, 1), Color(0.32, 0.38, 0.48), 0.5, 0.65)
	_box(self, Vector3(34, 0.35, 2.6), Vector3(0, 7.6, -58.5), bridge_mat)
	_box(self, Vector3(34, 0.12, 0.12), Vector3(0, 8.85, -57.35), bridge_mat)
	_box(self, Vector3(34, 0.12, 0.12), Vector3(0, 8.85, -59.65), bridge_mat)
	for i in 23:
		var tx := -16.5 + i * 1.5
		_box(self, Vector3(0.09, 1.15, 0.09), Vector3(tx, 8.3, -57.35), bridge_mat)
		_box(self, Vector3(0.09, 1.15, 0.09), Vector3(tx, 8.3, -59.65), bridge_mat)
	_box(self, Vector3(34, 0.07, 0.3), Vector3(0, 7.38, -57.6),
		_emissive(Color(0.35, 0.85, 1.0), 2.6)) # 桥下青色灯带
	for px2 in [-11.0, 11.0]:
		_cyl(self, 0.32, 7.6, Vector3(px2, 3.8, -58.5), bridge_mat)
	_cyl(self, 0.16, 34, Vector3(0, 8.15, -59.9),
		_pbr("corrugated_iron", Vector3(6, 1, 1), Color(0.5, 0.42, 0.38), 0.55, 0.6),
		Vector3(0, 0, PI / 2)) # 沿桥管线
	_omni(Vector3(0, 6.9, -57.8), Color(0.4, 0.8, 1.0), 1.8, 13.0)
	# 雾中远景高楼（后景层次）：中轴远塔 + 亮窗，靠雾拉开纵深
	for spec in [[-7.0, 42.0, -88.0], [5.0, 50.0, -94.0], [14.0, 36.0, -84.0], [-16.0, 34.0, -82.0]]:
		_box(self, Vector3(10, spec[1], 9), Vector3(spec[0], spec[1] / 2, spec[2]),
			_pbr("concrete_wall_004", Vector3(3, 8, 1), Color(0.2, 0.24, 0.36)))
		for w in 40:
			if rng.randf() < 0.5:
				_box(self, Vector3(0.65, 0.9, 0.1),
					Vector3(spec[0] + rng.randf_range(-4.2, 4.2),
						rng.randf_range(4, spec[1] - 2), spec[2] + 4.56),
					_emissive(Color(1, 0.78, 0.45) if rng.randf() < 0.7 else Color(0.5, 0.9, 1),
						rng.randf_range(0.7, 1.6)))
		_box(self, Vector3(0.35, 0.35, 0.35), Vector3(spec[0], spec[1] + 0.4, spec[2]),
			_emissive(Color(1, 0.25, 0.25), 3.5)) # 航空障碍灯
	_collider(Vector3(13, 6, 1), Vector3(0, 3, -52.2))
	_build_boundary()

# ---------- 角色与过肩镜头 ----------
func _build_boundary() -> void:
	# 封边界：入口后墙+两侧远景剪影楼+街尾后排高楼，任何镜头角度不露虚空
	var dark := _pbr("concrete_wall_004", Vector3(4, 4, 1),
		Color(0.34, 0.40, 0.58) if is_android else Color(0.16, 0.19, 0.28))
	_box(self, Vector3(30, 26, 2), Vector3(0, 13, 7.5), dark) # 入口后方楼体
	for sx in [-1, 1]:
		_box(self, Vector3(3, 34, 90), Vector3(17.0 * sx, 17, -28), dark) # 两侧远景楼排
		_box(self, Vector3(46, 40, 3), Vector3(0, 20, -102), dark) # 街尾后排
	# 遮挡剔除体：两侧建筑排内部（occlusion culling 已在项目设置开启）
	for sx in [-1, 1]:
		var occ := OccluderInstance3D.new()
		var shape := BoxOccluder3D.new()
		shape.size = Vector3(6, 18, 52)
		occ.occluder = shape
		occ.position = Vector3(8.0 * sx, 9, -25)
		add_child(occ)
	_apply_visibility_ranges(self)

func _apply_visibility_ranges(node: Node) -> void:
	# 远处剔除：小道具/窗件/瓶罐等小网格 48 米外不绘制（合并重复小件的绘制开销）
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			var aabb := mi.mesh.get_aabb()
			var sz: Vector3 = aabb.size * mi.global_transform.basis.get_scale()
			if maxf(sz.x, maxf(sz.y, sz.z)) < 1.6:
				mi.visibility_range_end = 48.0
				mi.visibility_range_end_margin = 6.0
				mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	for child in node.get_children():
		_apply_visibility_ranges(child)

func _mat_key(mat: Material) -> String:
	if mat == null:
		return "null"
	if not (mat is StandardMaterial3D):
		return str(mat.get_instance_id())
	var m := mat as StandardMaterial3D
	var tex := func(t: Texture2D) -> String:
		return t.resource_path if t != null else ""
	var qc := func(c: Color) -> String: # 颜色量化归组，夜景下细微色差可接受
		return "%d,%d,%d,%d" % [roundi(c.r * 3), roundi(c.g * 3),
			roundi(c.b * 3), roundi(c.a * 3)]
	return "|".join([
		qc.call(m.albedo_color), tex.call(m.albedo_texture),
		tex.call(m.normal_texture), tex.call(m.roughness_texture),
		tex.call(m.ao_texture), str(roundi(m.metallic * 5)),
		str(roundi(m.roughness * 5)),
		str(m.emission_enabled), qc.call(m.emission),
		str(roundi(m.emission_energy_multiplier)), str(m.uv1_scale),
		str(m.transparency), str(m.shading_mode), str(m.cull_mode),
		str(m.vertex_color_use_as_albedo), str(m.billboard_mode),
		str(m.no_depth_test), str(m.albedo_texture_force_srgb)])

var _skinned_decimate_cache := {}
func _decimate_skinned(root_node: Node) -> void:
	## 蒙皮网格顶点聚类减面（保留代表顶点骨骼/权重），57k 角色压到约 1/3。
	var stack: Array = [root_node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi.mesh == null or not (mi.get_node_or_null(mi.skeleton) is Skeleton3D):
				continue
			if _skinned_decimate_cache.has(mi.mesh.get_instance_id()):
				mi.mesh = _skinned_decimate_cache[mi.mesh.get_instance_id()]
				continue
			var cell := 0.04
			var out := ArrayMesh.new()
			for s in mi.mesh.get_surface_count():
				var arr := mi.mesh.surface_get_arrays(s)
				var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
				var remap := {}
				var vmap := PackedInt32Array()
				vmap.resize(verts.size())
				var keep: Array = []
				for i in verts.size():
					var k := Vector3i((verts[i] / cell).floor())
					if remap.has(k):
						vmap[i] = remap[k]
					else:
						remap[k] = keep.size()
						vmap[i] = keep.size()
						keep.append(i)
				var na := []
				na.resize(Mesh.ARRAY_MAX)
				for slot in Mesh.ARRAY_MAX:
					if arr[slot] == null or slot == Mesh.ARRAY_INDEX:
						continue
					var src_arr = arr[slot]
					var per_vert: int = src_arr.size() / verts.size()
					var dst = src_arr.duplicate()
					dst.resize(keep.size() * per_vert)
					for j in keep.size():
						for t in per_vert:
							dst[j * per_vert + t] = src_arr[keep[j] * per_vert + t]
					na[slot] = dst
				var ni := PackedInt32Array()
				for t in range(0, idx.size(), 3):
					var a := vmap[idx[t]]
					var b := vmap[idx[t + 1]]
					var c := vmap[idx[t + 2]]
					if a != b and b != c and a != c:
						ni.append_array([a, b, c])
				na[Mesh.ARRAY_INDEX] = ni
				out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, na)
				out.surface_set_material(s, mi.mesh.surface_get_material(s))
			_skinned_decimate_cache[mi.mesh.get_instance_id()] = out
			mi.mesh = out

func _merge_skinned(root_node: Node) -> void:
	## 蒙皮角色表面按材质合并，减少每角色绘制调用（保留骨骼/权重）。
	var groups := {}
	var stack: Array = [root_node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi.mesh != null and mi.get_node_or_null(mi.skeleton) is Skeleton3D:
				for s in mi.mesh.get_surface_count():
					var mat: Material = mi.get_surface_override_material(s)
					if mat == null:
						mat = mi.mesh.surface_get_material(s)
					var key := _mat_key(mat)
					if not groups.has(key):
						groups[key] = {"mat": mat, "mi": mi, "surfaces": []}
					groups[key]["surfaces"].append([mi, s])
	for key in groups:
		var g: Dictionary = groups[key]
		if g["surfaces"].size() < 2:
			continue
		var combined := []
		combined.resize(Mesh.ARRAY_MAX)
		var vert_offset := 0
		for entry in g["surfaces"]:
			var src_mi := entry[0] as MeshInstance3D
			var arr := src_mi.mesh.surface_get_arrays(entry[1])
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			for slot in Mesh.ARRAY_MAX:
				if arr[slot] == null:
					continue
				if slot == Mesh.ARRAY_INDEX:
					var idx: PackedInt32Array = arr[slot].duplicate()
					for i in idx.size():
						idx[i] += vert_offset
					if combined[slot] == null:
						combined[slot] = idx
					else:
						combined[slot].append_array(idx)
				elif combined[slot] == null:
					combined[slot] = arr[slot].duplicate()
				else:
					combined[slot].append_array(arr[slot])
			vert_offset += verts.size()
			src_mi.visible = false
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, combined)
		mesh.surface_set_material(0, g["mat"])
		var first := g["mi"] as MeshInstance3D
		var merged := MeshInstance3D.new()
		merged.mesh = mesh
		merged.transform = first.transform
		first.get_parent().add_child(merged)
		merged.skeleton = merged.get_path_to(first.get_node(first.skeleton))
		merged.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		merged.visibility_range_end = 40.0
		merged.visibility_range_end_margin = 4.0

func _optimize_mobile() -> void:
	## 安卓性能合批：静态基础几何按材质合并为单个网格；重复模型用 MultiMesh；
	## 高面数道具/远处角色加远处剔除；激进 LOD 阈值。目标一帧 ≤30万面/≤300绘制。
	get_viewport().mesh_lod_threshold = 20.0
	var moving: Array = [player, vehicle]
	if mission != null:
		moving.append_array([mission.client, mission.hostage, mission.drone])
		moving.append_array(mission.enemies)
	_merge_skinned(player)
	if mission != null:
		# NPC/敌人/人质先蒙皮减面再合并表面：面数与绘制一起降，玩家保持原精度
		var npcs: Array = [mission.client, mission.hostage]
		npcs.append_array(mission.enemies)
		for root_node in npcs:
			if root_node != null:
				_decimate_skinned(root_node)
				_merge_skinned(root_node)
	var merge_groups := {} # material -> SurfaceTool
	var mm_groups := {} # key -> {mesh, mats, transforms}
	var stack: Array = [self]
	var statics: Array = []
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is MeshInstance3D:
			statics.append(n)
	for mi in statics:
		var node := mi as MeshInstance3D
		if node.mesh == null:
			continue
		if node.get_node_or_null(node.skeleton) is Skeleton3D:
			# 蒙皮角色不合批；远处角色剔除
			if not (player != null and player.is_ancestor_of(node)):
				node.visibility_range_end = 40.0
				node.visibility_range_end_margin = 4.0
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			continue
		var skip := false
		var anc: Node = node
		while anc != null and anc != self:
			if anc in moving or anc is CharacterBody3D:
				skip = true
				break
			anc = anc.get_parent()
		if skip:
			# 远处角色剔除：敌人/人质/委托人 40 米外不绘制（雾中不可见）
			if node.get_parent() != player and not (player != null and player.is_ancestor_of(node)):
				node.visibility_range_end = 40.0
				node.visibility_range_end_margin = 4.0
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			continue
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if node.mesh is PrimitiveMesh:
			var mat: Material = node.get_surface_override_material(0)
			if mat == null:
				mat = node.mesh.surface_get_material(0)
			var mkey := _mat_key(mat) # 同参数材质合为一组，避免材质实例碎片化
			if not merge_groups.has(mkey):
				var st := SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				merge_groups[mkey] = {"st": st, "mat": mat}
			merge_groups[mkey]["st"].append_from(node.mesh, 0, node.global_transform)
			node.visible = false
		else:
			# 模型：按网格+材质分组 MultiMesh；单例高面数道具加远处剔除
			var mats: Array = []
			for s in node.mesh.get_surface_count():
				var m: Material = node.get_surface_override_material(s)
				mats.append(_mat_key(m) if m != null else "0")
			var key := str(node.mesh.get_instance_id()) + "|" + str(mats)
			if not mm_groups.has(key):
				mm_groups[key] = {"mesh": node.mesh, "node": node, "transforms": []}
			mm_groups[key]["transforms"].append(node.global_transform)
			node.visible = false
	for key in mm_groups:
		var g: Dictionary = mm_groups[key]
		var transforms: Array = g["transforms"]
		var src := g["node"] as MeshInstance3D
		var mesh: Mesh = _decimate(g["mesh"]) # 高面数道具减面（顶点聚类）
		if transforms.size() == 1:
			# 单例模型减面后烘进静态合批（按材质），不再单独绘制
			for s in mesh.get_surface_count():
				var mat: Material = src.get_surface_override_material(s)
				if mat == null:
					mat = mesh.surface_get_material(s)
				var mkey := _mat_key(mat)
				if not merge_groups.has(mkey):
					var st := SurfaceTool.new()
					st.begin(Mesh.PRIMITIVE_TRIANGLES)
					merge_groups[mkey] = {"st": st, "mat": mat}
				merge_groups[mkey]["st"].append_from(mesh, s, transforms[0])
			continue
		# MultiMeshInstance 无逐面材质覆盖：把覆盖材质烘进网格副本
		var has_override := false
		for s in src.mesh.get_surface_count():
			if src.get_surface_override_material(s) != null:
				has_override = true
		if has_override:
			mesh = mesh.duplicate()
			for s in src.mesh.get_surface_count():
				var om: Material = src.get_surface_override_material(s)
				if om != null:
					mesh.surface_set_material(s, om)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = transforms.size()
		for i in transforms.size():
			mm.set_instance_transform(i, transforms[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.custom_aabb = AABB(Vector3(-30, -2, -110), Vector3(60, 45, 125))
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)
	for mkey in merge_groups:
		var merged := MeshInstance3D.new()
		merged.mesh = merge_groups[mkey]["st"].commit()
		merged.set_surface_override_material(0, merge_groups[mkey]["mat"])
		merged.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(merged)
	# 无人机/远景飞行器零件按材质合并（整体移动，相对静止）
	if mission != null and mission.drone != null:
		_merge_primitives_under(mission.drone)
	if vehicle != null:
		_merge_primitives_under(vehicle)

func _merge_primitives_under(root_node: Node3D) -> void:
	var groups := {}
	var stack: Array = [root_node]
	var parts: Array = []
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is MeshInstance3D and n.visible:
			parts.append(n)
	for mi in parts:
		var node := mi as MeshInstance3D
		if node.mesh == null or not (node.mesh is PrimitiveMesh):
			continue
		var mat: Material = node.get_surface_override_material(0)
		if mat == null:
			mat = node.mesh.surface_get_material(0)
		var mkey := _mat_key(mat)
		if not groups.has(mkey):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			groups[mkey] = {"st": st, "mat": mat}
		var local: Transform3D = root_node.global_transform.affine_inverse() \
			* node.global_transform
		groups[mkey]["st"].append_from(node.mesh, 0, local)
		node.visible = false
	for mkey in groups:
		var merged := MeshInstance3D.new()
		merged.mesh = groups[mkey]["st"].commit()
		merged.set_surface_override_material(0, groups[mkey]["mat"])
		merged.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root_node.add_child(merged)

var _decimate_cache := {}
func _decimate(mesh: Mesh) -> Mesh:
	## 顶点聚类减面：网格吸附合并顶点，>2500 面的静态道具压到约 1/6。
	if _decimate_cache.has(mesh.get_instance_id()):
		return _decimate_cache[mesh.get_instance_id()]
	var total := 0
	for s in mesh.get_surface_count():
		var idx: PackedInt32Array = mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX]
		total += idx.size() / 3
	if total <= 2500:
		_decimate_cache[mesh.get_instance_id()] = mesh
		return mesh
	var aabb := mesh.get_aabb()
	var cell: float = maxf(aabb.size.x, maxf(aabb.size.y, aabb.size.z)) / 20.0
	var out := ArrayMesh.new()
	for s in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var uvs: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		if idx.is_empty():
			idx.resize(verts.size())
			for i in verts.size():
				idx[i] = i
		var remap := {}
		var nv := PackedVector3Array()
		var nn := PackedVector3Array()
		var nu := PackedVector2Array()
		var vmap := PackedInt32Array()
		vmap.resize(verts.size())
		for i in verts.size():
			var k := Vector3i((verts[i] / cell).floor())
			if remap.has(k):
				vmap[i] = remap[k]
			else:
				remap[k] = nv.size()
				vmap[i] = nv.size()
				nv.append(verts[i])
				nn.append(norms[i] if i < norms.size() else Vector3.UP)
				nu.append(uvs[i] if i < uvs.size() else Vector2.ZERO)
		var ni := PackedInt32Array()
		for t in range(0, idx.size(), 3):
			var a := vmap[idx[t]]
			var b := vmap[idx[t + 1]]
			var c := vmap[idx[t + 2]]
			if a != b and b != c and a != c:
				ni.append_array([a, b, c])
		var na := []
		na.resize(Mesh.ARRAY_MAX)
		na[Mesh.ARRAY_VERTEX] = nv
		na[Mesh.ARRAY_NORMAL] = nn
		na[Mesh.ARRAY_TEX_UV] = nu
		na[Mesh.ARRAY_INDEX] = ni
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, na)
		out.surface_set_material(s, mesh.surface_get_material(s))
	_decimate_cache[mesh.get_instance_id()] = out
	return out

func _build_player() -> void:
	player = CharacterBody3D.new()
	player.position = Vector3(0.4, 0.1, -1.5)
	player.collision_layer = 2
	player.collision_mask = 1
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new() # 仅碰撞体，不可见
	capsule.radius = 0.34
	capsule.height = 1.75
	shape.shape = capsule
	shape.position.y = 0.9
	player.add_child(shape)
	var body: Node3D = load(CC0 + "character/street_runner.glb").instantiate()
	player.add_child(body)
	_tone_down_outfit(body)
	anim_player = _find_anim_player(body)
	add_child(player)
	# 过肩镜头：右肩偏移 + 景深
	camera_rig = Node3D.new()
	add_child(camera_rig)
	var spring := SpringArm3D.new()
	spring.spring_length = 5.4
	spring.position = Vector3(0.95, 1.72, 0)
	camera_rig.add_child(spring)
	camera = Camera3D.new()
	camera.fov = 55.0
	camera.far = 170.0
	camera.h_offset = 0.28 # 角色偏画面左侧，中间留给街景
	var attrs := CameraAttributesPractical.new()
	attrs.dof_blur_far_enabled = not is_android # 安卓关景深
	attrs.dof_blur_near_enabled = not is_android
	attrs.dof_blur_far_distance = 42.0
	attrs.dof_blur_far_transition = 14.0
	attrs.dof_blur_near_distance = 1.1
	attrs.dof_blur_near_transition = 0.7
	attrs.dof_blur_amount = 0.028
	attrs.exposure_sensitivity = 1.0
	camera.attributes = attrs
	spring.add_child(camera)
	_play_anim("Idle")

func _tone_down_outfit(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(i)
			if mat is StandardMaterial3D and "Outfit" in mat.resource_name:
				var copy := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
				copy.albedo_color = Color(0.68, 0.68, 0.72)
				mi.set_surface_override_material(i, copy)
	for child in node.get_children():
		_tone_down_outfit(child)

func _play_anim(keyword: String) -> void:
	if anim_player == null:
		return
	for anim_name in anim_player.get_animation_list():
		if keyword in anim_name and anim_player.current_animation != anim_name:
			anim_player.play(anim_name, 0.22)
			return

func _find_anim_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node
	for child in node.get_children():
		var found := _find_anim_player(child)
		if found != null:
			return found
	return null

func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null

# ---------- 雨 / 蒸汽 / 飞行器 ----------
func _build_atmosphere() -> void:
	var rain := GPUParticles3D.new()
	rain.amount = 275 if is_android else 1100 # 安卓雨粒子为桌面四分之一
	rain.lifetime = 0.9
	rain.position = Vector3(0, 13, -25)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(7, 0.5, 27)
	pm.direction = Vector3(-0.12, -1, 0.03)
	pm.spread = 2.0
	pm.initial_velocity_min = 13.0
	pm.initial_velocity_max = 17.0
	pm.gravity = Vector3.ZERO
	pm.scale_min = 0.7
	pm.scale_max = 1.15
	rain.process_material = pm
	var drop := QuadMesh.new()
	drop.size = Vector2(0.0035, 0.22)
	var drop_mat := StandardMaterial3D.new()
	drop_mat.albedo_color = Color(0.62, 0.78, 1.0, 0.12)
	drop_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	drop_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	drop_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	drop.material = drop_mat
	rain.draw_pass_1 = drop
	add_child(rain)
	# 蒸汽
	for pos in [Vector3(-3.4, 0.3, -17), Vector3(3.5, 0.3, -36)]:
		var steam := GPUParticles3D.new()
		steam.amount = 13 if is_android else 26
		steam.lifetime = 3.2
		steam.position = pos
		var sm := ParticleProcessMaterial.new()
		sm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		sm.emission_sphere_radius = 0.35
		sm.direction = Vector3(0.15, 1, 0)
		sm.spread = 16.0
		sm.initial_velocity_min = 0.55
		sm.initial_velocity_max = 1.0
		sm.gravity = Vector3(0, 0.22, 0)
		sm.scale_min = 0.7
		sm.scale_max = 1.6
		sm.color = Color(0.75, 0.82, 0.95, 0.045)
		steam.process_material = sm
		var puff := QuadMesh.new()
		puff.size = Vector2(1.5, 1.5)
		var puff_mat := StandardMaterial3D.new()
		puff_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		puff_mat.albedo_color = Color(0.72, 0.8, 0.94, 0.1)
		puff_mat.albedo_texture = load("res://assets/alley/steam_soft.png")
		puff_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		puff_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		puff_mat.no_depth_test = false
		puff.material = puff_mat
		steam.draw_pass_1 = puff
		add_child(steam)
	# 远处飞行器
	vehicle = Node3D.new()
	var hull := _box(vehicle, Vector3(3.6, 0.55, 1.1), Vector3.ZERO,
		_pbr("metal_plate", Vector3.ONE, Color(0.3, 0.36, 0.5), 0.35, 0.8))
	hull.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_box(vehicle, Vector3(0.5, 0.18, 0.3), Vector3(1.9, 0, 0), _emissive(Color(1, 0.3, 0.3), 5.0))
	_box(vehicle, Vector3(0.5, 0.18, 0.3), Vector3(-1.9, 0, 0), _emissive(Color(0.3, 0.9, 1), 5.0))
	vehicle.position = Vector3(-38, 27, -78)
	add_child(vehicle)


# ---------- 制作名单（C 键开关） ----------
func _build_credits() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var hint := Label.new()
	hint.text = "C 制作名单"
	hint.visible = not DisplayServer.is_touchscreen_available() # 手机隐藏键盘提示
	hint.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	hint.position = Vector2(18, -96)
	hint.add_theme_font_size_override("font_size", 20)
	hint.add_theme_color_override("font_color", Color(0.75, 0.85, 1.0, 0.85))
	layer.add_child(hint)
	fps_label = Label.new()
	fps_label.position = Vector2(18, 12)
	fps_label.add_theme_font_size_override("font_size", 28)
	fps_label.add_theme_color_override("font_color", Color(0.55, 1.0, 0.65, 0.95))
	fps_label.text = "v%s FPS --" % BUILD_VERSION
	layer.add_child(fps_label)
	quality_btn = Button.new()
	quality_btn.text = "画质:流畅" if DisplayServer.is_touchscreen_available() else "画质:流畅(F10)"
	quality_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	quality_btn.position = Vector2(-264, 12)
	quality_btn.custom_minimum_size = Vector2(240, 76) # 手机按钮加大
	quality_btn.add_theme_font_size_override("font_size", 30)
	quality_btn.gui_input.connect(_quality_input) # 与其它按钮同一套触摸处理
	layer.add_child(quality_btn)
	credits_panel = PanelContainer.new()
	credits_panel.set_anchors_preset(Control.PRESET_CENTER)
	credits_panel.position = Vector2(-330, -230)
	credits_panel.size = Vector2(660, 460)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.03, 0.05, 0.1, 0.92)
	style.border_color = Color(0.2, 0.8, 0.95)
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(28)
	credits_panel.add_theme_stylebox_override("panel", style)
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", 21)
	label.add_theme_color_override("font_color", Color(0.9, 0.94, 1.0))
	label.text = "制作名单 Credits\n\n" \
		+ "主角 Street Runner：作者 vinish.dev\n" \
		+ "来源：https://vinish.dev/free-3d-models/premium-heroes-and-creatures\n" \
		+ "许可：CC BY 4.0（https://creativecommons.org/licenses/by/4.0/）\n\n" \
		+ "PBR 材质与道具（沥青、砖墙、变电箱、垃圾桶、纸箱等）：\n" \
		+ "Poly Haven，CC0 1.0（https://polyhaven.com）\n\n" \
		+ "动画库 Universal Animation Library：Quaternius，CC0 1.0\n\n" \
		+ "招牌文字、蒸汽、积水遮罩：本项目原创程序化生成。\n\n" \
		+ "《霓虹街区》原创开发中。" + ("" if DisplayServer.is_touchscreen_available() else "按 C 关闭。")
	credits_panel.add_child(label)
	credits_panel.visible = false
	layer.add_child(credits_panel)

var _quality_touch_id := -2
func _quality_input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		if e.pressed and _quality_touch_id == -2:
			_quality_touch_id = e.index
			_toggle_quality() # 按下触发一次
		elif not e.pressed and e.index == _quality_touch_id:
			_quality_touch_id = -2
	elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		_toggle_quality()

func _toggle_quality() -> void:
	quality_high = not quality_high
	var vp := get_viewport()
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR # 禁 FSR2，Compatibility 兼容
	vp.scaling_3d_scale = 1.0 if quality_high else 0.67
	dyn_scale = vp.scaling_3d_scale
	var suffix := "" if DisplayServer.is_touchscreen_available() else "(F10)"
	quality_btn.text = ("画质:高" if quality_high else "画质:流畅") + suffix

func _process(delta: float) -> void:
	if fps_label != null:
		fps_label.text = "v%s FPS %d" % [BUILD_VERSION, Engine.get_frames_per_second()]
	# 动态分辨率：流畅档下 FPS<50 降缩放，>58 升回，目标稳 60
	if not quality_high:
		_dyn_t += delta
		if _dyn_t > 0.5:
			_dyn_t = 0.0
			var fps := Engine.get_frames_per_second()
			var old := dyn_scale
			if fps < 50 and dyn_scale > 0.5:
				dyn_scale = maxf(0.5, dyn_scale - 0.05)
			elif fps > 58 and dyn_scale < 0.85:
				dyn_scale = minf(0.85, dyn_scale + 0.05)
			if dyn_scale != old:
				get_viewport().scaling_3d_scale = dyn_scale

func show_credits() -> void:
	if credits_panel != null:
		credits_panel.visible = true

# ---------- 输入 / 移动 / 存档复用 ----------
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or DisplayServer.get_name() == "headless"):
		yaw -= event.relative.x * 0.0026
		pitch = clampf(pitch - event.relative.y * 0.0022, -0.62, 0.5)
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F10:
		_toggle_quality()
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_C:
		credits_panel.visible = not credits_panel.visible
	if event.is_action_pressed("close_ui"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if event.is_action_pressed("save_game"):
		saver.save_game({"alley3d_pos": [player.position.x, player.position.y, player.position.z],
			"quests": quests.to_dict(), "mission": mission.to_dict()})
	if event.is_action_pressed("load_game"):
		var state := saver.load_game()
		if state.has("alley3d_pos"):
			var p: Array = state["alley3d_pos"]
			player.position = Vector3(p[0], p[1], p[2])
		if state.has("quests"):
			quests.from_dict(state["quests"])
		if state.has("mission"):
			mission.from_dict(state["mission"])

func _physics_process(delta: float) -> void:
	_time += delta
	if Input.is_key_pressed(KEY_BRACKETLEFT):
		yaw += delta * 2.2
	if Input.is_key_pressed(KEY_BRACKETRIGHT):
		yaw -= delta * 2.2
	var input_dir := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if touch_dir != Vector2.ZERO:
		input_dir = touch_dir
	if input_locked:
		input_dir = Vector2.ZERO
	if auto_walk:
		input_dir = Vector2(0, -1)
	var running := Input.is_action_pressed("run") or auto_walk or touch_dir.length() > 0.85
	if auto_tour:
		# 30 秒录屏脚本：走 10s → 跑 6s → 转向 2s → 走回 12s
		input_dir = Vector2(0, -1)
		if _time < 10.0:
			running = false
		elif _time < 16.0:
			running = true
		elif _time < 18.0:
			running = false
			yaw = lerp_angle(yaw, PI, delta * 1.6) # 平滑转向
		else:
			running = false
			yaw = PI
	var speed := (4.6 if running else 2.1) * move_speed_mult
	var basis_yaw := Basis(Vector3.UP, yaw)
	var dir := (basis_yaw * Vector3(input_dir.x, 0, input_dir.y))
	if dir.length() > 0.01:
		dir = dir.normalized()
		var target_yaw := atan2(dir.x, dir.z)
		player.rotation.y = lerp_angle(player.rotation.y, target_yaw, delta * 10.0)
	player.velocity.x = dir.x * speed * input_dir.length() + dash_velocity.x
	player.velocity.z = dir.z * speed * input_dir.length() + dash_velocity.z
	player.velocity.y -= 18.0 * delta
	player.move_and_slide()
	player.position.x = clampf(player.position.x, -3.9, 3.9)
	player.position.z = clampf(player.position.z, -50.5, 1.5)
	# 动画状态
	var h_speed := Vector2(player.velocity.x, player.velocity.z).length()
	var want := "Idle"
	if h_speed > 3.4:
		want = "Run"
	elif h_speed > 0.25:
		want = "Walk"
	_play_anim(want)
	# 过肩镜头跟随 + 轻微晃动
	bob_t += delta * (2.2 + h_speed * 1.5)
	var bob := sin(bob_t) * 0.016 * clampf(h_speed / 3.0, 0.0, 1.0)
	camera_rig.position = player.position + Vector3(0, bob, 0)
	camera_rig.rotation = Vector3(pitch, yaw, sin(_time * 0.6) * 0.0022)
	# 灯管闪烁与飞行器
	for entry in flicker_lights:
		var n := sin(_time * 47.0 + entry["seed"]) * sin(_time * 13.7 + entry["seed"])
		(entry["light"] as OmniLight3D).light_energy = entry["base"] * (0.55 if n > 0.86 else 1.0)
	if vehicle != null:
		vehicle.position.x += delta * 7.5
		if vehicle.position.x > 46.0:
			vehicle.position.x = -46.0
