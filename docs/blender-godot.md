# Blender 建模 ↔ Godot 关联约定

模型地图的**两端契约**：Blender 侧（`source/maps/<id>/scripts/*.py`）负责几何、材质名、顶点色数据通道、UV、碰撞网格和 `route.json`；Godot 侧负责按这些**名字和通道**换成写实材质、着色器和碰撞体。
glb 里只有纯色材质，一端的名字 / 通道对不上，另一端**不会报错**，只是悄悄退回纯色或算错权重 —— 所以这份文档写清楚哪些必须一致，做新地图 / 新物体时照这里扩展。

相关：[`assets/maps/README.md`](../assets/maps/README.md)（资产目录与做新地图步骤）、[`scripts/game/map_materials.gd`](../scripts/game/map_materials.gd)（材质表）、[`assets/textures/README.md`](../assets/textures/README.md)（贴图集）。

## 数据流

```
source/maps/<id>/scripts/*.py                          assets/maps/<id>/<id>.glb         Godot 运行时
  layout / track / terrain / water /                 （几何 + 纯色材质 +        ──►   MapAsset / RaceSession._build_map_from_model()
  flora / props / buildings / scene_setup             顶点色 + COL_* 碰撞）            ├─ MapMaterials.apply() 按材质名换 shader / 贴图
        │  make maps（build.py -- --save）                     ▲                      ├─ COL_* → 碰撞体（RoadBody / MapGroundBody）
        ▼                                                      │ glTF Y-up            └─ route.json → 出生点 / 通用标记门（起终点 + 检查点） / 小地图中心线
  <id>.glb + <id>.route.json + track_centerline.json ──────────┘
  verify.py（make map-check）只读交付文件做验收；test_model_map.gd（make test-map）验 Godot 侧加载结果
```

- `source/maps/.gdignore` 覆盖整个目录树，Godot 不扫描 Blender 源码 / `.blend`。
- 导出：`build.py::export_glb()` —— `export_yup=True`、`export_vertex_color="ACTIVE"`、`export_all_vertex_colors=True`、`export_extras=True`（`collision` 自定义属性走 glTF extras）、不导出相机 / 灯光 / 动画。

## 车辆资产（`source/vehicles` → `assets/vehicles`）

```
source/vehicles/<id>/source/*.blend                  assets/vehicles/<id>/exports/*_game.glb        Godot 运行时
  零件树（每个零件一个带语义名的对象）        ──►    完整零件树 + 扁平 Principled +        ──►   CarModel.build(glb, car_id)
  扁平材质（无贴图）                                KHR_materials_clearcoat 等扩展（无贴图）        ├─ 朝向 / 拆轮组 / 补清漆
        │  make vehicles（tools/export_vehicles.py）                                     ├─ 背面剔除（make solids 名单）+ 材质细节（flake / 织纹 / 车窗折射 shader）
        ▼                                                                                 ├─ 车牌印号（CarPlate，Plate_Front / Plate_Rear）
  assets/vehicles/<id>/exports/<Name>_game.glb  ──►                                     ├─ 按材质合并（_merge_scene）
                                                                                      ├─ 换车漆 / CarLights / CarInterior
  make solids（tools/measure_vehicle_solidity.py）→ generated/car_solid_materials.json ──┘
```

- **Blender 侧负责几何与命名**（零件名、材质名、principled 标量、清漆 / transmission 等 glTF 扩展）；**Godot 侧负责一切写实化与运行时动作**（清漆补回、背面剔除、合并、材质细节、车窗折射 shader、车牌印号、换色、灯光、方向盘 / 仪表），跟地图的「材质写实化一律留到 Godot 侧做」一致 —— 车模 GLB 里**没有贴图**。
- **按名取件的契约**（改名 / 挪零件前先查这张表；对不上不会报错，只是静默失效）：

| 节点名 | 谁用 | 约定 |
| --- | --- | --- |
| `Wheel_<FL\|FR\|RL\|RR>_Root`（子树）/ `_BrakeCaliper` / `_Tire` | `car_model.gd::_extract_wheel` | 4 个轮组根必须在；卡钳移到车身下（不随轮转）；`Tire` 用来量轮半径 / 胎宽，没有就退回整棵子树包围盒；左右按轮心 x 判，不看标签 |
| 灯组节点（`Headlight_*` / `TailLight_*` / `Taillight_*` / `Indicator_*` / `SideMarker_*` / `DRL_*` …） | `car_lights.gd::CAR_MAP` | 按车列通配模式分通道（headlight / headlight_soft / drl / red / reverse / indicator）；左右**按几何中心 x** 分，不看 `_L` / `_R` 标签。新增灯组零件 = 往对应车的通配表加一条 |
| `Interior_SteeringWheel*` / `Interior_Steering_Column` | `car_interior.gd` | 方向盘零件统一旋转（必须同父节点）；`_Rim` / `_Column` 精确名用来取轮心 / 转向柱轴 |
| `Interior_Gauge*_Face` / `_Needle` | `car_interior.gd` | `_Face` 取表盘中心 / 直径，`_Needle` 取针尖并每帧旋转；必须同名配对 |
| `Interior_Seat_[LR]_Cushion` / `_Backrest` | `car_interior.gd` | 推驾驶位眼点（座舱机位） |
| `Body_Shell` | `tools/test_paint.gd` | 门禁按名取它验「表面 0 是 Paint_ 材质」 |
| 材质名 `Paint_*` | `CarModel._collect_paint_materials` | 每车只此一类上漆材质；换色只改它的副本 |
| `Plate_Front` / `Plate_Rear` + 材质名 `Plate_Base` | `car_plate.gd` / `CarModel._apply_plate_texture` | 车牌本体是 440×140×10 mm 的白板 box（`details.py::build_plates`，中心 y = 该车最外表面 ± 11 mm，即 6 mm 间隙；z 按车型调）；`tools/export_vehicles.py` 4b 段按牌面矩形给 0..1 平面 UV（前牌 u 从车左→右，后牌 u 从车后视角左→右；v 在 glTF 导出后 Godot 顶 = 0），覆盖 smart UV。号码文字由 Godot 侧 `CarPlate` 印，GLB 保持无贴图；缺任一牌面 / UV / `Plate_Base` 名字 → `test_carmodel` 报错 |
| `Door_<L\|R>_Hinge`（子树） | `car_model.gd::_collect_doors` / `car_doors.gd` | 铰链是无旋转的空物体，位于门前缘；子树含门板 `Door_xx`、`DoorHandle_xx`、`DoorSeam_xx_Front / Rear / Bottom`。`CarModel` 合并车身时把整棵子树保持独立，`build()` 返回字典的 `doors` 给出 `{"L": Node3D, "R": Node3D}`；只有 F40 有（其余四车 `CarDoors.available()` 为 false）。开合 = 绕**竖直轴**（父空间）旋转，左门 −角 / 右门 +角 |

- **合并（`CarModel._merge_scene` / `_merge_wheel`）在 Godot 运行时做，不改 GLB**：上屏网格节点按材质合并后从数百降到几十（`make test-carmodel` 门禁验 ≤ 60 个），车身 draw call 相应大减。粒度由上面的契约决定：静态车身、内饰各 1 节点（按材质分 surface）；灯组按 **(通道集合 × 左右) × 材质** 各 1 节点、节点名沿用组里最短的源名字；轮组每轮 1 节点；表里「按名取件」的零件保持独立（`_keep_separate`）。内饰与灯组不投阴影。
- **可开关车门（`scripts/game/car_doors.gd`，`CarDoors`，2026-12-27 追加）**：只认 `Door_*_Hinge` 节点 —— `_collect_merge_groups(..., keep)` 遇到名字以 `Door_` 开头且以 `_Hinge` 结尾的节点时整棵子树 `child_keep = true`（不合并）；其余四车的 `DoorSeam_*` / `DoorHandle_*` 没有铰链父级，照旧并入静态车身，合并后节点数不受影响（`test_carmodel` 仍 ALL PASSED）。`CarDoors.build(doors)` 记下每个铰链的初始 `transform`；`toggle()` / `set_open(on)` 目标 0 / 62°（`OPEN_ANGLE_DEG`），`update(delta)` 按 `OPEN_SPEED_DEG = 190`°/s 用 `move_toward` 逼近并写回 `node.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(sign * angle)) * base.basis, base.origin)`（`SIDE_SIGN` 左 −1 / 右 +1）。`session.gd` 在 `_unhandled_input` 响应可改键动作 `doors`（`key_bindings.gd` `ACTIONS`，默认 **F**）并 toast `toast.doors_open / closed`，在 `_process` 推进 `doors.update(delta)`。`test_carmodel` 的 `_test_doors` 验：合并后铰链 / 门板 / 把手 / 门缝都在铰链下、`CarDoors.available()`、开满 fraction 1 且门板 AABB 位移 ≥ 0.05 m、关回 fraction 0 且 AABB 回原位。
- **背面剔除的名单是量出来的**：`make solids` 在 Blender 里 import 每份 GLB、焊掉 UV 接缝后逐个网格验 `BMEdge.is_manifold` + 绕序一致 + 有向体积 > 0，只有**五辆车里所有用它生成的网格都封闭**的材质才写进 `solid_materials`（`_apply_cull` 给它们 `CULL_BACK`，其余保持双面 —— GLB 里材质全是 `doubleSided`）。改了资产 / 新增材质后重跑 `make solids`；薄片件（玻璃、灯罩、格栅网、表盘贴片）永远进不了名单。
- **材质细节在 Godot 侧补**：GLB 里没有贴图，材质只有纯标量（`materials.py` 的 noise→roughness / bump 节点在 `export_vehicles.py` 第 5 步被压平，进 Godot 只剩纯色 + 一个标量粗糙度）。
  - **车漆清漆层**（`CarModel._apply_paint_finish`，每个 `Paint_*` 副本都走）：CPU 合成两张 256² 贴图 —— normal（橙皮纹 2.4 次/tile + 颗粒 5 次/tile 叠成一个高度场再转法线）与 roughness 乘倍率（颗粒噪声 → 金属漆 1±0.10 / 纯色漆 1±0.04），`normal_scale` 金属漆 0.28 / 纯色漆 0.20，物体空间三平面 `PAINT_TILE = 0.16 m`。纯色漆（原 `metallic < 0.3`：GT1 0.06 / F40 0.15）额外把 metallic 抬到 `SOLID_PAINT_METALLIC = 0.20`、roughness 收进 0.22–0.30，才接得住环境反射（原来漫反射吃满就是一片平色）。颗粒波长刻意留在 ~3 cm：11 次/tile 时追尾视角 aliasing 成一片蚂蚁纹。**`albedo_color` 不动** —— `test_paint` 按色板 / 原厂色严格比对。
  - **非车漆表面噪声**（`CarModel.SURFACE_NOISE` + `SURFACE_NOISE_MATERIALS`，`_apply_surface_noise_look`）：按材质名补程序化 roughness + normal，6 类（`rubber` 胎 / `disc` 刹车盘 / `plastic` 饰件 / `leather` 皮革 / `fabric` 绒面织物 / `brushed` 拉丝金属与轮辋），覆盖 16 个真实存在的材质名（`Tire_Rubber`、`Brake_Disc_Steel`、`Trim_Black_Plastic`、`Interior_Leather_Black`、`Interior_Alcantara_Charcoal`、`Rim_Silver` …），没列的保持原样。**遍历必须同时走车身 `scene_root` 和 `wheels`**：轮组在合并前已被 `_extract_wheel` 摘走，只走车身会漏掉 42 个表面。
  - **碳纤织纹**（`Carbon_Weave` / `Carbon_Matte`，目前只有 GT1）：2×2 斜纹的 albedo / roughness / normal，物体空间三平面 0.14 m（每格 ~1.8 cm，放大到追尾视角还能看出纹路），基色比原值稍提亮（哑光 `normal_scale 0.6` / 亮面 0.9）。其它车的黑色件是塑料（`Trim_Black_Plastic` / `Intake_Dark` 等），不加织纹。
  - **透明材质 specular**（`_apply_glass_specular`，兜底）：GLB 里剩下的透明 `StandardMaterial3D`（车窗、灯罩都已换成下面的折射 shader，当前五车没有剩余）把 `metallic_specular` 拉到 1.0，近似 GLB 的 `specularColorFactor` 1.6–1.7。
  - 贴图一律**物体空间三平面**（`uv1_triplanar`，`uv1_world_triplanar = false`）：世界空间会让花纹在车开动时游过车身。
  - 门禁：`make test-carmodel` 现在要求每个 `Paint_*` 都有 normal + roughness 贴图 / 物体空间三平面 / clearcoat / `metallic >= SOLID_PAINT_METALLIC`，且 16 个 `SURFACE_NOISE_MATERIALS` 命中材质都有 rough + normal 贴图。
