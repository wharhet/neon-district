class_name DayNight
extends Node
## 游戏时钟：hour 为 0–24 的浮点小时；昼夜判定与环境色在此统一计算。

signal phase_changed(is_night: bool)

var hour: float = 10.0
var day_length_seconds: float = 1080.0
var dawn_hour: float = 6.0
var dusk_hour: float = 18.0
var _was_night: bool = false

func setup(config: GameConfig) -> void:
	day_length_seconds = config.day_length_seconds
	dawn_hour = config.dawn_hour
	dusk_hour = config.dusk_hour
	hour = config.start_hour
	_was_night = is_night()

func is_night() -> bool:
	return hour < dawn_hour or hour >= dusk_hour

func advance(delta: float) -> void:
	hour = fmod(hour + delta * 24.0 / day_length_seconds, 24.0)
	var night := is_night()
	if night != _was_night:
		_was_night = night
		phase_changed.emit(night)

func toggle_wait() -> void:
	## 玩家按 T 等待：跳到下一个昼/夜分界之后。
	hour = 7.0 if is_night() else 19.0
	var night := is_night()
	if night != _was_night:
		_was_night = night
		phase_changed.emit(night)

func seconds_until_dusk() -> float:
	## 距离天黑（dusk_hour）的真实秒数；已入夜返回 0。
	if is_night():
		return 0.0
	return (dusk_hour - hour) * day_length_seconds / 24.0

func clock_text() -> String:
	var h := int(hour)
	var m := int((hour - float(h)) * 60.0)
	return "%02d:%02d %s" % [h, m, "夜" if is_night() else "昼"]

func ambient_color() -> Color:
	## 白天偏亮暖、夜里深蓝紫；黄昏/清晨平滑过渡。
	if hour >= 8.0 and hour < 16.0:
		return Color(0.92, 0.90, 0.95)
	if hour >= 16.0 and hour < 19.0:
		var t := (hour - 16.0) / 3.0
		return Color(0.92, 0.90, 0.95).lerp(Color(0.66, 0.64, 0.98), t)
	if hour >= 5.0 and hour < 8.0:
		var t := (hour - 5.0) / 3.0
		return Color(0.66, 0.64, 0.98).lerp(Color(0.92, 0.90, 0.95), t)
	return Color(0.66, 0.64, 0.98)

func to_dict() -> Dictionary:
	return {"hour": hour}

func from_dict(d: Dictionary) -> void:
	hour = float(d.get("hour", hour))
	_was_night = is_night()
