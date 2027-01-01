# 目录结构与模块接口

```
neon-district/
├─ project.godot            # Godot 4.3 工程、输入映射（键鼠/手柄）
├─ README.md
├─ docs/                    # 设计文档、模块接口、验收清单
├─ config/game_config.gd    # 全部可调数值（@export），不散落硬编码
├─ data/game_data.gd        # 分区/NPC/物品/敌人/地点的原创数据表
├─ scenes/main.tscn         # 唯一入口场景，节点由 Main 组装
├─ scripts/
│  ├─ main.gd               # 组装各模块、互动分发、任务推进衔接
│  ├─ world/world_builder.gd# 地图绘制、建筑碰撞、分块显隐、地标发现
│  ├─ player/player.gd      # 移动/奔跑/攻击/受伤/绘制
│  ├─ npc/npc.gd            # NPC 数据、昼夜位置与台词
│  ├─ quests/quest_manager.gd# 主线/支线状态机、目标文本与坐标
│  ├─ items/pickup.gd       # 可拾取物
│  ├─ enemies/enemy.gd      # 两类敌人的巡逻/追击/攻击/受击
│  ├─ systems/day_night.gd  # 游戏时钟、昼夜判定、环境色
│  ├─ systems/save_manager.gd# JSON 存档读写与序列化
│  └─ ui/hud.gd             # 对话框、任务追踪、地图、触控控件
└─ tests/run_tests.gd       # 无头自动测试（任务/收集/昼夜/存档往返）
```

## 模块接口（信号优先，低耦合）
- `GameConfig`（Node，@export 数值）：被 Main 读取后注入 Player/Enemy/DayNight，避免各模块自行硬编码。
- `WorldBuilder.build(parent, config) -> Dictionary`：生成分区地面、道路、建筑碰撞与分块；`update_chunks(player_pos)` 按距离显隐视觉分块；`landmarks` 提供发现判定数据。
- `Player`：`setup(config)`；信号 `health_changed(hp,max_hp)`、`died`；方法 `take_damage(amount)`、`heal_full()`；`attack_requested` 由 Main 转交敌人判定。
- `NPC.setup(data)`；`apply_time(is_night)` 切换位置/台词；`dialogue_for(quest_state) -> Array[String]`。
- `QuestManager`：纯状态机，不依赖场景节点。`talk_to(npc_id) -> Dictionary{changed,dialogue}`、`investigate_terminal()`、`collect(item_id) -> Dictionary`、`choose_ending(choice)`、`objective() -> Dictionary{text,pos}`、`to_dict()/from_dict(d)`。
- `Pickup.setup(data)`；信号 `collected(pickup)`。
- `Enemy.setup(data, config)`；信号 `defeated(enemy)`；`take_hit(damage, from_pos)`。
- `DayNight`：信号 `phase_changed(is_night)`；`advance(delta)`、`toggle_wait()`、`clock_text()`、`to_dict()/from_dict(d)`。
- `SaveManager.save_game(state) -> bool` / `load_game() -> Dictionary`：只负责 JSON 文件，不理解游戏规则。
- `HUD`：`show_dialogue(name, lines)`、`set_objective(text)`、`set_status(...)`、地图绘制数据由 Main 注入；信号 `marker_added(world_pos)`、`touch_move(vector)`、`touch_action(name)`。

## 分块加载说明
地图视觉元素按 800×800 px 分块（8×8 共 64 块）。Main 每 0.5 秒调用 `update_chunks`，仅显示玩家周围 2 块半径内的视觉分块；碰撞体数量有限（百余个）常驻，避免显隐导致穿墙。后续地图扩大时可将分块改为场景流式加载，接口不变。

## 各模块测试方法
- 任务/收集/昼夜/存档序列化：`godot --headless --path . --script tests/run_tests.gd`
- 场景启动与运行时报错：`godot --headless --path . --quit-after 180`
- 移动/碰撞/穿行、对话、地图、敌人绕行：按 docs/acceptance.md 手动清单在编辑器或导出包中验证。
- 触控/手柄：需真机验证（见验收清单“未验证”）。
