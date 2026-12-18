# vehicles — 车模资产（来自 reNFS-assets）

本目录存放从上一级仓库 `../reNFS-assets` 导入的游戏车模。两辆车都是程序化建模的
可编辑 PBR 模型（无品牌标识），以 GLB 形式进项目，由 `scripts/core/car_model.gd`
在运行时加载。**车模唯一来源是 `../reNFS-assets`**：以后新增或替换车模也按同一
流程从那里导出 GLB，不在本仓库直接建模：

| 车型 | 游戏 id | 文件 | 来源 |
| --- | --- | --- | --- |
| 911 GT1（白色赛车版） | `gt1` | `911_gt1/exports/GT1_game.glb` | `reNFS-assets/assets/vehicles/911_gt1` |
| 996 Turbo（银色宽体版） | `996` | `996_turbo/exports/996_game.glb` | `reNFS-assets/assets/vehicles/996_turbo` |

GLB 保留了完整零件树（~290 个带名字的节点）：车身、玻璃、饰条、空气动力件、
灯组、后视镜、轮组×4（每个 `Wheel_xx_Root` 下 14 个零件）、内饰、底盘、排气、
尾翼、前唇、扩散器。后续做刹车灯 / 转向灯 / 卡钳 / 车门等细节时直接按节点名取用。

## 重新导出

源工程在隔壁仓库的 `source/*.blend`。改完模型后重新导出到本目录：

```bash
make vehicles          # 调用 Blender 跑 tools/export_vehicles.py（约 2 s）
# 源仓库不在 ../reNFS-assets 时可指定：
RENFS_ASSETS_DIR=/path/to/reNFS-assets make vehicles
```

导出脚本会删影棚、曲线转网格、应用旋转缩放、展 UV、压平程序化材质连线，然后
导出 GLB；不会改源 `.blend`。导出后跑一次 `godot --headless --path . --import`
让 Godot 重新导入 GLB。

## 加载约定（`scripts/core/car_model.gd`）

- glTF 是 +Z 车头、+Y 向上；进游戏时套一层 Y 轴 180° 的 wrapper，让车头朝 Godot
  车辆前进方向 −Z，零件名与层级不变。
- `Wheel_FL_Root` 等 4 个轮组子树拆出来挂在物理轮下（轮心归零、随 GEVP 滚动 /
  转向）；`Wheel_xx_BrakeCaliper` 留在车身下（卡钳不随轮转）。
- 轮组 L/R 按 Godot 车辆坐标重排（车头 −Z 时司机左侧为 −X），与 GEVP 的
  `front_left_wheel` / `front_right_wheel` 对齐。
- 车漆是名字以 `Paint_` 开头的材质（GT1：`Paint_White`；996 Turbo：
  `Paint_Silver_Metallic`）；换色改它们的 `albedo_color`，其它材质不动。
- 轮拱余量由 `tools/measure_arch_gaps.mjs` 直接读 GLB 量出，写进
  `generated/arch_gaps.json`（重建/改模型后要重跑）。
