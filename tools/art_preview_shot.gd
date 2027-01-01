extends Node
## 街角美术预览截图：同一街角停电/通电各一张（游戏内实际渲染）。
## 运行：xvfb-run godot --path . --resolution 1280x720 res://tools/art_preview_shot.tscn

func _ready() -> void:
	var preview = load("res://scenes/street_corner_preview.tscn").instantiate()
	add_child(preview)
	await get_tree().create_timer(1.2).timeout
	preview.set_powered(false)
	await get_tree().create_timer(0.6).timeout
	get_viewport().get_texture().get_image().save_png("res://docs/art/street_corner_blackout.png")
	preview.set_powered(true)
	await get_tree().create_timer(0.6).timeout
	get_viewport().get_texture().get_image().save_png("res://docs/art/street_corner_powered.png")
	print("art preview screenshots saved")
	get_tree().quit()
