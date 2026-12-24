# 大众桑塔纳 2003（普桑，无品牌标识）

所属项目：**reNFS**（车辆资产）

上海大众桑塔纳 2003 款（经典「普桑」，Passat B2 平台三厢轿车，2003 年改款）的从零重建版本：程序化网格 + 程序化 PBR 材质，Blender 5.3 可编辑工程。**全车不含任何品牌标识**：无车标/徽标、前格栅为空白横条（无 VW 标）、车身无 SANTANA / 上海大众 等字样、机盖与后备箱盖光面无字、轮心盖为空白银色圆盘、无车牌文字、无文字对象（FONT=0）。

> 本资产无对应原模型参考套件，仅按公开数据校准比例（4.546 × 1.710 × 1.427 m、轴距 2.548 m、前/后轮距 1.414 / 1.422 m、195/60 R14 轮胎、6J×14 钢轮毂），完全程序化建模。
>
> 车漆采用 2003 款可选色「魔力黑金属漆」（Magic Black Metallic）——普桑实车最常见颜色之一（白、黑、银灰），同时避开仓库已有机型使用的红（F40）、黄（GT1）、青金石蓝（996）、冷光银（Model Y）与白色；黑色前后环绕式保险杠 + 黑色防擦条 + 黑色后视镜为基本型特征。

## 资产参数

| 项目 | 数值 |
|---|---|
| 尺寸（宽 × 长 × 高） | 2.014 × 4.564 × 1.792 m（Z 朝上，−Y 为车头，四轮落地 Z=0；公开桑塔纳 2003 尺寸 1.710 × 4.546 × 1.427 m；宽不含后视镜、含后视镜 2.014 m；车壳漆面本体 1.710 × 4.400 m，黑色前后杠带外缘正好落在 ±2.273 m；长 +1.8 cm 来自前杠进气口/下护板与排气尾管，高 1.792 m 来自车顶天线（车顶本身 1.427 m）） |
| 车身主壳 | `Body_Shell` 1.710 × 4.400 × 0.775 m（Z 0.195…0.970）；车顶/立柱壳 `Canopy_RoofAndPillars` 1.626 × 2.400 × 0.527 m（顶高 1.427，Y −0.680…1.720） |
| 轴距 / 轮心 | 2.548 m；前轴 Y=−1.393（轮心高 0.295），后轴 Y=+1.155（轮心高 0.295）；轮心 X=±0.7070（前）/ ±0.7110（后） |
| 轮胎 | 四轮 R 0.295 m × 宽 0.195 m（195/60 R14 公路胎，带 4 条纵向排水沟槽与胎壁环）；轮距 1.414 / 1.422 m，胎壁外缘 1.609 / 1.617 m |
| 轮辋 | 6J×14 钢圈（R 0.178 m，`Rim_Steel_Painted`）+ 5 辐银色轮盖（空白中心盖）+ 打孔刹车盘（前 Ø0.280 / 后 Ø0.256）+ 灰色卡钳 |
| 零件数 | 259（237 Mesh + 22 Curve），另有 4 个轮组 Empty 枢轴 |
| 三角面 | 127,882（237 个 Mesh）；22 个 Curve 转网格后全车 141,330 |
| 材质 | 34 个程序化 PBR 材质（全部被模型使用；另 1 个 `Studio_Cyclorama` 属影棚），无外部贴图/库依赖 |
| 集合 | 11 个功能集合（车身、玻璃、饰条与密封、外饰件、灯组、后视镜、轮组×4、内饰、底盘护板、后包围/排气、前包围/格栅）+ `STUDIO` 影棚 |
| UV | 暂未生成（进引擎要烘焙时按文档第 5.4 节展 UV） |
| 配色 | 魔力黑金属漆 `Paint_MagicBlack_Metallic`（metallic 0.45，清漆层 1.0）+ 黑色前后环绕保险杠/防擦条/门把手/后视镜 + 银轮盖 + 深色玻璃 |

## 目录内容

| 路径 | 内容 |
|---|---|
| `source/Volkswagen_Santana_2003.blend` | 主工程（含影棚与 4 机位） |
| `source/scripts/` | 全部建模脚本（`build_santana.py` 为入口；`lib/studio/materials/body/details/wheels/interior.py` 为模块） |
| `renders/` | 4 张 96-sample 验证渲染 + 四视图联系表（`00_contact_sheet.jpg`，3200×1676） |
| `docs/README_GAME_ASSET.md` | 游戏接入说明：导出前处理、材质对照表、导出脚本、Unity/Unreal/Godot 速查、LOD 建议 |
| `docs/PARTS_MANIFEST.md` / `docs/parts_manifest.csv` | 逐对象零件清单 |
| `exports/` | 本仓库不保留空目录；游戏 GLB 由 `make vehicles` 导出到仓库根 `assets/vehicles/santana_2003/exports/` |

