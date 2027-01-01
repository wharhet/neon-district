class_name Enemy
extends CharacterBody2D
## 两种敌对单位：drone（快、脆）/ guard（慢、耐打）。巡逻—追击—攻击，可绕行。

signal defeated(enemy: Enemy)

var enemy_id: String = ""
var kind: String = "drone"
var display_name: String = ""
var health: int = 40
var max_health: int = 40
var speed: float = 120.0
var damage: int = 8
var alive: bool = true
var target: Node2D = null
var config: GameConfig
var _home: Vector2
var _patrol: Vector2
var _to_patrol: bool = true
var _attack_cd: float = 0.0
var _flash: float = 0.0
var _phase: float = 0.0

func setup(data: Dictionary, cfg: GameConfig) -> void:
	config = cfg
	enemy_id = str(data["id"])
	kind = str(data["kind"])
	display_name = str(data["name"])
	position = data["pos"]
	_home = data["pos"]
	_patrol = data["patrol"]
	if kind == "drone":
		max_health = cfg.drone_health
		speed = cfg.drone_speed
		damage = cfg.drone_damage
	elif kind == "captain":
		max_health = cfg.captain_health
		speed = cfg.captain_speed
		damage = cfg.captain_damage
	else:
		max_health = cfg.guard_health
		speed = cfg.guard_speed
		damage = cfg.guard_damage
	health = max_health
	z_index = 9
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 16.0 if kind == "drone" else 22.0
	shape.shape = circle
	add_child(shape)

func _physics_process(delta: float) -> void:
	if not alive:
		return
	_attack_cd = maxf(0.0, _attack_cd - delta)
	_flash = maxf(0.0, _flash - delta)
	_phase += delta * 4.0
	var dest := _patrol if _to_patrol else _home
	var chasing := false
	if target != null and is_instance_valid(target):
		var dist := global_position.distance_to(target.global_position)
		if dist < config.enemy_sense_radius:
			chasing = true
			dest = target.global_position
			if dist < config.enemy_attack_range and _attack_cd <= 0.0:
				_attack_cd = config.enemy_attack_cooldown
				if target.has_method("take_damage"):
					target.take_damage(damage)
	var to_dest := dest - global_position
	if to_dest.length() < 24.0 and not chasing:
		_to_patrol = not _to_patrol
		velocity = Vector2.ZERO
	else:
		var sp := speed if chasing else speed * 0.45
		velocity = to_dest.normalized() * sp
	move_and_slide()
	queue_redraw()

func take_hit(amount: int, from_pos: Vector2) -> void:
	if not alive:
		return
	health -= amount
	_flash = 0.18
	# 击退
	global_position += (global_position - from_pos).normalized() * 26.0
	if health <= 0:
		_set_dead(true)
	queue_redraw()

func mark_defeated_silent() -> void:
	## 读档恢复已击败状态：不发 defeated 信号，避免重复发放击杀奖励。
	health = 0
	_set_dead(false)

func _set_dead(emit_signal: bool) -> void:
	alive = false
	visible = false
	set_physics_process(false)
	# 关闭碰撞，避免尸体挡路
	for child in get_children():
		if child is CollisionShape2D:
			(child as CollisionShape2D).set_deferred("disabled", true)
	if emit_signal:
		defeated.emit(self)

func revive() -> void:
	alive = true
	health = max_health
	visible = true
	position = _home
	set_physics_process(true)
	for child in get_children():
		if child is CollisionShape2D:
			(child as CollisionShape2D).set_deferred("disabled", false)
	queue_redraw()

func _draw() -> void:
	if not alive:
		return
	var hover := sin(_phase) * 3.0 if kind == "drone" else 0.0
	var main_col := Color(1.0, 0.30, 0.35) if _flash <= 0.0 else Color.WHITE
	draw_circle(Vector2(0, 16), 18.0, Color(0, 0, 0, 0.35))
	if kind == "drone":
		draw_circle(Vector2(0, hover), 15.0, Color(0.14, 0.10, 0.14))
		draw_arc(Vector2(0, hover), 15.0, 0, TAU, 28, main_col, 3.0)
		draw_circle(Vector2(0, hover), 6.0, main_col)
		for i in 4:
			var a := _phase * 2.0 + float(i) * PI / 2.0
			draw_line(Vector2(cos(a), sin(a)) * 14.0 + Vector2(0, hover),
				Vector2(cos(a), sin(a)) * 24.0 + Vector2(0, hover), main_col, 3.0)
	else:
		draw_rect(Rect2(-22, -26, 44, 48), Color(0.16, 0.12, 0.10))
		draw_rect(Rect2(-22, -26, 44, 48), main_col, false, 3.0)
		draw_circle(Vector2(0, -10), 8.0, main_col)
		draw_rect(Rect2(-16, 6, 32, 6), Color(1.0, 0.55, 0.2))
	# 血条
	if health < max_health:
		var w := 44.0
		draw_rect(Rect2(-w / 2, -44, w, 6), Color(0, 0, 0, 0.6))
		draw_rect(Rect2(-w / 2, -44, w * float(health) / float(max_health), 6),
			Color(1.0, 0.35, 0.35))
	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(-70, 42), display_name, HORIZONTAL_ALIGNMENT_CENTER, 140, 13,
		Color(1, 0.75, 0.75, 0.9))