- **影棚反射（`scripts/core/car_studio.gd`，`class_name CarStudio`）**：选车页 3D 预览（`car_3d_preview.gd`）和缩略图（`tools/render_art.gd`）共用同一张程序化 equirect 影棚全景（512×256 RGBF）：上亮下暗的影棚底色 + 地平线亮带 + 4 条 HDR 柔光箱（头顶长条 2.3 / 左前竖条 1.9 / 右前竖条 1.5 / 背后冷色轮廓 0.8），`Sky.radiance_size = 256`，进程内缓存一份；`CarStudio.apply(env)` 只设 `sky` 与 `reflected_light_source = SKY`（背景仍归调用方，两处都是透明底）。亮度调过一轮：初版过亮把车漆洗白，现值为调暗后版本。改参数后重渲缩略图：`godot --path . --script res://tools/render_art.gd`。
- **跟随车的反射探针（`session.gd::_build_car_probe` / `_place_car_probe` / `_update_car_probe`）**：`ReflectionProbe` 尺寸 `PROBE_SIZE = 16×10×18 m`（中心在车上 `PROBE_HEIGHT = 0.9`，`origin_offset (0, 0.4, 0)`，`blend_distance = 3.0`）、`UPDATE_ONCE`、`ambient_mode = AMBIENT_DISABLED`（环境光仍归 `Environment`，探针只管反射）、`box_projection = true`、不投阴影；挂在 `session` 下不挂车，盒轴保持世界对齐，车侧倾 / 俯仰不带着反射晃。车模（body + 4 轮组，`CarModel.set_render_layer`）与司机放独占的 `CarModel.CAR_RENDER_LAYER = 2`，探针 `cull_mask` 排除该层 —— 否则车会把自己内壳拍进反射。**`UPDATE_ONCE` 不会跟场景变化自动重拍**：车相对上次拍照点 ≥ 24 m，或已开动（≥ 2 m）且过了 1.2 s 时，靠**重新赋值 `probe.update_mode = UPDATE_ONCE`（同一个值）** 触发重拍；车停着不拍。该版本 `ReflectionProbe` 没有 `get_rid()`，`RenderingServer.reflection_probe_set_update_mode` 那条路不可用。
- **车窗换成反射/折射 shader（`scripts/game/car_glass.gdshader`，`CarModel._apply_glass_shader`）**：`Glass_Windscreen` / `Glass_Tinted_Auto` 两个材质按 `surface_override_material` 换成 `ShaderMaterial`（参数照搬原材质：`tint`=albedo_color、`opacity`=alpha、`roughness`、`specular`）。GLB 的 `KHR_materials_transmission` / `KHR_materials_ior` 在 `StandardMaterial3D` 上没有对应项，之前只能双面 alpha BLEND —— 背景按 `(1-alpha)` 混进来，反射也被 alpha 削掉。shader 跟 `water.gdshader` 一样拿屏幕纹理手动合成：透射 = 背景屏幕纹理按观察空间法线投影做小幅偏移（`refract 0.008` UV，薄玻璃只做轻微扭曲）× `(1-alpha)`，走 `EMISSION`；反射 / 高光交给引擎 PBR，`ALPHA = 1` 手动合成所以不再被 alpha 削弱；掠射角按菲涅尔把透射压掉。
  - **别按 1/距离放大折射偏移**：座舱机位里风挡离相机只有 0.3 m，`normal.xy / dist` 会把偏移放大到 0.2 UV，采到仪表盘 / 车身的像素（实测座舱 58% 像素变样）。
  - **灯罩换成 `scripts/game/car_lens.gdshader`（`CarModel._apply_lens_shader`）**：`Headlight_ClearLens` / `Indicator_Amber` 两个材质按 `surface_override_material` 换 `ShaderMaterial`（`LENS_MATERIALS` / `LENS_OPACITY` 透明罩 0.15、琥珀罩 0.45 / `LENS_REFRACT = 0.020` / `LENS_ALBEDO` 透明罩 0.03、琥珀罩 0.35）。原来灯罩是 alpha BLEND 的乳白罩 + `KHR_materials_transmission`，进 Godot 只剩半透明罩，后面的镀铬反光碗 / 投影灯芯被糊成白雾（GT1 前灯是两个蓝白气球）。shader 同样用屏幕纹理：透射 = 背景屏幕纹理按 `NORMAL.xy * refract` 偏移 × `(1 - opacity)`（掠射角再乘 `1 - 0.9 * fresnel^5`），走 `EMISSION`；`ALBEDO = tint * albedo_scale`（透明罩几乎为 0，透过去看反光碗；琥珀罩留 0.35，熄灯仍是一块琥珀罩）；`ALPHA = 1` 手动合成。`cull_back`（灯罩是闭合/朝外单面壳，避免背面二次采样屏幕）。
  - **灯罩点亮由 `CarLights` 写 uniform**：`car_lights.gd::_setup` 取 `mi.get_surface_override_material(s)` 优先（没有才用网格原材质），再 `duplicate()` —— `ShaderMaterial` 走 `emission_color`（Vector3）与 `emission_energy` 两个 uniform，`StandardMaterial3D`（尾灯等）仍走 `emission` / `emission_energy_multiplier`；`_zero_emission()` 灭灯把 shader 的 `emission_energy` 置 0。亮度和旧 alpha BLEND 对齐：shader 侧 `emission_scale = 原材质 albedo_color.a`（旧 BLEND 会乘 alpha），所以 `emission_energy` 直接给 `E_HEADLIGHT` / `E_INDICATOR` 的标称值。
  - 门禁（`tools/test_carmodel.gd`）：`ShaderMaterial` 分支按 shader 分流 —— `car_glass.gdshader` 走原校验，`car_lens.gdshader` 校验 `resource_name ∈ LENS_MATERIALS`、`opacity ∈ (0,1)`、`tint` / `albedo_scale` 已设、初始 `emission_energy == 0`；其余 shader 直接报错。
  - 实测（固定时序截图对比 P1）：座舱 mean 差 7.8（风挡略偏蓝、略暗）、影棚侧视 2.31% 像素有变化（玻璃反射更亮）、追尾视角 0.00%（车外远距离玻璃占比小）。
- **温室 / 格栅几何（第二批，2026-12-26；改的是 `source/vehicles/*/source/scripts/body.py` + `aero.py`/`details.py`/`materials.py`）**：
  - **风挡 A 柱**：五车统一 t 空间梯形 `ws_half_t(y) = lerp(WS_T_BASE 0.900, WS_T_TOP, p)`（GT1 0.635 / 996 0.655 / F40 0.620 / Model Y 0.745 / 桑塔纳 0.695，按「可见 A 柱 ≥ 60 mm 且风挡与侧窗玻璃不重叠」解算；F40 六视图重构后改为 `WS_T_BASE 0.820 / WS_T_TOP 0.580` + `WS_BASE_SWEEP 0.300` 弧形风挡底边，2026-12-27 下角修正再定为 `WS_T_BASE 0.950` + `WS_BASE_SWEEP 0.170 / WS_BASE_POW 2.4`，实测 0 重叠、最窄 A 柱 68 mm → 57 mm）。旧做法是「世界半宽 ÷ w(y) + `min(0.96x, …)` 截顶」，风挡根部一路外扩到温室肩部、跟侧窗玻璃叠在一起（GT1 是哪块固定 0.822 矩形，A 柱只剩 1 cm，玻璃重叠 434 个采样）。GT1 另补 `WS_Y0/WS_Y1` / `ws_half_t()` / `side_rear()`，玻璃、饰条、sunstrip 都跟梯形走。审计：可见柱宽 73–77 mm、玻璃重叠 0、洞口被玻璃全覆盖。
  - **洞口与饰条**：`canopy_hole` 按格心判定，边界抖动 ±半格（5–10 mm）。洞口原来比饰条线内缩 12–30 mm，抖动后的阶梯边会从饰条内侧透出来（透过玻璃看到锯齿）。现在洞口贴到饰条线（t 内缩 0.004、y 0.008），饰条管加粗（风挡 14–15 mm / 侧窗 12 mm / 后窗 12–13 mm），玻璃边缘齐到饰条线（Model Y、桑塔纳风挡玻璃原比洞口小 6–8 mm 已补齐）；顶棚 `canopy_hole_pad()` 洞口再放大 30 mm，顶棚边藏到蒙皮洞口后。
  - **细分**：车身 `nst` GT1 61→97 / 996·F40 71→101 / Model Y·桑塔纳 75→105；温室蒙皮 ny×nt 翻倍。
  - **格栅**：新材质 `Intake_Slat`（深枪灰缎面金属，metallic 0.82 / roughness 0.30 / coat 0.15）；前格栅叶片从「`Trim_Black`/`Carbon_Matte` 平面贴片（跟 `Intake_Dark` 网面同黑，等于一块黑贴片）」改成 `front_slat()` 的凸起叶片（圆角截面，叶片根部贴网面、顶面鼓出 13 mm）。GT1 机盖散热格栅 / 翼子板百叶 / 侧进气叶片、996 与 F40 发动机盖格栅叶片同步改用 `Intake_Slat`。F40 六视图重构后发动机百叶格栅移到后窗玻璃下方（`canopy_patch()`，y 0.580–0.950、9 片横叶；后甲板修复后延长到 y 0.580–1.340、19 片横叶），材质不变。
  - **F40 快背后窗与后甲板（同日追加）**：车壳后甲板原在 y≈1.0 拱成宽圆顶（顶 1.000）压过后窗（当时止于 y 0.974、冠线 0.990），从侧面像一块与玻璃不相干的鼓包。改为温室整段承担快背：`CANOPY_TABLE` 扩到 y 1.650（冠线 1.036 → 0.856 → 末三行 0.830 / 0.790 / 0.760 陡插甲板，末行收进壳内）、`REAR_GLASS_Y1` 0.974 → 1.440 + 圆角后缘 `rear_glass_y1(t) = 1.440 − 0.105·(|t|/0.86)^4`、`rear_fn` nv 22 → 40、`RearWindow_Trim` 后缘/两侧边跟 `rear_glass_y1(t)`、温室网格 `ny 128 → 172`（y −0.920 → 1.650，格距仍 ~15 mm）、`canopy_normal` 上界 0.999 → 1.649；`BODY_TABLE` 后段（y 0.85–1.45）降到玻璃边线以下 22–60 mm 的单调肩台（y 0.90–1.05 zc/zf 0.890/0.897 → 0.892/0.899，无鼓包），温室在甲板外只剩 3.5–5.3 cm 红色窗框带。教训：温室尾端若与车壳甲板几乎相切（差 1–4 mm）会在渲染里互相穿插出条纹，必须陡插；车壳若在 C 柱根部起一个比后续更高的脊，会在温室侧壁交点冒出尖角折痕，甲板应单调下降。审计：`RearWindow_Glass` 对 `Body_Shell` 由 18 对相交 → 0；侧视顶部轮廓 0.50–1.60 m 段与参考差 ≤ ±9 mm（之前 0.90–1.50 为 −8…−12 mm）；`make solids` F40 open objects 84 → 94（新增 10 片百叶）。
  - **格栅框不要越过前脸转折线（F40 / GT1 / 桑塔纳）**：`front_patch()` 是沿世界 −Y 偏移的贴片，法向间隙按偏移 × n.y 折算；框顶跨过「前脸转机盖 / 引擎盖前沿」的转折线后，顶排射线打到上斜面、网格弦切进 `Body_Shell`，渲染成框顶锯齿毛刺。三车格栅整体压到转折线以下（余量 7–8 mm）：F40 Frame z 0.228–0.344（高 168→116 mm；六视图重构后重测为 1.000 × 0.144 m @ z 0.158–0.302，顶边余量约 49 mm）、GT1 中央框 0.184–0.292（156→108 mm）、桑塔纳 `Front_Grille_Frame` 0.574–0.652（108→78 mm），Mesh / Slat 同步收在开口内。审计这类穿面要剔除零面积退化面后再用精确线段-三角形验证 —— 单跑 `BVHTree.overlap` 会被车身上的折叠面误报（GT1 侧进气实测 0 互穿，旧的 10 对/负 clearance 是假信号）。F40 重构后同样的弦切出现在格栅框的**圆角下缘**（鼻锥平面圆角 |x|>0.45 处表面后卷，0.8 mm 埋入）：中央格栅框 / 网 / 叶片整体外移 3 mm 后 0 互穿。
  - **F40 机盖风口 / 侧饰件 / 可开关车门（2026-12-27 追加）**：机盖三角风口从贴片 `HoodVent_L/R` 改成 `build_body_shell` 的精确布尔实切凹槽（`lib.py` 新增 `apply_boolean(..., operation, material_mode)`，此处 `"DIFFERENCE"` + `"TRANSFER"`，切面继承 `Intake_Dark`，深 26 mm；同时新增 `normalize_materials` 清掉未用 / 重复材质槽并重排 `material_index`，车漆始终留在槽 0 —— `test_paint` 的「`Body_Shell` 表面 0 是 Paint_」契约靠它保持），槽内每侧 4 根 `Intake_Slat` 横条 `HoodVent_xx_Slat_1..4`（条顶低于机盖面 4 mm、条底埋进槽底 6 mm）；侧面删除 `SideIntake_L/R_Frame / _Mesh`、`SideIntakeLower_L/R_Frame / _Mesh`、`SideMolding_L/R` 共 10 件（`Door_Seam` 因此进入全局封闭材质，`make solids` 可给背面剔除）。车门 `Door_L/R` = 切门前的车壳副本 ∩ 门轮廓棱柱（`"INTERSECT"` + `"TRANSFER"` `Trim_Black`；外皮保留车漆，切边与内侧面为 `Trim_Black`），挂在门前缘的竖直铰链空物体 `Door_L/R_Hinge`（无旋转）下，`DoorHandle_xx` 与门缝曲线同步改挂铰链；`Body_Shell` 用 `"DIFFERENCE"` 切出门洞（内壁 `Trim_Black`，x 0.700 处留整面深色内壁、不切穿到座舱，内饰门板保持静态）。`build_bvh()` 改为 `BVHTree.FromPolygons` 快照并在 `build_doors` 之前建立（切开后细节贴片仍按合拢外表面取 x）。游戏侧见上面「可开关车门」条。
