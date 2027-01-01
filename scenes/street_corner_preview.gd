extends Node2D
## 栖光居民区街角美术预览：同一街角停电/通电两套渲染。
## 像素素材由 tools/generate_pixel_art.py 脚本绘制（原创），地块32x32、角色32x48、整数2倍缩放。
## 用途：确认画风。偷电点城玩法在确认后接入现有主场景，本预览不改其他分区。

const SCALE := 2.0
const TILE := 64.0 # 32 * 2

var powered: bool = false
var _modulate: CanvasModulate
var _swappable: Array = [] # {sprite, off, on}
var _powered_only: Array = []
var _lights: Array = []
var _objective: Label
var _state_label: Label

func _tex(path: String) -> Texture2D:
	return load("res://assets/pixel/" + path)

func _sprite(path: String, pos: Vector2, parent: Node = null) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = _tex(path)
	s.position = pos
	s.scale = Vector2(SCALE, SCALE)
	s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	(parent if parent != null else self).add_child(s)
	return s

func _tile_atlas(index: int, col: int, row: int) -> Sprite2D:
	var s := Sprite2D.new()
	var atlas := AtlasTexture.new()
	atlas.atlas = _tex("tiles.png")
	atlas.region = Rect2(index * 32, 0, 32, 32)
	s.texture = atlas
	s.position = Vector2(col * TILE + TILE / 2, row * TILE + TILE / 2)
	s.scale = Vector2(SCALE, SCALE)
	s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(s)
	return s

func _swap(off_path: String, on_path: String, pos: Vector2) -> Sprite2D:
	var s := _sprite(off_path, pos)
	_swappable.append({"sprite": s, "off": _tex(off_path), "on": _tex(on_path)})
	return s

func _light(pos: Vector2, color: Color, energy: float, radius: float) -> PointLight2D:
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 1, 1, 1))
	grad.set_color(1, Color(1, 1, 1, 0))
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 256
	gt.height = 256
	var l := PointLight2D.new()
	l.texture = gt
	l.position = pos
	l.color = color
	l.energy = energy
	l.texture_scale = radius / 128.0
	add_child(l)
	_lights.append(l)
	return l

func _animated(sheet: String, pos: Vector2, anim: String) -> AnimatedSprite2D:
	var frames := SpriteFrames.new()
	var rows := {"idle": 0, "walk": 1, "attack": 2, "hurt": 3}
	for name in rows.keys():
		frames.add_animation(name)
		frames.set_animation_speed(name, 6.0)
		frames.set_animation_loop(name, true)
		for f in 4:
			var atlas := AtlasTexture.new()
			atlas.atlas = _tex(sheet)
			atlas.region = Rect2(f * 32, rows[name] * 48, 32, 48)
			frames.add_frame(name, atlas)
	var a := AnimatedSprite2D.new()
	a.sprite_frames = frames
	a.position = pos
	a.scale = Vector2(SCALE, SCALE)
	a.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(a)
	a.play(anim)
	return a

func _ready() -> void:
	_modulate = CanvasModulate.new()
	add_child(_modulate)
	_build_street()
	_build_characters()
	_build_rain()
	_build_hud()
	set_powered(false)

