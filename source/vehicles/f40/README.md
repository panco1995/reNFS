# 法拉利 F40（1987，无品牌标识）

所属项目：**reNFS**（车辆资产）

法拉利 F40（1987 年发表的中置 V8 楔形宽体超跑）的从零重建版本：程序化网格 + 程序化 PBR 材质，Blender 5.3 可编辑工程。**全车不含任何品牌标识**：无盾徽/车标、车身无 FERRARI / F40 字样、轮心盖为空白合金盘、无车牌文字、尾部黑色格栅面板无字、引擎盖光面无字。

> 本资产无对应原模型参考套件，仅按公开数据校准比例（4.358 × 1.972 × 1.124 m、轴距 2.450 m、前/后轮距 1.591 / 1.606 m），完全程序化建模。**车高是唯一偏离公开尺寸的一项**：温室顶棚为塞下参考驾驶者抬高了 0.105 m（整车高 1.122 → 1.227 m），详见下文「座舱人体工学」。

## 资产参数

| 项目 | 数值 |
|---|---|
| 尺寸（宽 × 长 × 高） | 1.978 × 4.440 × 1.227 m（Z 朝上，−Y 为车头，四轮落地 Z=0；公开 F40 尺寸 1.972 × 4.358 × 1.124 m；长度多约 8 cm 来自前唇与排气尾嘴；**高度多 10.3 cm 来自温室顶棚抬高**，见「座舱人体工学」） |
| 车身主壳 | 1.972 × 4.358 × 0.777 m（Z 0.101…0.879） |
| 轴距 / 轮心 | 2.450 m；前轴 Y=−1.230（轮心高 0.322），后轴 Y=+1.220（轮心高 0.333）；轮心 X=±0.7955（前）/ ±0.8030（后） |
| 轮胎 | 前 R 0.322 m / 后 R 0.333 m；前宽 0.235 m、后宽 0.335 m（公路胎，4 条纵向排水沟槽）；轮距 1.591 / 1.606 m，胎壁外缘 1.826 / 1.941 m |
| 轮辋 | 前 R 0.216 m / 后 R 0.220 m，5 粗辐星形轮辐 + 抛光轮唇 + 打孔刹车盘 + 红色卡钳 |
| 零件数 | 297（268 Mesh + 29 Curve），另有 4 个轮组 Empty 枢轴 |
| 三角面 | 145,666（268 个 Mesh）；29 个 Curve 转网格后全车 164,934 |
| 材质 | 32 个程序化 PBR 材质（全部被模型使用；另 1 个 `Studio_Cyclorama` 属影棚），无外部贴图/库依赖 |
| 集合 | 13 个功能集合（车身、玻璃、饰条、空气动力、灯组、后视镜、轮组×4、内饰、底盘、排气、尾翼、前保险杠/前唇、扩散器）+ `STUDIO` 影棚 |
| UV | 暂未生成（进引擎要烘焙时按文档第 5.4 节展 UV） |
| 配色 | Rosso Corsa 红金属漆 `Paint_RossoCorsa`（清漆层 1.0）+ 黑色饰条/进气格栅 + 银轮辋 |

## 目录内容

| 路径 | 内容 |
|---|---|
| `source/Ferrari_F40.blend` | 主工程（含影棚与 4 机位） |
| `source/scripts/` | 全部建模脚本（`build_f40.py` 为入口；`lib/studio/materials/body/details/wheels/interior.py` 为模块） |
| `renders/` | 4 张 96-sample 验证渲染 + 四视图联系表 |
| `docs/README_GAME_ASSET.md` | 游戏接入说明：导出前处理、材质对照表、导出脚本、Unity/Unreal/Godot 速查、LOD 建议 |
| `docs/PARTS_MANIFEST.md` / `docs/parts_manifest.csv` | 逐对象零件清单 |
| `exports/` | 本仓库不保留空目录；游戏 GLB 由 `make vehicles` 导出到仓库根 `assets/vehicles/f40/exports/` |

## 外观要点（F40 特征）