- **车牌号在 Godot 侧印（`scripts/core/car_plate.gd`，`CarModel._apply_plate_texture`）**：号码取 `CarSpecs.CARS[car].plate`（8 字符 A-Z / 0-9 / 空格 / `-`，缺省 `RNFS 000`），用内置 5×7 点阵在 264×84 RGB8 图里画蓝底白字（2 px 深色包边 + 4 px 白边，`GLYPH_SCALE = 5`），`generate_mipmaps()`，再按 `surface_override_material` 换掉 `Plate_Base`。不用字体资源 / SubViewport —— headless 门禁里也能生成同一张贴图。材质 `resource_name` 保持 `Plate_Base`、roughness 0.38、metallic 0、`TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC`，按号码串缓存（`static var _cache`）；前 / 后牌共用同一份材质，合并后进 `Body_Static_Merged` 的一个 surface。`Plate_Base` 是封闭 box → 已进 `make solids` 名单。
- 重导车模后：`make import` → `make gaps` → `make solids` → `make test-carmodel test-camera test-paint test-suspension`。车牌位置改动后逐车拍前后特写目检（`tools/preview_built.gd` 自定义机位，车尾 +Z）。

## 材质名约定

**材质名就是两端的接口**。Blender 里用 `common.simple_material("Name", color, rough, metallic)` 建扁平 Principled 材质，Godot 侧 `MapMaterials` 按 `resource_name` 查表替换。

### 已接管（Godot 会换材质）

| glb 材质名 | Blender 侧来源 | Godot 处理 | 投影 / 贴图 |
| --- | --- | --- | --- |
| `Track_Asphalt` | `track.py`（`Track_Road` 沥青段） | `MATERIALS` → 贴图 PBR | 米制 UV（u=横向 m，v=沿路里程 m）· `asphalt_04` |
| `Track_Deck_Planks` | `track.py`（`Track_Road` 木桥段顶面） | `MATERIALS` | 米制 UV（tile 2.4×1.2 m）· `weathered_brown_planks`；只给顶面（侧面 lat 恒定、u 不变，用它会抽成竖条） |
| `Terrain_Sand` / `Terrain_Soil` / `Terrain_ReefRock` | `terrain.py`（`Terrain_Island_Seabed` 三个材质槽，按面分配） | 三层合成一个 `Terrain_Blend` 材质 → `terrain_blend.gdshader` | 三平面 · `dense_sand` / `park_dirt` / `coral_ground_02`，按 `masks` 顶点色 R/G 混合；另叠水位线湿沙带（压暗 + 降粗糙度）和水下焦散（两层移动等值线噪声，`caustic_noise` 运行时生成） |
| `Reef_Rock` | `props.py`（礁石） | `MATERIALS` | 三平面 1.6 m · `coral_ground_02` |
| `Timber` / `Timber_Dark` | `track.py`（桥栏杆 / 纵梁 + 边梁 / 桥桩 + 横梁 / 甲板侧面与底面） | `MATERIALS` | 三平面 · `weathered_brown_planks` |
| `Villa_Thatch` | `buildings.py`（茅草屋顶） | `MATERIALS` | 三平面 · `reed_roof_04` |
| `Palm_Trunk` | `flora.py` | `FOLIAGE["Palm_Trunk"]`（`"mat"` 指向 `MATERIALS` 同名项） | 三平面 0.9 m · `palm_bark` + 风摆 |
| `Palm_Frond` / `Palm_Coconut` / `Shrub_Leaf` / `Shrub_Stem` / `Tree_Leaf` / `Banana_Leaf` / `Banana_Stem` / `Pandanus_Leaf` / `Grass_Blade` | `flora.py` | `FOLIAGE`（纯色路径） | 无贴图：底色→叶尖色渐变 + 三平面噪声斑驳 + 风摆 + 逆光 + alpha 轮廓（按叶卡 UV `discard` 裁出叶形 / 锯齿 / 撕裂边，不用贴图；参数 `cut`）+ 叶片级细节（叶脉 `vein` / 枯边 `dry` / 每叶色相抖动 `hue`；树干 / 椰子 / 茎不写 = 关闭） |
| `Water_Lagoon` / `Water_Ocean` | `water.py`（`Water_Surface` 两个材质槽，按面分配） | `WATER` → `water.gdshader` (+ `WaterReflection` 平面反射纹理)；`CarSpecs.TRACKS[<id>]["water"]` 可按材质覆盖任意 `WATER` 键 | 无贴图：深度 RGB 吸收水色 / 4 层噪声法线（域扭曲 + 距离淡出）+ 解析远波 / 顶点位移波浪（`Wave` 权重）/ 平面反射 + Fresnel 天空 / 动态泡沫 + 浪尖白沫 / 运行时噪声 |
| `Barrier_Concrete` | `track.py`（维修区墙 `Barrier_PitWall`） | `MATERIALS` | 三平面 2.4 m · `concrete_wall_009` |
| `Kerb_Red` / `Kerb_White` | `track.py`（`Track_Kerbs`；红也用在维修区工具箱盖 / 抽屉拉手、气瓶、计时塔色带与信标 `Pit_GarageClutter` / `Pit_TimingTower`） | `MATERIALS`（同一张混凝土贴图乘红 / 白色；tint 压在混凝土中灰上做旧：红 (0.62, 0.17, 0.13)、白 (0.83, 0.81, 0.77)） | 三平面 1.0 m · `concrete_wall_009` |
| `Barrier_Steel` | `track.py`（护栏条带 + 立柱 + 门架桁架） | `NOISE`（噪声微变化，保留原色 / 金属度） | 三平面 0.8 m · 细颗粒 roughness 噪声 + 轻法线噪声 |
| `Barrier_TireWall` | `track.py`（轮胎墙黑色段；维修区门口轮胎堆 `Pit_TireStacks`） | `NOISE` | 三平面 0.9 m · 低频 roughness 噪声 + 法线噪声 |
| `Barrier_TireWall_Band` | `track.py`（轮胎墙白色段） | `NOISE`（`soft`） | 三平面 0.9 m · 同轮胎墙 + tint 压成旧白 |
| `Track_Paint` | `track.py`（路面边线 / 维修区车道 / 起跑线 `Track_StartLine` / 发车格 `Track_Markings` / 格号文字 `Track_SlotNum_*`） | `NOISE` | 三平面 1.2 m · 低频 roughness 噪声 + 轻法线噪声 |
| `Coral_Brain` / `Coral_Staghorn_*` / `Coral_Fan_*` | `props.py`（珊瑚） | `CORAL` → `coral.gdshader` | 无贴图：0 几何，花纹由网格局部坐标推出来（`cull_disabled` 双面）—— Brain 用 3D Voronoi 细胞边界做脑纹沟槽 + 细胞提亮；Fan 用方位角主肋（约 15 条）+ 径向细纹（扇面在局部 XZ 平面，见 `reef_kit.fan_mesh`）；Staghorn 用沿枝长的生长环纹 + 枝梢提亮；保留 glb 原色 / 粗糙度 / 金属度 |
| `Shell_Nacre` / `Shell_Nacre_Pink` / `Shell_Cowrie_Lip` | `props.py`（珠光贝壳面 / 宝螺唇） | `CORAL` → `coral.gdshader`（pattern 3） | 无贴图：视角相关 Fresnel 虹彩（EMISSION 叠加 + 微微染 albedo），保留原色 / 粗糙度 / 金属度 |
| `Shell_Conch` / `Shell_Scallop` / `Shell_Cowrie`（非珠光） | `props.py`（贝壳） | `NOISE`（`soft`） | 三平面 0.3–0.4 m · 保留原色 + 轻噪声 |
| `Fish_*` | `props.py`（鱼群，`reef_kit.school_mesh`） | `SWIM` → `reef_swim.gdshader` | 无贴图：`cull_disabled` 双面；顶点阶段整群绕实例本地原点 Y 轴慢转（`spin`）+ 上下浮动（`bob`）+ 摆尾（`wiggle`，由 `Swim` 顶点色解出的侧向轴驱动、`UV.x` 尾重）；保留 glb 原色 / 粗糙度 / 金属度 + 世界坐标明暗斑 |
| `Sign_Banner_White` / `Sign_Board_Black` / `Sign_Arrow_Yellow` / `Sign_Text_Black` / `Sign_Text_White` | `track_kit.build_signage` / `build_gantry` / `build_pit_building`（距离牌白板、箭头牌黑板 + 黄 chevron、距离数字与门牌文字） | `NOISE`（`soft`） | 三平面 0.9–1.1 m · 漆面磨损噪声 + 轻法线噪声（黑漆面 tint 微提亮，保留原色；`Sign_Banner_White` 不 tint —— 门架横幅 `banner.gdshader` 从它读底色 / 粗糙度） |
| `Pit_Wall` | `track.py`（`Pit_Building` 墙体；计时塔塔身 `Pit_TimingTower`） | `MATERIALS` | 三平面 2.4 m · `concrete_wall_009`（tint 提亮成白墙） |
| `Pit_Roof` | `track.py`（`Pit_Building` 屋顶板；屋顶空调机组风扇罩 / 百叶 `Pit_RoofUnits`） | `NOISE`（`soft`） | 三平面 2.0 m · 金属漆面噪声（metallic 0.25） |
| `Pit_GarageDoor` | `track.py`（`Pit_Building` 10 个卷帘门） | `NOISE`（`ribbed` 条纹档） | 三平面 1.2 m · 12 条板程序贴图（albedo 接缝暗 / roughness / 圆棱法线 ≈ 10 cm 一条） |
| `Pit_Glass` | `track.py`（`Pit_Building` 上层玻璃带；计时塔两块屏 `Pit_TimingScreen_01..02`） | `NOISE`（`soft`） | 三平面 2.0 m · 深蓝反射玻璃（metallic 0.55） |
| `Pit_Trim` | `track.py`（`Pit_Building` 腰线 / 雨棚 + 斜撑 / 玻璃竖梃 / 门框卷帘盒 / 屋顶收边与设备 / 落水管；维修区道具工具箱 / 气瓶阀帽 / 空调箱体与风叶 / 计时塔收边与天线 / 旗杆横臂 `Pit_GarageClutter` / `Pit_RoofUnits` / `Pit_TimingTower` / `Pit_Flags`） | `NOISE`（`steel`） | 三平面 0.9 m · 深色金属细颗粒噪声（metallic 0.55） |
| `Villa_Wall_Cladding` | `buildings.py`（`Villa_*` 木墙板） | `MATERIALS` | 三平面 1.4 m · `weathered_brown_planks` |
| `Villa_Door` | `buildings.py`（`Villa_*` 门） | `MATERIALS` | 三平面 1.0 m · `weathered_brown_planks`（深色木） |
| `Villa_Trim` | `buildings.py`（`Villa_*` 角柱 / 踢脚 / 檐口梁 / 窗框百叶 / 门框把手 / 檐下椽头 / 甲板收边 / 躺椅） | `MATERIALS` | 三平面 0.8 m · `weathered_brown_planks`（中深柚木色） |
| `Villa_Thatch_Dark` | `buildings.py`（`Villa_*` 屋脊卷 / 四道斜脊卷） | `MATERIALS` | 三平面 1.4 m · `reed_roof_04`（深色茅草） |
| `Villa_Glass` | `buildings.py`（`Villa_*` 窗） | `NOISE`（`soft`） | 三平面 1.0 m · 深蓝反射玻璃（metallic 0.52） |

### 未接管（保持 glb 纯色 + 原 roughness / metallic）

