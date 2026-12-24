# 996 Turbo（青金石蓝，NFS5 宽体版参考，无品牌标识）

所属项目：**reNFS**（车辆资产）

保时捷 996 Turbo 宽体版（NFS5 参考套件）的从零重建版本：程序化网格 + 程序化 PBR 材质，Blender 5.3 可编辑工程。**全车不含任何品牌标识**：车头无盾徽、车身无 PORSCHE / 911 / Turbo 字样、轮心盖为空白合金盘、无车牌文字、引擎盖光面无字。车漆采用 996 Turbo 发布期代表色「青金石蓝金属漆」（Lapis Blue Metallic）——原银色在棚拍灯下泛白，青金石蓝更能体现 996 宽体的曲面。

## 资产参数

| 项目 | 数值 |
|---|---|
| 尺寸（宽 × 长 × 高） | 1.952 × 4.467 × 1.275 m（Z 朝上，−Y 为车头，四轮落地 Z=0；参考 Turbo 包围盒 1.951 × 4.436 × 1.276 m） |
| 轴距 / 轮心 | 2.360 m；前轴 Y=−1.187（轮心高 0.315），后轴 Y=+1.173（轮心高 0.315）；轮心 X=±0.7420（前）/ ±0.7500（后） |
| 轮胎 | 前后 R 0.315 m；前宽 0.235 m、后宽 0.305 m（公路胎，4 条纵向排水沟槽）；轮距 1.484 / 1.500 m，胎壁外缘 1.719 / 1.805 m |
| 零件数 | 294（273 Mesh + 21 Curve），另有 4 个轮组 Empty 枢轴 |
| 三角面 | 150,446（273 个 Mesh）；21 个 Curve 转网格后全车 161,554 |
| 材质 | 33 个程序化 PBR 材质（全部被模型使用；另 1 个 `Studio_Cyclorama` 属影棚），无外部贴图/库依赖 |
| 配色 | 青金石蓝金属漆 `Paint_LapisBlue_Metallic`（metallic 0.80，清漆层 1.0）+ 黑色饰条 + 银轮辋 |
| 集合 | 13 个功能集合（车身、玻璃、饰条、空气动力、灯组、后视镜、轮组×4、内饰、底盘、排气、尾翼、前保险杠/前唇、扩散器）+ `STUDIO` 影棚 |
| UV | 暂未生成（进引擎要烘焙时按文档第 5.4 节展 UV） |
| 参考使用 | 建模阶段曾用 `reference/996` 做 LOD1 非 damaged 网格的轮廓/尺寸测量（Turbo 宽体套件；参考数据已移出仓库，重建不依赖）；未导入参考 OBJ/MTL/贴图 |

## 目录内容

| 路径 | 内容 |
|---|---|
| `source/Porsche_996_Turbo.blend` | 主工程（含影棚与 4 机位） |
| `source/scripts/` | 全部建模脚本（`build_996.py` 为入口） |
| `renders/` | 4 张 96-sample 验证渲染 + 四视图联系表 |
| `docs/README_GAME_ASSET.md` | 游戏接入说明：导出前处理、材质对照表、导出脚本、Unity/Unreal/Godot 速查、LOD 建议 |
| `docs/PARTS_MANIFEST.md` / `docs/parts_manifest.csv` | 逐对象零件清单 |
| `exports/` | 本仓库不保留空目录；游戏 GLB 由 `make vehicles` 导出到仓库根 `assets/vehicles/996_turbo/exports/` |

## 座舱人体工学（P0 修正 · 2026-12-22）

驾驶位按参考驾驶者（`source/vehicles/tools/ergonomics.py` 的 Dr_170 + 低矮车用短盔）解算后调整：

| 项 | 值 |
|---|---|
| 座椅偏移 | `SEAT_DY = -0.203` / `SEAT_DZ = -0.027`（定义在 `source/scripts/interior.py`） |
| 连带改动 | 无（仅座椅总成位移） |
| 修正后肩→腕 | 0.567 m（臂长硬上限 0.60，设计目标 ≤ 0.58） |
| 修正后头盔净空 | 0.030 m（要求 ≥ 0.03，F40 取物理极限 0.015） |
| 座椅框架 | 靠背高 0.610 → 0.741 m，靠背上沿高出参考驾驶者肩线 0.100 m，头枕中心落在头心下方 0.020 m（`SEAT_BACK_CZ / SEAT_BACK_H / SEAT_HEAD_OFFSET`） |
| 座舱视角渲染 | `source/vehicles/tools/render_cockpit.py`（相机按驾驶者眼位自动定位，俯角 12°、水平 FOV 90°） |

改动只影响车内：整车尺寸、三角面数、导出规格均未变；`renders/05_interior_driver_view.png` 已用上述脚本重渲。

```bash
# 座舱驾驶者视角渲染
/Applications/Blender.app/Contents/MacOS/Blender -b --python ../tools/render_cockpit.py -- --car 996_turbo
```


## 常用命令

完整重建（约 52 s，含 4 张渲染）：

```bash
cd source/vehicles/996_turbo
NFS996_STAGE=full NFS996_RENDER=1 NFS996_SAMPLES=96 \
  /Applications/Blender.app/Contents/MacOS/Blender -b --python source/scripts/build_996.py
```

只重建 `.blend` 与清单（约 1.4 s）：

```bash
cd source/vehicles/996_turbo
NFS996_STAGE=full /Applications/Blender.app/Contents/MacOS/Blender -b --python source/scripts/build_996.py
```

快速预览（4 张 20-sample 小图写入 `preview/`，不进仓库）：

```bash
cd source/vehicles/996_turbo
NFS996_STAGE=preview /Applications/Blender.app/Contents/MacOS/Blender -b --python source/scripts/build_996.py
```

游戏导出（删影棚 / 曲线转网格 / 应用变换 / 展 UV / 材质扁平化 / 导出 FBX+GLB）的完整脚本见 `docs/README_GAME_ASSET.md` 第 7.2 节（已实测，约 1.3 s）。
