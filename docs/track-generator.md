# 自研地图：样条驱动的赛道生成

> 目标：放弃 NFS5 导入地图模型，改为自研地图。赛道由**样条线**驱动生成，支持
> 分叉路线、隧道、大桥、半山腰（悬崖）、左右两侧地形不同（一边悬崖 / 一边山体 /
> 一边护栏），赛道两侧布景涵盖树林、房子、城市、高速公路等多元场景。
>
> 状态：**M0 + M1 + M2 + M3 + M4 已实现，M5 已做完（M5a 沿路小件、M5b 建筑群、M5c 平行高速路 + triplanar、M5d 跨路龙门架 + 高速车流）**（2026-12-22）——
> 手写 YAML 描述 → 样条求值 → 等弧长烘焙 → 编译成赛道数据 → 运行时重建路面 +
> 走廊带地形（世界空间 triplanar 材质）+ 护栏 + 生物群系与植被散布 + 桥（谷底 / 箱梁 /
> 桥墩 / 防撞墙 / 桥台）+ 隧道（拱形洞身 / 外壳 / 洞门环 / 套环 / 灯带 / 洞内光源）+
> 分叉支线 + 沿路小件（路灯 / 路牌 / 隔离墩 / 围挡 / 路锥）+ 建筑群（郊区房 / 商业楼 /
> 厂房）+ 平行高速路（高架：路面 / 箱梁 / 混凝土护栏 / 桥墩 + 背景车流 + 跨路龙门架），
> 跑通并有门禁守着。M6（性能）进行中：三角面预算 + 分块剔除已做，静态几何分块 +
> 碰撞网格简化已做。

## 0. 先说结论

- **现有管线约一半可以直接复用**：`scripts/core/track_data.gd`（数据加载 + 空间哈希
  投影）、`scripts/game/track_builder.gd`（横截面铺条带）、`scripts/game/session.gd`
  的三层装配、`tools/test_track.gd` 门禁框架都在。真正要新写的是**数据 authoring
  端**（现在是从导入模型反推）和**地形 / 布景生成**。
- **视觉上零差别的部分（路面保真）可以整体扔掉**。自研路面是连续曲面，导入模型的
  路面是马赛克式铺装（材质带逐三角断裂、有接缝），自研反而更平顺。
- **最大风险是分叉（junction）**，其次是隧道 / 桥下地形与走廊带的接缝。
- **建议先做 1 条完全自研的赛道**（3~5 km 山道，含悬崖 + 隧道 + 分叉）跑通全管线，
  量出真实成本，再决定是否全量替换 9 条导入赛道。

### M0 做完了什么

| 文件                                 | 干什么                                                                   |
| ------------------------------------ | ------------------------------------------------------------------------ |
| `source/tracks/straight_test.yaml` | 手写的直线测试赛道：400 m 直道，路宽 9 m → 7 m，沥青 + 碎石路肩         |
| `tools/lib/yaml.mjs`               | YAML 子集读取器（仓库不引第三方依赖，Node 也不自带 YAML）                |
| `tools/lib/spline.mjs`             | 向心 Catmull-Rom 样条 + 弧长表 + 等弧长烘焙                              |
| `tools/compile_tracks.mjs`         | YAML → `generated/tracks/<id>.json` + `generated/minimap/<id>.json` |
| `tools/test_track_yaml.mjs`        | 编译侧一致性门禁（读取器 / 样条 / 模型）                                 |
| `scripts/game/session.gd`          | 支持「没有导入模型」的赛道：只建路面，不建景观                           |
| `scripts/game/car_specs.gd`        | `straight_test` 赛道条目                                               |
| `tools/render_art.gd`              | 没有导入模型时，缩略图从赛道数据画                                       |

跑法：

```bash
make tracks-yaml      # 编译 source/tracks/*.yaml → generated/tracks/*.json
make test-track-yaml  # 编译侧门禁
make test-track       # 运行时门禁（路面 / 起跑线 / 检查点）
```

**M0 没做的**：地形（走廊带、悬崖、山体）、隧道、桥、分叉、布景 —— 直线赛道周围现在
是空的，缩略图里垫了一块地面底板占位。路线只支持一条（分叉是 M4）；弯道超高
（bank）还没有，因为运行时的横断面只认平面。

### M1 做完了什么

走廊带地形 + 护栏，跟 M0 一样是**手写描述 → 编译 → 运行时展开**，并且有门禁守着。

| 文件                                 | 干什么                                                                                                 |
| ------------------------------------ | ------------------------------------------------------------------------------------------------------ |
| `tools/compile_tracks.mjs`         | 解析 `terrain` / `structures` 段并校验（剖面坡折点数一致、分段首尾相接、材质已定义、结构类型合法） |
| `scripts/core/track_data.gd`       | `has_terrain()` / `terrain_at(s)` —— 按弧长给出**混合后**的左右剖面                        |
| `scripts/game/track_terrain.gd`    | 走廊带扫掠地形：逐采样点读左右剖面，相邻采样的坡折点缝成条带                                           |
| `scripts/game/track_structures.gd` | 护栏扫掠几何：W 型横梁断面沿路缘拖出 + 每 4 m 一根立柱                                                 |
| `scripts/game/session.gd`          | 装配地形（组 `Grass`）与结构（组 `Grass`）                                                         |
| `tools/test_track_yaml.mjs`        | 编译侧地形 / 结构校验门禁                                                                              |
| `tools/test_track.gd`              | 运行时门禁：地面连续、不侵路面、不翻面、护栏位置与高度                                                 |

**M1 的几条定下来的规矩**：

- **地形剖面 = 坡折点序列**：`out`（离路缘的横向距离，米）/ `dz`（相对路面的高度
  偏移，负 = 下降）/ `mat`（这一段地形的材质）。两个坡折点之间是一块地形面 ——
  `out` 差得多、`dz` 差得多的时候，那一块就是悬崖。
- **左右各一套剖面** → 「一边悬崖一边山体」天然成立（`terrain.segments` 的每段给
  `left` / `right` 两个剖面名，可以是同一个）。
- **剖面之间在交界处混合**（`terrain.blend`，米）：一个坡折点对一个坡折点地插值。
  所以**所有剖面的坡折点数必须一样** —— 编译器会报错，不会默默拼一条竖缝。
- **地形法线按条带平直**：平滑法线会把悬崖边缘磨圆，边缘要看得见。
- **地形贴图按世界 XZ 投影**（`uv1_scale` = 材质 `u_scale`）：横向步长越远越疏，
  贴图不能跟着拉伸。triplanar 留到 M5。
- **地形与结构进 `Grass` 组**，不是 `Road`：轮胎离地打滑按组查表面参数。
- **护栏是扫出来的，不是模型**：W 型断面（`(横向, 高度)` 折线）沿路缘拖出 +
  每 4 m 一根立柱。路怎么弯，护栏就跟着弯，不用美术逐段画。

**M1 没做的**：左右剖面还是各用各的、**没有布景**（树 / 房子 / 城市）、没有隧道、
没有桥、没有分叉；地形只有走廊（远景是超宽带状四边形，贴图被拉伸，靠雾遮）。
地形贴图借的是 NFS5 的素材（`abgs` 草地 / `abrc` 岩石 / `grbe` 碎石），
自研贴图是 M5 的活。

### M2 做完了什么

**左右不对称剖面 + 悬崖 + 生物群系 + 植被散布**，素材也换成了自研的那一套。

| 文件 | 干什么 |
| --- | --- |
| `tools/compile_tracks.mjs` | 坡折点数改成**按侧**校验；新增 `biomes` 段（群系 / 密度 / 模型名），模型名对着素材清单查 |
| `scripts/core/track_data.gd` | 生物群系解码（`biome_at(s)`）、地形表面高度（`terrain_surface_height`）、坡度（`terrain_slope_at`） |
| `scripts/game/track_scatter.gd` | 植被散布：确定性的、按每公顷密度、避开路面与陡坡 |
| `scripts/game/session.gd` | 装配植被：每个模型一个 MultiMesh + 可撞的植物给圆柱碰撞 |
| `scripts/core/renfs_mesh.gd` | 材质认 `normal` / `orm` 两张贴图（AO 读 R / 粗糙度读 G / 金属度读 B） |
| `tools/fetch_scenery_assets.mjs` | 从 Poly Haven / Kenney 拉素材（CC0），写清单 |
| `tools/import_scenery_models.mjs` | 从素材包里挑模型、改名、按尺度定缩放系数 |
| `tools/test_track_yaml.mjs` | 编译侧：按侧的坡折点数、群系分段 / 密度 / 模型路径 |
| `tools/test_track.gd` | 运行时：两边剖面不一样、有悬崖面、植被不在路上 / 不在陡坡 / 站在地上 / 每次一样 |

**M2 的几条定下来的规矩**：

- **坡折点数只要同一侧一致**。左右可以不一样（测试道：左边 4 个、右边 3 个）——
  这就是「一边悬崖一边山体」的写法。交界处仍是一个坡折点对一个坡折点地混合。
- **悬崖就是剖面里一块很陡的带**：`out` 只走出去一点点、`dz` 掉下去很多（测试道
  的第一块：1.5 m 掉 6 m，坡度 3.9）。没有单独的「悬崖」开关，全看剖面怎么画。
- **地形的高度以网格为准**：两个采样之间的地面是把两份剖面的坡折点缝出来的
  双线性面，不是哪一份剖面的高度。`terrain_surface_height(s, out, side)` 算的就是
  它 —— 散布和门禁都调这一个函数，于是「植物站在地上」可以按 0.1 m 判。
- **生物群系**：沿路线分段，每段一种群系，交界处按 `blend`（米）混合密度。
  密度单位是**每公顷**的株数。材质不能混合，取更近的那一侧。
- **散布是确定性的**：种子来自赛道 id 的哈希 —— 同一条赛道每次长出来的是同一片
  林子，改描述才会变。
- **散布还要看地面**：离路缘不到 `margin` 的不长（草 0.6 m / 石 1.5 m / 灌木 2 m /
  树 3 m）；坡度超过 `max_slope` 的不长（树 0.7 / 灌木 1.2 / 石 1.6 / 草 2.5）——
  悬崖上只剩裸岩。
- **植被用 MultiMesh**：一个模型一批，几百棵树就是几次 draw call。可撞的（树、石）
  另给一个静态体，每棵一个圆柱。
- **素材全是 CC0**（Poly Haven 贴图 + Kenney 模型），逐文件的来源和 SHA-256 记在
  `assets/scenery/MANIFEST.json`，见 `assets/scenery/README.md`。

**M2 没做的**：隧道 / 桥 / 分叉 / 房子与城市（M3~M5）；Kenney 的树是它自己的
青绿色调（低模玩具风格），写实配色留到 M5 自研贴图那一步；远景仍是走廊边缘。

### M3 做完了什么

**桥 + 隧道**：路面可以「穿过去」了 —— 描述里加了 `features` 段，桥和隧道都是
**沿路扫出来的**（和护栏同一种做法），不用美术逐段建模。

| 文件 | 干什么 |
| --- | --- |
| `tools/compile_tracks.mjs` | 新增 `features` 段并校验：类型、范围、最短 10 m、互不重叠；桥墩位置（显式 `piers` 或按 `pier_spacing` 自动等距）；隧道的 `lights`。顺手补上 `materials` 的 `normal` / `orm` 写出（M2 只读进来、写 JSON 时漏了） |
| `scripts/core/track_data.gd` | `features` / `has_features()` / `feature_at(s)` / `feature_type_at(s)` / `features_of(type)`；`across_road_y_at(s, lateral)` —— 路面正下方那块地面的高度（左右剖面第一个坡折点插值）；地形 / 群系的混合改成**以边界为中心各混一半**（原来在边界处两边各混到对方，地面和密度会跳变） |
| `scripts/game/track_features.gd` | 新文件：桥（箱梁 / 墩柱 / 防撞墙 / 两端桥台）与隧道（拱形内壁 / 外壳 / 洞门套环 + 门脸环 / 灯带 / 洞内光源）的扫掠几何；`build` 额外返回 `lights`（位置 / 颜色 / 射程 / 能量） |
| `scripts/game/track_terrain.gd` | 桥段的「谷底」闭合 `_across`：两侧走廊带之间补一块地面，桥墩落在它上面 |
| `scripts/game/track_scatter.gd` | 隧道段不散布植被（壳里不该长树） |
| `scripts/game/session.gd` | 装配特征件（组 `Grass`，带碰撞）；按 `lights` 创建 `OmniLight3D`（不投影，阴影交给灯带自发光） |
| `source/tracks/straight_test.yaml` | 峡谷地形 + 80~200 m 的桥（4 个桥墩）、山体地形 + 290~350 m 的隧道；新增 `concrete` 材质 |
| `tools/test_track_yaml.mjs` | 编译侧：特征的形状 / 范围 / 桥墩位置 / 隧道灯；材质带齐 normal / orm |
| `tools/test_track.gd` | 运行时：桥有箱梁 / 两侧防撞墙 / 不高于防撞墙 / 两端各有一个桥台、每根桥墩落在桥下的地面上；隧道两侧有墙、拱顶封住路面、有外壳、两端有朝外的洞门、有洞门套环且伸出两端、有灯带、有洞内光源（在路面之上、拱顶之下、沿路线等距且有灯）、洞里不长植被 |

**M3 的几条定下来的规矩**：