func _build_street() -> void:
	# 建筑立面（上三行）与窗户
	for col in 20:
		_tile_atlas(4, col, 0)
		_tile_atlas(6 if col % 3 == 1 else 4, col, 1)
		_tile_atlas(4, col, 2)
	# 店面：停电关门 / 通电开门
	_swap("shop_closed.png", "shop_open.png", Vector2(192, 138))
	_swap("shop_closed.png", "shop_open.png", Vector2(704, 138))
	# 招牌
	_swap("sign_pink_off.png", "sign_pink_on.png", Vector2(352, 128))
	_swap("sign_cyan_off.png", "sign_cyan_on.png", Vector2(864, 128))
	# 人行道与路面
	for col in 20:
		_tile_atlas(2, col, 3)
		_tile_atlas(2, col, 4)
		for row in range(5, 11):
			_tile_atlas(3 if col in [13, 14] and row >= 6 else 1, col, row)
	# 路面标线
	for col in range(0, 20, 2):
		var line := ColorRect.new()
		line.color = Color(0.9, 0.8, 0.4, 0.55)
		line.position = Vector2(col * TILE + 8, 8 * TILE + 30)
		line.size = Vector2(40, 5)
		add_child(line)
	# 水洼与倒影（通电时霓虹倒影，停电时只有冷蓝微光）
	for p in [Vector2(352, 470), Vector2(864, 520), Vector2(576, 620)]:
		var puddle := _tile_atlas(9, 0, 0)
		puddle.position = p
		puddle.scale = Vector2(4, 2)
	for spec in [["sign_pink_on.png", Vector2(352, 560)],
			["sign_cyan_on.png", Vector2(864, 610)],
			["lamp_on.png", Vector2(576, 690)]]:
		var refl := _sprite(spec[0], spec[1])
		refl.flip_v = true
		refl.modulate = Color(1, 1, 1, 0.16)
		refl.scale = Vector2(SCALE, SCALE * 0.55)
		_powered_only.append(refl)
	# 人行道道具：货箱、空调外机、海报墙
	for spec in [[Vector2(430, 300), Color(0.32, 0.26, 0.2)], [Vector2(462, 312), Color(0.26, 0.3, 0.38)],
			[Vector2(1010, 305), Color(0.3, 0.34, 0.42)]]:
		var crate := ColorRect.new()
		crate.color = spec[1]
		crate.position = spec[0]
		crate.size = Vector2(44, 36)
		add_child(crate)
	for spec in [[Vector2(120, 205), Color(0.9, 0.4, 0.7, 0.8)], [Vector2(985, 200), Color(0.3, 0.9, 1.0, 0.8)]]:
		var poster := ColorRect.new()
		poster.color = spec[1]
		poster.position = spec[0]
		poster.size = Vector2(30, 44)
		add_child(poster)
		_powered_only.append(poster)
	# 路灯与变电箱
	for x in [224.0, 576.0, 928.0]:
		_swap("lamp_off.png", "lamp_on.png", Vector2(x, 330))
		_light(Vector2(x, 250), Color(1.0, 0.72, 0.38), 1.5, 300.0)
	_light(Vector2(352, 128), Color(1.0, 0.4, 0.8), 1.2, 260.0)
	_light(Vector2(864, 128), Color(0.3, 0.9, 1.0), 1.2, 260.0)
	_swap("transformer_off.png", "transformer_on.png", Vector2(1130, 400))
	_light(Vector2(1130, 400), Color(0.3, 0.9, 1.0), 1.3, 240.0)
	_sprite("icon_cell.png", Vector2(1130, 300))

func _build_characters() -> void:
	# 阴影
	for p in [Vector2(520, 512), Vector2(790, 482), Vector2(300, 548), Vector2(740, 588)]:
		var sh := ColorRect.new()
		sh.color = Color(0, 0, 0, 0.35)
		sh.position = p - Vector2(26, 6)
		sh.size = Vector2(52, 12)
		add_child(sh)
	_animated("hero.png", Vector2(520, 462), "walk")
	_light(Vector2(545, 450), Color(0.3, 0.9, 1.0), 0.7, 130.0).set_meta("always", true)
	_animated("guard.png", Vector2(790, 432), "idle")
	_animated("drone.png", Vector2(950, 350), "idle")
	# 行人：通电后才出来
	for spec in [[Vector2(300, 498), false], [Vector2(740, 538), true]]:
		var frames := SpriteFrames.new()
		frames.add_animation("walk")
		frames.set_animation_speed("walk", 6.0)
		frames.set_animation_loop("walk", true)
		for f in 4:
			var atlas := AtlasTexture.new()
			atlas.atlas = _tex("pedestrian.png")
			atlas.region = Rect2(f * 32, 0, 32, 48)
			frames.add_frame("walk", atlas)
		var ped := AnimatedSprite2D.new()
		ped.sprite_frames = frames
		ped.position = spec[0]
		ped.scale = Vector2(SCALE, SCALE)
		ped.flip_h = spec[1]
		ped.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		add_child(ped)
		ped.play("walk")
		_powered_only.append(ped)