`Sign_*` 里只剩：门架横幅蓝 / 背（`Sign_Banner_Blue` / `Sign_Banner_Back`）和起步灯占位 `Sign_StartLight`（`Sign_Banner_Blue` 也用在维修区旗面 `Pit_Flags`，旗面与门牌一样是硬板，不挂 `banner.gdshader`）。海边道具的 `Prop_*`（`Prop_Boat_Hull` / `Prop_Boat_Trim` / `Prop_Kayak_Orange` / `Prop_Canvas_Red` / `Prop_Canvas_Cream` / `Prop_Buoy_Red` / `Prop_Buoy_White`，见 `lib/beach_kit.py`）同样保持 glb 纯色 —— 这些色值是设计 sRGB，在 `palette.py` 里按 `srgb=True` 先转线性再写进 Principled Base Color，这样 glTF / Godot 导入后（导入器再线性→sRGB）最终 albedo 正好等于设计色；其他已按线性调好的材质不加 `srgb`。

其余（横幅白 / 牌面黑 / 箭头黄 / 文字黑 / 文字白）已走 `NOISE`（见上表）。这些未接管材质在 `MapMaterials.apply()` 里只做一件事：关掉 `vertex_color_use_as_albedo`；门架横幅实例（`Sign_Gantry_*_Banner`）另外加 surface override → `banner.gdshader`（布面：上缘吊死、下缘放开的风浪 + 静态褶皱 / 布纹 / 接触阴影 / 透光；布纹 `weave` 和褶皱 `fold` 按布面像素足迹 `fwidth` 距离淡出，低频 `cloth_fold` 防远处白格细噪点；共享材质本身不改，维修区门牌 / 距离牌背板等硬板不受影响；布面底色 / 粗糙度从 `Sign_Banner_*` 材质读）；起步灯 `Sign_StartLight` 由 `scripts/game/start_lights.gd`（`StartLights`）按节点名逐盏挂 surface override 的发光材质（红 / 绿 / 灭），共享材质同样不改。

### 材质侧硬约束（`verify.py` 会挡）

- **前缀白名单**：材质名 `split("_")[0]` 必须在 `Track / Kerb / Barrier / Sign / Terrain / Water / Palm / Shrub / Tree / Banana / Pandanus / Grass / Coral / Fish / Shell / Reef / Timber / Pit / Villa / Prop` 里（`verify.py::material_names_prefixed`）。新前缀要同步改白名单。
- **只能扁平 Principled**：材质节点树里只允许 `ShaderNodeOutputMaterial` + `ShaderNodeBsdfPrincipled`（`flat_principled_materials`）—— 不加贴图、节点组、驱动、修改器。写实化一律留到 Godot 侧做。

## 顶点色数据通道

顶点色**不是颜色，是数据**。Blender 里用 `mesh_data(..., attrs={"属性名": N×4 数组})` 建 `FLOAT_COLOR` / `POINT` 域属性；`source/maps/lib/blender_kit.py` 会把唯一的属性设为 active（atoll 的 `common.py` 现在只是它的一层 shim）。glb 只导出 active 颜色属性 → Godot 里就是 `COLOR`。导出参数已含 `export_vertex_color="ACTIVE"` / `export_all_vertex_colors=True`。

| 属性名 | 用在哪 | 通道语义 | 生成位置 | Godot 读取 |
| --- | --- | --- | --- | --- |
| `masks` | `Terrain_Island_Seabed` | R = 礁石（reef）权重、G = 植被（veg）权重、B = 0、A = 1 | `terrain.py::build_terrain()`（`layout.terrain_info` 的 `reef` / `veg`，路边 verge 切掉 veg） | `terrain_blend.gdshader`：按 R/G 用 `smoothstep`（`veg_range` 0.25–0.60、`reef_range` 0.30–0.65）混合三层 |
| `Wind` | 全部植被共享 mesh（`Palm_*` / `Shrub_*` / `Tree_*` / `Banana_*` / `Pandanus_*` / `Grass_*`） | R = 摆动权重（叶尖 1、树干小）、G = 植株高度比例（顶点 z 归一化到 0–1）、B = 0、A = 1 | `flora_kit.plant_data()`（`col = [W, zf, 0, 1]`） | `foliage.gdshader`：位移 `COLOR.g * 0.12 + COLOR.r * (阵风 + 快抖)`；叶尖色混合用 `COLOR.r` |
| `Swim` | `Fish_School_*`（鱼群共享 mesh，`reef_kit.school_mesh`） | RGB = 每条鱼的侧向轴编码 `axis * 0.5 + 0.5`（解码 `COLOR.rgb * 2 - 1` 得单位轴；长度 ≈ 1）、A = 1；UV：u = 尾部权重 0 鼻→1 尾尖、v = 每条鱼相位（0..1） | `reef_kit.school_mesh()` 返回 `(V, F, uv, attrs)`，`props.py` 把 `uv=` / `attrs=` 传给 `mesh_data` | `reef_swim.gdshader` 顶点阶段：摆尾位移 `wiggle * u² * sin(rate * TIME + phase * TAU)` 沿侧向轴；整群绕本地原点 Y 轴慢转 + 上下浮动按实例原点相位 |

**UV 也是数据通道（只给叶卡用）**：`flora_kit` 给每张叶卡写 UV（u = 横向 0..1、v = 叶基 0 → 叶尖 1；菱形叶卡四角 / 脊点分别映射到 (0.5,0)/(0,0.5)/(0.5,0.5)/(1,0.5)/(0.5,1)，条带叶 u 横跨整条、v 沿叶长分段推进），树干 / 茎 / 椰子恒为 (0.5,0.5)。`foliage.gdshader` 用 `UV` 算叶片剪影：`|u-0.5|*2 > w(v)` 就 `discard`（`w` 按 `cut_shape` 取菱形剖面 `(1-2|v-0.5|)^cut_taper` 或条带剖面 `sin(πv)^cut_taper`，再乘锯齿 `1 - cut_serr * tooth(v)`），视距超 `cut_fade`（默认 90 m）关掉裁切避免远处闪烁。**新增叶材质必须给网格 UV**，全 0 会把整片叶子裁光（`test_model_map.gd` 查 `ARRAY_FORMAT_TEX_UV`）。鱼群 UV 另有语义（u = 尾部权重 0 鼻→1 尾尖、v = 每条鱼相位），`reef_swim.gdshader` 用来决定摆尾幅度和错相；`test_model_map.gd` 同样查 `Fish_School_*` 带 UV + `COLOR`。
| `Wave` | `Water_Surface` | R = 波幅权重（浅水 0 / 水道 1 / 加密块边缘渐隐到 0，粗网格恒 0）、G = B = 0、A = 1 | `water_kit.build_water()`（`detail` 矩形 + 地图 `weight(X, Y)` 浅水衰减回调） | `water.gdshader` 顶点阶段：位移 `VERTEX.y += geo_wave.x * wave_amp * COLOR.r`；片元用同一波梯度补法线 |

**Godot 端要注意**：

- glb 导入器默认把每个材质设成 `vertex_color_use_as_albedo = true`，B 通道 0 会把颜色乘没（地形发黑、棕榈发黄绿）。`MapMaterials.apply()` 第一遍统一关掉所有材质——**新增材质不用单独处理**。
- 读数据通道的自定义 shader 直接读 `COLOR`，不要依赖 albedo 乘色。

## UV 约定

| 生成方式 | UV 单位 | 用在哪 |
| --- | --- | --- |
| `track.py::ribbon()` | **米制**：u = 横向偏移（m，`u0` 起算；路缘 / 路肩接着路面宽度延续），v = 沿中心线的弧长 s（m） | `Track_Road`（沥青 / 桥面 / 边线）、`Track_Kerbs`、`Barrier_Guardrail`、`Barrier_TireWall`、`Barrier_PitWall`、桥栏杆 / 桥桩、`Track_PitLane` |
| `track.py::UVQ()` | 每块四边形 **0..1** 归一化 | `Track_Markings`（发车格）、`Track_StartLine`（起跑线）、门架 / 标牌牌面（`Sign_*`；门架横幅无文字，距离牌与维修区文字由 `_TEXT_JOBS` 按牌面 UV 生成） |
| `buildings.py` 手给四边形 | **米制**（`dx, dy` / `width, ln`） | 别墅平台 / 木栈道甲板（`Track_Deck_Planks`） |
| `lib/blender_kit.py::MB`（`box` / `cyl`） | **不生成 UV**（除非显式 `uvs=`） | 护栏立柱、门架桁架、桥桩、标牌立柱等箱体件 |

- Godot 侧 `MATERIALS` 里 `"map": "uv"` 只给**米制 UV** 的材质用（`tile` 是「一张贴图覆盖多少米」）；其余全部走世界空间三平面（`"map": "triplanar"`），不需要 UV。
- 注意**同一材质可能同时挂在不同 UV 的网格上**：`Barrier_Steel` 的护栏条带来自 `ribbon()`（米制 UV），立柱和门架桁架来自 `MB`（**没有 UV**）。这种材质进 `MATERIALS` 只能用 `triplanar`（或者先给 `MB` 补米制 UV），用 `"map": "uv"` 会在无 UV 的网格上糊成一团；所以 `Barrier_Steel` 走的是 `NOISE`（三平面噪声），不是贴图。
- `UVQ()` 的 0..1 UV 材质（标牌 / 地面标线）如果以后要贴图，得按 0..1 调 `tile`，不能套米制假设。

## 网格名约定

| 名字 | 谁用 | 约定 |
| --- | --- | --- |
| `COL_Road` | `session.gd` / `test_model_map.gd` / `verify.py` | 路面碰撞 trimesh → `RoadBody`（组 `Road` = 沥青抓地） |
| `COL_Shoulder` / `COL_Barrier` / `COL_Terrain` | 同上 | 其余碰撞 → `MapGroundBody`（组 `Grass` = 草地抓地） |
| `Terrain_Island_Seabed` / `Terrain_Alpine_Range` / `Terrain_Coast_Range` / `Terrain_City_Ground` | 各图 `terrain.py` | 唯一带 `masks` 顶点色、三个 `Terrain_*` 材质按面分配的网格（atoll / alpine / cliff / tokyo 的地形网格名与通道含义各不相同，见 `assets/maps/README.md` 各图小节） |
| `Water_Surface` | `water.py` | y = 0 平面网格，两个 `Water_*` 材质按面分配；带走道加密块（2.5 m 格）和顶点色 `Wave` 波幅权重（顶点波浪位移用）；`apply()` 按材质名把水面所在 MeshInstance 的 `cast_shadow` 关掉（否则水下地形挡光发黑） |
| `Track_Road` | `track.py` | 路面网格，沥青 / 木桥面 / 边线按面分配 |
| `Track_Markings` | `track.py::build_markings()` | 地面标线：12 个交错发车格框（白色 `Track_Paint`）；起终点不在这张网格里（见下两行） |
| `Track_StartLine` | `track.py::build_markings()` | 起跑 / 终点线：纯白 0.45 m 横带、全路宽 12 m、贴地 z +0.012 m，居中于 `tr.i_start`（= `route.json` `start` = 门 0 = `StartFinish`）；**不画棋盘格**（棋格只在 13 座门架横幅上，避免视觉重复）；`verify.py` 的 `start_line_painted_at_route_start` 验质心 / 宽度 / 带厚 / 高度，`test_model_map.gd` 同步验 |
| `Track_SlotNum_01..12` | `track.py::build_markings()` + `_text` / `_flush_texts`（`resolution_u=4`） | 12 个双位格号文字（`"01"`..`"12"`，单材质 `Track_Paint`，`Track` 集合）：平贴内倾 / 坡度路面，读向朝驶来车手；首排与 `route.json` `spawn` 同读 `layout.SPAWN_BACK_M=8 m`，往后每 8 m 一排、横向交替 ±2.6 m（编号在格框中心后 0.8 m）；`verify.py` 的 `grid_slot_numbers` 验位置 + 字形宽度 ≥ 0.25 m（单位数 `"1"` 在 Bfont 里只剩 8 cm 竖条） |
| `Fish_School_*` | `props.py::build_props` + `reef_kit.school_mesh` | 鱼群共享 mesh（数量见 `OBJECTS.md`）；带 `Swim` 顶点色 + 鱼群 UV，Godot `reef_swim.gdshader` 做群游 / 摆尾；`Fish_*` 材质走 `SWIM` 表 |
| `Sign_Gantry_START_FINISH` / `Sign_Gantry_CHECKPOINT_NN`（+ `_Banner` + `_Hang`） | `track.py::build_gantry()` | 门架（装饰，`Signage`）：桁架 `Barrier_Steel`；横幅无文字，满幅 0.55 m 方格 20×2（11.0 × 1.10 m，无边框，棋盘铺到边），起点与检查点统一蓝白棋（起点靠横梁上的倒计时灯区分），背面 `Sign_Banner_Back`；横幅网格每格 4×4 细分（0.1375 m）+ 背面同网格（给布面 shader 弯曲）；`_Hang` 是 9 条吊带（挂横梁，`Barrier_Steel`）；Godot 侧对 `*_Banner` 实例挂 `banner.gdshader`（布面风吹 / 褶皱 / 透光；布纹 / 褶皱按 `fwidth` 距离淡出） |
| `Pit_Building` | `track.py::build_pit_building()` | 维修区大楼（Props）：壳体 + 程序化细节件（11 根壁柱、腰线、雨棚 + 斜撑、19 根窗竖梃 + 横档、10 套门框 / 卷帘盒 / 门槛 / 门号牌、屋顶女儿墙 + 立边 + 设备、5 根落水管、端墙检修门 + 百叶）；文字 `Pit_Name_Text` / `Pit_Door_Num_01..10` 也由 `_flush_texts()` 转 mesh（同在 Props，`verify.py` 的 Signage 文本检查不管它们） |
| `Pit_TireStacks` / `Pit_GarageClutter` / `Pit_RoofUnits` / `Pit_TimingTower` / `Pit_TimingScreen_01..02` / `Pit_Flags` | `track.py::build_pit_details()`（`build_pit_building` 末尾同局建，同一局部系 `M`） | 维修区生活化道具（Props，6 个独立对象，共 5,264 tri）：门口轮胎堆 10 垛（5 个中间桥墩两侧各一垛，`Barrier_TireWall`）/ 10 个工具箱 + 20 个气瓶（每门对侧，`Pit_Trim` + `Kerb_Red`）/ 屋顶后侧 6 台空调机组（`Pit_Trim` + `Pit_Roof`，风扇罩 + 百叶）/ 屋顶前缘计时塔（`Pit_Wall` + `Pit_Trim` + `Kerb_Red`，含天线 + 红色信标 + 屏幕边框）/ 塔正面两块玻璃屏 `Pit_TimingScreen_01..02`（1.36 × 0.10 × 0.92 m，单材质 `Pit_Glass`、12 tri，留作以后接圈数 / 最佳圈）/ 女儿墙 4 根旗杆 + 竖向蓝白长旗（1.85 × 0.55 m，双面薄带 `_banner_ribbon`，硬板不摆）；`verify.py` 的 `pit_details` / `pit_timing_screens` 验名字 / 材质 / 高度 / 聚簇 / 屏幕尺寸与朝向 |
| `Villa_Overwater` / `Villa_1..6` | `buildings.py::villa_mesh()` / `build_buildings()` | 水上屋（Props，6 个实例共享同一份 mesh）：木甲板 + 木屋 + 茅草四坡顶；细节件（墙角柱 / 踢脚 / 檐口梁 / 窗框 + 窗台 + 中梃 + 百叶 / 门框把手 / 深色屋脊卷 + 斜脊卷 + 脊饰 / 檐下椽头 / 甲板收边 + 龙骨 / 躺椅 + 小桌）。`build_buildings()` 返回 `villas` / `villa_names` |
| `Palm_*` / `Shrub_*` / `Tree_*` / `Banana_*` / `Pandanus_*` / `Grass_*` 实例 | `flora.py` | `common.instance()` 链接副本共享同一份 mesh（每类若干份源 mesh，清单见 `OBJECTS.md`）；**同一株的树干 / 叶 / 椰子实例共享同一个原点** —— `foliage.gdshader` 按实例原点（`MODEL_MATRIX[3]`）取风摆相位，原点不一致会各摆各的 |