- **桥就是一段「地面掉下去」的路**：地形在桥段用深谷剖面（测试道 `gorge_l` /
  `gorge_r`：路缘处就掉到 −26 m），桥面还是原来的路面高度。箱梁挂在路面下 1.2 m，
  两根墩柱落到**路缘处地面高度按路面宽度线性插值**出来的谷底 —— 这个高度
  `across_road_y_at` 和地形网格是同一个数，所以「墩底落地」可以按 0.3 m 判。
- **桥下的地面是地形补的**：走廊带只铺路两侧，路面正下方原本是空的。桥段由
  `TrackTerrain` 用左右剖面的第一个坡折点缝一块谷底（`_across`），不然从桥上往下
  看是个洞。
- **隧道是套在路外面的壳**，不是在地形上挖洞：走廊带铺不到路面正上方，所以隧道
  自带拱形内壁 + 外壳（岩体，厚 2.2 m）+ 两端洞门环 + 灯带，地形**不动**（可以在
  隧道段换成陡起的山体剖面，把壳体埋进山坡 —— 测试道就是这么写的）。
  原计划「地形走廊带闭合成山包」的做法放弃：走廊带在路面宽度内没有几何。
- **洞口是一个环 + 一个套环**：门脸环把内拱到外壳之间的空间封住，**洞门套环**是
  沿开口外扩 0.8 m、伸出山体 1.0 m 的混凝土短管（内壁 / 外壁 / 端环三份面），
  法线朝外（入口朝 −切线、出口朝 +切线），门脸不会朝里。
- **桥台是桥两端的挡墙**：在桥的起止采样点各放一个横跨路面的混凝土箱体，从路面下
  一直到桥下地面以下 0.4 m（同时盖住箱梁敞开的端面），桥和陆地不再悬空断开。
- **桥的构件挂在路面上**：箱梁、防撞墙、桥墩、桥台、洞门套环全部从路面几何派生，
  没有一处写死坐标；改路线时它们跟着走。
- **隧道里有真的光源**：`lights: true` 时每 15 m 放一盏 `OmniLight3D`（离洞两端
  4 m 起算，高 3.4 m，射程 14 m、能量 1.8，颜色与灯带相同，不投影），灯带本身
  仍是自发光的条带。门禁会检查光源数量、位置（在路面之上、拱顶之下）和间距。
- **自定义网格的绕向必须和法线一致**：Godot 的正面是**从正面看顺时针**（三角的
  叉积 = −法线），双面材质（`CULL_DISABLED`）会把背面法线翻到反面 —— 绕向反了
  的网格看起来还在，却整片不受太阳和灯光照射（M3 收尾时发现并全量修正）。
- **特征段互不重叠**，最短 10 m；编译器不认得的类型直接报错。
- **隧道段不散布植被**：壳不是地面，树穿过壳就像从没有的山里长出来。
- **过渡带混合以边界为中心**：地形 / 群系的 `blend` 现在跨边界各占一半
  （`boundary ± blend/2`），两段在边界处都是「各混一半」，不再跳变。

**M3 没做的**：分叉（M4）、房子与城市（M5）、LOD / 分块（M6）。收尾时补了桥台、
洞门套环和洞内光源；隧道照明仍是静态点光（不投影、不随车辆移动），桥台与套环
是素混凝土箱体，没有贴花 / 排水口之类的细节。

### M4 做完了什么

**分叉（支线）**：路线可以「分出去、再并回来」了 —— 描述里加了 `branches` 段，
支线是一小段**相对主线写控制点**（主线弧长 `s` + 横向偏移 `lateral`）的独立路线，
编译成自己的采样与横截面，运行时用同一套铺路代码铺出来。

| 文件 | 干什么 |
| --- | --- |
| `tools/compile_tracks.mjs` | 新增 `branches` 段并校验（id 唯一、范围、最短 20 m、不与 features / 其它支线重叠、points ≥ 3 且 `s` 递增、首尾点在主线上、中间点同侧且最远 ≥ 4 m）；`buildBranches` 把相对坐标换成世界坐标（`spline.at(s)` + 右向量 × `lateral`，`y` 取主线高度）再建样条、等弧长烘焙、算横截面；抽出 `flattenSamples` 与主线共用；编译摘要打印支线数与长度 |
| `scripts/core/track_data.gd` | `branches` 解码；`has_branches()` / `branch_at(s)` / `branch_routes()` —— 后者把每条支线的采样包成一个 `TrackData`（共享主线材质），所以支线能被 `project` / `point_at` / `sample` 当路线一样查 |
| `scripts/game/track_branches.gd` | 新文件：`TrackBranches.build(track)` 逐支线复用 `TrackBuilder.build_road`，返回 `{id, from_s, to_s, meshes, faces, length, samples}`；路面整体抬高 `BRANCH_LIFT = 0.02` m |
| `scripts/game/session.gd` | 装配支线路面（`BranchMesh%d`，抬高 0.02 m），碰撞面并入主线 `RoadShape`（同一 `Road` 组，轮胎在支线上照样算沥青） |
| `scripts/game/track_scatter.gd` | 散布跳过支线：落点投影到支线在路面上（`on_road`）或横向在路宽 + `margin` 内的不要 |
| `source/tracks/straight_test.yaml` | 段 190~280 m 的地形换成平面剖面（`flat_l` / `flat_r`，路缘外都是 −0.15 m 草地）+ `bypass` 支线（200→270 m，10 个控制点，最远往右 12 m，长 75.3 m / 39 采样） |
| `tools/test_track_yaml.mjs` | 编译侧：支线 id / 范围 / 最短长度 / 不与特征重叠、采样间隔、横截面相接、两端接主线 ≤ 0.1 m、离开主线 > 6 m、末采样 `s` 与 `length` 一致 |
| `tools/test_track.gd` | 运行时 `_check_branch`：两端接主线 ≤ 0.1 m、中线连续（采样间隔误差 < spacing×0.25、最大转角 < 35°）、离开主线 ≥ 6 m、路面三角 > 100 且每个采样点都有路面、路面在主线高度上（< 0.15 m）、外侧肩线贴地（< 0.5 m）、支线上无植被 |

**M4 的几条定下来的规矩**：

- **支线写在 `branches`，不是第二条 `routes`**：`routes` 只允许一条主线（写多条会报错
  并指路到 `branches`）。
- **支线用相对坐标写**：`{ s, lateral }` —— 主线上弧长 `s` 处、往右 `lateral` 米
  （负 = 往左）。第一个点必须是 `{ from_s, 0 }`、最后一个必须是 `{ to_s, 0 }`，
  所以支线一定从主线分出去、再并回主线。
- **支线只在一侧**：中间控制点的 `lateral` 不能有正有负（跨过主线就等于穿过主路线）。
- **支线至少 20 m、最远至少离开主线 4 m**（后者是在 `points` 中间的；门上写死，
  否则「支线」等于主线的复制品）。
- **支线不能穿过桥 / 隧道，也不能和另一条支线重叠**。
- **支线宽度默认跟着主线**（`s` 处的路宽）—— 分叉口和主线一样宽，接得上没有台阶。
- **支线用的是「土办法」，不是 TIN**：分叉口不是把两条路缝成一块三角网，而是
  **各自铺、重叠处把支线抬高 2 cm**（`TrackBranches.BRANCH_LIFT`）压住 z-fighting。
  观感是在分叉口能看到两条路叠在一起的一片，但不会闪、不会漏，而且支线整条复用
  主线的铺路代码（横截面 / 材质 / 碰撞都一样）。
- **支线要铺在平地上**：地形是走廊带、只铺主线两侧，支线离开主线后如果地形在起伏
  （悬崖 / 山脊），地面会从支线路面里穿出来。测试道在支线段把剖面换成了平面
  （`flat_l` / `flat_r`）。非平面地形穿支线留作已知局限。
- **支线的碰撞并进主线 `RoadShape`**：不是单独的 `StaticBody3D` —— 轮胎查表面材质
  只看 `Road` 组，并进同一个体，支线上就是沥青。
- **支线上不长植被**：支线也是路。
- **小地图暂时只画主线**（M4 没做支线的路网）。

**M4 没做的**：小地图的支线、支线高程变化（支线 `y` 现在等于主线 `y`）、
分叉口的真实三角化（TIN）、非平面地形上的支线、支线穿过桥 / 隧道（编译器直接
拒）。

### M5 做完了什么（M5a：沿路小件）

**props（路灯 / 路牌 / 隔离墩 / 围挡 / 路锥）**：描述里加了 `props` 段，把素材库里
`structures` 组的模型按规则沿路摆出去 —— 规则是「模型 + 侧 + 范围 + 间距 + 离路缘
偏移 + 朝向」，运行时算位置、落地、给碰撞。

| 文件 | 干什么 |
| --- | --- |
| `tools/compile_tracks.mjs` | 新增 `props` 段并校验（模型在素材清单里且属于 `structures` 组、`side` 合法、范围在路线内、`spacing ≥ 2 m`、`offset ≥ 0`、`facing ∈ along / against / road / out`、`yaw` 是数字）；把模型路径和缩放系数写进赛道数据；摘要打印小件规则数 |
| `scripts/core/track_data.gd` | `props` 解码；`has_props()` |
| `scripts/game/track_props.gd` | 新文件：`TrackProps.build(track)` 逐规则按 `from_s + k × spacing` 算位置（左右边缘 + `offset`，高度走 `ground_y_at`），跳过桥上 / 隧道里 / 支线上 / 坡度 > 0.8 的位置；按 `facing` + `yaw` 算朝向；返回 `{instances: {模型路径: [{pos, yaw, scale, model, rule, side, s, offset}]}, count}` |
| `scripts/game/session.gd` | `_build_props`：模型按部件拆成 MeshInstance3D 用的 MultiMesh（模型是导入场景，收集各 MeshInstance3D 的网格 + 局部变换，一次实例化一批）；每个小件按模型包围盒（乘缩放、按 yaw 旋转）给一个 `BoxShape3D` 碰撞盒，全部并进 `PropsBody`（`Scenery` 组） |
| `source/tracks/straight_test.yaml` | 7 条 `props` 规则：路灯 `lamp_curved` 两侧 0~400 m 每 30 m、警告牌 `sign_warning` 275 / 375 m、停车牌 `sign_stop` 45 m、平地段左侧隔离墩 `barrier_new_jersey` 190~280 m 每 2.4 m + 围挡 `fence_construction` 190~280 m 每 4 m、平地段右侧路锥 `cone` 195~280 m 每 12 m（共摆出 62 个） |
| `tools/test_track_yaml.mjs` | 编译侧：`props` 是列表且非空、模型路径在 `structures/` 下且文件存在、`scale > 0`、侧 / 朝向合法、范围 / 间距 / 偏移 / yaw 合法；要求测试道上有路灯 / 警告牌 / 隔离墩 / 围挡 / 路锥 |
| `tools/test_track.gd` | 运行时 `_check_props`：小件能建出来（> 0 个）、**不在路面上**、**不在桥上 / 隧道里**、**不在支线路上**、**不在陡坡上**（坡度 ≤ 0.8）、**站在地上**（离地 < 0.05 m）、**沿规则等间距**（相邻步长是 spacing 的整数倍、误差 ≤ 0.05 m，跳过的位置只能是桥 / 隧道 / 支线 / 陡坡）、**规则要求的侧都摆得到**（`both` 两侧都有、`left` / `right` 不越侧） |

**M5a 的几条定下来的规矩**：

- **`props` 是「摆件规则」，不是坐标**：位置由「主线路由 + 侧的边缘 + offset」算出来，
  改路线挪路宽时小件跟着走；桥和隧道上没有路缘外地面，自动跳过（不报错）。
- **模型只认素材清单里的 `structures` 组**（路灯 / 路牌 / 隔离墩 / 路锥 / 围挡 / 电杆等）；
  写错名字或拿了植被 / 建筑模型，编译直接报错。
- **朝向按「模型本地 +Z」约定**：`facing` 把模型本地 +Z 指向顺着行车方向（`along`）、
  逆着（`against`）、朝路面中线（`road`）或背离路面（`out`）；`yaw` 再叠加角度。
  路灯灯臂在本地 −Z（背路面 = 灯臂朝路），路牌面板法线在本地 +X（`along` + `yaw: 90`）。
- **跳过规则**：桥上、隧道里、支线上、坡度 > 0.8 的位置不摆（`TrackProps.MAX_SLOPE`），
  门禁验证这些位置确实一个都没有。
- **每个小件都有碰撞盒**：盒子的尺寸是模型包围盒 × 素材缩放，绕 yaw 旋转；全并进一个
  `PropsBody`（`Scenery` 组，静态）。
- **缩放沿用清单 `scale`**（City Kit = 10），写进赛道数据，运行时不读清单。
- **MultiMesh 按「模型 × 部件」分**：一个模型场景里的多个 MeshInstance3D 各自一批
  （目前的小件都是单部件，dumpster 是 3 个），避免一件一个节点。

**M5a 没做的**：建筑群（郊区房 / 商业楼 / 厂房，M5b）、平行高速公路、地形材质
triplanar（M5c）—— 后两项已在 M5b / M5c 补上；跨越路面的龙门架牌（`sign_highway`
需要跨路中心线，现在的 offset 从路缘算，暂未用）；树干 / 路灯上没有影子投放优化。

### M5 做完了什么（M5b：建筑群）

**settlements（郊区房 / 商业楼 / 厂房）**：描述里加了 `settlements` 段，沿路每隔
`spacing` 扎一栋，落在离路缘的 `offset: [最小, 最大]` 带里，模型从池子里挑 ——
房子、商业楼、厂房都用同一套规则。

