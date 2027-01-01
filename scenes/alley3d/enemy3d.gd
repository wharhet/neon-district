extends CharacterBody3D
## 《带她回家》据点敌人：巡逻 / 警戒 / 追击射击 / 倒地。带动画人形模型由 mission.gd 注入。

var kind := "guard" # guard / boss
var display_name := "守卫"
var hp := 60.0
var max_hp := 60.0
var damage := 6.0
var fire_interval := 1.4
var hit_chance := 0.38
var patrol_points: Array = []
var mission: Node # mission.gd
var body: Node3D
var anim: AnimationPlayer
var state := "patrol" # patrol / alert / combat / search / dead / ko
var last_seen_pos := Vector3.ZERO
var lose_t := 0.0
var search_t := 0.0
var detect_meter := 0.0
var shoot_cd := 0.0
var patrol_idx := 0
var wait_t := 0.0
var strafe_dir := 1.0
var strafe_t := 0.0
var fall_t := 0.0
var home_pos := Vector3.ZERO
var home_yaw := 0.0
var flash_t := 0.0

func setup(p_mission: Node, p_kind: String, p_name: String, points: Array) -> void:
	mission = p_mission
	kind = p_kind
	display_name = p_name
	patrol_points = points
	if kind == "boss":
		hp = 170.0
		damage = 10.0
		fire_interval = 1.1
		hit_chance = 0.55
	max_hp = hp
	home_pos = position
	home_yaw = rotation.y

func reset_enemy() -> void:
	apply_state({"state": "patrol", "hp": max_hp, "pos": home_pos, "yaw": home_yaw,
		"detect": 0.0, "patrol_idx": 0})

func apply_state(d: Dictionary) -> void:
	## 读档/重置完整恢复：生死、血量、位置、朝向、状态、碰撞、倒地姿态。
	state = str(d.get("state", "patrol"))
	if state == "combat" or state == "search":
		state = "alert" # 读档后不保留永久仇恨，给玩家重新潜行机会
	hp = float(d.get("hp", max_hp))
	if is_down():
		hp = 0.0
	elif hp <= 0.0:
		hp = max_hp
	var raw_pos: Variant = d.get("pos", home_pos)
	position = raw_pos if raw_pos is Vector3 else Vector3(
		float(raw_pos[0]), float(raw_pos[1]), float(raw_pos[2])) if raw_pos is Array and raw_pos.size() == 3 else home_pos
	rotation.y = float(d.get("yaw", home_yaw))
	detect_meter = clampf(float(d.get("detect", 0.0)), 0.0, 0.9) if not is_down() else 0.0
	patrol_idx = int(d.get("patrol_idx", 0))
	lose_t = 0.0
	search_t = 0.0
	last_seen_pos = position
	velocity = Vector3.ZERO
	fall_t = 1.0 if is_down() else 0.0
	if body != null:
		body.rotation = Vector3(-PI / 2, 0, 0) if is_down() else Vector3.ZERO
		body.position = Vector3(0, 0.25, 0) if is_down() else Vector3.ZERO
	# 倒地敌人不挡子弹/不参与碰撞；存活恢复碰撞层 3（值 4）
	set_collision_layer_value(3, not is_down())
	visible = true

func to_dict() -> Dictionary:
	return {"state": state, "hp": hp, "pos": [position.x, position.y, position.z], "yaw": rotation.y,
		"detect": detect_meter, "patrol_idx": patrol_idx}

func is_down() -> bool:
	return state == "dead" or state == "ko"

func take_damage(amount: float) -> void:
	if is_down():
		return
	hp -= amount
	flash_t = 0.12
	if hp <= 0.0:
		state = "dead"
		set_collision_layer_value(3, false)
		mission.on_enemy_down(self, false)
	else:
		enter_combat()

func knockout() -> void:
	if is_down():
		return
	state = "ko"
	hp = 0.0
	set_collision_layer_value(3, false)
	mission.on_enemy_down(self, true)

func enter_combat() -> void:
	if is_down():
		return
	if state != "combat":
		state = "combat"
		detect_meter = 1.0
		lose_t = 0.0
		if mission != null and mission.get_player() != null:
			last_seen_pos = mission.get_player().global_position
		mission.on_detected(self)

func hear_noise(at: Vector3, radius: float) -> void:
	if is_down() or state == "combat":
		return
	if position.distance_to(at) < radius:
		state = "alert"
		last_seen_pos = at
		detect_meter = maxf(detect_meter, 0.65)

func _play(keyword: String) -> void:
	if anim == null:
		return
	for anim_name in anim.get_animation_list():
		if keyword in anim_name and anim.current_animation != anim_name:
			anim.play(anim_name, 0.2)
			return

