extends Node
## 性能探针：三机位测三角面/绘制调用（Compatibility 渲染）。
## 运行：godot --path . --rendering-driver opengl3 --resolution 1280x720 res://tools/perf_probe.tscn

func _ready() -> void:
	var alley = load("res://scenes/alley3d/alley.tscn").instantiate()
	alley.is_android = true # 按手机配置测（灯≤4、雨275、关特效）
	add_child(alley)
	# LOD 阈值由游戏 _optimize_mobile 设置
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var shots := [
		[Vector3(0.4, 0.1, -0.5), 0.0, "巷口"],
		[Vector3(-1.2, 0.1, -14.2), -0.38, "摊位"],
		[Vector3(-0.6, 0.1, -38.5), -0.42, "巷尾"],
	]
	for shot in shots:
		alley.player.position = shot[0]
		alley.player.rotation.y = PI + shot[1]
		alley.yaw = shot[1]
		alley.pitch = -0.1
		# 等几帧让剔除/LOD 稳定
		for i in 12:
			await get_tree().process_frame
		var prims := 0.0
		var draws := 0.0
		var objs := 0.0
		for i in 4:
			await get_tree().process_frame
			prims = maxf(prims, Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
			draws = maxf(draws, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
			objs = maxf(objs, Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
		print("PERF ", shot[2], " prims=", int(prims), " draws=", int(draws), " objs=", int(objs))
		get_viewport().get_texture().get_image().save_png("/tmp/perf_" + shot[2] + ".png")
	get_tree().quit()