- **车头**：楔形鼻锥 + 翼子板顶面矩形透明罩大灯（罩内每侧双矩形灯组 + 镀铬圈），前保险杠中央宽进气 + 两侧小进气（黑框/深色网/横条），琥珀色侧标灯，黑色前唇。
- **车侧**：黑色侧裙、后轮前大侧进气口（框/网/双银叶片）、门缝/门把手、右后翼子板圆形油箱盖、双雨刷、车身同色方形后视镜。
- **车尾**：黑色横贯尾灯面板 + 4 圆尾灯（每侧 2 个，黑框/镀铬圈/红灯罩）+ 2 个透明倒车灯、中部纯黑网格（无字）、黑色下包围 + 扩散器斜坡 + 5 鳍片、**中置双出圆形排气**。
- **尾部上方**：引擎盖百叶格栅（黑框 + 深色网 + 11 片横叶）、**标志性高尾翼**（主翼 + 高大端板 + 双立柱 + 脚座）。
- **内饰**：左驾两座桶椅（黑皮革 + 炭灰 Alcantara 嵌片、一体头枕）、仪表台 + 双大表（速度/转速）+ 中控三小表（机油/水温/增压）、三辐方向盘、带镀铬槽板的挡杆 + 手刹、门板、后隔板、顶衬。

## 座舱人体工学（P0 修正 · 2026-12-22）

驾驶位按参考驾驶者（`source/vehicles/tools/ergonomics.py` 的 Dr_170 + 低矮车用短盔）解算后调整：

| 项 | 值 |
|---|---|
| 座椅偏移 | `SEAT_DY = -0.093` / `SEAT_DZ = -0.070`（定义在 `source/scripts/interior.py`） |
| 温室顶棚 | 冠线抬高 0.105 m（`body.py` `CANOPY_TABLE`，整车高 1.122 → 1.227 m）。原顶棚下参考驾驶者只能「坐在地板上」：座椅压到 14 cm 高、地板托盘只剩 3.5 cm，**掉到底盘护板（8.2 cm）以下** —— 护板从地毯和座椅滑轨里穿过去。抬高温室后座椅回到 28 cm、地板托盘回到 11.5 cm，护板下移到 6.2 cm，三者重新自洽 |
| 连带改动 | 地板托盘 / 传动隧道 / 中控台整体上移 0.084 m，门板与后隔板延伸对齐新地板；方向盘轮心后移 0.125 m（转向柱相应加长），保持肩→腕距离不变；底盘护板与侧梁下移 20 mm |
| 修正后肩→腕 | 0.548 m（臂长硬上限 0.60，设计目标 ≤ 0.58） |
| 修正后头盔净空 | 0.019 m（要求 ≥ 0.03，F40 取物理极限 0.015） |
| 座椅框架 | 靠背高 0.600 → 0.741 m，靠背上沿高出参考驾驶者肩线 0.100 m，头枕中心落在头心下方 0.020 m（`SEAT_BACK_CZ / SEAT_BACK_H / SEAT_HEAD_OFFSET`） |
| 座舱视角渲染 | `source/vehicles/tools/render_cockpit.py`（相机按驾驶者眼位自动定位，俯角 12°、水平 FOV 90°） |

除温室抬高外，改动只影响车内：轮距 / 轴距 / 三角面数 / 导出规格均未变；`renders/05_interior_driver_view.png` 已用上述脚本重渲。

```bash
# 座舱驾驶者视角渲染
/Applications/Blender.app/Contents/MacOS/Blender -b --python ../tools/render_cockpit.py -- --car f40
```


## 常用命令

完整重建（约 52 s，含 4 张渲染）：

```bash
cd source/vehicles/f40
F40_STAGE=full F40_RENDER=1 F40_SAMPLES=96 \
  /Applications/Blender.app/Contents/MacOS/Blender -b --python source/scripts/build_f40.py
```

只重建 `.blend` 与清单（约 1.5 s）：

```bash
cd source/vehicles/f40
F40_STAGE=full /Applications/Blender.app/Contents/MacOS/Blender -b --python source/scripts/build_f40.py
```

快速预览（4 张 20-sample 小图写入 `preview/`，不进仓库）：

```bash
cd source/vehicles/f40
F40_STAGE=preview /Applications/Blender.app/Contents/MacOS/Blender -b --python source/scripts/build_f40.py
```

游戏导出（删影棚 / 曲线转网格 / 应用变换 / 展 UV / 材质扁平化 / 导出 FBX+GLB）的完整脚本见 `docs/README_GAME_ASSET.md` 第 7.2 节（已实测，约 1.3 s）。