- 碰撞体在 Blender 里必须 `hide_render=True` + 自定义属性 `collision=True`（`verify.py::collision_meshes` 会检查这 4 个名字都存在）。Godot 只按名字取：`COL_*` 前缀的都做成碰撞形状（`backface_collision=true`），只有 `COL_Road` 进 `RoadBody`。
- 目前 `test_model_map.gd` 写死了：4 个 `COL_*`、`MapGroundBody` 3 个形状、`RoadBody` 至少 4000 三角 —— 加新 `COL_*` 或改路面面数要同步改门禁。
- 除 `COL_*` 外 Godot 只按节点名找起步倒计时灯（见下）；其余全遍历 `MeshInstance3D`，改其他物体名只影响 `verify.py` 中按名字查的检查项。

### 起点倒计时灯（`Sign_StartLight_*`）

- **几何在 Blender**：`lib/track_kit.py::build_gantry(start=True)` 在 `Sign_Gantry_START_FINISH` 桁架横梁正面、横幅上方贴一块灯盘（中心 6.70 m，落在 6.3–7.1 m 的横梁高度内，正面比横幅凸 8 cm）—— 外壳 `Sign_StartLight_Housing`（3.40 × 0.30 × 0.68 m，材质 `Sign_Board_Black`）+ 5 盏圆灯片 `Sign_StartLight_01..05`（间距 0.62 m、半径 0.20 m，各自独立对象，材质 `Sign_StartLight` 暗红占位，无 emission）。检查点门架不生成。
- **Godot 侧**：`StartLights.build(model)`（`scripts/game/start_lights.gd`）按 `Sign_StartLight_<数字>` 节点名收集 5 盏，每盏 `set_surface_override_material` 挂共享的 off / red / green 发光材质（`Sign_StartLight` 不进 `MapMaterials` 表）；找不到灯就 0 盏，不报错。
- **倒计时逻辑在 `session.gd`**：`_build_map_from_model` 末尾建 `start_lights`，`build()` 末尾 `_begin_countdown()` 置 `racing = false` → 每 `COUNTDOWN_STEP` (0.8 s) 亮一盏红灯（延时 0.5 s 起，5 盏共 4.5 s）→ 全灭 + 闪绿 `COUNTDOWN_GO` (1.2 s) = GO，`race_started.emit()`、`racing = true`。倒计时期间 `_physics_process` 把油门 / 刹车清零并用**手刹 + 离合**（`hand = 1.0`）锁车（不能用 `brake_input=1` 长压，GEVP 自动挡静止时会挂倒挡）；转向保留。暂停自动冻结（节点 PAUSABLE），拍照模式冻结倒计时。
- **HUD**：`hud_state()` 多返回 `racing` 与 `countdown_text`（`"5"…"1"` / `"GO"` / `""`），`hud.gd` 居中大字显示；`skip_countdown()` 给截图工具 / 调试立即开赛并熄灯。
- **门禁**：`verify.py` 的 `start_gantry_countdown_lights`（`verify_kit.check_start_lights`：5 盏名字 / 材质 / 集合 / 距起点 ≤ 20 m）验 Blender 侧；`test_model_map.gd` 验 5 盏能找到、倒计时期间 `racing == false`、走完解锁且 HUD 报 GO；`auto_test` / `verify_tracks` / `smoke_realtime` / `probe_handling` / `test_camera` / `test_audio` 按油门前都等 `session.racing`（`_wait_go`）。

### 起跑线 / 发车格 / 过线平面

- **同一套数字**：起跑线几何（`Track_StartLine`）、`route.json` 的 `start`、`StartFinish` 通用标记门、Godot 过线平面全部锚定 `tr.i_start`；首排发车格与 `route.json` 的 `spawn` 同读 `layout.SPAWN_BACK_M`（atoll 8.0 m，`verify.py` 的 `route_json_in_godot_axes` 顺带验 `spawn_back ≈ 8.0`）。
- **视觉去重**：起跑线是纯白实心横带，13 座门架横幅保留统一蓝白棋格（`verify.py` 仍强制横幅材质 / 满幅），路面不再画第二个棋盘格。
- **过线判定原语**（`scripts/core/map_asset.gd`）：`gate_crossing(gate, from, to, half_width := INF) -> int` 返回沿 `gate.forward` 过线 +1 / 反向 -1 / 未过或横向偏出 `half_width` 为 0；`start_line_crossed(map_id, from, to) -> int` 用 `start_spec()` + `road_width_m * 0.5` —— 终点判定按线的**真实位置与路宽**，不是由门架网格反推。目前只是原语，尚未接计时 / 圈数规则层（见 [known-issues](known-issues.md)）。
- **门禁**：`verify.py` 的 `start_line_painted_at_route_start`（质心距 `C[0]` < 0.04 m、宽 12.0、带 0.45、z +0.012）、`grid_slot_numbers`（12 编号位置 + 字形宽度）、`ground_markings_paint_only`；`test_model_map.gd` 的 `the painted start line sits on gate 0`、`finish-line plane follows the painted line position`（`start_line_crossed` 前进 +1 / 反向 -1 / 线外 20 m 0）。

### 鱼群游动与天空漂移（Godot shader）

- **鱼群**：`reef_swim.gdshader`（`MapMaterials.SWIM` 表：`Fish_Orange` / `Fish_Blue` / `Fish_Yellow`，参数 `spin` 群转速度 / `bob` 上下浮动 / `wiggle` 摆尾幅度 / `rate` 摆尾频率）；几何不变，靠 `Swim` 顶点色 + UV 驱动；`NOISE` 表里已不再包含这 3 个材质。`test_model_map.gd` 查 3 个材质是 shader、`Fish_School_*` 带 `COLOR` + UV。
- **珊瑚 / 贝壳**：`coral.gdshader`（`MapMaterials.CORAL` 表：`pattern` 0 脑纹 / 1 扇面放射肋 / 2 鹿角环纹 + 枝梢 / 3 珠光虹彩；`scale` / `groove` / `ridge` / `accent` / `irid` / `irid_power`）；局部坐标由 `vertex()` 传 `varying v_local`（同一共享 mesh 的每个实例自带一套花纹）；`NOISE` 表里不再包含 6 个珊瑚材质和 3 个珠光贝壳（仅 `Shell_Conch` / `Shell_Scallop` / `Shell_Cowrie` 仍在）。`test_model_map.gd` 查每个 `CORAL` 材质挂的是 `ShaderMaterial` + `base_color` / `pattern`，且 nacre 有 `iridescence > 0`、非 nacre 有 `groove_depth > 0`。
- **天空**：`sky_drift.gdshader`（`shader_type sky`，`panorama` + `energy`，`SKY_COORDS` 与 `PanoramaSkyMaterial` 同映射，正弦方位漂移 `drift_amount` / `drift_speed` + 垂直呼吸 `breath_amount` / `breath_speed`）；`session.gd::_build_environment` 在 HDRI 分支建 `ShaderMaterial` 并设 `Sky.PROCESS_MODE_INCREMENTAL`（防 TIME 每帧重渲染辐射图），shader / 贴图缺失退回 `PanoramaSkyMaterial`。`panorama` 采样用 `filter_linear`（不用 mipmap）——`filter_linear_mipmap` 会在经度接缝处出现斜向亮线。`test_model_map.gd` 接受 `PanoramaSkyMaterial` 或带 `panorama` 的 `ShaderMaterial`。

## 坐标、单位与 `route.json`

