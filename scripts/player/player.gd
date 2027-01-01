class_name Player
extends CharacterBody2D
## 玩家：移动/奔跑/近战请求/受伤。攻击命中判定由 Main 统一处理。

signal health_changed(hp: int, max_hp: int)
signal died
signal attack_requested(from_pos: Vector2, facing: Vector2)

var config: GameConfig
var health: int = 100
var facing: Vector2 = Vector2.DOWN
var touch_move: Vector2 = Vector2.ZERO
var stamina: float = 100.0
var _exhausted: bool = false
var controls_locked: bool = false
var _attack_cd: float = 0.0
var _walk_phase: float = 0.0
var _flash: float = 0.0

func setup(cfg: GameConfig) -> void:
	config = cfg
	health = cfg.player_max_health
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 18.0
	shape.shape = circle
	add_child(shape)
	var cam := Camera2D.new()
	cam.zoom = Vector2(0.95, 0.95)
	cam.position_smoothing_enabled = true
	cam.position_smoothing_speed = 6.0
	add_child(cam)
	cam.make_current()
	z_index = 10

func _physics_process(delta: float) -> void:
	_attack_cd = maxf(0.0, _attack_cd - delta)
	_flash = maxf(0.0, _flash - delta)
	if controls_locked:
		velocity = Vector2.ZERO
		move_and_slide()
		queue_redraw()
		return
	var dir := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if touch_move.length() > 0.15:
		dir = touch_move.normalized()
	var want_run := Input.is_action_pressed("run") and dir.length() > 0.1
	if _exhausted and stamina >= config.stamina_exhausted_until:
		_exhausted = false
	var running := want_run and not _exhausted and stamina > 0.0
	if running:
		stamina = maxf(0.0, stamina - config.stamina_drain_per_sec * delta)
		if stamina <= 0.0:
			_exhausted = true
	else:
		stamina = minf(config.stamina_max, stamina + config.stamina_regen_per_sec * delta)
	var speed := config.player_run_speed if running else config.player_speed
	velocity = dir * speed
	if dir.length() > 0.1:
		facing = dir.normalized()
		_walk_phase += delta * (14.0 if running else 10.0)
	move_and_slide()
	# 世界边界
	var limit := config.world_size_px() - 40.0
	if position.x > config.world_size_px():
		# 室内场景区（世界东侧独立房间）
		position.x = clampf(position.x, config.world_size_px() + 60.0, 8600.0)
		position.y = clampf(position.y, 40.0, 5200.0)
	else:
		position.x = clampf(position.x, 40.0, limit)
		position.y = clampf(position.y, 40.0, limit)
	queue_redraw()

func try_attack() -> void:
	if controls_locked or _attack_cd > 0.0:
		return
	_attack_cd = config.player_attack_cooldown
	attack_requested.emit(global_position, facing)
	queue_redraw()

func take_damage(amount: int) -> void:
	if health <= 0:
		return
	health = maxi(0, health - amount)
	_flash = 0.18
	health_changed.emit(health, config.player_max_health)
	if health == 0:
		died.emit()

func heal(amount: int) -> void:
	health = mini(config.player_max_health, health + amount)
	health_changed.emit(health, config.player_max_health)

func _draw() -> void:
	var bob := sin(_walk_phase) * 2.0
	var body := Color(0.15, 0.85, 0.95) if _flash <= 0.0 else Color(1, 0.3, 0.3)
	# 影子与霓虹光圈
	draw_circle(Vector2(0, 16), 20.0, Color(0, 0, 0, 0.35))
	draw_arc(Vector2.ZERO, 26.0, 0, TAU, 40, Color(0.2, 0.95, 1.0, 0.55), 2.0)
	# 身体（夹克）与头
	draw_circle(Vector2(0, bob * 0.4), 17.0, Color(0.08, 0.10, 0.18))
	draw_arc(Vector2(0, bob * 0.4), 17.0, 0, TAU, 32, body, 3.0)
	draw_circle(Vector2(0, -6 + bob * 0.4), 10.0, Color(0.92, 0.78, 0.66))
	# 朝向指示 / 武器
	var hand := facing * 20.0 + Vector2(0, bob * 0.4)
	draw_line(hand, hand + facing * 16.0, Color(1.0, 0.85, 0.25), 4.0)
	if _attack_cd > config.player_attack_cooldown - 0.14:
		var a := facing.angle()
		draw_arc(Vector2.ZERO, config.player_attack_range * 0.75, a - 0.7, a + 0.7, 24,
			Color(1.0, 0.85, 0.25, 0.8), 5.0)
