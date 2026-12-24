# 911 GT1（速度黄，NFS5 赛车版参考，无品牌标识）

所属项目：**reNFS**（车辆资产）

保时捷 911 GT1 的从零重建版本：程序化网格 + 程序化 PBR 材质，Blender 5.3 可编辑工程。已移除全部品牌标识（车头无盾徽、前风挡遮阳条纯黑无字、尾翼碳纤维面平整无字）。车漆采用保时捷赛车「速度黄」（Speed Yellow）——原白色在无拉花前提下过于素净，速度黄最能衬托 GT1 的碳纤维前唇/侧裙/尾翼与宽体轮拱；建模阶段曾用 `reference/gt1` 做 LOD1 轮廓/尺寸测量（参考数据已移出仓库，重建不依赖）。

## 资产参数

| 项目 | 数值 |
|---|---|
| 尺寸（宽 × 长 × 高） | 2.071 × 4.883 × **1.271** m（Z 朝上，−Y 为车头，四轮落地 Z=0；**温室已抬高 0.25 m 以容纳驾驶员**，比 NFS5 参考包围盒高 0.196 m） |
| 轴距 / 轮心 | 2.625 m；前轴 Y=−1.280（轮心高 0.331），后轴 Y=+1.345（轮心高 0.340） |
| 零件数 | 286（270 Mesh + 16 Curve），另有 4 个轮组 Empty 枢轴 |
| 三角面 | 136,760（270 个 Mesh）；16 个 Curve 转网格后全车 146,428 |
| 材质 | 35 个程序化 PBR 材质，无外部贴图/库依赖 |
| 配色 | 速度黄 `Paint_SpeedYellow`（清漆层 1.0，roughness 0.20）+ 碳纤维前唇/侧裙/尾翼/百叶 + 银轮辋 |
| 集合 | 13 个功能集合（车身、玻璃、饰条、空气动力、灯组、后视镜、轮组×4、内饰、底盘、排气、尾翼、前唇、扩散器）+ `STUDIO` 影棚 |
| UV | 暂未生成（进引擎要烘焙时按文档第 5.4 节展 UV） |
| 参考使用 | 建模阶段曾用 `reference/gt1` 做 LOD1 轮廓/尺寸测量（参考数据已移出仓库，重建不依赖）；未使用 `reference/996` |

## 座舱人体工学（P0 修正 · 2026-12-22）

GT1 原本是 NFS5 风格化赛车：整车高 1.074 m、温室只有 0.33 m，坐垫面到顶棚仅 0.629 m，而戴盔驾驶者需要 0.90 m —— **头盔要穿出车顶 0.27 m**，任何成人驾驶者都坐不进去。

**决定与执行：抬高温室，GT1 也放驾驶员。**

| 项 | 值 |
|---|---|
| 温室改造 | `body.py` 的 `CANOPY_TABLE` 顶棚整体抬高 0.25 m（冠线峰值 0.996 → 1.246）；挡风玻璃根部、车尾、翼片不动 |
| 顶置风道 | `build_roof_scoop` 改为**相对顶棚构建**（冠线高度 + 偏移），进气口与两片导流片按开口尺寸重做，不再超出风道 |
| 座椅偏移 | `SEAT_DY = -0.257` / `SEAT_DZ = -0.077`（定义在 `source/scripts/interior.py`）；地板托盘 −0.040 |
| 连带改动 | 防滚架主环与安全带横杆按参考驾驶者肩线重定位；安全带肩带改从横杆过肩接到腰带扣 |
| 修正后肩→腕 | 0.539 / 0.540 m（臂长硬上限 0.60，设计目标 ≤ 0.58） |
| 修正后头盔净空 | **0.036** m（要求 ≥ 0.03） |
| 座椅框架 | 靠背高 0.620 → 0.742 m，靠背上沿高出参考驾驶者肩线 0.100 m，头枕中心落在头心下方 0.020 m |
| 整车高 | 1.074 → **1.271 m**（比 NFS5 参考 1.075 高 0.196 m，比真实 911 GT1 的 1.16 m 高 0.111 m） |
| 座舱视角渲染 | `source/vehicles/tools/render_cockpit.py`（相机按驾驶者眼位自动定位，俯角 12°、水平 FOV 90°） |

1.271 m 是当前车身比例下的物理下限：坐垫面离地板托盘只剩 0.157 m，再低就贴地，而驾驶者头顶需要坐垫面上方 0.93 m。要更矮的车顶只能牺牲坐姿高度（坐垫再降 100 mm 才到 1.20 m），代价是驾驶者几乎坐在地板上。

## 目录内容

| 路径 | 内容 |
|---|---|
| `source/Porsche_911_GT1.blend` | 主工程（含影棚与 4 机位） |
| `source/scripts/` | 全部建模脚本（`build_gt1.py` 为入口） |
| `renders/` | 4 张 96-sample 验证渲染 + 四视图联系表 |
| `docs/README_GAME_ASSET.md` | 游戏接入说明：导出前处理、材质对照表、导出脚本、Unity/Unreal/Godot 速查、LOD 建议 |
| `docs/PARTS_MANIFEST.md` / `docs/parts_manifest.csv` | 逐对象零件清单 |
| `exports/` | 本仓库不保留空目录；游戏 GLB 由 `make vehicles` 导出到仓库根 `assets/vehicles/911_gt1/exports/` |

## 常用命令

完整重建（约 60 s，含 4 张渲染）：

```bash
cd source/vehicles/911_gt1
GT1_STAGE=full GT1_RENDER=1 GT1_SAMPLES=96 \
  /Applications/Blender.app/Contents/MacOS/Blender -b --python source/scripts/build_gt1.py
```

只重建 `.blend` 与清单（约 1 s）：

```bash
cd source/vehicles/911_gt1
GT1_STAGE=full /Applications/Blender.app/Contents/MacOS/Blender -b --python source/scripts/build_gt1.py
```

游戏导出（删影棚 / 曲线转网格 / 应用变换 / 展 UV / 材质扁平化 / 导出 FBX+GLB）的完整脚本见 `docs/README_GAME_ASSET.md` 第 7.2 节。