- 单位米；Blender Z 朝上 → glTF / Godot Y 朝上：`(x, y, z)_Blender → (x, z, -y)_Godot`。`export_yup=True` 自动完成，`route.json` 由 `lib/route_export.py::write_route_json()`（`build.py` 调用）**直接按 Godot 轴写出**。
- `route.json` 字段：`id` / `model` / `source` / `length_m` / `road_width_m` / `closed` / `spacing_m` / `axes`、`start{ x, y, z, tx, tz, s, yaw }`（起终点线 / 第 0 道门；**闭环图一般是 s = 0，但可以非 0 —— tokyo 的起点线在 s = 70 m；开放路线可以留发车引道，cliff 是 s = 30 m**）、可选 `spawn{ x, y, z, tx, tz, s, yaw }`（发车位：起点线后方 `layout.SPAWN_BACK_M` 米，车在这里出生、起步后过线；**`start` 仍是门与门架的位置**，Godot `MapAsset.start()` / `spawn_spec()` 读 `spawn`，没有该字段就退回 `start`）、`checkpoints[{ i, s, x, y, z, tx, tz }]`（atoll / alpine / cliff / tokyo 各 12 个）、可选 `finish{ x, y, z, tx, tz, s, yaw }`（**只有 `closed: false` 的开放路线有**：末采样点的门，cliff = 终点门架；闭环图没有这个字段）、`centerline[[x, y, z], ...]`（>1000 点；闭环图首尾闭合，开放路线首尾分开）。`yaw = atan2(-tx, -tz)`。`verify.py` 逐点核对检查点 / 起跑点 / 发车位在中心线上（发车位还要在起点线后方、朝向切线）。`closed` 每张交付的 `route.json` 都显式写出（atoll / alpine / tokyo `true`、cliff `false`）；`MapAsset.is_closed(id)` 读它，小地图 / 门禁 / 景色照机位按它分支；景色照 1 的机位还读 `start.s`（闭环图以起终点线真实里程为准，`capture_map_art.gd`）。
- 游戏只认 `route.json`：出生点与朝向、**通用标记门**（起终点是第 0 道门 `StartFinish`，检查点 1..N；`MapAsset.gate_specs` 读出，`session.gd::_build_gates` 摆成 28×10×4 m Area3D，meta 带 `gate_kind` / `gate_index` / `gate_s` / `gate_forward`）、小地图中心线。门架 `Sign_Gantry_*` 只是装饰（横幅无文字：满幅 0.55 m 方格 20×2、无边框，起点 / 检查点统一蓝白棋；Godot 侧 `banner.gdshader` 布面风吹 + 褶皱）。
- 地图显示名（`locales/*.json` 的 `map.<id>.name`，选图页只显示地图名）、3 张实机景色照（`shots`）、环境参数（天空 HDRI `sky_hdri` / `sky_rotation` / `sky_energy`、太阳 `sun_rot`、雾、曝光）都在 Godot 侧，见 `scripts/game/car_specs.gd` 的 `TRACKS`。选图页右列还能选**天气**（图标卡，默认选中地图自己的默认档，不落盘）：`CarSpecs.WEATHERS` 是通用天气预设表（`day` / `dawn` / `sunset` / `overcast` / `night`，`icon` 指到 `assets/icons/weather/` 的 Meteocons 图标，没配 `sky_hdri` 的档走程序化渐变天空），地图在自己的 `TRACKS[<id>]["weathers"]` 列出可选档位、`"weather"` 指定默认档；`CarSpecs.weather_env()` / `weather_water()` 按「地图环境 ← 天气覆盖 ← 地图级按天气覆盖」/「地图 water ← 天气 water」合并（地图级覆盖写在 `TRACKS[<id>]["weather_over"][<档>]`，键同样只认 `WEATHER_ENV_KEYS` —— 给默认 env 不是白天的图补白天档，如 tokyo 的 `weather_over.day` 写晴天天空 / 太阳，同时压薄各档体积雾），`session.gd::build(map, car, weather)` 读合并结果。每档天气都配了下雨概率 `rain_chance`（0..1）与下雨时的雨强 `rain`（0..1）——不是只有 `overcast` 会下雨：`day` 25% / `dawn` 30% / `sunset` 30% / `overcast` 80% / `night` 35%（雨强 0.35 / 0.45 / 0.45 / 0.85 / 0.45）。每局 `session.build()` 用 `CarSpecs.roll_rain(weather_id, roll)` 掷一次骰子得到本局实际雨强 `session.rain`（0 = 这局不下雨；`rain_roll >= 0` 时用固定骰子，门禁 / 截图脚本用）：`_build_environment()` 只在 `rain > 0` 时建 `RainOverlay` 屏幕雨丝遮罩，`MapMaterials.apply(model, water_cfg, rain, window_glow)` 按 `WET` 表湿化路面 / 路缘 / 混凝土并把水面 `rain_ripple` 写成本局雨强，`window_glow` 是窗户 shader 材质的发光系数（`WEATHERS` 各档都给了：day 0 / dawn 0.35 / sunset 0.5 / overcast 0.2 / night 1.0，白天 = 0 只剩玻璃 + 百叶 / 窗帘），`WheelFx` 据此开轮后水雾。选图页天气卡底部直接标出该档的下雨概率（`map.rain_chance_badge`，如「雨 25%」，悬停提示保留完整的「降雨概率」说法），开赛时掷中雨的局由 `session._announce_rain()` 用 HUD toast 提示「小雨 / 大雨」（`toast.rain_light` / `toast.rain_heavy`）。天气档还可以写体积雾 `vfog_density / vfog_albedo / vfog_anisotropy / vfog_length / vfog_ambient`（`session._apply_quality()` 读，设置里关掉体积雾时整组不生效），`test_model_map` 的天气探针会核对开关与数值真的落到 `Environment` 上。夜景 / 弱光档另有两个可选键：`ambient_color`（给了就把环境光从 SKY 切成 `AMBIENT_SOURCE_COLOR`，颜色 × `ambient` 做补光 —— 夜空渐变在线性空间几乎为零，靠 SKY 环境光照不亮楼影里的街道；`night` = (0.32, 0.38, 0.54)）与 `headlight`（前照灯 SpotLight 能量倍率，`CarLights.SPOT_ENERGY` 4.0 为白天基准，`night` 6.0 / `sunset`·`dawn` 2.2 / `overcast` 2.0；深色沥青 albedo 低，不放大车灯照不出来）。夜景 / 弱光档另有三个可选键：`glow_threshold`（辉光 HDR 阈值，缺省 0.95；tokyo 夜色档 1.10，打开辉光时亮窗芯 / 霓虹起小光晕）、`ssao_radius` / `ssao_intensity`（SSAO 半径 / 强度，缺省 1.2 / 2.0；tokyo 夜色档放到 2.4 / 2.4 盖住楼体转角与雨棚）。辉光**开关**仍只听设置里的辉光项（`RenderSettings`，默认关）。`test_model_map` 的天气探针一并核对这些键真的落到 `Environment` 上。
- 门禁里 `test_model_map.gd` 写死的只有通用契约：4 个 `COL_*`、3 个地面形状；路线长度 / 检查点数量 / 门数量都按 `route.json` 动态读（起终点与检查点是通用标记门，换地图模型不用改门禁）。

## 新增东西怎么扩展

**新地图**

1. Blender：**先看 [`source/maps/lib/README.md`](../source/maps/lib/README.md)**（公共库模块表 + 地图私有 `layout` 协议 + 最低契约），再照 `source/maps/atoll/` 建 `source/maps/<id>/`。可复用的代码/素材在 `source/maps/lib/`（`blender_kit` / `math_kit` / `palette` / `track_kit` / `route_export` / `water_kit` / `reef_kit` / `beach_kit` / `flora_kit` / `villa_kit` / `city_kit` / `street_kit` / `expressway_kit` / `scene_kit` / `verify_kit` / `inventory_kit`）；atoll 的脚本是一套现成模板，物体清单与复用速查见 [`source/maps/atoll/OBJECTS.md`](../source/maps/atoll/OBJECTS.md)（数据版 `objects.json`，`make map-inventory` 生成）。沿用 4 个 `COL_*`、`Terrain_*` + `masks`、`Water_*` + `Water_Surface`、`route.json` 的字段；**材质名沿用上表的名字就能直接复用写实材质**（材质只在 `palette.py` 定义一次），新材质名走前缀白名单。**换不同天空的新图**：`MapMaterials.WATER` 一套默认值是按 atoll 白天 HDRI 调的，水色 / 反射天空色在 `CarSpecs.TRACKS[<id>]["water"]` 里按材质名覆盖（如 `{"Water_Ocean": {"shallow": ..., "deep": ..., "sky_horizon": ..., "sky_zenith": ...}}`，部分覆盖即可，`session.gd` 传给 `MapMaterials.apply(model, overrides)`），不动共享表；天气档位的 `WEATHERS[<weather>]["water"]` 也按同样格式叠在地图 water 之上。用 `track_kit.build_track()` 的门架会自动带起点倒计时灯（`Sign_StartLight_Housing` + `Sign_StartLight_01..05`），`make map-check` / `make test-map` 会验它（含 water override 键名 / 生效检查）。
2. Godot：`car_specs.gd` 的 `TRACKS` / `TRACK_ORDER`（含 `sky_hdri` / `sky_rotation` / `sun_rot` / 曝光这组环境参数，抄 `atoll` 再按新图改；`weathers` / `weather` 从 `WEATHERS` 里挑要挂的天气档位）、`locales/` 三条翻译、`make import`、`make map-shot MAP=<id>`。`test_model_map.gd` 按地图 id 跑，只验模型里**真的存在**的材质家族（地形混合材质认 `Terrain_Blend`(atoll 沙/土/礁石)、`Terrain_Alpine`(alpine 草甸/裸岩/积雪)、`Terrain_Cliff`(cliff 海岸干草) 或 `Terrain_City`(tokyo 街道/人行道/公园)；没有水面 / 珊瑚 / 鱼群 / 发车格的地图自动跳过对应断言并要求它们真的缺席），`make test-map-all` 逐张跑。
   - 第二张图 `alpine`（山地）是参考实现：`terrain_alpine.gdshader`（三层归一化权重 + 双尺度采样）、`MapMaterials` 的 `TERRAIN_ALPINE_*` / `Pine_Trunk` / `Pine_Needle` / `Rock_Granite`、`flora_kit.conifer_mesh`、`track_kit.build_markings(grid=False)`（无发车格）。它没有 `Water_*` / 珊瑚 / 鱼群 / 维修区。
   - 第四张图 `tokyo`（城市）是「**可见街面护栏** / 程序化窗户夜景 / 白天档 / 非零起点 / 外圈环带」的参考实现：`MapMaterials` 的 `TERRAIN_CITY_*`（第三套复用 `terrain_alpine.gdshader` 的材质族）、`MATERIALS` 里 7 个城市混凝土件（其中 `City_Concrete/_Dark/_Light` 走 `WALL` 表）与提亮的街道沥青 `Terrain_City_Road`（乘色 0.90，夜景可见性）、`NOISE` 里 23 个件（9 个玻璃 / 钢构 / 招牌底板 + 14 个护栏漆面 / 车漆 / 路牌 / 街道家具）、**`LAMPS` 里 25 个自发光件**（`City_*`，glb 自带 `emission_strength` 但 Godot 侧显式接管并压低能量以保住 ACES 色彩；亮窗带 1.25–1.45 / 暗窗带 0.34–0.42 / TV 0.75（亮暗差 3.5 倍，远看楼面有明暗层次），霓虹 2.0–2.4、路灯 2.8–3.0、信号 2.4–2.8、障碍灯 4.2、大面积白灯条 `City_Neon_White` 1.0 —— 亮窗芯 / 霓虹刚好过夜色档辉光阈值 1.10 起小光晕，大面积白灯条压在阈值下不起团状雾）、**`WINDOW` 里 8 个窗户材质**（7 个 `City_Window_*` + 非发光的 `City_Window_Dark`）→ `building_window.gdshader`（`WINDOW_SHADER`：窗格 quad 的 UV + 顶点色编码 `seed / 室内样式 / 上下渐变`，程序化出 4 种室内样式 / 窗框竖梃横档 / 污渍 / 每窗亮度抖动；夜间写实结构：窗洞进深（窗框内暗环 + 顶部檐影）、室内视差（按视线偏移窗帘 / 百叶 / 货架）、按墙面世界坐标的片区亮暗分组（整层亮 / 整户灭，不再逐窗均匀撒点）、夜间玻璃 Fresnel 反光（暗窗也映夜色 / 霓虹）、店面纵深（货架层板 + 筒灯点 + 柜台暗区 + 门扇竖缝）；无 UV 的盒体地标 / 天际线 / 车站用局部坐标 fallback 虚拟窗格；发光强度随 `window_glow` 收放，白天 = 0 走暗玻璃 + 百叶 / 窗帘 + 反光，新加的夜间项都乘 `glow`，白天观感不变；`test_model_map` 验窗户材质是 ShaderMaterial、`glow` 与 `window_glow` 一致、窗 mesh 带 COLOR + UV 通道；Blender 侧 `verify_kit.check_city_windows` 门禁 `city_windows_uv_colour_contract` 验每个 `City_Window_*` 面要么是合规窗格 quad 要么是 UV 全 0 的 fallback 面，tokyo 当前 25 网格 / 8479 窗格 / 204 fallback 面）、**`WALL` 里 3 个混凝土外墙**（`City_Concrete/_Dark/_Light`）走 `city_wall.gdshader`（`WALL_SHADER`：三平面 `concrete_wall_009` 贴图 + 夜间外墙压暗 `night_dim`（= `NIGHT_DIM` 同值：夜 0.34/0.34/0.38，白天不压）+ 街道暖光自下而上渗出（12 m 内，emission）+ 竖向水渍 + 每 3.7 m 层间暗带；夜间项同样乘 `glow`，白天只剩贴图；`test_model_map` 验它挂 shader、三张图 / `glow` / `night_dim` 一致）、`NIGHT_DIM` 剩下三件玻璃 / 屋顶（`City_Glass/_Blue`、`City_Roof`）按 `window_glow` 乘 albedo（夜 0.55 / 0.40，白天不压）、`WET` 里 8 个湿面件（窗户材质雨天另开 `wet`；混凝土墙改由墙 shader 的 `wet` uniform 做压暗 + roughness + 清漆水膜）；默认天气用通用 `night` 档（冷蓝 `ambient_color` 补光 + `headlight` 倍率，夜景可见性靠它 + 提亮的街道沥青），另有 `sunset` / `dawn` / `overcast` / **`day`**（tokyo 默认 env 是夜色，白天档由 `weather_over.day` 给晴天天空 / 太阳 / 曝光 / `window_glow` 0，各档在 `weather_over` 里把体积雾从通用的 0.012–0.016 压到 0.0020–0.0022，夜景档再叠 `glow_threshold` 1.10 / `glow` 1.0 / `ssao_radius` 2.4 / `ssao_intensity` 2.4 / `fog_density` 0.00026 / `vfog_density` 0.0020：打开辉光时亮窗与霓虹起小光晕（开关听设置）、楼体转角有遮蔽、远楼有薄雾）；`Barriers` 集合有 `COL_Barrier` + `City_RaceBarrier`（`barriers.py` 沿 `tr.bar_off` 扫出的红白护栏，`verify.py` 的 `city_visible_race_barriers` 断言只有这两件、街面双侧覆盖 100 %、高架段不铺、与碰撞线偏差 ≤ 0.5 m；高架段边界是 `City_Expressway_Parapet`，且 `bar_off` 在 `z ≥ 0.30` 收窄到 6.2 m 藏进护墙内侧）；道具一律先过 `layout.pad_on()`（街块垫板减 R22 街角切角，或 60 m 宽外圈垫板环带），`verify.py` 的 `city_props_on_sidewalk_pads` / `city_street_life` 验 3724 个道具 `off_pad = 0`；`CarSpecs.TRACKS["tokyo"]` 的 `art_spot2 = "high"` / `art_views` 是给 `capture_map_art.gd` 的机位提示（城市楼房离路线只有 9.5 m，默认侧向机位会钻进楼里；`corner.side` 7 m），白天照用 `capture_map_art.gd -- tokyo day _day` 出 `tokyo_shot_day_1..3.png`。