| 文件 | 干什么 |
| --- | --- |
| `tools/compile_tracks.mjs` | 新增 `settlements` 段并校验（`models` 非空且在素材清单里、属于 `houses` / `buildings` / `industrial` 组、`side` / `facing` 合法、范围在路线内、`spacing ≥ 8 m`、`offset` 是数字或 `[min, max]` 且 `min ≥ 5 m`、`max ≥ min`、`yaw` 是数字）；模型路径 + 缩放写进赛道数据；摘要打印建筑群规则数 |
| `scripts/core/track_data.gd` | `settlements` 解码；`has_settlements()` |
| `scripts/game/track_settlements.gd` | 新文件：`TrackSettlements.build(track)` 逐规则按 `from_s + k × spacing` 排「格」，每格用确定性随机（种子 = 赛道 id + 规则 + 侧 + 格位置）挑模型与偏移带内的位置；跳过桥上 / 隧道里 / 支线上（`BRANCH_MARGIN = 10 m`）/ 地面坡度 > 0.3（自己 + 左右前后各 5 m 各查一次）；朝向复用 `TrackProps._yaw` |
| `scripts/game/session.gd` | 把 `_build_props` 泛化成 `_build_scenery(instances, label)`：`Prop` 与 `Building` 两组都按「模型 × 部件」建 MultiMesh，每个实例按模型包围盒 × 缩放 + yaw 给一个 `BoxShape3D`（`PropBody` / `BuildingBody`，进 `Scenery` 组） |
| `source/tracks/straight_test.yaml` | 平地段 204~272 m 两条建筑群规则：左侧郊区房（`house_01/03/05/07/09`，每 22 m，offset 24~40 m）+ 右侧商业楼（`building_01..04`，每 22 m，offset 26~44 m），共 8 栋（避开 200~270 m 的支线） |
| `tools/test_track_yaml.mjs` | 编译侧：`settlements` 是列表且非空、模型池在建筑组且文件存在、scale > 0、side / facing 合法、范围 / `spacing ≥ 8` / offset 带 / yaw 合法；测试道上有郊区房、有商业楼 |
| `tools/test_track.gd` | 运行时 `_check_settlements`：建筑群能建出来（> 0 栋）、**不在路面上**、**不在桥上 / 隧道里**、**不在支线路上**（10 m 余量）、**不在陡坡上**（坡度 ≤ 0.3）、**落在规则给的 offset 带里**、**站在地上**（离地 < 0.1 m）、**沿规则等间距**（步长是 spacing 的整数倍、误差 ≤ 0.05 m）、**规则要求的侧都摆得到** |

**M5b 的几条定下来的规矩**：

- **建筑按「格」摆**：`s = from_s + k × spacing` 固定，每格从模型池里挑一个模型、
  在 `offset` 带里挑一个偏移 —— 模型和偏移**由赛道 id + 规则 + 侧 + 格位置算出来**
  （不是全局 RNG），所以同一格永远是同一栋楼，在一端加一格不会把整村洗牌。
- **建筑组的模型才认**：只接受 `houses` / `buildings` / `industrial` 三组；写错名字
  或拿了路灯 / 树，编译就报错。
- **摆不下就跳过**：桥上、隧道里、支线 10 m 余量内、地面坡度 > 0.3（自己加上左右前后
  各 5 m 都查）的位置跳过；所以平地段 200~270 m 右侧的支线把靠路的格让给了它。
- **每栋都是实心的**：模型包围盒 × 缩放、绕 yaw 转成 `BoxShape3D`，并进 `BuildingBody`。
- **没有重叠检查**：靠 `spacing ≥ 8 m` 的编译期下限与作者的间距（测试道 22 m）保证
  相邻建筑不挤在一起；写得比房子窄（十多米）就会挨上。

**M5b 没做的**：城市街区规划（贴路成一排的沿街面、路口转角、围墙 / 停车场 /
`fence_wood` 这类围栏摆件）、夜间窗户自发光、建筑与地形的「基础 / 裙脚」（坡地上
仍靠 `MAX_SLOPE` 直接跳过）；工业厂房还没有进测试道（素材在 `industrial/` 20 个）。

### M5 做完了什么（M5c：平行高速路 + 地形 triplanar）

**平行高速路（`highways`）**：另写一条和主线平行、架在不同高度的路 —— 照着主线的
样条走，偏离中线 `lateral` 米、高（或低）`height` 米，桥面下挂箱梁、两侧混凝土护栏，
比地面高的地方每 `pier_spacing` 米一对桥墩落到地面。**地形材质改世界空间 triplanar**：
悬崖、斜坡上的贴图不再被平面投影拉成条纹。

| 文件 | 干什么 |
| --- | --- |
| `tools/compile_tracks.mjs` | 新增 `highways` 段并校验（`id` 非空且不重复、`side` ∈ left/right、范围在路线内、至少 40 m、不能和隧道重叠、`lateral > 0` 且离主线最近边缘 ≥ 1 m、`width > 1`、`height` 是数字、`railings` ∈ both/left/right/none、`pier_spacing ≥ 6 m`）；把高速路烘成自己的采样 + 横截面（`flattenSamples`），写进赛道数据；摘要打印高速路条数 |
| `scripts/core/track_data.gd` | `highways` 解码；`has_highways()`、`highway_routes()`（和支线一样包成小 `TrackData`）、`side_roads()`（支线 + 高速路，给避让查询用） |
| `scripts/game/track_highways.gd` | 新文件：`TrackHighways.build(track)` —— 每条高速路铺路面（`TrackBuilder.build_road`）+ 桥面箱梁与混凝土护栏（`TrackFeatures`，`abutments: false` 不建桥台）+ 每 `pier_spacing` 一根双柱桥墩（落到主线地形 `ground_y_at`，沉 `PIER_SINK = 0.3 m`，高 < 0.5 m 不建）；返回路面 / 桥面 / 桥墩各自的 meshes + faces |
| `scripts/game/track_features.gd` | 桥的特征加 `abutments: false` 选项（高架两头不落地，不建桥台墙） |
| `scripts/core/renfs_mesh.gd` | `make_map_material(rec, cache, triplanar := false)`：`uv1_triplanar` + `uv1_world_triplanar`（世界空间三向投影，`uv1_scale` 仍是 1/m 的密度）；材质缓存键带上是否 triplanar |
| `scripts/game/track_terrain.gd` | 地形材质传 `triplanar = true`；路面继续 UV（车道线要对位） |
| `scripts/game/session.gd` | 装配高速路：路面网格 `HighwayRoadMesh*`，faces 并进 `RoadBody`（`Road` 组，能开）；箱梁 / 护栏 / 桥墩 `HighwayStructMesh*`，faces 进 `HighwayBody`（`Scenery` 组） |
| `scripts/game/track_scatter.gd` / `track_props.gd` / `track_settlements.gd` | 避让改用 `track.side_roads()`：植被、小件、建筑都不落在高速路（及其余量）上 |
| `source/tracks/straight_test.yaml` | 左侧 `highway_left`：0~280 m，离中线 60 m，宽 8 m，高 12 m（高过左侧房顶），护栏 both，每 25 m 一根桥墩（11 站 × 2 柱 = 22 根） |
| `tools/test_track_yaml.mjs` | 编译侧：高速路字段合法、不与隧道重叠、采样横向 = ±lateral（±0.05 m）/ 高度 = 主线 + height（±0.05 m）/ 在指定一侧、带首尾相接、步长 = spacing、末采样与 length 一致；测试道上有带护栏的高速路 |
| `tools/test_track.gd` | 运行时 `_check_highways`：能建出来、路面 / 桥面有面、桥墩柱数 > 0、采样离主线 lateral 且不压主线（`on_road` 为 0）、采样高度 = 主线表面 + height（≤ 0.05 m）、桥面高于地面（最小净空 > 0.5 m）、路面盖住自己的中线（0 洞）、**植被不长在高速路上**（0 株）、护栏高出桥面且 < 1.3 m、每根墩柱是整箱、**墩脚落在主线地形上**（沉 `PIER_SINK`、误差 < 0.15 m）、**墩顶接到箱梁底**（误差 < 0.2 m） |

**M5c 的几条定下来的规矩**：

- **高速路 = 一条独立路线**（和支线同一种东西）：采样从主线的样条偏移
  `lateral` / `height` 烘出来，带自己的横截面与材质带；运行时用同一个 `TrackBuilder` 铺。
- **高度是相对主线路面的**（`height` 可负 = 在主线下面的一层）；桥墩的高度不是写的，
  是拿主线走廊地形在该横向位置的**真实地面**（`ground_y_at`）算出来的。
- **高架的结构面用桥的那一套**（箱梁 + 混凝土护栏）；不叠加 W 型护栏，也不建桥台。
- **不能压在主线上**（离主线最宽处的边缘至少 1 m），**不能和隧道重叠**（会被埋进山体）；
  宽度沿用同一条 `cross_section`（两侧固定 5 m 边），所以宽 < 10 m 才合法。
- **静物都要避让它**：植被 / 沿路小件 / 建筑群把高速路当支线一样避开
  （`TrackData.side_roads()`）。
- **地形 triplanar 是世界空间的**：贴图跟着世界坐标走，相邻条带之间没有 UV 接缝，
  悬崖立面上贴图也不会被拉长；路面仍用 UV（顺路平铺）。

**M5c 没做的**：高速路上的车流 / 路灯 / 龙门架 / 服务区 —— 车流与龙门架已在 M5d 补上，
路灯与服务区仍没有；高速路不能跨越主线（只能在某一侧平行，立交留给以后）；高速路和
支线 / 建筑的交叉；高速路面没有自己的车道线贴图（和主线共用沥青 + 碎石路肩横截面）。

### M5 做完了什么（M5d：跨路龙门架 + 高速路车流）

**跨路龙门架**：`props` 的规则加 `mount: gantry`，模型就**跨在路中线上方**而不是立在
路边（`sign_highway` 本身就是门架：两根柱子 + 横梁 + 两块绿牌）。牌面朝着开过来的
车，不给碰撞盒（不然就是路中间的一堵墙）。高速路上也能挂龙门架（`highways.gantries`），
它们站在自己的桥面上。

**高速路车流**：`highways` 的规则加 `traffic`，高速路上就有车在跑 —— 恒速、双向
（右侧通行：顺行的车在右道、逆行的车在左道），到头循环。纯装饰：无碰撞、无 AI，
每帧只改 MultiMesh 的实例变换。

| 文件 | 干什么 |
| --- | --- |
| `tools/compile_tracks.mjs` | `props` 加 `mount` 字段（`ground` / `gantry`，默认 ground）；`highways` 加 `traffic`（`count` / `speed` / `lane_offset` / `direction`，车必须留在沥青上：`lane ≤ 宽/2 − 1.5`）与 `gantries`（`from_s` / `to_s` / `spacing` / `yaw`，范围不能超出高速路本身）；龙门架模型固定是清单里的 `sign_highway` |
| `scripts/game/track_props.gd` | 新增 `gantry_at(route, s, yaw, scale)`：站在路线中线上、脚下是路面、牌面朝来车（面板是模型的**本地 −X** 面，所以模型的本地 +X 指向行车方向）、实例带 `no_collision`（不给碰撞盒）；隧道里不放 |
| `scripts/game/track_highways.gd` | 新增 `_gantries()`：把 `highways.gantries` 的规则摆到高速路**自己的**路线上（站在桥面上，不是桥下的地面上），返回给 session 摆 |
| `scripts/game/track_traffic.gd` | 新文件：`TrackTraffic.build(track)` 给出每条高速路的车流（`{s, lane, dir, speed, color}`，确定性摆放：种子 = 高速路 id）；`car_xform(route, s, lane, dir)` 算出车在路线上的位置与朝向；`car_mesh(color)` 程序化拼一辆方块车（车身 / 座舱玻璃 / 4 个轮子 / 红色尾灯 / 白色大灯） |
| `scripts/game/session.gd` | 摆车流：每种车漆颜色一个 MultiMesh（每条高速路 3~5 个 draw call）；`_update_traffic(delta)` 每帧推进并回写实例变换；`_split_by_mount()` 把龙门架和路边小件分成两组（节点名与碰撞体分开）；`_build_scenery` 跳过带 `no_collision` 的实例 |
| `source/tracks/straight_test.yaml` | 主线两座龙门架（60 m、250 m，`mount: gantry`）；高速路 `traffic`（6 辆、24 m/s、车道 2.4 m、双向）+ `gantries`（20~260 m 每 60 m 一座） |
| `tools/test_track_yaml.mjs` | 编译侧：prop 的 `mount` 合法、测试道上有龙门架；高速路的 `traffic`（辆数 / 速度 / 车道在沥青内 / 方向）与 `gantries`（范围在高速路内 / 间距 / yaw / 模型路径）合法；测试道上有车流与龙门架 |
| `tools/test_track.gd` | 运行时 `_check_gantries`：龙门架站在**中线**上、脚下是路面（沉 0.2 m）、**牌面朝来车**（yaw 与 `atan2(-tz, tx)` 一致）、不在隧道里、**没有碰撞盒**、同一条规则按 spacing 排开；`_check_traffic`：车都在自己的高速路上（`on_road`）、在**自己的车道**里（横向误差 < 0.05 m）、**站在路面上**、**不在比赛主线上**、**每辆车都在动**、**每次摆出来一样** |

**M5d 的几条定下来的规矩**：

- **龙门架不站在路边**：它跨在路上，所以 `side` / `offset` 对它没有意义（编译器仍按
  默认值接受），位置由弧长算，落在中线上。
- **牌面朝来车**：模型 `sign_highway` 的牌面在**本地 −X**，所以模型的本地 +X 指向
  行车方向，`yaw = atan2(-tz, tx) + 规则里的 yaw`（想给对面来车看就 +180）。
