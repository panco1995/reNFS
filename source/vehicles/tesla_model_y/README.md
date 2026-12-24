# 特斯拉 Model Y（2020，无品牌标识）

所属项目：**reNFS**（车辆资产）

特斯拉 Model Y（2020 年紧凑型跨界纯电 SUV）的从零重建版本：程序化网格 + 程序化 PBR 材质，Blender 5.3 可编辑工程。**全车不含任何品牌标识**：无车标/徽标、车身无 TESLA / Model Y / Dual Motor 等字样、车头光面无字、尾门光面无字、轮心盖为空白合金盘、无车牌文字、无文字对象（FONT=0）。

> 本资产无对应原模型参考套件，仅按公开数据校准比例（4.750 × 1.921 × 1.624 m、轴距 2.890 m、前/后轮距 1.636 / 1.634 m、255/45 R19 轮胎），完全程序化建模。
>
> 车漆采用 2020 款原厂「冷光银金属漆」（Midnight Silver Metallic），在黑包围与全景玻璃车顶的映衬下对比最清晰。

## 资产参数

| 项目 | 数值 |
|---|---|
| 尺寸（宽 × 长 × 高） | 2.078 × 4.778 × 1.628 m（Z 朝上，−Y 为车头，四轮落地 Z=0；公开 Model Y 尺寸 1.921 × 4.750 × 1.624 m，宽不含后视镜、含后视镜约 2.129 m；本模型后视镜外缘 2.078 m，长度多约 3 cm 来自前唇与前保格栅、尾部倒车灯与扩散器嵌条，高度多 4 mm 来自全景玻璃车顶弧面） |
| 车身主壳 | 1.921 × 4.750 × 0.836 m（Z 0.184…1.020）；车顶/立柱壳 `Canopy_RoofAndPillars` 1.696 × 3.210 × 0.679 m（顶高 1.624） |
| 轴距 / 轮心 | 2.890 m；前轴 Y=−1.445（轮心高 0.356），后轴 Y=+1.445（轮心高 0.356）；轮心 X=±0.8180（前）/ ±0.8170（后） |
| 轮胎 | 四轮 R 0.356 m × 宽 0.255 m（255/45 R19 公路胎，带 4 条纵向排水沟槽与胎壁环）；轮距 1.636 / 1.634 m，胎壁外缘 1.891 / 1.889 m |
| 轮辋 | R 0.242 m，5 粗辐微扭空气动力学风格轮辐 + 抛光轮唇 + 打孔刹车盘 + 红色卡钳 |
| 零件数 | 220（198 Mesh + 22 Curve），另有 4 个轮组 Empty 枢轴 |
| 三角面 | 128,404（198 个 Mesh）；22 个 Curve 转网格后全车 140,180 |
| 材质 | 28 个程序化 PBR 材质（全部被模型使用；另 1 个 `Studio_Cyclorama` 属影棚），无外部贴图/库依赖 |
| 集合 | 11 个功能集合（车身、玻璃车顶/车窗、饰条与密封、空气动力与黑色包围、灯组、后视镜、轮组×4、内饰、底盘护板、后包围/扩散器、前包围/前唇）+ `STUDIO` 影棚 |
| UV | 暂未生成（进引擎要烘焙时按文档第 5.4 节展 UV） |
| 配色 | 冷光银金属漆 `Paint_MidnightSilver_Metallic`（metallic 0.72，清漆层 1.0）+ 黑色轮拱/侧裙/下包围饰板 + 银轮辋 + 全景黑玻璃车顶 |

## 目录内容

| 路径 | 内容 |
|---|---|
| `source/Tesla_Model_Y.blend` | 主工程（含影棚与 4 机位） |
| `source/scripts/` | 全部建模脚本（`build_model_y.py` 为入口；`lib/studio/materials/body/details/wheels/interior.py` 为模块） |
| `renders/` | 4 张 96-sample 验证渲染 + 四视图联系表（`00_contact_sheet.jpg`，3200×1676） |
| `docs/README_GAME_ASSET.md` | 游戏接入说明：导出前处理、材质对照表、导出脚本、Unity/Unreal/Godot 速查、LOD 建议 |
| `docs/PARTS_MANIFEST.md` / `docs/parts_manifest.csv` | 逐对象零件清单 |
| `exports/` | 本仓库不保留空目录；游戏 GLB 由 `make vehicles` 导出到仓库根 `assets/vehicles/tesla_model_y/exports/` |