3. 详细步骤见 [`assets/maps/README.md`](../assets/maps/README.md#做一张新地图)。

**新物体（新材质）**

| 你想要的效果 | Blender 侧要做的 | Godot 侧要做的 |
| --- | --- | --- |
| 保持纯色 | `simple_material("Prefix_Name", color, rough, metallic)`，前缀在白名单里 | 不用改（`apply()` 自动只关顶点色乘色） |
| 换贴图 PBR | 正确材质名；若要 UV 平铺，网格给**米制 UV**（`ribbon()` 或手给）；否则留空走三平面 | `MapMaterials.MATERIALS["Prefix_Name"] = { tex, map, tile, tint, rough, normal }`；贴图集放 `assets/textures/pbr/<id>/`（`diff` / `nor_gl` / `arm` 三张，法线图按 BC7 三通道 `.import`，见 [`assets/textures/README.md`](../assets/textures/README.md)） |
| 只加噪声微变化（没有合适贴图） | 正确材质名，扁平 Principled 给好原色 / 金属度 / 粗糙度 | `MapMaterials.NOISE["Prefix_Name"] = { kind, tile, rough, normal, tint?, metallic? }`（`kind` 选 `steel` 细颗粒 / `soft` 低频 / `ribbed` 横向条纹卷帘片；三平面；不给 `tint` / `metallic` 就保留 glb 原值） |
| 风摆 / 双面薄片 / 叶片剪影 | 几何 + 顶点色通道（如 `Wind`）+ 叶卡 UV + 占位材质名 | 在 `MapMaterials.FOLIAGE` 表加一项（`sway` / `cut` 等；或照 `foliage.gdshader` 写新 shader + `apply()` 分支 + 门禁） |
| 其他自定义 shader（水面 / 地形那种） | 占位纯色材质 + 需要的顶点色 / 分面材质 | 新 `scripts/game/<name>.gdshader` + `MapMaterials` 表 + `apply()` 分支 + `make import` 生成 `.uid` + `test_model_map.gd` 加检查 + 本文档补一行 |

- 自定义 shader 的几条硬经验：双面薄片要 `cull_disabled` + 按 `FRONT_FACING` 翻法线；法线贴图用 BC7 三通道（不加 `hint_normal`）；同一个采样 helper 函数接收的 `sampler2D` 必须 hint 一致（见[已解决的问题](solved.md)）。
- 新增 `MapMaterials` 表项后，`test_model_map.gd` 会自动查它：`MATERIALS` 的材质在 glb 里存在时必须有 albedo / 法线 / 粗糙度，`NOISE` 的材质必须有粗糙度 + 法线噪声且开了世界三平面（或对应 shader 参数）；`SWIM` 的材质必须是挂了 `reef_swim.gdshader` 的 `ShaderMaterial`；`CORAL` 的材质必须是挂了 `coral.gdshader` 的 `ShaderMaterial`（nacre 查 `iridescence`，其余查 `groove_depth`）。

**新碰撞体**

- 只加 `COL_<Name>`：`session.gd` 自动做成 `MapGroundBody`（`Grass` 组）的 trimesh，但 `verify.py` 的 4 个固定检查、`test_model_map.gd` 的「4 个 COL_* / 3 个形状」断言要一起改。
- 想改抓地力，得改 `session.gd` 的分组逻辑（目前只有 `COL_Road` 是 `Road` 组）。

## 会静默坏掉的地方

| 现象 | 原因 | 防复发 / 排查 |
| --- | --- | --- |
| 新材质 / 改名材质在游戏里还是纯色 | Godot 按名查表查不到，静默保留 glb 原材质；`test_model_map` 只在材质存在时才查贴图，不会报缺失 | 对照 `MapMaterials` 各表 + `verify.py` 白名单；改名前搜一下是不是在表里 |
| 地形变成一整块礁石色 / 植物整株连根狂摆、叶色全亮 / 整张水面都在晃 / 鱼群不摆尾 | 顶点色属性名写错 / 不是 active / 没导出：Godot 里 `COLOR` 变白（全 1） | 属性名固定 `masks` / `Wind` / `Wave` / `Swim`；`mesh_data` 只建一个颜色属性；`verify.py` 的 `wind` / `water_wave_weight_attr` / `fish_schools_with_swim_data` 检查 |
| 天空全景出现斜向亮线（经度接缝） | `sky_drift.gdshader` 的 `panorama` 用了 `filter_linear_mipmap`，mip 导数跨经度接缝爆掉 | 采样用 `filter_linear`（不要 mipmap）；`test_model_map.gd` 的 HDRI 检查只看 `panorama` 参数 / `ShaderMaterial` |
| 贴图在某物体上糊成一片 / 密度不对 | 材质混用了米制 UV 和无 UV 网格（如 `Barrier_Steel`），或把 0..1 UV 的材质按米制 `tile` 配 | 没 UV 的统一 `triplanar`；或者给生成网格的代码补米制 UV |
| 车掉进虚空 / 撞空气 | `COL_*` 改名或没 `hide_render` / `collision=True` | `make map-check` + `make test-map` |
| 出生点在地底下、门不在路上 | `route.json` 轴写反 / 检查点不在中心线上 | `verify.py` 核对 + `test_model_map.gd` 的射线 / 中心线检查 |
| 新地图门禁全红 | 模型不符合通用契约（4 个 `COL_*`、3 个地面形状、5 盏 `Sign_StartLight_01..05`）或 `route.json` 缺 `start` / `checkpoints`（或 `spawn` 不落在中心线上 / 不在起点线后方） | 按 [`assets/maps/README.md`](../assets/maps/README.md) 的模型约定导；检查点数量 / 门数量按 `route.json` 动态读；发车位由 `layout.SPAWN_BACK_M` 生成 |
| 起步灯不亮（但仍会按 4.5 s 自动解锁） | 模型缺 / 改名了 `Sign_StartLight_01..05`：`StartLights` 按名找不到就 0 盏，不报错 | `make map-check`（`start_gantry_countdown_lights`）+ `make test-map`（5 盏 + 倒计时解锁） |

## 文件索引

**Blender 侧公共库**（`source/maps/lib/`，通用，新地图直接复用；详见 [`source/maps/lib/README.md`](../source/maps/lib/README.md)）

| 文件 | 管什么 |
| --- | --- |
| `math_kit.py` | 纯 numpy 数学（`smoothstep` / `perlin2` / `fbm2` / `se_dist` / `min_dist` / `thin_axis` / `face_mean` / `Spacing` 撒点 …） |
| `blender_kit.py` | Blender 基础：`reset_scene`、8 个顶层集合、`mesh_data`（UV / 顶点色属性）、`MB`（箱体 / 圆柱）、`instance`、`simple_material`、`tri_count`、张量网格 `grid_faces_mesh` / `grid_collision_sheet` |
| `palette.py` | **地图材质的唯一来源**（名字 / 默认色 / 粗糙度 / 金属度）+ 材质前缀白名单 `NAME_PREFIXES` |
| `track_kit.py` | 路面 / 路缘 / 护栏 / 轮胎墙 / 桥面 / 维修区 / 起跑线 + 发车格 + 格号 / 标牌与门架 / 维修楼 / 碰撞体 / 中心线（`build_track()`） |
| `reef_kit.py` | 礁石 / 珊瑚 / 鱼群（`school_mesh` 返回 `(V, F, uv, attrs)`，attrs 带 `Swim`）/ 贝壳网格生成器（纯几何） |
| `beach_kit.py` | 海边生活道具网格生成器（`boat_mesh` / `kayak_mesh` / `surfboard_mesh` / `umbrella_mesh` / `towel_mesh` / `buoy_mesh` / `life_ring_mesh` / `crate_mesh`，材质 `Prop_*` + `Timber*`；`towel_mesh` 返回 `(V, F, M)` 双材质槽：上下两层布 + 卷边 + 圆角 + 3 道织纹色带） |
| `flora_kit.py` | 六类植被网格生成器（椰树 `palm_mesh` / 阔叶树 `tree_mesh` / 芭蕉 `banana_mesh` / 露兜 `pandanus_mesh` / 灌木 `shrub_mesh` / 草丛 `grass_mesh`，均含 `Wind` 顶点色 + 叶卡 UV）+ `plant_data`；`tree_mesh(rng, height, crown_r, trunk_r, leaves=15)` 是两层 13 簇密冠（1 顶 + 5 内环主枝 + 6 外环次枝，冠幅仍收在 `crown_r` 内）；`palm_mesh` 树干 14 段 × 10 边、每片叶 16 片小叶是 5 顶点 4 tri 折叶（中肋起棱） |
| `villa_kit.py` | 水上茅草屋 `villa_mesh` + 木栈桥 `jetty(..., terrain=)` |
| `scene_kit.py` | 预览用世界 / 太阳 / Cycles 渲染设置 |
| `water_kit.py` | 静态海面 `build_water(fine_x, fine_y, extent, split, detail=None, weight=None)` → `Water_Surface`（z=0 平面，按 `split<0` 分 `Water_Lagoon` / `Water_Ocean`）；`detail` 矩形列表加密成细格 + 顶点色 `Wave`（`weight` 回调 × 边缘渐隐） |
| `route_export.py` | `write_centerline_json` / `write_route_json`（Godot 轴换算）/ `export_glb` |
| `city_kit.py` | 城市楼房套件：`Geo`（含窗格 `window` UV + `Col` 契约）、窗格亮暗 / 室内样式、`banded_body` / `punched_windows`（`fins` 壁柱 + `belt` 腰线 + 窗楣几何分层） / `balconies` / `roof` / `shop_bays`（门框 / 竖梃 / 卷帘盒 / 台阶） / `podium`（檐口 + 深色压顶线 + 雨棚斜撑） / `low_extras`（低层空调 / 落水管 / 屋顶招牌架） / `sign_stack`、19 套 `archetypes()`、街块 `pad_with_cuts` / `grid_street_markings` / `skyline_meshes`（剪影屋顶：女儿墙 / 设备间 / 水塔 / `taper_block` · `gable_block` 斜顶冠） |
| `street_kit.py` | 城市街具 10 套网格：`lamp_mesh` / `signal_mesh` / `vending_mesh` / `pole_mesh` / `car_mesh` / `bus_stop_mesh` / `bench_mesh` / `bin_mesh` / `utility_box_mesh` / `road_sign_mesh`（原点底面中心、局部 -Y 为正面） |
| `expressway_kit.py` | 高架快速路：`build_expressway(tr, scale, terrain, ...)`（桥面 / 防撞墙 / 桥墩 / 桥面标线 / 门架基柱） |
| `inventory_kit.py` | 物体清单 `objects.json`（`main(map_dir, generated_by)`，四图 `scripts/inventory.py` 的 shim） |
| `verify_kit.py` | 验收框架 `CheckRunner`（PASS/FAIL + `verify_report.json`）+ `world_verts` / `tri_count` / `nearest` + 四图共用 `check_build_contract` / `check_collision_meshes` + 窗户数据契约门禁 `check_city_windows` |

**Blender 侧 atoll 模板**（`source/maps/atoll/scripts/`；标 ★ 的是 `lib/` 的薄适配层 / 只剩 atoll 私有的部分）

| 文件 | 管什么 |
| --- | --- |
| `build.py` | 入口：按序 build → `build_manifest.json` → `track_centerline.json` / `route.json` → `export_glb()`（导出调 `route_export`） |
| `layout.py` | 路线中心线、`Track` 类、地形高度场与 reef / veg 权重（`terrain_info`）—— 新地图必须自己写这类东西（协议见 `lib/README.md`） |
| `track.py` ★ | 薄 shim：`from track_kit import *` |
| `terrain.py` | `Terrain_Island_Seabed`（3 材质 + `masks`）与 `COL_Terrain`（atoll 高度场模板） |
| `water.py` ★ | 薄封装：`FINE_X` / `FINE_Y` / `EXTENT` + `L.ring_dist` 传给 `water_kit.build_water`（`Water_Surface` 网格生成在 `lib/water_kit.py`） |
| `flora.py` ★ | 摆放（`grove_sections` / `build_flora`：道路行道树 / 路边绿篱草带 / 岛内网格行 / S 弯椰林行 / 海岸带）；网格生成器来自 `flora_kit` |
| `props.py` ★ | 摆放（`_seg_dist` / `_water_spot` / `build_props`：礁石 / 珊瑚 / 鱼群 / 贝壳 + 海边生活道具，`info["beach"]` 计数；`place_coral` 按源 mesh 高度 × 缩放把珊瑚顶压在水面下 ≥1.2 m，`CORAL_CLEAR`；毛巾 `towel_object` 用 `beach_kit.towel_mesh` 并逐顶点贴地形（`+0.032 m`，沙面粗网格会戳穿更低的抬升），红 / 奶油布身交替、条纹用另一个 canvas 槽）；生成器来自 `reef_kit` / `beach_kit` |
| `buildings.py` ★ | 摆放（`build_buildings`）；几何来自 `villa_kit` |
| `scene_setup.py` / `preview_map.py` | 预览用相机 / 灯光 / 渲染（相机与预设 atoll 私有，世界/太阳/渲染调 `scene_kit`；不进 glb） |
| `common.py` ★ | 薄 shim：`from blender_kit import *`（+ atoll 场景名） |
| `verify.py` | 验收（检查项 atoll 私有，框架调 `verify_kit`；只读交付文件） |
| `inventory.py` | 读 `atoll.blend` 生成物体清单 `../objects.json`（`make map-inventory`） |
| `trace_route.py` | 从 `route_reference.png` 提取中心线（一次性工具） |

**Godot 侧**

| 文件 | 管什么 |
| --- | --- |
| `scripts/core/map_asset.gd` | 读 `<id>.glb` / `<id>.route.json` 的唯一入口；起终点 / 检查点统一成通用标记门（`start_spec` / `checkpoint_specs` / `gate_specs`）；`spawn_spec` / `start()` 给发车位（`spawn`，缺省回退 `start`）；过线原语 `gate_crossing(gate, from, to, half_width)` / `start_line_crossed(map_id, from, to)`（沿 forward 交叉 ±1、横向超宽 0） |
| `scripts/game/session.gd` | `_build_map_from_model()`：用 `CACHE_MODE_IGNORE` 载入模型（每局一份独立 Mesh / 材质，避免上一局 apply 过的材质留在资源缓存里）→ 实例化 → `MapMaterials.apply(model, water_cfg, rain, window_glow)` → `WaterReflection`（水面平面反射）→ `StartLights.build()` → `COL_*` → 碰撞体 → 通用标记门（`_build_gates`：起终点 `StartFinish` + 检查点 `CheckpointNN`）；`_build_environment()` 的 HDRI 分支用 `sky_drift.gdshader`（`SKY_DRIFT_SHADER`，`PROCESS_MODE_INCREMENTAL`，缺失退回 `PanoramaSkyMaterial`），本局 `rain > 0`（`rain = CarSpecs.roll_rain(...)`）时挂 `RainOverlay`（CanvasLayer 5）；`_apply_quality()` 把画质设置（Glow / SSR / SSAO / 体积雾 `volumetric_fog_enabled` + `vfog_*`）写进 `Environment`（`apply_render_settings()` 暂停菜单改设置时调同一套）；`_build_birds()` 建 `BirdFlock`；`_build_vehicle()` 后建 `SkidMarks` / `WheelFx` / `ExhaustFx` / `ImpactFx`（每物理帧喂车辆状态）；起步倒计时 / 输入锁 / `race_started` / `skip_countdown()` |
| `scripts/game/water_reflection.gd` | 水面平面反射（`WaterReflection`）：关于水面 y=0 镜像的主相机渲染到半分辨率 `SubViewport`，`water.gdshader` 采它当反射色（纹理左右翻转 → `1-SCREEN_UV.x`）；没有水面材质的地图不建 |
| `scripts/game/start_lights.gd` | 起步灯控制（`StartLights`）：按节点名找 `Sign_StartLight_01..05`，共享 off / red / green 发光材质用 surface override 逐盏切换；`show_state()` / `flash_green()` / `all_off()` |
| `scripts/game/map_materials.gd` | `MATERIALS` / `NOISE` / `WATER` / `FOLIAGE` / `SWIM` / `CORAL` / `WINDOW` / `WALL` / `LAMPS` / `NIGHT_DIM` / `WET` 表、`apply()` 分支（本局 `rain > 0` 时 `apply_wet()` 湿化路面 / 路缘 / 混凝土 + `apply_rain_ripples()` 把水面 `rain_ripple` 设成本局雨强；override 显式写了 `rain_ripple` 的尊重覆盖值）、噪声贴图生成 |
| `scripts/game/rain_overlay.gd` | 雨丝遮罩 `RainOverlay`（`CanvasLayer` layer 5，HUD 之下）：`setup(intensity)` 建全屏 `ColorRect`（节点名 `RainScreen`）挂 `rain_screen.gdshader`，随 viewport `size_changed` 更新 `aspect`；`intensity` = 本局实际雨强 `session.rain`（掷中时 = 天气表的 `rain`） |
| `scripts/game/terrain_blend.gdshader` / `water.gdshader` / `foliage.gdshader` / `banner.gdshader` / `reef_swim.gdshader` / `sky_drift.gdshader` / `coral.gdshader` / `building_window.gdshader` / `city_wall.gdshader` / `rain_screen.gdshader` | 地形混合 / 水面 / 植被（风摆 + 双面逆光 + 程序化 alpha 轮廓 + 叶脉 / 枯边 / 色相抖动）/ 门架横幅布面（风摆 + 褶皱 + 布纹 + 接触阴影 + 透光；布纹 / 褶皱按 `fwidth` 像素足迹距离淡出、低频 `cloth_fold` 防远处细噪点；按实例 surface override，只作用于 `Sign_Gantry_*_Banner`）/ 鱼群（群转 + 浮动 + 摆尾，`SWIM` 表）/ 天空全景（缓慢漂移 + 呼吸）/ 珊瑚 + 珠光贝壳（脑纹 Voronoi / 扇面肋条 / 鹿角环纹 / Fresnel 虹彩，`CORAL` 表）/ 建筑窗户（窗洞进深 / 室内视差 / 片区亮暗分组 / 夜玻璃 Fresnel 反光 / 店面纵深，随天气 `window_glow` 收放，夜间项全乘 `glow`，`WINDOW` 表）/ 混凝土外墙（三平面 `concrete_wall_009` + 夜间压暗 `night_dim` + 街道暖光渗出 + 竖向水渍 + 层间暗带 + 雨天 `wet`，`WALL` 表）/ 雨丝遮罩（canvas_item，三层斜落雨丝，湿度来自天气 `rain`） |
| `scripts/game/skid_marks.gd` | `SkidMarks`：胎痕（`Road` 组 + `Wheel.slip_vector` 超阈值时留痕；MultiMesh 环形缓冲 2048 段、`skid.gdshader` 里按 `INSTANCE_CUSTOM = (strength, birth, life, seed)` 淡出，`now` uniform 由脚本喂，暂停时冻结） |
| `scripts/game/wheel_fx.gd` | `WheelFx`：每轮 3 套 GPUParticles3D —— 胎烟（干路打滑）/ 离地扬尘（非 `Road` 组 + 车速）/ 雨天水雾（`rain > 0` + 湿路高速）；`amount_ratio` 按强度写、平时 `emitting = false` |
| `scripts/game/exhaust_fx.gd` | `ExhaustFx`：每根尾管（`CarModel.exhaust_tips`）一组尾气烟 + 回火 one_shot；换挡 `puff()`、高转收油（油门明显回落 + 转速 > 62% + 车在动）`restart()`，0.45 s 冷却 |
| `scripts/game/impact_fx.gd` | `ImpactFx`：撞墙火花 / 尘土（one_shot，对齐接触法线）+ 橙色 OmniLight 闪光（0.13 s 衰减）；`burst(pos, normal, strength, soft_surface)` 由 `_on_body_entered` 按冲量调 |
| `scripts/game/fx_assets.gd` | `FxAssets`：车辆粒子工具（见下方 shader 行）：环境底色 `light_tint(env_cfg)`、`puff_material` / `spark_material`、`alpha_ramp` / `scale_curve`、`new_emitter`（默认 `amount_ratio = 0`、不投影） |
| `scripts/game/puff.gdshader` / `spark.gdshader` / `skid.gdshader` | 车辆特效 shader（0 贴图）：软广告牌烟雾（`INV_VIEW_MATRIX` 自建 billboard + 面内旋转、fbm 噪声蚀边、`tint` 按天气写）/ 叠加发光火花 / 胎痕薄片（边缘软化 + 噪声条纹 + 寿命淡出） |
| `scripts/game/bird_flock.gd` | `BirdFlock`：海鸥群（单 `MultiMeshInstance3D`，每群固定只数 `PER_GROUP`），**按地图配置** `TRACKS[<id>]["birds"]`（`groups` / `lateral` / `altitude` / 可选 `sample`；不写就没有）。群中心取 `route.json` 中心线采样点 + 横向 / 高度偏移，每帧脚本写实例变换（绕群中心盘旋 + 切线朝向 + 压翼），网格程序化 |
| `scripts/game/bird.gdshader` | 海鸥：`unshaded` + 顶点色（机身白灰 → 翼尖深灰）× 天气底色 `tint`；按局部翼展坐标 `|x|` 做拍翅（翼尖幅度最大），时钟 `now` 由脚本传入 |
| `scripts/game/camera_rig.gd` | 跟随相机（视角表 / 鼠标视角 / 拍照模式 / 撞击震动）；速度感动态 FOV：`fov = 视角表 fov + _fov_boost`（最多 +4° @ 62 m/s，`_apply_view` / snap / 拍照模式归零） |
| `scripts/game/car_specs.gd` | `TRACKS`：显示名、3 张实机景色照 `shots`、天空 HDRI / 太阳 / 雾 / 曝光、可选 `weathers` / `weather`（默认天气档）与 `weather_over`（地图级按天气覆盖，如 tokyo 的 `day` 晴天 / 各档压薄体积雾 / 夜色档 `glow_threshold` / `ssao_radius` / `ssao_intensity`）；`WEATHERS`：天气档（含体积雾 `vfog_density / vfog_albedo / vfog_anisotropy / vfog_length / vfog_ambient`、环境光补光 `ambient_color`、前照灯倍率 `headlight`、下雨 `rain_chance` / `rain`，键名在 `WEATHER_ENV_KEYS` 里过门禁）；`TRACKS[<id>]["birds"]`：可选的海鸥群配置（键名在 `BIRD_KEYS` 里过门禁） |
| `tools/test_model_map.gd` | 模型地图门禁（glb / route / `COL_*` / 出生点 / 通用标记门（起终点 + 检查点）/ 起跑线 + 格号 + `start_line_crossed` 过线平面 / 鱼群 `SWIM` + `Swim` 顶点色 / HDRI 天空 shader / 小地图 / 材质表 / 天气探针（每档天气的太阳 / 曝光 / 雾 / 体积雾开关与 `vfog_*`）/ 海鸥群配置合法性与实际建出的群数（没配就不建）/ 雨景：每档天气 `rain_chance` / `rain` 合法（0..1，概率>0 ⇒ 雨强>0）、`roll_rain` 边界（roll=0 必下水强=rain、roll≥概率必不下）、默认天气固定骰子干爽（无 `RainOverlay` + 路面无清漆）、阴天固定骰子没掷中也不建 `RainOverlay`、每档 roll=0 探针 `intensity` 对上、雨档 session（雨强最大的档）路面变湿 + 水面 `rain_ripple` = 本局雨强 + 与晴天材质不共享 / 窗户材质是 `building_window.gdshader` 且 `glow` = 天气 `window_glow` / 混凝土外墙走 `city_wall.gdshader`（三张贴图 / `night_dim` / `glow` 一致）/ 夜色档 `glow_threshold` / `ssao_radius` / `ssao_intensity` 落到 `Environment`，辉光开关只听设置 `RenderSettings.glow_enabled()`） |
| `assets/textures/pbr/` | CC0 贴图（`<id>/<id>_{diff,nor_gl,arm}_1k.jpg`） |