- **龙门架没有碰撞**：横梁在头顶、柱子在路肩外，一个包住模型的盒子会把整条路封死。
- **车流是装饰**：没有碰撞、没有 AI，车恒速行驶，到高速路尽头循环；因此玩家撞不到
  它们，也不需要它们的碰撞体。
- **车流确定性**：种子是高速路 id，同一条赛道永远是同一批车、同一批位置。

**M5d 没做的**：车流没有刹车 / 变道 / 速度差（只有恒速与 ±8% 的小抖动），没有车灯
照路面，没有声音；方块车不是真车模（等 M6 的实例化方案统一了再换）；龙门架上没有
自己的文字贴图（用的是素材自带的绿牌）；主线上的龙门架还不能按车道分（它总在
中线上）。

### M6 做完了什么（第一步：三角面预算 + 分块剔除）

**先量，再省，再钉住。** M6 的第一步不是「优化」，是**知道钱花在哪**：一条
`tools/track_stats.gd` 把赛道拆成九块（路面 / 地形 / 护栏 / 桥隧 / 支线 / 高速路 /
植被 / 小件 / 建筑），报出每块多少三角、几个 draw call。测试道 400 m 的第一版账：

| 子系统 | 三角 | draw call | 备注 |
| --- | ---: | ---: | --- |
| 植被 | **309,697** | 9 | 3666 个实例 —— **占全场的 94%** |
| 建筑 | 4,914 | 6 | 8 栋 |
| 小件 | 3,494 | 7 | 64 件 |
| 高速路 | 3,624 | 3 | M5c 加的 |
| 桥隧 | 2,952 | 5 | |
| 地形 | 2,122 | 4 | |
| 路面 | 1,600 | 2 | |
| 护栏 | 1,144 | 1 | |
| 支线 | 368 | 1 | |
| **合计** | **329,915** | 38 | 每公里 33 万三角 |

于是 M6 的三件事：**① 植被按 chunk 分块 + 距离剔除；② 地被减量；③ 三角面预算门禁。**

| 文件 | 干什么 |
| --- | --- |
| `tools/track_stats.gd` | 新文件：赛道三角面预算表 —— 每个子系统多少三角、几个 draw call、每公里多少；`make track-stats TRACK=straight_test` |
| `scripts/game/track_scatter.gd` | 每株植物记下它属于**哪一段路线**（`chunk`，每 25 个采样 = 50 m 一段） |
| `scripts/game/session.gd` | 植被按「模型 × chunk」建 MultiMesh（一个模型散在几段路线上就是几个 MultiMesh）；每个 chunk 一个节点，带 `visibility_range_end`（600 m，引擎自动不画）；碰撞按 chunk 分体（`VegetationBody_c<N>`），离玩家 200 m 外的关掉碰撞层；离玩家 120 m 外的关掉阴影（每 0.25 s 检查一次） |
| `scripts/game/track_terrain.gd` | 地形也按 chunk 切（每 25 个采样一块，每块一个 mesh）；碰撞仍是一整张（物理不关心三角面在哪儿） |
| `scripts/game/session.gd` | 地形 chunk 带 `visibility_range_end`（900 m） |
| `source/tracks/straight_test.yaml` | 森林段的地被（草）密度 180 → 60 株/公顷：地面本身就是草皮贴图，草又比树贵（一株 88~149 三角，一棵树 77~108） |
| `tools/test_track.gd` | 新增 `_check_triangle_budget`：静态几何 ≤ 35,000 三角/km、实例化布景 ≤ 600,000 三角/km（都按路线长度折算，长赛道不吃亏） |

**M6 的几条定下来的规矩**：

- **预算按公里算**：静态 35k/km、实例化 600k/km。实例化那半大得多 —— 一株植物是
  按实例数付钱的，而一棵树自带上百个三角。
- **chunk 是丢弃的单位**：50 m 一段。远处的 chunk 不画、不碰、不投阴影；物理上
  关掉的是**碰撞层**（`collision_layer = 0`），不是销毁节点。
- **草是最贵的地被**：1413 株草 = 16.7 万三角，比 940 棵树还多。地面贴图本身就是
  草皮，草只在近处看得见 —— 密度从 180 降到 60 株/公顷，全场三角面 −34%。
- **碰撞体也要分块**：3666 株植物各挂一个圆柱，物理服务器要逐个处理；分块之后
  只有近处的 chunk 参与碰撞。

**M6 第一步之后的账**（测试道 400 m）：

| | 之前 | 之后 |
| --- | ---: | ---: |
| 植被 | 309,697 | **197,686** |
| 合计三角 | 329,915 | **217,904**（−34%） |
| draw call | 38 | 53（地形分块的代价，换来远处的整块不画） |

**M6 还没做的**：植物没有 LOD（远处的树还是近处的树）；一条 3~5 km 的真实山路赛道
（用来量出真实成本）；地形碰撞仍是全部三角。

### M6 做完了什么（第二步：静态几何分块 + 碰撞网格简化）

第一步把**实例化**那 95% 压下去了，第二步处理剩下那 5% 的**静态几何**。静态几何
只占全场 5%，但它有两个特点：三角面不多、却**每帧都在画**；而且它是**程序化生成
的**（换的是贴图，不是美术模型），所以这块活**不会因为以后换素材而作废**。

**做三件事**：

| 文件 | 干什么 |
| --- | --- |
| `scripts/game/track_builder.gd` | 路面按 chunk 切（每 25 个采样 = 50 m 一块，每块一个 mesh）；碰撞也跟着切（`chunk_faces`，每块一个 `ConcavePolygonShape3D`） |
| `scripts/game/track_structures.gd` | 护栏按 chunk 切；**碰撞从三角网改成解析盒** —— 每 4 m 一个 `BoxShape3D`，沿弧长排（不是按采样点排，采样点疏密不匀会留缝） |
| `scripts/game/track_features.gd` | 桥隧的碰撞只留**混凝土**（`COLLIDING_PARTS = ["concrete", "abutment", "portal"]`）：隧道的岩壳是山，不是墙，撞上去没有任何意义，却占了隧道一半的三角 |
| `scripts/game/session.gd` | 所有分块的东西都带**淡出**（`visibility_range_end_margin` + `FADE_SELF`）：远处那块不是「啪」地消失，而是化在雾里 |
| `scripts/game/session.gd` | 路 / 护栏 / 桥隧 / 高速路各有自己的剔除距离（900 m），地形和路面**一起消失** —— 路面先没了、地面还在，是明显的 bug |
| `tools/track_stats.gd` | 多一张**碰撞表**：物理服务器要走的三角面 vs 站在三角面旁边的盒 |
| `tools/test_chunks.gd` | 新增断言：路面按块建、**每块都有碰撞**、碰撞覆盖整条路线、护栏是盒不是三角网、**射线打过去必须撞到护栏**、每块都淡出 |

**为什么护栏要换成盒**：一条 10 km 的护栏是 14 万个三角 —— 比整条路面还多。盒是
**解析形状**，物理服务器不用走三角网就能回答一次查询；护栏的形状本身是「沿着路边
的一条线」，用盒表达比用四边形的薄片表达便宜得多，也稳得多。

**分块与剔除的账**（测试道 400 m）：

| | 分块前 | 分块后 |
| --- | ---: | ---: |
| 路面 draw call | 2 | 18（9 块 × 2 材质，远处整块不画） |
| 护栏 draw call | 1 | 2（2 块） |
| 碰撞三角面 | 10,970 | **9,826**（护栏的 1,144 换成 42 个盒） |
| 碰撞形状 | 4 张三角网 | 4 张三角网 + 42 个盒 |

**注意**：分块**不减三角面总数**，它减的是「每帧提交的三角面」—— 长赛道上差距是
20 倍（路面：整条一次提交 4 万面 → 分块后每帧只交 4000 面），短赛道上反而是多几
个 draw call。**这个结论只在长赛道上成立，400 m 的测试道量不出来** —— 所以
「一条 3~5 km 的真实山路赛道」还是 M6 剩下的活。

**M6 的几条规矩**（补）：

- **碰撞形状按「车会撞到什么」选，不按「画出来什么」选**：隧道岩壳不碰、护栏用盒、
  路面用三角（地面必须是三角，盒拼不出坡）。
- **分块之后，剔除距离要成对给**：路面和地形一起消失，护栏跟路面一起消失。
- **远处要淡出，不要硬切**：`visibility_range_end_margin` + `FADE_SELF`，远处的
  东西化在雾里，而不是「啪」地不见。

### M7 做完了什么（第一条真实赛道：alpine_pass）

M6 的账是在 400 m 的**直道**上量的 —— 那是最不该优化的一条道：静态几何只占全场
5%，分块的收益根本看不出来。M7 做的是「一条真的能玩的山路」，把 M6 的结论拿到
真实长度上量一遍。

**alpine_pass（云岭盘山道）**：3.93 km、1966 个采样、爬坡 110 m、最大坡度 7%，
两个回头弯、一座峡谷桥、一条穿山隧道、一个山谷村子加一条老路支线。

#### 路线是算出来的，不是摆出来的

路线按**路线要素表**积分：直段（长度）/ 弯段（角度 + 半径 + 缓和段长），
逐段积分出中线；高程按**坡度剖面**积分（先定每一段的坡度，再积成高程），
所以「最陡 7%」是设计出来的，不是碰巧。积分完的路线再拿**同一套样条**算回来
核对贴合度（豪斯多夫距离），偏差必须 < 1 m。

| | 长度 | 控制点 | 样条贴合偏差 | 最大坡度 | 最高点 |
| --- | ---: | ---: | ---: | ---: | ---: |
| alpine_pass | 3930.6 m | 158 | 0.49 m | 7.0 % | 110 m |

#### 硬约束：路线的最小曲率半径必须大于走廊半宽

这是这一版最贵的教训。走廊带地形是**沿着路扫出来的一条 ±220 m 的带子**，
带子内侧的半径是 `R − 220`。所以：

> **路线的最小曲率半径 > 走廊半宽**，否则带子会从弯心穿过去**对折** —— 上面的
> 路被下面的地形埋掉，地形自己叠自己。

第一版按「直段 + 纯圆弧」积分，标称 R=250，**样条实际的最小半径只有 156 m**
（曲率在「直段 ↔ 圆弧」处直接跳变，样条在那个尖角处把半径切得比设计值还紧）。
156 < 220 → 两个回头弯的内侧走廊全部对折 → 地形的四边形在平面上互相盖住 →
**7 株植物埋在地面下面**。

两处修法：

1. **弯段加缓和段（clothoid）**：曲率从 0 平滑升到 1/R 再平滑降回来，样条不再
   有尖角。R=280 + 缓和段 120 m → 样条的最小半径 **249 m** > 220 ✓。
   （控制点密度没用：3 m 间距的最小半径还是 149 m —— 尖角是曲率不连续本身，
   不是采样太稀。）
2. **走廊半宽和弯半径一起定**：半宽 220 m 要求弯半径 > 220 m，于是发夹弯
   （R 几十米）**做不了**，只能做回头弯。

回头弯的代价：两条腿相距 560 m，带子之间露出一条 ~120 m 的缝（弯的内侧没有
地面）。这条缝从驾驶位上看**看不出来** —— 剖面在那一侧是上坡的 hillside，
地形把缝挡住了；只有从正上方俯视才看得见那个 U 形的洞。

#### 「站在地上」要站在**网格**上，不是站在剖面上

剖面（每个采样点的坡折点）和**地形网格**（采样点之间缝合的四边形）是**两个
不同的面**：剖面按坡折点自己的比例插值高度，网格按四个角点在世界空间里插值。
只要一个 band 的宽度在两个采样点之间变了（悬崖接上山谷就是这样），两个面就
差好几米。植物按剖面放 → 一半浮空、一半埋进地里。

改法：加 `TrackTerrain.band_point()` —— 把植物放在**那块地形四边形的某一个
三角形上**（重心坐标插值），小件和建筑走 `TrackTerrain.surface_point()`。
于是「站在地上」这件事有了唯一的真相：**脚下那张网格**。门禁也跟着改成量
**网格三角面**（`_ground_height`），容差从 2.0 m 收到 0.25 m。

#### M6 的预算按真实赛道重新标定

| | straight_test（400 m） | alpine_pass（3.93 km） | 每 km |
| --- | ---: | ---: | ---: |
| 静态几何（路面/地形/护栏/桥隧/支线） | 8,186 | 99,518 | 25,316 |
| 实例化布景（植被/小件/建筑） | 208,526 | 2,228,297 | 566,946 |
| 合计三角面 | 220,336 | 2,327,815 | 592,228 |
| draw call | 85 | 462 | |
| 碰撞三角面 | 9,826 | 40,566 | |
| 碰撞盒（护栏） | 42 | 1,966 | |

结论和 M6 的预判一致，但更极端：**植被占全场的 95%**（预测 91%）。静态几何
只占 4.3%。所以预算门禁标定为：

- 静态几何 **35,000 /km**（alpine_pass 用掉 72 %）
- 实例化布景 **600,000 → 650,000 /km**（alpine_pass 用掉 87 %）

分块的收益在真实长度上才显出来：alpine_pass 的路面有 79 个 chunk、158 个
draw call，远处整块不画；护栏的碰撞是 1,966 个盒而不是 5.5 万个三角。

#### 门禁这一版修的测量 bug

