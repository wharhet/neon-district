extends SceneTree
## 本机渲染截图：正常运行状态，用触摸事件拖摇杆让角色走动后截取。
var _frames := 0
var _done := false
var _main: Node

func _initialize() -> void:
	var scene: PackedScene = load("res://scenes/main.tscn")
	_main = scene.instantiate()
	root.add_child(_main)

func _touch(index: int, pos: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = pos
	e.pressed = pressed
	Input.parse_input_event(e)

func _drag(index: int, pos: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = index
	e.position = pos
	Input.parse_input_event(e)

func _physics_process(_delta: float) -> bool:
	_frames += 1
	if _frames == 10:  # 按住摇杆向左上拖，角色正常走动
		_touch(0, Vector2(160, 540), true)
		_drag(0, Vector2(110, 470))
	if _frames == 100:
		_touch(0, Vector2(110, 470), false)
	return false

func _process(_delta: float) -> bool:
	if _frames >= 110 and not _done:
		_done = true
		print("player pos ", _main.player.position)
		var img := root.get_texture().get_image()
		img.save_png(OS.get_environment("SHOT_OUT"))
		print("saved ", img.get_size())
		return true
	return false