## 外观要点（2003 款普桑特征）

- **车头**：**全白组合大灯** ×2（深色底壳 / 内嵌双圆形镀铬反射碗 + 白色灯泡 / 透明外罩 + 外侧白色转向灯段）、空白黑色格栅（黑框 + 深色底 + 3 条横格栅条，中央无标）、黑色环绕式前保险杠（一体式杠带 + 深色下进气口）、黑色下护板、机盖缝。
- **车侧**：黑色防擦条（前翼子板 / 两门 / 后翼子板三段）、四门缝（前缝、B 柱中缝、后缝沿后轮拱、下缝）、**外拉式黑色门把手 ×4**、前翼子板**白色外罩侧转向灯**、双雨刷、黑色后视镜（底座/支臂/黑镜壳/黑边框/镜片）。
- **车顶**：平顶圆肩三厢车顶（实心涂装，无天窗）、黑色车顶滴水条、B 柱黑色饰条、**车顶后部中央天线**（2003 款位置标志）。
- **车尾**：矩形**红/白/琥珀三色尾灯** ×2（黑框 + 红灯罩 + 透明倒车灯 + 琥珀转向灯）+ 侧面包角红灯、黑色环绕式后保险杠 + 两侧红色反光条、左侧单出镀铬排气尾管、后备箱缝。
- **内饰**：左驾——深灰仪表台 + **银色组合仪表盘**（双圆表：车速表 / 转速表，红色指针）+ 中央出风口 / 收音机 / 三旋钮空调面板 + 手套箱、**四辐方向盘**（空白喇叭盖 + 左右拨杆）、5 速手动挡杆（挡把 + 防尘套）+ 机械手刹、前排双座椅（深色人造革侧翼 + 灰色花纹织物嵌片 + 头枕）、后排三座长椅（3 头枕）、门板（塑料卡 + 织物上饰 + 扶手 + **手摇窗摇柄**）、地毯、后搁物板、车内后视镜、顶衬。

## 座舱人体工学（P0 修正 · 2026-12-22）

驾驶位按参考驾驶者（`source/vehicles/tools/ergonomics.py` 的 Dr_170 + 低矮车用短盔）解算后调整：

| 项 | 值 |
|---|---|
| 座椅偏移 | `SEAT_DY = -0.125` / `SEAT_DZ = -0.027`（定义在 `source/scripts/interior.py`） |
| 连带改动 | 无（仅座椅总成位移） |
| 修正后肩→腕 | 0.534 m（臂长硬上限 0.60，设计目标 ≤ 0.58） |
| 修正后头盔净空 | 0.030 m（要求 ≥ 0.03，F40 取物理极限 0.015） |
| 座椅框架 | 靠背高 0.600 → 0.738 m，靠背上沿高出参考驾驶者肩线 0.100 m，头枕中心落在头心下方 0.020 m（`SEAT_BACK_CZ / SEAT_BACK_H / SEAT_HEAD_OFFSET`） |
| 座舱视角渲染 | `source/vehicles/tools/render_cockpit.py`（相机按驾驶者眼位自动定位，俯角 12°、水平 FOV 90°） |

改动只影响车内：整车尺寸、三角面数、导出规格均未变；`renders/05_interior_driver_view.png` 已用上述脚本重渲。

```bash
# 座舱驾驶者视角渲染
/Applications/Blender.app/Contents/MacOS/Blender -b --python ../tools/render_cockpit.py -- --car santana_2003
```


## 常用命令

完整重建（约 56 s，含 4 张渲染）：

```bash
cd source/vehicles/santana_2003
SAN_STAGE=full SAN_RENDER=1 SAN_SAMPLES=96 \
  /Applications/Blender.app/Contents/MacOS/Blender -b --python source/scripts/build_santana.py
```

只重建 `.blend` 与清单（约 1.7 s）：

```bash
cd source/vehicles/santana_2003
SAN_STAGE=full /Applications/Blender.app/Contents/MacOS/Blender -b --python source/scripts/build_santana.py
```

快速预览（4 张 20-sample 小图写入 `preview/`，不进仓库）：

```bash
cd source/vehicles/santana_2003
SAN_STAGE=preview /Applications/Blender.app/Contents/MacOS/Blender -b --python source/scripts/build_santana.py
```

游戏导出（删影棚 / 曲线转网格 / 应用变换 / 展 UV / 材质扁平化 / 导出 FBX+GLB）的完整脚本见 `docs/README_GAME_ASSET.md` 第 7.2 节（已实测，约 1.1 s）。