| 门禁 | 原来 | 问题 |
| --- | --- | --- |
| 护栏高度 | 用最近采样的 `road_height_at` | 陡坡上差 0.3 m —— 改成在两个采样之间插值 |
| 隧道灯带 | 数 `faces` 里的三角 | M6 把 `faces` 限制成只含碰撞部件后，灯带根本不在里面 —— 数的是混凝土墙 |
| 终点带 | 和 `track.length` 比 | 长度不是采样间隔整数倍的赛道会误报 —— 改成和最后一个采样比 |
| 植物落地 | `ground_y_at`（投影近似） | 弯道上弧长对不上，误差可达 24 m —— 改成量地形网格三角面 |
| 支线起止 | `point_at`（最近采样） | 2 m 采样下最多差 1 m —— 改成在两个采样之间插值 |

## 1. 现状：管线长什么样

当前是「模型 → 反推数据 → 运行时重建路面」：

```
NFS5 OBJ ──build_assets.mjs──> generated/*.map.bin          (含路面 + 全部景观)
                    │
                    └──build_track.mjs──> generated/tracks/<id>.json  (反推的数据)
                                                │
运行时 session.gd:235 _build_map_from_track() ──┴──> TrackBuilder.build_road()
                                                ├── 重建路面（组 "Road"）
                                                ├── 导入模型剩余路面（组 "Road"）
                                                └── 导入模型其余部分 → 景观（组 "Grass"）
```

问题在中间那一步：**数据是派生物，不是事实来源**。资产一动就要重跑提取，提取结果
还常常不满足约束（本次 F40 就是典型：资产把座舱地板压到护板以下，游戏侧只能兜）。

自研地图把中间那一步反过来 —— **数据是事实来源，模型是派生物**：

```
手写赛道描述 (YAML) ──make tracks──> generated/tracks/<id>.json  (事实来源)
                                             │
运行时 ─────────────────────────────────────┴──> 路面 + 地形 + 结构 + 布景（全部几何）
```

## 2. 新管线总览

```
              手写赛道描述 (source/tracks/<id>.yaml)
                         │
                    make tracks（编译器）
                         │
        ┌────────────────┴────────────────┐
        ▼                                 ▼
generated/tracks/<id>.json         generated/geometry/<id>/*.res
（路线 / 剖面 / 特征 / 布景规则）   （路面 / 地形 / 结构 / 实例 资源）
        │
        └──────────> runtime: TrackData → TrackWorld（新增）→ 场景装配
```

原计划新增的模块（**M0 / M1 落地情况见下**）：

| 模块                            | 职责                                                     | 规模估计    | 落地情况                                                             |
| ------------------------------- | -------------------------------------------------------- | ----------- | -------------------------------------------------------------------- |
| `tools/lib/spline.mjs`        | 样条求值 + 弧长重参数化 + 车道宽度 / 侧向剖面插值        | 300 行      | **M0 已落地**（263 行）                                        |
| `tools/lib/terrain.mjs`       | 走廊带地形剖面求值（左右不对称）                         | 400 行      | **没做** —— 剖面求值挪到了运行时（见下）                     |
| `tools/lib/scatter.mjs`       | 布景散布规则 → 实例表（树 / 房 / 街区块）               | 400 行      | 没做（M5）                                                           |
| `scripts/game/track_world.gd` | 运行时把描述展开成网格（路面 / 地形 / 结构 / MultiMesh） | 800~1200 行 | **拆成了两个**：`track_terrain.gd` + `track_structures.gd` |

地形剖面求值之所以没做成编译器侧的 `terrain.mjs`：剖面要沿**路线弧长**变化，运行时
才有弧长（编译出的 JSON 里是烘焙好的采样点，但混合是按采样点算的）。所以地形数据
在编译期只存「剖面 + 分段」，剖面求值与混合放在 `track_data.gd` 的 `terrain_at(s)` ——
一份实现，路面和地形共用同一套采样点。

## 3. 数据模型

### 3.1 路线网络（Route）

现有 `TrackData` 存的是**密集采样数组**（每 2 m 一采样 + 每采样的横截面），是反推
的产物。自研要换成**稀疏控制点 + 插值规则**：

```yaml
id: mountain_pass
length: 4200
routes:
  - id: main
    closed: false
    spacing: 2.0          # 编译后的采样间距
    control_points:
      - pos: [0, 0, 0]     # 位置
        tangent: [0, 0, 1] # 切线（可选，默认由相邻点求）
        bank: 0.0           # 侧倾角（度），弯道超高用
        width_l: 3.5        # 路面左半宽
        width_r: 3.5        # 路面右半宽（允许路面偏离参考中线）
        profile_l: cliff    # 左侧地形带预设（见 §3.3）
        profile_r: wall     # 右侧地形带预设
        terrain: [0, 0, 0]  # 路基高度偏移
```

要点：

- **样条**：Catmull-Rom / 三次 Hermite，编译时**烘焙成等弧长折线**（Blender 的
  "bake to polyline"）。等弧长是必须的 —— 圈速、检查点、车辆位置投影都按弧长算。
- **左右不对称**：`width_l` / `width_r` / `profile_l` / `profile_r` 是四个独立通道，
  这就是「一边悬崖一边山体」的表达点。路面本身也可以偏心（悬崖侧路窄、山体侧路宽）。
- **侧倾（bank）**：自研可以做真实的弯道超高，导入模型是平的。GDScript 侧按切线
  变化率 + 速度上限推自动 bank，也允许手填覆盖。

### 3.2 特征段（Feature）

隧道、桥、护栏段不是独立的模型，而是**沿路线的区间标注**，在生成时被解释：

```yaml
features:
  - type: tunnel
    from_s: 1200
    to_s: 1680
    profile: tunnel_arch     # 洞身剖面
    portals: [1200, 1680]   # 洞口位置（洞门几何）
    lights: true
  - type: bridge
    from_s: 2400
    to_s: 2760
    deck: box_girder
    piers: [2480, 2620]     # 桥墩位置（其余自动等距）
    railings: both
  - type: guardrail
    from_s: 3000
    to_s: 3600
    side: right
    kind: w_beam
  - type: fork
    at_s: 3800
    branch: shortcut        # 引用 routes[] 里的另一条
    merge_at_s: 4400
```

`fork` 指向另一条 route，因此**高速公路、支线、捷径全部是同一种东西** —— 一条
独立样条。高速公路 = 一条与主路平行、可分层（桥上/桥下）的独立 route。

### 3.3 地形带预设（Terrain Profile）

每个方向的地形由一串「坡折点」定义，从路肩往外：

```yaml
profiles:
  cliff:      # 悬崖：路肩 → 急降 → 岩壁 → 谷底
    - { out: 1.0, dz:  0.0, mat: shoulder_gravel }
    - { out: 2.5, dz: -0.3, mat: shoulder_gravel }
    - { out: 3.0, dz: -1.0, mat: rock_wall }     # 近乎垂直的岩壁
    - { out: 5.0, dz: -12.0, mat: rock_wall }
    - { out: 40.0, dz: -45.0, mat: scree }
  mountain:   # 山体：路肩 → 抬升 → 山坡 → 山脊
    - { out: 1.0, dz:  0.3, mat: shoulder_grass }
    - { out: 6.0, dz:  4.0, mat: grass }
    - { out: 25.0, dz: 18.0, mat: forest_floor }
    - { out: 90.0, dz: 42.0, mat: rock }
  wall:       # 护栏 + 外侧落差（路肩之后是挡墙/护栏）
    - { out: 1.2, dz:  0.0, mat: shoulder_gravel }
    - { out: 2.0, dz: -0.4, mat: shoulder_gravel }
    - { out: 6.0, dz: -9.0, mat: rock_wall }
    - { out: 30.0, dz: -28.0, mat: forest_floor }
```

- `out` = 离路面边缘的横向距离（m），`dz` = 相对路面的高度偏移（m，负 = 下降）。
- 剖面沿路线**逐控制点插值**（`profile_l` 在 cliff 与 mountain 之间过渡时，
  `out` / `dz` / `mat` 都线性插值），于是「一边悬崖渐渐变成山体」是自然的。
- **坡度钳制**：相邻坡折点的坡度超过上限（默认 70°，岩壁段可放宽到 85°）时按
  横向距离自动降坡，防止急弯处坡面自交翻面。
- 材质带之间有横向重叠（同 `TrackBuilder` 的 `EDGE_OVERLAP`），避免接缝漏光。

### 3.4 布景规则（Scenery）

布景**只描述规则，不描述实例** —— 实例由散布器按规则生成：

```yaml
scenery:
  biomes:
    - { from_s: 0,    to_s: 1200, side: both, kind: forest,   density: 0.35 }
    - { from_s: 1200, to_s: 1680, side: both, kind: none }      # 隧道段不长树
    - { from_s: 3000, to_s: 3600, side: left,  kind: village,  density: 0.6 }
    - { from_s: 3600, to_s: 4200, side: right, kind: highway }
  props:
    - { kind: lamp_post, from_s: 0, to_s: 4200, side: left,  spacing: 40 }
    - { kind: guard_post, from_s: 3000, to_s: 3600, side: right, spacing: 4 }
```

散布规则：

- **植被**：在走廊带地形上按密度撒树 / 灌木 / 石块。密度受**离路距离**、**坡度**
  （陡壁不长树）、**生物群系**三者调制 —— 悬崖段自动只有裸岩。
- **建筑**：沿路线按区间 + 侧 + 距路距离摆房子；城市用「街区」规则（街道样条 +
  地块矩形 → 建筑按地块摆）。
- **高速公路**：作为一条独立 route 复用路面生成，路面 + 护栏 + 桥墩一起出。

### 3.5 M0~M4 已经实现的描述格式

上面 §3.1~3.4 是**目标**格式。M0 做了其中能独立成立的部分：路线（控制点 + 宽度
+ 横截面）；M1 加上了地形带与护栏；M2 加上了生物群系与植被散布；M3 加上了特征段
（桥 / 隧道）；M4 加上了支线（`branches`）；M5a 加上了沿路小件（`props`）；M5b
加上了建筑群（`settlements`）；M5c 加上了平行高速路（`highways`）。

`source/tracks/straight_test.yaml`（真实文件，删节）：

```yaml
id: straight_test
display: 直线测试道
spacing: 2.0            # 中线采样间距（m）
checkpoint_spacing: 50.0 # 检查点间距（m）
start_s: 20.0           # 起跑线在路线上的位置（m）
closed: false

materials:
  - { name: asphalt, tex: "res://assets/NFS5_export/maps/autobahn/textures/rdhg.png", u_scale: 0.1667 }
  - { name: gravel,  tex: "res://assets/NFS5_export/maps/autobahn/textures/rdhs.png", u_scale: 0.25 }
  - { name: grass,   tex: "res://assets/NFS5_export/maps/autobahn/textures/abgs.png", u_scale: 0.05 }
  - { name: rock,    tex: "res://assets/NFS5_export/maps/autobahn/textures/abrc.png", u_scale: 0.08 }

# 横截面：从左边缘到右边缘的材质带，必须首尾相接。
# from / to 是离中线的横向距离（米，右为正），或 left_edge / right_edge（跟着路宽走）。
# dz 是这条带左边缘的高度偏移，dz_to 是右边缘的（不给就整条平的）。
cross_section:
  - { mat: gravel,  from: -5.0,       to: left_edge,  dz: -0.15, dz_to: 0.0 }
  - { mat: asphalt, from: left_edge,  to: right_edge, dz: 0.0 }
  - { mat: gravel,  from: right_edge, to: 5.0,        dz: 0.0, dz_to: -0.15 }

routes:
  - id: main
    control_points:
      - { pos: [0.0, 0.0,   0.0], width: 9.0 }
      - { pos: [0.0, 3.0, 200.0], width: 9.0 }
      - { pos: [0.0, 10.0, 400.0], width: 7.0 }

# 路两边的地面（M1）
terrain:
  blend: 20.0            # 两段地形交界处混合过去的长度（m）
  profiles:
    ridge:               # 命名剖面：一串坡折点
      - { out: 0.0,   dz: -0.15, mat: gravel }
      - { out: 2.0,   dz: -1.6,  mat: rock }
      - { out: 9.0,   dz: -12.0, mat: rock }
      - { out: 60.0,  dz: -40.0, mat: rock }
      - { out: 220.0, dz: 20.0,  mat: rock }
    cutting:
      - { out: 0.0,   dz: -0.15, mat: gravel }
      - { out: 5.0,   dz: 1.2,   mat: grass }
      - { out: 18.0,  dz: 9.0,   mat: grass }
      - { out: 60.0,  dz: 26.0,  mat: grass }
      - { out: 220.0, dz: 40.0,  mat: grass }
  segments:              # 沿路线的分段：每段给左右各一个剖面名
    - { s0: 0.0,   s1: 150.0, left: ridge,   right: ridge }
    - { s0: 150.0, s1: 400.0, left: cutting, right: cutting }

# 立在路边的东西（M1，现在只有护栏）
structures:
  - { type: guardrail, from_s: 0.0, to_s: 150.0, side: both }

# 路面穿过去的东西（M3）：桥与隧道
features:
  - { type: bridge, from_s: 80.0, to_s: 200.0, pier_spacing: 25.0, railings: both }
  - { type: tunnel, from_s: 290.0, to_s: 350.0, lights: true }

# 分出去再并回来的另一条路（M4）：控制点相对主线写
branches:
  - id: bypass
    from_s: 200.0
    to_s: 270.0
    points:
      - { s: 200.0, lateral: 0.0 }   # 首点必须在主线中线上
      - { s: 235.0, lateral: 12.0 }  # 往右偏 12 m
      - { s: 270.0, lateral: 0.0 }   # 末点也必须回到主线中线

# 沿路摆的小件（M5a）：模型 + 侧 + 范围 + 间距 + 离路缘偏移 + 朝向
props:
  - { model: lamp_curved, side: both, from_s: 0.0, to_s: 400.0, spacing: 30.0, offset: 1.4, facing: out }
  - { model: sign_warning, side: right, from_s: 275.0, to_s: 275.0, spacing: 30.0, offset: 2.0, facing: along, yaw: 90 }
  - { model: barrier_new_jersey, side: left, from_s: 190.0, to_s: 280.0, spacing: 2.4, offset: 0.75, facing: along }

# 建筑群（M5b）：模型池 + 侧 + 范围 + 间距 + 离路缘的偏移带
settlements:
  - models: [house_01, house_03, house_05]
    side: left
    from_s: 204.0
    to_s: 272.0
    spacing: 22.0
    offset: [24.0, 40.0]
    facing: road

# 跨路龙门架（M5d）：不用 side / offset，它跨在路中线上方，牌面朝着来车
props:
  - { model: sign_highway, mount: gantry, from_s: 60.0, to_s: 60.0, spacing: 30.0, yaw: 0.0 }

# 平行高速路（M5c）：另一条平行于主线、有自己高度的路（高架 / 低一层）
highways:
  - id: highway_left
    side: left              # 在主线的哪一侧
    from_s: 0.0
    to_s: 280.0
    lateral: 60.0           # 离主线中线的横向距离（m）
    width: 8.0              # 路宽（m，沿用同一套 cross_section）
    height: 12.0            # 相对主线路面的高度（m，负 = 在下面）
    railings: both          # 混凝土护栏：both / left / right / none
    pier_spacing: 25.0      # 桥墩间距（m）
    # 背景车流（M5d）：恒速、双向（右侧通行）
    traffic:
      count: 6
      speed: 24.0           # m/s
      lane_offset: 2.4      # 离中线多少米（车得留在沥青上）
      direction: both       # both / forward / backward
    # 跨路龙门架（M5d）：站在高速路自己的桥面上
    gantries:
      from_s: 20.0
      to_s: 260.0
      spacing: 60.0
      yaw: 0.0
```