func _can_see_player(player: Node3D, crouching: bool) -> float:
	## 返回侦测填充速率（0=看不见）。视野锥+距离+蹲行缩短+射线遮挡。
	var to_player := player.global_position + Vector3(0, 0.9, 0) - (global_position + Vector3(0, 1.55, 0))
	var dist := to_player.length()
	var sight := 13.0 if not crouching else 7.5
	if dist > sight:
		return 0.0
	var facing := global_transform.basis.z # 模型面朝 +Z
	var flat_to := Vector3(to_player.x, 0, to_player.z).normalized()
	var flat_facing := Vector3(facing.x, 0, facing.z).normalized()
	var dot := flat_facing.dot(flat_to)
	if dot < 0.35 and not (dist < 0.75 and dot > -0.2):
		return 0.0 # 约 140 度视野锥；正后方贴身潜行不被发现（击倒窗口）
	var query := PhysicsRayQueryParameters3D.create(
		global_position + Vector3(0, 1.55, 0),
		player.global_position + Vector3(0, 0.9, 0), 1 | 2, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty() and hit["collider"] != player:
		return 0.0
	var rate := lerpf(2.2, 0.55, clampf(dist / sight, 0.0, 1.0))
	if crouching:
		rate *= 0.55
	return rate

func _physics_process(delta: float) -> void:
	if mission == null:
		return
	if is_down():
		fall_t = minf(fall_t + delta * 2.4, 1.0)
		if body != null:
			body.rotation.x = -PI / 2 * fall_t
			body.position.y = 0.25 * fall_t
		velocity = Vector3.ZERO
		return
	fall_t = 0.0
	var player: Node3D = mission.get_player()
	if player == null or not mission.mission_active():
		_play("Idle")
		return
	shoot_cd -= delta
	flash_t -= delta
	if body != null:
		body.scale = Vector3.ONE * (1.04 if flash_t > 0.0 else 1.0) * (1.06 if kind == "boss" else 1.0)
	# 侦测
	var rate := _can_see_player(player, mission.player_crouching())
	if state == "combat":
		if rate > 0.0:
			last_seen_pos = player.global_position
			lose_t = 0.0
		else:
			lose_t += delta
			if lose_t >= 8.0: # 丢失视野 8 秒 -> 去最后目击位置搜索
				state = "search"
				search_t = 0.0
				detect_meter = 0.6
	elif state == "search":
		if rate > 0.0:
			detect_meter += rate * delta
			if detect_meter >= 1.0:
				enter_combat()
		else:
			detect_meter = maxf(0.35, detect_meter - delta * 0.1)
	else:
		if rate > 0.0:
			detect_meter += rate * delta
			if detect_meter >= 1.0:
				enter_combat()
			elif detect_meter > 0.25:
				state = "alert"
		else:
			detect_meter = maxf(0.0, detect_meter - delta * 0.35)
			if state == "alert" and detect_meter <= 0.05:
				state = "patrol"
	var move_dir := Vector3.ZERO
	var speed := 0.0
	var dist := global_position.distance_to(player.global_position)
	match state:
		"patrol":
			if patrol_points.size() > 0:
				patrol_idx = patrol_idx % patrol_points.size()
				var target: Vector3 = patrol_points[patrol_idx]
				var to := target - global_position
				to.y = 0
				if to.length() < 0.6:
					wait_t += delta
					if wait_t > 2.2:
						wait_t = 0.0
						patrol_idx = (patrol_idx + 1) % patrol_points.size()
				else:
					move_dir = to.normalized()
					speed = 1.35
		"alert":
			_face_toward(last_seen_pos, delta, 3.5)
		"search":
			var to_last := last_seen_pos - global_position
			to_last.y = 0
			if to_last.length() > 0.8:
				move_dir = to_last.normalized()
				speed = 2.2
				_face_toward(last_seen_pos, delta, 5.0)
			else:
				search_t += delta
				rotation.y += delta * 1.6 # 原地环视搜索
				if search_t >= 3.0: # 搜不到 -> 回巡逻，可重新潜行
					state = "patrol"
					detect_meter = 0.0
					lose_t = 0.0
		"combat":
			_face_toward(player.global_position if rate > 0.0 else last_seen_pos, delta, 7.0)
			strafe_t -= delta
			if strafe_t <= 0.0:
				strafe_t = randf_range(1.2, 2.4)
				strafe_dir = -strafe_dir
			var to_player := (player.global_position - global_position)
			to_player.y = 0
			to_player = to_player.normalized()
			if rate <= 0.0:
				var to_last := last_seen_pos - global_position
				to_last.y = 0
				if to_last.length() > 0.8:
					move_dir = to_last.normalized()
					speed = 2.7
			elif dist > 10.0:
				move_dir = to_player
				speed = 2.7
			elif dist < 4.5:
				move_dir = -to_player
				speed = 2.0
			else:
				move_dir = Vector3(-to_player.z, 0, to_player.x) * strafe_dir
				speed = 1.5
			# 射击
			if shoot_cd <= 0.0 and dist < 17.0 and _has_los(player):
				shoot_cd = fire_interval * randf_range(0.85, 1.2)
				mission.enemy_shoot(self, player)
	if move_dir != Vector3.ZERO and state == "patrol":
		_face_toward(global_position + move_dir, delta, 4.0)
	velocity.x = move_dir.x * speed
	velocity.z = move_dir.z * speed
	velocity.y -= 18.0 * delta
	move_and_slide()
	position.x = clampf(position.x, -3.9, 3.9)
	position.z = clampf(position.z, -51.0, 1.0)
	var h_speed := Vector2(velocity.x, velocity.z).length()
	if h_speed > 2.2:
		_play("Run")
	elif h_speed > 0.25:
		_play("Walk")
	else:
		_play("Idle")

func _has_los(player: Node3D) -> bool:
	var query := PhysicsRayQueryParameters3D.create(
		global_position + Vector3(0, 1.5, 0),
		player.global_position + Vector3(0, 1.0, 0), 1 | 2, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit.is_empty() or hit["collider"] == player

func _face_toward(target: Vector3, delta: float, turn_speed: float) -> void:
	var to := target - global_position
	if Vector2(to.x, to.z).length() < 0.05:
		return
	var target_yaw := atan2(to.x, to.z) # 模型面朝 +Z
	rotation.y = lerp_angle(rotation.y, target_yaw, delta * turn_speed)
