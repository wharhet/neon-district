# 《霓虹街区》Neon District

原创俯视角 2D 开放世界探索游戏 · 第一阶段垂直切片（真人通关时长待试玩验证）。
赛博朋克夜间城市：栖光居民区、锈带工业区、沉市与废弃站台三区连续穿行，
主线二选一结局、四条收集支线、潜入取证小游戏、3 个室内场景、昼夜循环、地图标记与存档读档。

所有地名、角色、势力、物品与美术均为原创，美术为代码绘制，不含任何现有作品素材。

## 运行方式
需要 **Godot 4.3**（https://godotengine.org/download ，选 4.3-stable）。

1. 打开 Godot → Import → 选择本目录的 `project.godot`。
2. 按 F6/F5 运行（主场景 `scenes/main.tscn`）。

命令行运行（把 `godot` 换成你的 Godot 可执行文件路径）：
```bash
godot --path .
```

## 操作
| 操作 | 键位 |
|---|---|
| 移动 | WASD / 方向键 / 手柄左摇杆 / 触屏方向键 |
| 奔跑 | Shift / 手柄 B |
| 对话、拾取、调查 | E / 回车 / 手柄 A / 触屏「互动」 |
| 近战攻击 | J / 空格 / 鼠标左键（朝向鼠标）/ 手柄 X |
| 地图（点击地图加标记） | M / Tab / 手柄 Y |
| 在当前位置加标记 | B |
| 等待到昼/夜 | T |
| 存档 / 读档 | F5 / F9（手柄 Start 存档） |
| 关闭地图 | Esc |

## 玩法流程（剧透提示）
主线《熄灯的信号》：找岑姨 → 调查信号中继终端 → 潜入沉市破解 3 个取证节点（WASD/手柄十字键/触屏按钮按提示顺序输入，Esc/手柄B/取消按钮可退出）→
击败守卫队长回收稳压芯核 → 集齐 3 根灯塔保险丝 → **交给岑姨（结局 A）或洛九（结局 B）**。
支线 4 条：小灰的数据碎片、阿铆的旧式零件、面馆唐姐的热食包（在面馆室内）、米洛的喷罐，各 3 件。
栖光面馆、阿铆修理铺、沉市摊位区可进入室内；地图（M）上有黄色目标圈，点击或触屏点按地图可添加标记。奔跑消耗体力，力竭后需恢复。
敌人可绕行；被击倒会回到出生点，任务进度保留。洛九白天在沉市入口、夜里在废弃站台附近。

## 目录
见 `docs/modules.md`。设计文档 `docs/design.md`，验收清单 `docs/acceptance.md`。
数值集中在 `config/game_config.gd`（@export），数据表在 `data/game_data.gd`。

## 测试
```bash
godot --headless --path . --import          # 首次导入（生成类缓存）
godot --headless --path . --script tests/run_tests.gd    # 逻辑测试 42 项
godot --headless --path . res://tests/smoke_scene.tscn   # 场景冒烟测试 23 项
godot --headless --path . res://tests/playthrough_scene.tscn # 真实输入整合通关+计时 31 项
godot --headless --path . --quit-after 300               # 主场景启动无报错
```

## 已知问题 / 说明
- 美术为代码绘制的几何霓虹风占位，正式美术方向待确认。
- 三个分区本阶段开放穿行，以任务引导代替硬锁，避免切片卡关（待确认是否加门槛）。
- 天气系统未做（仅昼夜），避免第一阶段扩范围。
- 触控按钮与手柄映射已接入，但未经真机验证手感；触屏已禁用鼠标模拟，不会误触发攻击。
- 已按 A+C 扩充（内容扩充 + 移速 160/250 + 体力条），复测时长见 `docs/acceptance.md`。
- 存档位置：`user://neon_district_save.json`（Godot 用户目录）。

## 写实 3D 雨夜窄巷（当前主场景）
- 主场景已切换为 `scenes/alley3d/alley.tscn`：约 50 米雨夜窄巷，第三人称过肩视角，
  WASD 移动、鼠标转镜头、Shift 奔跑、F5/F9 存读档（复用任务/存档逻辑）。
- Godot 4.3 Forward+，PBR 材质与 CC0 道具/角色见 `assets/cc0/ASSETS.md`；
  原 2D 场景与测试保留（`scenes/main.tscn`）。
- 实机截图在 `docs/art/alley_*.png`，行走录屏 `docs/art/alley_walk.mp4`。
- 本机无独显，截图/录屏由 Mesa llvmpipe 软件 Vulkan 渲染；1080p60 需中端独显实测，未验证。