几个定下来的规矩：

- **UV 约定**：`u = 横向距离 × u_scale`（贴图单位 / 米），`v = 弧长 × v_scale`。
  `u_scale` 默认 0.1667，即一张贴图横向铺 6 m，和导入地图量出来的密度一致。
- **材质带之间不能留缝**：编译器会检查相邻两条带的边缘接不接得上（`left_edge` /
  `right_edge` 按名字比，数字按值比），留了缝车就会从缝里掉下去。
- **路宽跟着路线走**：`left_edge` / `right_edge` 在每个采样点按该处的路宽解析，
  所以控制点之间路宽变化时，横截面跟着变。
- **采样点等弧长**：不是等参数。样条先建弧长表，再按距离取点，再用牛顿迭代对到
  真实弧长（`tools/lib/spline.mjs`）。直道上误差为 0，圆弧上 < 10 mm / 5 m。
- **地形剖面的坡折点数按侧一致**（`terrain.profiles` 里，左侧的剖面彼此一样多、
  右侧的彼此一样多）：交界处要一个坡折点对一个坡折点地混合，数量对不上编译器直接
  报错。**左右可以不同**（测试道左边 4 个、右边 3 个）—— 这就是不对称。
- **地形分段必须首尾相接并铺到路线末端**：路线长度是**三维**距离（爬坡的赛道
  弧长比平面长），最后一段会自动钳到路线长度，所以写 `s1: 400.0` 对 400.1 m 的
  路线不会报错，但中间留缺口会。
- **地形材质和路面材质共用一张表**（`materials`）—— 编译器会把地形里用到但没定义的
  材质补成「没有贴图」的条目，运行时按材质名对表。
- **材质可以带 `normal` 和 `orm` 两张贴图**：`orm` 是 AO / 粗糙度 / 金属度打包在
  R / G / B 三通道（Godot 的约定），没给就还按单张 albedo 走。
- **生物群系也是沿路线分段**（`biomes.segments`），每段一种群系
  （`biomes.kinds.<名字>`），交界处按 `biomes.blend` 混合密度。密度是**每公顷**株数。
  `biomes.models` 给四类植物各一组模型名，编译器拿去对着素材清单查 —— 写错名字
  编译就报错。
- **支线写在 `branches`，用相对主线的坐标**（`{ s, lateral }`）：`s` 是主线弧长、
  `lateral` 是往右的米数（负 = 往左）。首尾点必须落在主线中线上（`lateral: 0`），
  中间点必须在同一侧、`s` 递增、最远至少离开主线 4 m；整条至少 20 m；不能和桥 /
  隧道 / 另一条支线重叠。路宽不给就跟着主线该处的路宽。编译器把它烘成自己的
  采样 + 横截面（和主线同一份 `flattenSamples`），运行时用同一个铺路器铺出来。
- **`routes` 只能有一条**（主线）；写多条会报错让你改写成 `branches`。
- **沿路小件写在 `props`**：每条规则 `{ model, side, from_s, to_s, spacing, offset,
  facing, yaw }` —— 模型必须是素材清单 `structures` 组的（名字写错编译就报错），
  `side` ∈ `left / right / both`，`offset` 是离路缘往外的米数（≥ 0），`spacing ≥ 2 m`，
  `facing` 是模型本地 +Z 的朝向（`along` 顺行车方向 / `against` 逆行 / `road` 朝路面
  中线 / `out` 背离路面），`yaw` 在它之上再转角度。范围写成 `from_s == to_s` 就是
  单点摆一个（测试道的路牌就是这么写的）。模型路径和缩放系数会写进赛道数据。
- **建筑群写在 `settlements`**：每条规则 `{ models, side, from_s, to_s, spacing, offset,
  facing, yaw }` —— `models` 是模型池（必须在 `houses` / `buildings` / `industrial`
  组里），`spacing ≥ 8 m`，`offset` 是数字或 `[最小, 最大]`（离路缘往外的米数，
  最小 ≥ 5 m）。每格按确定性随机挑模型与偏移；桥隧、支线 10 m 内、坡度 > 0.3 的
  格直接跳过。
- **沿路小件的 `mount`**：`ground`（默认，立在路边）或 `gantry`（跨在路上）。龙门架
  不用 `side` / `offset`：位置由弧长算，落在中线上，牌面朝来车，也没有碰撞盒。
- **平行高速路写在 `highways`**：每条 `{ id, side, from_s, to_s, lateral, width,
  height, railings, pier_spacing, traffic, gantries }` —— `side` ∈ `left / right`（只在主线一侧平行），
  `lateral` 是离主线中线的横向距离（要离主线边缘 ≥ 1 m），`height` 是相对主线路面的
  高度（高架为正，低一层为负），`railings` ∈ `both / left / right / none`，
  `pier_spacing ≥ 6 m`，至少 40 m 长，不能和隧道重叠。它被烘成自己的采样 +
  横截面（和支线同一份 `flattenSamples`），运行时铺路 + 箱梁 + 护栏 + 桥墩（墩子
  落到主线地形上）。

## 4. 运行时生成

### 4.1 地形：单层走廊扫掠

**推荐：地形只有一层，沿路线扫出来。**横向步长按几何级数增长（越远越疏）：

```
横向步长: 1.0, 2.0, 4.0, 8.0, 16.0, 32.0, 64.0, 128.0 ...
```

- **好处**：只有一层网格 → 没有任何接缝；悬崖可以用显式的近垂直四边形（不受高度场
  限制）；渲染网格和碰撞网格可以分别细分。
- **代价**：地图是「带状」的，远离路线的地形不存在（远景山靠低模 / 天空盒 / 雾解决）。
- 路两侧各自独立扫 → 天然支持左右不对称。

**M1 的落地做法**（`scripts/game/track_terrain.gd`）：

- 横向步长**不是**几何级数 —— 步长由剖面里坡折点的 `out` 决定（作者写死间距），
  所以「2 m 一级」还是「20 m 一级」由描述说了算，编译器不用猜。
- 每个采样点读一次左右剖面，相邻两个采样的坡折点缝成一条条带（每段一个四边形）。
  剖面是几条坡折线 → 地形是几条带。
- **法线按条带平直**（一个带共用一个法线）：平滑法线会把悬崖边缘磨圆，
  而悬崖的棱线正是要看得见的东西。
- **贴图按世界 XZ 投影**（`uv1_scale` = 材质 `u_scale`）：带越宽越远，贴图密度不能
  跟着变。斜坡上会有拉伸（triplanar 是 M5 的活）。
- 材质按坡折点的 `mat` 分桶 → 每个材质一个 surface；超过 256 个 surface 会拆网格
  （沿用 `TrackBuilder.MAX_SURFACES_PER_MESH`）。
- 地形与护栏都进碰撞（`ConcavePolygonShape3D`），组 `"Grass"`。
- **远景是超宽带状四边形**（最后一个坡折点在 220 m 外）—— 贴图被拉伸得很厉害，
  靠雾和天空盒遮。这是「只有走廊」的直接后果。

### 4.2 分叉（fork）：局部 TIN

最硬的一块。推荐做法：

1. 取分叉点处主线与支线的横截面边界，构成一个**闭合 2D 多边形**（Y 形三条腿
   围出的区域）。
2. `Geometry2D.triangulate_polygon()`（Godot 4 内置耳切三角化）→ 三角。
3. 每个三角的材质按**离哪条 route 最近**判定。
4. 顶点高度取最近 route 的路面高度。
5. 多边形自交（急回头弯）→ 检测到就回退成「两条路各自铺到分叉点 + 一个小重叠
   路口片」的土办法，并压低 3 cm 消除 z-fighting（沿用 `RIBBON_DROP` 的做法）。

支线不汇合（断头路）、支线走一圈再汇合，都是同一套数据结构的不同参数。

**M4 的落地做法**（`scripts/game/track_branches.gd`）：**走的是上面第 5 条的「土办法」**，
不是 TIN —— 支线在编译期就被烘成一条**独立的路线**（自己的采样、切线、横截面、材质带），
运行时：

- `TrackData.branch_routes()` 把每条支线包成一个 `TrackData`（共享主线材质），
  于是支线和主线一样能被 `project` / `point_at` / `sample` 查询。
- `TrackBranches.build(track)` 对每条支线调 `TrackBuilder.build_road` 铺路面，返回
  `{id, from_s, to_s, meshes, faces, length, samples}`。横截面材质、UV、碰撞都是同一套代码。
- 分叉口两段路重叠的地方，**支线路面抬高 2 cm**（`BRANCH_LIFT`，MeshInstance3D 与
  碰撞面同步抬高）压住 z-fighting；轮子找不到支线时会落回主线，两条都在容差内。
- 支线碰撞面并进主线的 `RoadShape`（同一个 `Road` 组 `StaticBody3D`），轮胎在支线
  上查到的是沥青。
- 支线只在一侧、且要铺在平地上：地形走廊带只铺主线两侧，支线离开主线后如果地形
  在起伏（悬崖 / 山脊剖面）就会穿出路面。测试道在支线段把剖面换成平面
  （`flat_l` / `flat_r`）。非平面地形上的支线留到以后（要么限制，要么给支线也做走廊带）。
- 植被散布通过 `TrackScatter._on_branch` 剔除落在支线路面（及 `margin` 内）的实例。
- 小地图暂时只画主线（`minimap` 仍然只有 `routes` 一条链）。

真正的 TIN 分叉口（把 Y 形三条腿缝成一块三角网、材质按最近路线判定）还没做；
现在是「两条路叠一片」，观感能接受，但分叉口不是一个连续曲面。支线的 `y` 也
等于主线在 `s` 处的高度 —— 支线目前不单独爬坡 / 下坡。

### 4.3 隧道 / 桥

**M3 的落地做法**（`scripts/game/track_features.gd`）：

- **桥**：路面下挂 1.2 m 箱梁（断面是上宽下窄的梯形，内缩 0.4 m）、每个桥墩位置
  两根墩柱（断面的 1/4 处，1.2 × 1.6 m）、两侧混凝土防撞墙（0.32 m 宽、0.95 m 高）。
  墩底高度 = `across_road_y_at`，也就是地形在桥下补出来的谷底。
- **隧道**：拱形内壁（直墙 2.2 m + 椭圆拱 3.6 m 高，横向贴着路面两侧边缘）、外壳
  （外扩 2.2 m 的同类拱，岩体材质）、两端洞门环、两侧 1.75~1.95 m 高的自发光灯带。
- **地形**：桥段补谷底（`TrackTerrain._across`）；隧道段不动地形 —— 测试道把隧道
  段的地形换成陡起的山体剖面，把壳体埋进山坡。原计划的「走廊带闭合成山包」不做：
  走廊带铺不到路面正上方，闭不出完整山包。

### 4.4 布景与渲染

- 树 / 灌木 / 石头 → `MultiMeshInstance3D`（每种一个 MultiMesh）。
- **M5a 的沿路小件**（`scripts/game/track_props.gd` + `session._build_props`）：模型
  场景按部件收集网格与局部变换，每个「模型 × 部件」一个 MultiMesh（实例变换 =
  摆放变换 × 部件局部变换）；每个小件再按模型包围盒 × 缩放出盒子碰撞形状，全部并进
  一个静态的 `PropsBody`（`Scenery` 组）。位置由 `props` 规则在运行时算（贴地、
  避开桥 / 隧道 / 支线 / 陡坡）。
