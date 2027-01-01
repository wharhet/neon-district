extends Node
## 3D 窄巷实机截图：三个机位（巷口过肩 / 中段摊位 / 巷尾变电箱）。
## 运行（需 Vulkan/Forward+）：godot --path . --resolution 1920x1080 res://tools/alley_shot.tscn

func _ready() -> void:
	var alley = load("res://scenes/alley3d/alley.tscn").instantiate()
	add_child(alley)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var shots := [
		[Vector3(0.4, 0.1, -0.5), 0.0, "alley_01_entrance.png"],
		[Vector3(-1.2, 0.1, -14.2), -0.38, "alley_02_stall.png"],
		[Vector3(-0.6, 0.1, -38.5), -0.42, "alley_03_transformer.png"],
	]
	for shot in shots:
		alley.player.position = shot[0]
		alley.player.rotation.y = PI + shot[1]
		alley.yaw = shot[1]
		alley.pitch = -0.1
		alley.auto_walk = true
		await get_tree().create_timer(1.15).timeout
		alley.auto_walk = false
		await get_tree().create_timer(0.4).timeout
		get_viewport().get_texture().get_image().save_png("res://docs/art/" + shot[2])
		print("saved ", shot[2])
	alley.player.position = Vector3(0.4, 0.1, -0.5)
	alley.yaw = 0.0
	alley.show_credits()
	await get_tree().create_timer(0.5).timeout
	get_viewport().get_texture().get_image().save_png("res://docs/art/credits.png")
	print("saved credits.png")
	get_tree().quit()
