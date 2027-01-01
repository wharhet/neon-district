class_name GameConfig
extends Node
## 全部可调数值集中于此（@export 暴露，可在编辑器中改），各模块只读取注入的配置。

@export_group("世界")
@export var world_size_meters: float = 400.0
@export var pixels_per_meter: float = 16.0
@export var chunk_size_px: float = 800.0
@export var chunk_view_radius: int = 2

@export_group("玩家")
@export var player_speed: float = 160.0
@export var player_run_speed: float = 250.0
@export var player_max_health: int = 100
@export var player_attack_damage: int = 45
@export var player_attack_range: float = 92.0
@export var player_attack_cooldown: float = 0.35
@export var interact_radius: float = 96.0
@export var stamina_max: float = 100.0
@export var stamina_drain_per_sec: float = 16.0 ## 奔跑消耗，约6秒跑空
@export var stamina_regen_per_sec: float = 20.0
@export var stamina_exhausted_until: float = 30.0 ## 力竭后恢复到此值才能再跑
@export var discover_radius: float = 280.0

@export_group("敌人")
@export var drone_health: int = 40
@export var drone_speed: float = 118.0
@export var drone_damage: int = 6
@export var guard_health: int = 110
@export var guard_speed: float = 82.0
@export var guard_damage: int = 10
@export var captain_health: int = 135
@export var captain_speed: float = 95.0
@export var captain_damage: int = 10
@export var enemy_sense_radius: float = 230.0
@export var enemy_lose_radius: float = 400.0
@export var enemy_attack_range: float = 58.0
@export var enemy_attack_cooldown: float = 1.2

@export_group("昼夜")
@export var day_length_seconds: float = 1080.0 ## 一昼夜真实秒数（18 分钟）
@export var start_hour: float = 10.0 ## 开局 10:00，距 18:00 天黑有 6 分钟
@export var dawn_hour: float = 6.0
@export var dusk_hour: float = 18.0

func world_size_px() -> float:
	return world_size_meters * pixels_per_meter