- 房子 / 建筑 → 模块化拼装（体块 + 贴图），按街区成批实例化（M5b）：`scripts/game/track_settlements.gd`
  按 `settlements` 规则排格选模型，`session._build_scenery(instances, "Building")` 负责
  MultiMesh 与 `BoxShape3D` 碰撞（与 M5a 的小件同一套渲染 / 碰撞代码）。
- **M5c 的平行高速路**（`scripts/game/track_highways.gd`）：每条高速路是烘好的独立
  路线，路面用 `TrackBuilder` 铺；桥面下挂箱梁、两侧混凝土护栏（`TrackFeatures` 的
  桥几何，去掉桥台），比地面高的地方双柱桥墩落到主线地形（`ground_y_at`）。装配时
  路面并进 `RoadBody`（`Road` 组），结构并进 `HighwayBody`（`Scenery` 组）。
- **M5d 的跨路龙门架**（`props` 的 `mount: gantry` + `highways.gantries`）：模型
  `sign_highway` 站在路中线上方，牌面朝来车（面板是模型的本地 −X 面），不给碰撞盒；
  高速路上的龙门架站在桥面自己的路线上。
- **M5d 的高速路车流**（`scripts/game/track_traffic.gd`）：程序化的方块车，每种车漆
  一个 MultiMesh，`session._update_traffic()` 每帧推进；恒速、双向、到头循环，无碰撞。
- **地形材质用 triplanar（世界空间）**（M5c，`RenfsMesh.make_map_material(..., true)`）：
  悬崖 / 斜坡不拉伸，相邻条带没有 UV 接缝；路面继续用 UV 平铺（车道线要能对位）。
- 静态批处理按 chunk 切分，隧道 / 桥单独成 chunk（M6）。路面、护栏、地形、植被、
  高速路全按 **50 m 一块**（`CHUNK_SAMPLES = 25` 个采样）；每块一个节点，引擎按
  `visibility_range` 丢掉远处的块，**并且淡出**（`visibility_range_end_margin` +
  `FADE_SELF`，远处化在雾里，不是「啪」地不见）。
- **碰撞跟着块走**：路面每块一个 `ConcavePolygonShape3D`；护栏不用三角网，改成每
  4 m 一个**解析盒**（`BoxShape3D`）；桥隧只留**混凝土**（隧道的岩壳是山，不碰）。

## 5. 工具链

| 环节         | 选型                                                            | 理由                                                                |
| ------------ | --------------------------------------------------------------- | ------------------------------------------------------------------- |
| 赛道描述格式 | **YAML**（`source/tracks/<id>.yaml`）                   | 手写友好、diff 友好、可加注释；Godot 运行时读 JSON，故编译产出 JSON |
| 路线         | `node tools/gen_route.mjs`（路线要素表 → 控制点）               | 路线是**算出来**的：直段 / 弯段 + 半径 + 缓和段逐段积分，高程按坡度剖面积分；带两条硬约束（见下） |
| 编译         | `make tracks`（Node 脚本）                                    | 与现有 `tools/build_track.mjs` 同位，改名/扩字段成本低            |
| 编辑         | **Godot EditorPlugin**（3D 视口拖控制点，实时预览走廊带） | 所见即所得 + 直接是游戏光照；Blender 迭代慢、junction 难做          |
| 预览         | `make preview-track <id>` 出俯视 PNG                          | 快速核对路线 / 地形剖面                                             |
| 门禁         | 扩 `tools/test_track.gd`                                      | 见 §7                                                              |

**路线生成器的两条硬约束**（`tools/gen_route.mjs`，不满足就退出码 1）：

1. **路线的最小曲率半径 > 走廊半宽**（还要留 20 m 余量）—— 否则走廊带地形会
   从弯心穿过去**对折**。
2. **路线的最小自接近距离 > 走廊半宽** —— 否则另一段路的地形会盖住这一段的路。

## 6. 需要准备的美术素材

> **现状（2026-12-22）**：M2 需要的那部分已经从网上的 CC0 源拉齐，进了
> `assets/scenery/` —— 21 套 PBR 贴图（63 张 JPG）+ 100 个低模模型（植被 22 /
> 结构件 15 / 建筑 19 / 郊区房 24 / 工业 20）。逐文件的来源、许可证、SHA-256 与
> 缩放系数在 [`assets/scenery/MANIFEST.json`](../assets/scenery/MANIFEST.json)，
> 说明在 [`assets/scenery/README.md`](../assets/scenery/README.md)。
> 下面几张表是**计划**，实际拿到的东西见 `assets/scenery/README.md` 的对照；
> 还没着落的（里程碑 / 水面 / 枯树）在那一页的「还缺什么」里；隧道洞门与桥箱梁
> 已经在 M3 落成沿路线扫出来的几何（`scripts/game/track_features.gd`），不用素材；
> M5a 的沿路小件用的是结构件那一组的模型（`props` 段）。

### 6.1 贴图材质（约 22 套，每套 albedo + normal + ORM）

| 类别 | 需要的材质                                     | 张数 | 备注                                  |
| ---- | ---------------------------------------------- | ---- | ------------------------------------- |
| 路面 | 沥青（干/湿）、水泥、碎石、施工路面、车道线    | 5    | 车道线直接画进 albedo，与现有做法一致 |
| 路肩 | 草、碎石、混凝土、土路肩                       | 4    |                                       |
| 地形 | 草皮、泥土、岩壁 / 岩石、砂砾、积雪、苔藓      | 6    | **岩壁最关键**，决定悬崖观感    |
| 隧道 | 混凝土内壁、瓷砖 / 检修道                      | 2    | 平铺，1024 足够                       |
| 结构 | 镀锌钢（护栏）、混凝土、沥青混合、标线漆       | 4    |                                       |
| 建筑 | 砖墙、灰泥、木板、屋瓦、窗户（夜间自发光变体） | 5    | 窗户用程序化重复 + 自发光             |

尺寸建议：1024×1024，`Roughness/Metallic` 打包进一张 ORM。**显存预算**：22 套 × 3 张
× 1024² RGBA ≈ 66 张 ≈ 260 MB 压缩后 → 用 mipmap + 适当压缩控制。

### 6.2 低模结构件（40~45 个）

| 类别 | 清单                                                         | 三角面预算  |
| ---- | ------------------------------------------------------------ | ----------- |
| 护栏 | W 型钢护栏直段 / 转角、New Jersey 混凝土墙、网状护栏、护栏柱 | ≤ 200 / 件 |
| 隧道 | 拱形洞门（单洞 / 双洞 / 明洞）、检修道、灯槽、洞门挡墙       | ≤ 600 / 件 |
| 桥   | 桥墩（柱 / 墙）、桥台、箱梁边梁、栏杆、伸缩缝                | ≤ 400 / 件 |
| 路侧 | 路灯（2 种）、反光标、里程碑、排水沟盖板、告示牌、里程桩     | ≤ 300 / 件 |
| 水系 | 河面（单材质平面）、水面泡沫                                 | —          |

### 6.3 植被（6~8 种树 + 6 种地被）

| 类别               | 清单                                                          | 预算                                                     |
| ------------------ | ------------------------------------------------------------- | -------------------------------------------------------- |
| 树                 | 云杉 ×2、松 ×1、橡 ×1、桦 ×1、枯树 ×1、棕榈 / 亚热带 ×1 | LOD0 ≤ 800 tri / 棵，LOD1 ≤ 300，LOD2 = 交叉面片 2 tri |
| 灌木 / 草丛 / 石块 | 各 2~3 种                                                     | ≤ 120 / 件                                              |
| 草皮               | 大面积草地贴片（alpha）                                       | —                                                       |

### 6.4 建筑（12~16 种）

| 类别 | 清单                                 | 说明                                  |
| ---- | ------------------------------------ | ------------------------------------- |
| 民居 | 平房、小楼、农家院、厂房、仓库 ×5   | 模块化：墙体 + 屋顶 + 门 + 窗，可拼装 |
| 城市 | 低层公寓、写字楼、高层 ×3           | 体块 + 程序化窗贴图（夜间自发光变体） |
| 市政 | 路灯（已在路侧）、公交站、加油站 ×3 | 提升城市识别度                        |

### 6.5 可程序化替代的部分（省素材的地方）

- **树的随机化**：同一种树随机缩放 0.75~1.3、随机 Y 轴旋转、随机色相偏移 → 6 种树
  足够撑起整片林子。
- **窗户**：一张窗户图 + UV 重复 + 夜间自发光变体 → 不需要单独建模窗户。
- **建筑立面**：体块 + 程序化贴图 → 不需要每栋楼一套贴图。
- **岩壁 / 地形细节**：靠法线贴图 + 顶点噪声，不做几何细节。
- **水面**：单材质平面 + 法线动画。

### 6.6 音频（可选）

隧道混响（Convolution reverb）、城市环境声、森林风声 —— 都需要实际素材，不能
程序化。

## 7. 门禁

现有 `tools/test_track.gd` 里**与导入模型保真相关**的断言在自研后失去意义，必须
替换：

| 现有断言                       | 自研后替换为                                |
| ------------------------------ | ------------------------------------------- |
| 重建路面与原模型高度差 ≤ 5 mm | 路面在路线下连续（0 洞）、逐点法线朝上      |
| 原模型路面被重建替换           | 删除（不再有导入模型）                      |
| 原模型其它层的路面保留         | 隧道 / 桥段几何闭合、桥墩落地、洞口在路面上 |
| 检查点在路面上                 | 保留（改成检查点投影到自研路面）            |
| 起跑线在路面上                 | 保留                                        |

新增：

- 地形带不出现翻面 / 自交（法线逐三角检查）—— **M1 已做**
- 布景实例不落在路面 / 不穿路面（投影检查）—— M5
- 三角面预算上限（按赛道）—— M6
- 分叉区无洞、支线每个采样点都有路面 —— **M4 已做**（TIN 三角化未做，见 §4.2）

M1 实际加进 `tools/test_track.gd` 的断言（自研赛道才有地形 / 结构，导入赛道自动跳过）：

- 地面能建出来、有面（> 100 个三角）
- 地面**不侵路面**（地面三角不能跑到路面范围里）
- 地面**没有翻面**（法线朝上）
- 地面在**每个采样点**都接到路缘（没有缝）
- 护栏立在路缘上（横向偏差 < 1.5 m）
- 护栏有横梁（横梁在 0.35~0.95 m 高）
- 护栏不高于 1.3 m

M2 加进 `tools/test_track.gd` 的断言：

- 两侧剖面**不一样**（至少有一个采样点左右不同）
- 存在**悬崖面**（坡度 > 1.5 的坡折点有若干个，最陡 5.71）
- 植被**能散布**（实例数 > 0）
- **不在路面上**（横向投影不在路面范围里）
- **不在陡坡上**（所在位置的坡度不超过这一类植物的上限）
- **站在地上**（离地面 < 1 m；高度以网格表面为准）
- **每次一样**（重建一次，逐实例比对位置）
- 模型文件存在（`ResourceLoader.exists`）

编译侧 `tools/test_track_yaml.mjs` 也跟着加了：左右各自坡折点数一致、群系分段首尾
相接并铺到末端、密度非负、模型路径都指向素材库且带缩放系数。

M3 加进 `tools/test_track.gd` 的断言（`_check_bridge` / `_check_tunnel`）：

- 桥**有箱梁**（桥段内、路面下方 0.15~1.8 m 的三角 > 0）
- 桥**不高于防撞墙**（路面以上 1.2 m 之内没有三角）
- 桥**两侧都有防撞墙**（左右路缘各 0.45 m 内、路面上方 0.5~1.2 m 的三角各 > 0）
- **每个桥墩落在桥下的地面上**：墩柱位置附近最低的顶点与**地形网格**（不是墩子
  自己用的那个数）的高度差 ≤ 0.3 m；找不到地形 = 失败（桥下不能是洞）
- 隧道**两侧有墙**（贴着左右路缘、路面以上 0.3~2.5 m）
- 隧道**拱顶封住路面**（中线 ±1.2 m 内、拱顶高度附近的三角 > 0）
- 隧道**有外壳**（路缘外侧 2.2 m 的侧墙 + 拱顶上方 2.2 m 的壳顶）
- 隧道**两端有朝外的洞门**（入口法线朝 −切线、出口朝 +切线，高度 > 1 m 的竖直面）
- 隧道**有灯带**（描述里 `lights: true` 时，墙面 1.75~1.95 m 高的三角 > 0）
- 隧道**洞里不长植被**（实例投影到弧长落在隧道段内的为 0）

编译侧 `tools/test_track_yaml.mjs` 也加了：特征的类型 / 范围 / 最短长度 / 互不重叠、
桥墩在桥段内且间距 ≥ 6 m、隧道的 `lights` 是布尔；每个材质的 `normal` / `orm` 都
写进了产物且文件存在（防止编译器再把贴图字段漏掉）；测试道上有桥也有隧道。

M4 加进 `tools/test_track.gd` 的断言（`_check_branch`，有一条支线就查一条）：

- 支线**两端接在主线**上（起点离 `from_s` 处的主线中线 ≤ 0.1 m、终点离 `to_s` 处
  ≤ 0.1 m）
- 支线**中线连续**（相邻采样 3D 步长与弧长步长差 < spacing × 0.25，最大转角 < 35°）
- 支线**真的离开主线**（最远 ≥ 6 m，否则就是主线的复制品）
- 支线**每个采样点都有路面**（点-三角判定，缺一个就失败）、路面三角 > 100
- 支线**在主线高度上**（路面与采样点高度差 < 0.15 m，2 cm 抬升在容差内）
- 支线**外侧肩线贴地**（离开主线 > 6 m 且横向超出路缘 4 m 的样本，地面与路面
  下 0.15 m 差 < 0.5 m）
