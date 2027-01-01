class_name SaveManager
extends RefCounted
## 只负责 JSON 文件读写，不理解游戏规则。默认存档：user://neon_district_save.json

var save_path: String = "user://neon_district_save.json"

func save_game(state: Dictionary) -> bool:
	var f := FileAccess.open(save_path, FileAccess.WRITE)
	if f == null:
		push_warning("存档失败：无法打开 %s" % save_path)
		return false
	f.store_string(JSON.stringify(state, "\t"))
	f.close()
	return true

func load_game() -> Dictionary:
	if not FileAccess.file_exists(save_path):
		return {}
	var f := FileAccess.open(save_path, FileAccess.READ)
	if f == null:
		return {}
	var text := f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary:
		return parsed
	push_warning("读档失败：存档格式损坏")
	return {}

func has_save() -> bool:
	return FileAccess.file_exists(save_path)