func _build_rain() -> void:
	var rain := CPUParticles2D.new()
	rain.amount = 650
	rain.texture = _tex("rain_drop.png")
	rain.lifetime = 0.85
	rain.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	rain.emission_rect_extents = Vector2(700, 10)
	rain.position = Vector2(640, -20)
	rain.direction = Vector2(-0.22, 1)
	rain.spread = 4.0
	rain.initial_velocity_min = 620.0
	rain.initial_velocity_max = 780.0
	rain.scale_amount_min = 1.0
	rain.scale_amount_max = 1.0
	rain.color = Color(0.65, 0.8, 1.0, 0.75)
	add_child(rain)

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var panel := ColorRect.new()
	panel.color = Color(0.04, 0.07, 0.14, 0.82)
	panel.position = Vector2(18, 16)
	panel.size = Vector2(430, 92)
	layer.add_child(panel)
	var border := ColorRect.new()
	border.color = Color(0.25, 0.9, 1.0, 0.9)
	border.position = Vector2(18, 16)
	border.size = Vector2(430, 3)
	layer.add_child(border)
	var portrait := TextureRect.new()
	portrait.texture = _tex("portrait_hero.png")
	portrait.position = Vector2(30, 28)
	portrait.size = Vector2(68, 68)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	layer.add_child(portrait)
	# 生命/体力条
	for spec in [[Vector2(112, 34), 240.0, Color(1.0, 0.38, 0.5)],
			[Vector2(112, 58), 180.0, Color(0.3, 0.95, 0.75)]]:
		var bg := ColorRect.new()
		bg.color = Color(0.1, 0.12, 0.22, 0.95)
		bg.position = spec[0]
		bg.size = Vector2(260, 15)
		layer.add_child(bg)
		var fg := ColorRect.new()
		fg.color = spec[2]
		fg.position = spec[0] + Vector2(2, 2)
		fg.size = Vector2(spec[1], 11)
		layer.add_child(fg)
	for i in 3:
		var icon := TextureRect.new()
		icon.texture = _tex("icon_cell.png")
		icon.position = Vector2(112 + i * 40, 78)
		icon.size = Vector2(28, 28)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		layer.add_child(icon)
	_objective = Label.new()
	_objective.position = Vector2(238, 80)
	_objective.add_theme_font_size_override("font_size", 21)
	_objective.add_theme_color_override("font_color", Color(1, 0.9, 0.65))
	layer.add_child(_objective)
	_state_label = Label.new()
	_state_label.position = Vector2(1010, 22)
	_state_label.add_theme_font_size_override("font_size", 30)
	layer.add_child(_state_label)

func set_powered(on: bool) -> void:
	powered = on
	for entry in _swappable:
		(entry["sprite"] as Sprite2D).texture = entry["on"] if on else entry["off"]
	for node in _powered_only:
		(node as CanvasItem).visible = on
	for l in _lights:
		(l as PointLight2D).visible = on or l.has_meta("always")
	_modulate.color = Color(0.96, 0.93, 1.0) if on else Color(0.42, 0.52, 0.82)
	if _objective != null:
		_objective.text = "守住变电箱！" if on else "抢电芯 0/3"
		_state_label.text = "通电" if on else "停电"
		_state_label.add_theme_color_override("font_color",
			Color(1.0, 0.78, 0.42) if on else Color(0.55, 0.7, 1.0))