- 支线上**没有植被**（实例投影到支线落在路面内的为 0）

编译侧 `tools/test_track_yaml.mjs` 也加了支线校验：id 非空、范围在路线内、至少 20 m、
不与特征重叠、采样间隔误差 ≤ 0.02 m、横截面带首尾相接、两端接主线 ≤ 0.1 m、
至少有一个采样离开主线 > 6 m、末采样的 `s` 与 `length` 一致（≤ 0.1 m），并打印
每条支线的范围 / 长 / 采样数。

> 还没做的：分叉口的 TIN 三角化（现在用重叠片土办法，见 §4.2），所以门禁里
> 「TIN 三角覆盖完整」那条只查到了「每个采样点都有路面」。

M5a 加进 `tools/test_track.gd` 的断言（`_check_props`，有 `props` 就查）：

- 小件**能建出来**（> 0 个）
- 小件**不在路面上**（`project` 不落在路幅内）
- 小件**不在桥上 / 隧道里**（弧长不落在 bridge / tunnel 特征里）
- 小件**不在支线路上**（投影到支线不在支线路面内）
- 小件**不在陡坡上**（`terrain_slope_at` ≤ `TrackProps.MAX_SLOPE` = 0.8）
- 小件**站在地上**（`ground_y_at` 与摆放高度差 < 0.05 m）
- 小件**沿规则等间距**（相邻水平步长是 `spacing` 的整数倍、误差 ≤ 0.05 m、不小于
  spacing；跳过只能是桥 / 隧道 / 支线 / 陡坡）
- **规则要求的侧都摆得到**（`both` 两侧都要有、`left` / `right` 不越侧）

编译侧 `tools/test_track_yaml.mjs` 也加了：`props` 是列表且非空、模型路径在
`res://assets/scenery/models/structures/` 下且文件存在、`scale > 0`、`side` /
`facing` 合法、范围在路线内、`spacing ≥ 2`、`offset ≥ 0`、`yaw` 是数字；测试道上有
路灯 / 警告牌 / 隔离墩 / 围挡 / 路锥，并打印每条规则。

M5b 加进 `tools/test_track.gd` 的断言（`_check_settlements`，有 `settlements` 就查）：

- 建筑群**能建出来**（> 0 栋）
- **不在路面上**、**不在桥上 / 隧道里**、**不在支线路上**（10 m 余量）
- **不在陡坡上**（`terrain_slope_at` ≤ `TrackSettlements.MAX_SLOPE` = 0.3）
- **落在规则给的 offset 带里**（`offset_min` ~ `offset_max`）
- **站在地上**（`ground_y_at` 与摆放高度 + 下沉 0.15 m 差 < 0.1 m）
- **沿规则等间距**（步长是 `spacing` 的整数倍、误差 ≤ 0.05 m、不小于 spacing）
- **规则要求的侧都摆得到**（`both` 两侧都有、`left` / `right` 不越侧）

编译侧 `tools/test_track_yaml.mjs` 也加了：`settlements` 是列表且非空、模型池每个都在
`res://assets/scenery/models/` 的 `houses` / `buildings` / `industrial` 组下且文件存在、
`scale > 0`、`side` / `facing` 合法、范围在路线内、`spacing ≥ 8`、`offset_min ≥ 5`、
`offset_max ≥ offset_min`、`yaw` 是数字；测试道上有郊区房、有商业楼，并打印每条规则。

M5c 加进 `tools/test_track.gd` 的断言（`_check_highways`，有 `highways` 就查每条）：

- 高速路**能建出来**、路面（> 100 三角）与桥面（> 100 三角）都有面、**桥墩柱数 > 0**
- 采样**在指定一侧**、离主线中线 = `lateral`（< 0.2 m）、**不压在主线上**
  （`on_road` 为 0）、高度 = 主线表面 + `height`（< 0.05 m）
- **桥面高于地面**（最小净空 > 0.5 m，采样点处）
- 路面**盖住自己的中线**（0 洞）
- **植被不长在高速路上**（实例投影落在高速路面 / 0.5 m 内 = 0 株）
- 护栏**高出桥面**（0.6~1.25 m 有面；路肩下沉 0.15 m 所以墙顶读到 1.10 m）且最高 < 1.3 m
- **每根墩柱是整箱**（12 个三角一块）、**墩脚落在主线地形上**（沉 `PIER_SINK`
  误差 < 0.15 m）、**墩顶接到箱梁底**（误差 < 0.2 m）

编译侧 `tools/test_track_yaml.mjs` 也加了：`highways` 是列表且非空、id / side /
范围 / 长度 ≥ 40 / `lateral > 0` / `width > 1` / `height` 是数字 / `railings` 合法 /
`pier_spacing ≥ 6` / 不与隧道重叠；采样步长 = spacing、带首尾相接、横向偏移 =
`lateral` 且符号对侧、高度 = 主线 + `height`、末采样与 `length` 一致；测试道上有
带护栏的高速路，并打印每条路。

M5d 加进 `tools/test_track.gd` 的断言：

- `_check_gantries`（有 `mount: gantry` 的 prop 就查）：站在**中线**上（横向偏差
  < 0.2 m）、脚下是**路面**（沉 0.2 m，误差 < 0.05 m）、**牌面朝来车**（yaw 与
  `atan2(-tz, tx) + 规则的 yaw` 差 < 0.02 rad）、**不在隧道里**、**没有碰撞盒**、
  同一条规则按 spacing 排开
- `_check_traffic`：车**都在自己的高速路上**（投影 `on_road`）、在**自己的车道**里
  （横向误差 < 0.05 m）、**站在路面上**（< 0.05 m）、**没有一辆跑到比赛主线上**、
  **每辆车都在动**（1 秒后位置变了 > 1 m）、**每次摆出来一样**（逐辆比 `s`）

编译侧 `tools/test_track_yaml.mjs` 也加了：prop 的 `mount` ∈ ground / gantry、测试道
上有龙门架；高速路的 `traffic`（辆数 0~64 的整数、速度 0~60 m/s、车道 0 < lane ≤
宽/2 − 1.5、方向 ∈ both / forward / backward）与 `gantries`（范围在高速路内、间距
≥ 2 m、yaw 是数字、模型在 structures 组）；测试道上有车流与龙门架。

M6 加进 `tools/test_track.gd` 的断言（`_check_triangle_budget`）：

- **静态几何**（路面 + 地形 + 护栏 + 桥隧 + 支线 + 高速路的三角）≤ 35,000 三角/km
- **实例化布景**（植被 + 小件 + 建筑，按实例数算）≤ 600,000 三角/km
- 两个预算都按路线长度折算，所以长赛道不吃亏；门禁会打印两个数

另有 `tools/track_stats.gd`（`make track-stats`）把同一个账按子系统拆开报出来 ——
它不是门禁，是量表：改密度、改模型、改剔除距离之后先看它。它还有第二张**碰撞表**：
物理服务器要走的三角面 vs 站在三角面旁边的盒。

分块剔除本身也有门禁（`tools/test_chunks.gd`，`make test-chunks`，无头）：

- 植被按「模型 × chunk」建、远处 chunk 丢碰撞 / 不投阴影、近处 chunk 保留、车流在跑、
  龙门架没有碰撞体
- 路面**按块建**、**每块都有碰撞**、碰撞**覆盖整条路线**（少一块就是路上一个洞）
- 护栏**是盒不是三角网**（盒是解析形状，物理服务器不用走三角网）
- **射线从路边打过去必须撞到护栏**（画出来但不碰 = 装饰品，车直接开过去）
- **每一块被剔除的东西都淡出**（`visibility_range_end_margin` + `FADE_SELF`）

**这些毛病都是静默的** —— 剔除没生效只是帧率掉，碰撞漏一块只是车偶尔穿模，门禁不
会自己变红，所以得有人看着。

## 8. 里程碑

| 阶段 | 内容                                                             | 产出                 | 状态                                                                  |
| ---- | ---------------------------------------------------------------- | -------------------- | --------------------------------------------------------------------- |
| M0   | 赛道描述格式（YAML）+ 样条求值 + 弧长烘焙；路面生成改吃样条      | 第一条直线测试道     | **已做**（2026-12-22）                                          |
| M1   | 走廊带地形（先对称）+ 护栏；接地形材质                           | 一条有山路的完整赛道 | **已做**（2026-12-22，测试道已带爬坡 + 山脊 / 山谷地形 + 护栏） |
| M2   | 左右不对称剖面 + 悬崖 + 生物群系 + 植被散布                      | 悬崖山道             | **已做**（2026-12-22，测试道左悬崖 / 右山坡 + 两段群系 + 4822 株植被；素材换成自研 CC0 套） |
| M3   | 隧道 + 桥                                                        | 加隧道与高架桥       | **已做**（2026-12-22，测试道 80~200 m 峡谷高架桥 4 个桥墩 + 290~350 m 隧道；拱形洞身 / 外壳 / 洞门环 / 灯带） |
| M4   | 分叉 junction（支线）                                             | 带分叉的赛道         | **已做**（2026-12-22，测试道 200~270 m `bypass` 支线 75.3 m / 39 采样；路由「各自铺 + 重叠片抬高 2 cm」的土办法，TIN 留给以后） |
| M5   | 布景：房子 → 城市街区 → 平行高速路；自研贴图 + triplanar       | 多元场景             | **已做**（M5a 沿路小件 `props`：路灯 / 路牌 / 隔离墩 / 围挡 / 路锥，测试道 62 件 + 碰撞；M5b 建筑群 `settlements`：郊区房 / 商业楼 / 厂房池，测试道 8 栋 + 碰撞；M5c 平行高速路 `highways`：左侧 0~280 m 高架（离中线 60 m、高 12 m、22 根墩柱）+ 地形材质世界空间 triplanar；M5d 跨路龙门架（主线 2 座 + 高速路 5 座）+ 高速路背景车流 6 辆；城市街区规划（沿街面 / 路口转角 / 围墙）留给以后） |
| M6   | 性能：分块 LOD、碰撞网格简化、MultiMesh、静态批处理              | 三角面预算达标       | **进行中**（第一步：三角面统计表 `make track-stats` + 预算门禁（静态 35k/km、实例化 600k/km）+ 植被与地形按 50 m 分块 + 距离剔除（远处不画 / 不碰 / 不投阴影）+ 地被减量；测试道三角面 33 万 → 21.8 万。第二步：路面 / 护栏 / 桥隧静态几何分块 + 远处淡出 + 护栏碰撞盒化（三角网 → 解析盒）+ 桥隧碰撞只留混凝土。植物 LOD、3~5 km 山路赛道待做） |
| M7   | 下线导入地图（`generated/*.map.bin` 与 build_assets 一并退役） | 9 条赛道全部自研     |                                                                       |
| M8   | 可视化地图编辑器：支持路线、布景、结构件等支持的格式和资产       | 扩展地图             |                                                                       |

## 9. 风险

1. **分叉三角化**（最高）：多边形自交、支线与主线夹角过小、汇合处路面宽度不一致。
   兜底是土办法（各自铺 + 重叠片），观感差一点但不崩 —— **M4 就是走的这条兜底**
   （支线抬高 2 cm 叠在主线上一片）；真正的 TIN 还没做。另一个 M4 暴露的限制：
   支线要铺在平地上（地形走廊带只铺主线两侧，起伏地形会穿出支线路面）。
2. **走廊带横向步长**与弯道半径的关系：急弯处横向外扩会自交 → 需要按曲率收窄
   步长。
3. **三角面预算**：现有 9 条赛道 82.9 万碰撞三角。自研只做走廊带，理论上更省，
   但地形细分 + 结构件可能抵消。要先定预算。
4. **门禁重写**：`test_track.gd` 半数的断言要重写，别把旧断言留着假装通过。
5. **资产与代码的耦合**：现有 `assets/vehicles/README.md` 之类文档假定地图来自
   NFS5 导入，下线时要同步。

## 10. 判断：值不值得做

**值得，但不要一次全量替换。**

支持的理由：

1. 导入模型的路面是**马赛克式铺装**，材质带逐三角断裂、接缝多 → 车轮颠簸、
   材质跳变。自研路面是连续曲面，**驾驶质感会直接变好**。
2. 现在「从模型反推数据」极脆：资产一动就得重跑提取，提取结果还常常不满足约束
   （F40 座舱塌陷就是典型）。自研后**改赛道 = 改数字**，有门禁能证明没改坏。
3. 分叉 / 隧道 / 桥 / 城市这些**导入模型本来就没有** —— 现在这套 9 条赛道全部是
   环路，没有分叉、没有隧道、没有城市街区。
4. 三角面可以更省：只生成走廊带，不生成「玩家永远看不到的模型背面」。

反对的理由 / 成本：

1. 前期投入大：按单人估算 M0~M4 约 3~5 周，之后每条赛道边际成本很低。
2. 美术素材量不小（§6 全部，约 22 套贴图 + 40~45 个低模 + 16 个建筑 + 8 种树）。
3. 导入地图的「真实感」来自它自带的细节密度（树、路灯、护栏、贴图），自研要靠
   布景密度补回来，前期观感会明显「干净」。

**建议路径**：M0~M4 做**一条** 4~5 km 的自研山道（含悬崖、隧道、分叉、村庄），
配 2~3 种树 + 1 套护栏 + 5 套贴图起步，把三角面数、帧率、制作一条赛道的实际
工时量出来，再决定是否投入全量替换。