## 外观要点（Model Y 特征）

- **车头**：封闭式前脸（纯电车无进气格栅、光面机盖）+ 两侧狭长上置头灯（深色底壳 / 透明罩 / 白色 LED 日行灯 / 双投射灯）、前保下方黑色横贯进气（黑框 + 深色网）、两侧竖向导流槽（黑框 + 深色网）、黑色前唇、机盖缝线。
- **车侧**：黑色轮拱饰板 ×4 + 黑色侧裙饰板、四门缝（前/后/下三边）、**隐藏式门把手 ×4**（贴合车身）、右后翼子板**充电口盖 + 缝线**、双雨刷、车身同色后视镜（底座/支臂/漆面镜壳/黑边框/镜片）。
- **车顶**：**全景玻璃车顶**（前风挡 → 玻璃车顶 → 后窗连续深色玻璃带 + 橡胶饰条）、B/C 柱黑色饰条、贴合尾门的黑色扰流唇（沿 canopy 曲面生成）。
- **车尾**：**贯穿式红色尾灯条**（黑框 + 红灯罩）+ 两侧环绕式尾灯（侧面包角）+ 2 个透明倒车灯、下包围黑色饰板 + 扩散器嵌条 + 两侧红色反光条、尾门缝。
- **内饰**：左驾极简——大尺寸悬浮中控屏（14° 后倾，深色玻璃带微发光）、贯穿式仪表台 + 银色饰条 + 出风口、三辐方向盘（双滚轮 + 按钮 + 左右拨杆）、高位中央通道（无线充电板 + 双杯架 + 扶手箱）、前排两张座椅（导轨/坐垫/靠背/侧翼/头枕）、后排三座长椅（3 头枕）、门板、顶衬、地毯、后备箱底板/侧饰板。

## 座舱人体工学（P0 修正 · 2026-12-22）

驾驶位按参考驾驶者（`source/vehicles/tools/ergonomics.py` 的 Dr_170 + 低矮车用短盔）解算后调整：

| 项 | 值 |
|---|---|
| 座椅偏移 | `SEAT_DY = -0.200` / `SEAT_DZ = 0.000`（定义在 `source/scripts/interior.py`） |
| 连带改动 | 轭式方向盘后移 0.183 m，转向柱加长至 0.443 m |
| 修正后肩→腕 | 0.566 m（臂长硬上限 0.60，设计目标 ≤ 0.58） |
| 修正后头盔净空 | 0.106 m（要求 ≥ 0.03，F40 取物理极限 0.015） |
| 座椅框架 | 靠背高 0.620 → 0.737 m，靠背上沿高出参考驾驶者肩线 0.100 m，头枕中心落在头心下方 0.020 m（`SEAT_BACK_CZ / SEAT_BACK_H / SEAT_HEAD_OFFSET`） |
| 座舱视角渲染 | `source/vehicles/tools/render_cockpit.py`（相机按驾驶者眼位自动定位，俯角 12°、水平 FOV 90°） |

改动只影响车内：整车尺寸、三角面数、导出规格均未变；`renders/05_interior_driver_view.png` 已用上述脚本重渲。

```bash
# 座舱驾驶者视角渲染
/Applications/Blender.app/Contents/MacOS/Blender -b --python ../tools/render_cockpit.py -- --car tesla_model_y
```


## 常用命令

完整重建（约 55 s，含 4 张渲染）：

```bash
cd source/vehicles/tesla_model_y
MY_STAGE=full MY_RENDER=1 MY_SAMPLES=96 \
  /Applications/Blender.app/Contents/MacOS/Blender -b --python source/scripts/build_model_y.py
```

只重建 `.blend` 与清单（约 1.5 s）：

```bash
cd source/vehicles/tesla_model_y
MY_STAGE=full /Applications/Blender.app/Contents/MacOS/Blender -b --python source/scripts/build_model_y.py
```

快速预览（4 张 20-sample 小图写入 `preview/`，不进仓库）：

```bash
cd source/vehicles/tesla_model_y
MY_STAGE=preview /Applications/Blender.app/Contents/MacOS/Blender -b --python source/scripts/build_model_y.py
```

游戏导出（删影棚 / 曲线转网格 / 应用变换 / 展 UV / 材质扁平化 / 导出 FBX+GLB）的完整脚本见 `docs/README_GAME_ASSET.md` 第 7.2 节（已实测，约 0.9 s）。
