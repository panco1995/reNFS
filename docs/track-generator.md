# 自研地图：编辑指南与资产目录

> **地图 = 一份 YAML 描述 + 素材库里的模型与贴图。**
> 改地图 = 改 YAML → 编译 → 预览 → 门禁，四条命令。
>
> - **怎么改** → §1（含可视化地图编辑器）
> - **能放什么** → §2（贴图 21 套、模型 99 个，还有十几样不用素材就生成的）
> - **字段定义** → §3。权威来源是 [`tools/compile_tracks.mjs`](../tools/compile_tracks.mjs)
>   顶部的注释 —— 那里比这里细
> - **为什么是这样设计的** → [自研地图：开发日志](track-history.md)（M0~M7 踩过的坑）

---

## 1. 怎么编辑地图

### 1.1 一条赛道由三个文件组成

| 文件 | 谁写 | 入库？ | 说明 |
| --- | --- | --- | --- |
| `source/tracks/<id>.yaml` | **人手写** | ✅ | 描述：路线、地形、桥隧、布景规则。**唯一的事实来源** |
| `generated/tracks/<id>.json` | 编译器 | ✅ | 运行时读的赛道数据（路线采样 + 横截面 + 规则） |
| `generated/minimap/<id>.json` | 编译器 | ✅ | 小地图路网 |

> `generated/` 是入库的。**改了 YAML 一定要重新编译，并把 JSON 一起提交** ——
> 否则别人拿到的是旧赛道。

### 1.2 可视化地图编辑器（M8）

不想碰 YAML 的话，游戏里有个**可视化地图编辑器**：主菜单 → Map Editor（地图编辑器）。

![地图编辑器](../docs/screenshots/editor.png)

左边是分类和条目，右边是属性表单，底下是时间轴（规则类）或地形剖面图（地形类），
中间是 3D 视口 —— 视口里的**路面、地形和全部布景**用的都是游戏那套构建代码
（`TrackBuilder.build_road` / `TrackTerrain.build` / `TrackStructures` /
`TrackFeatures` / `TrackProps` / `TrackSettlements` / `TrackScatter`），所以
**看到的就是游戏里跑出来的那张图**：护栏、桥、隧道（连隧道灯）、路灯标牌、房子、
树，全都长在该在的地方，编辑器里不另画一份近似图。

布景的节点构建统一走 `TrackScenery`（`scripts/game/track_scenery.gd`）—— 比赛和
编辑器共用同一份代码，只是编辑器传 `with_collision = false`（那儿没有车要撞）。
所以模型部件按路径缓存、MultiMesh 的分组方式，两边永远是同一套。

![编辑器里的村子：房子、厂房、路灯、树都在视口里](../docs/screenshots/editor-village.png)

> 改了道具 / 护栏 / 桥隧 / 建筑群，视口重搭约 0.3 秒；拖了控制点或者改了地形 /
> 群系，要重撒植被，约 0.8 秒。植被的落点只跟着**地面**（路面 + 地形 + 群系 +
> 支线）走，地面没动时上一轮的树原样留着 —— 细节和怎么量的见
> [solved.md](solved.md#编辑器视口加布景后改一个数字要卡两秒)。

| 分类 | 能改什么 |
| --- | --- |
| 路线 | 控制点的位置（水平面上拖动，Shift+拖动改高度）和路宽；Insert 加点、Delete 删点 |
| 地形 | 地形剖面的坡折点（2D 剖面图里拖）、材质；剖面列表选左右两侧。加点会**给这一侧用到的所有剖面各加一个** —— 坡折点数在同一侧必须一致，否则两段地形交界处混不出缝 |
| 群系 | 群系段的起止弧长与种类；每种群系的植被密度 |
| 结构件 | 护栏：类型、起止弧长、装在哪一侧 |
| 道具 | 沿路小件：模型、起止弧长、间距、外移距离、朝向 |
| 特征 | 桥与隧道：类型、起止弧长 |
| 支线 | 支线的起止弧长 |
| 建筑群 | 建筑池：起止弧长、间距、装在哪一侧 |
| 横截面 | 路面每一带：材质、左右边界（米或 `left_edge` / `right_edge`）、左右高度。**改一个边界，相邻带的那一端自动跟着走** —— 编译器要求相邻带首尾相接，不然路面上有一道缝 |
| 材质 | 贴图集（从 `assets/scenery/textures` 的 21 套里选，一次写 tex / normal / orm 三条）和 `u_scale`；文件里另外写了 `v_scale` / `alpha` 的也会列出来。**材质名不改**（改名要同时改横截面和地形剖面里引用它的地方） |

横截面和材质不是沿路的区间，选这两个分类时下面那一栏（时间轴）不显示；
新建 / 删除带子或材质条目还要手改 YAML。

顶栏的按钮：

- **新建** —— 填一个 id，按 `source/templates/minimal.yaml` 往
  `source/tracks/<id>.yaml` 写一份骨架（400 m 直道 + 路面 + 地形 + 群系 + 护栏，
  每个分类各一条，新图在编辑器里每个分类页都有的改），并编译出 `generated/` 下的
  赛道与小地图 JSON。**写盘前先拿临时文件试编译一遍**，编不过就什么都不写；id
  只能是小写字母开头、字母 / 数字 / 下划线（文件名 = id）。新图**不会自动进选图页** ——
  要在 `scripts/game/car_specs.gd` 的 `TRACKS` / `TRACK_ORDER` 里登记（见 §1.5）。
- **撤销 / 重做** —— 每次改动前存一份行快照，最多 64 步。
- **保存** —— 写回 `source/tracks/<id>.yaml`，然后把真的那条赛道也编译一遍
  （`generated/tracks/<id>.json` + 小地图）。
- **编译** —— 只重编译，不写源文件。
- **重载** —— 丢掉改动，从源文件重读。

**改到一半源文件不会被动。** 视口里的实时预览走的是临时副本：编辑器把改到一半的
YAML 写进 `user://editor_tmp/`，用 `node tools/compile_tracks.mjs --in … --out …`
编一份临时的出来（几十毫秒），再读回来建 3D。源文件只有按「保存」才会动。

**注释会保住。** 编辑器不是把 YAML 重新序列化一遍 —— 那是把描述文件里的设计说明
全冲掉的死法。它是**按行打补丁**：改哪个值就改那一行，别的行（连同注释和排版）
一个字节都不动。

**一次拖动 = 一次撤销。** 拖控制点、拖坡折点时每一帧都会改一次文档，但撤销栈
只在第一次真的拖动时压一份 —— 每帧压一次的话，撤销一次只退一帧。

视口里控制点是**画在 2D 层上的圆点**，不是 3D 的球：球做不到「远看近看一样大」
（世界恒定大小则远看小于一个像素，屏幕恒定大小则近看时把相邻的点连成一条带子）。

| 按键 | 作用 |
| --- | --- |
| 左键 | 选中控制点 / 拖动 |
| Shift + 左键拖动 | 只改高度（Y） |
| 右键拖动 | 转视角 |
| 滚轮 | 推近 / 拉远 |
| `WASD` / `Q` `E` | 平移 / 升降 |
| `F` | 聚焦选中的控制点 |
| `Insert` / `Delete` | 加点 / 删点（地形分类里是加删坡折点） |

门禁：

```bash
make test-editor-yaml   # 数据层：按行改写、注释保住、撤销重做
make test-editor        # 编辑器场景：加载、逐个分类走一遍、保存回读、视口里的布景数对上规则
```

目视复核（要开窗口，输出到 `tools/shots/editor_*.png`）：

```bash
godot --path . --resolution 1600x900 --fixed-fps 60 -s res://tools/preview_editor.gd
```

其中 `editor_village.png`（村子的房子）和 `editor_props.png`（路灯那一段）是看
**布景**用的 —— 视口里有没有房子和路灯，看这两张。

### 1.3 编辑循环（四条命令）

```bash
# ① 改 source/tracks/<id>.yaml
#
# ② 编译：YAML → 赛道数据
make tracks-yaml                              # 全部赛道
node tools/compile_tracks.mjs alpine_pass    # 只编一条
#
# ③ 预览（要开窗口；MODE=top 俯视 / MODE=eye 驾驶位；S 是镜头对准的弧长）
make preview-track TRACK=alpine_pass MODE=top OUT=tools/shots/topo.png
make preview-track TRACK=alpine_pass MODE=eye S=1750 OUT=tools/shots/bridge.png
#
# ④ 门禁
make test-track-yaml     # 编译侧（Node，秒级）
make test-track          # 运行时（Godot 无头，查全部赛道）
```

Godot 不在 PATH 时给上路径：

```bash
export GODOT="/Applications/Godot.app/Contents/MacOS/Godot"
```

只查一条赛道：

```bash
"$GODOT" --headless --fixed-fps 60 --path . --script res://tools/test_track.gd -- alpine_pass
```

### 1.4 常见改动实例

| 想干什么 | 改哪一段 | 关键字段 | 容易踩的坑 |
| --- | --- | --- | --- |
| 路面变宽 / 变窄 | `routes[].control_points[]` | `width`（米） | 横截面里的 `left_edge` / `right_edge` 跟着路宽走，不用改 |
| 换路面贴图 | `materials[]` | `tex` / `normal` / `orm` / `u_scale` | `u_scale` = 每米多少贴图周期（0.1667 = 一张贴图横铺 6 m） |
| 路肩加宽 | `cross_section[]` | `from` / `to` | 材质带必须**首尾相接**，留缝车会从缝里掉下去 |
| 加一段悬崖 | `terrain.profiles` + `terrain.segments` | 坡折点 `{out, dz, mat}` | 同一侧所有剖面的坡折点**个数**要一样；左右可以不一样 |
| 护栏加长 / 换侧 | `structures[]` | `from_s` / `to_s` / `side` | 只有 `guardrail` 一种；护栏是扫出来的，不是模型 |
| 加路灯 / 路牌 / 隔离墩 | `props[]` | `model` / `side` / `from_s` / `to_s` / `spacing` / `offset` / `facing` | 模型只能取 `structures` 组；`from_s == to_s` = 只摆一个 |
| 加一片房子 / 厂房 | `settlements[]` | `models` / `side` / `spacing` / `offset` | 模型只能取 `houses` / `buildings` / `industrial`；坡度 > 0.3 的位置自动跳过 |
| 加桥 / 隧道 | `features[]` | `type` / `from_s` / `to_s` | 特征互不重叠、每段 ≥ 10 m；桥段的地形必须真的掉下去 |
| 加一条老路支线 | `branches[]` | `points: [{s, lateral}]` | 首尾点必须落回主线中线；中间点只能在一侧 |
| 加一条平行高速路 | `highways[]` | `lateral` / `height` / `railings` | ≥ 40 m；不能压住主线（要离主线边缘 ≥ 1 m） |
| 改植被密度 | `biomes.kinds` | `trees` / `bushes` / `rocks` / `grass` | 密度是**每公顷株数**；坡太陡不长 |
| 换树 / 换灌木 | `biomes.models` | `trees` / `bushes` / `rocks` / `grass` | 编译器只查「在不在清单」，**不查组** —— 放错组不报错但会用错规则 |
| 改路线的弯 / 坡 | 用 `tools/gen_route.mjs` 算，再粘进 `routes[].control_points` | | 最小曲率半径必须 > 走廊半宽（见 §7.1） |

### 1.5 从零写一条新赛道

**① 建文件**（`id` 必须和文件名一致）：

最省事的是在编辑器里点顶栏的「新建」填一个 id —— 它按 `source/templates/minimal.yaml`
生成骨架（400 m 直道，地形 / 群系 / 护栏各一条）并顺手编译好。手抄也行：

```bash
cp source/templates/minimal.yaml source/tracks/my_pass.yaml
```

然后把里面 `id: __ID__` / `display: __DISPLAY__` 两个占位符换成 `my_pass`。想要更复杂
的起点也可以从现有赛道拷（`cp source/tracks/alpine_pass.yaml ...`），但记得改 `id:`。

> 新图编出来还**不在选图页**里：要在 `scripts/game/car_specs.gd` 的 `TRACKS`
> （显示名、缩略图、天空、太阳、雾的一整块配置）和 `TRACK_ORDER` 里登记。

**② 算路线**

路线是**算出来的**，不是手摆的：

```bash
node tools/gen_route.mjs --yaml
```

它按「路线要素表」积分：直段（长度）/ 弯段（角度 + 半径 + 缓和段长），高程按坡度
剖面积分，最后用同一套样条算回来核对贴合度（偏差 < 1 m）。**两条硬约束不满足就
退出码 1**（见 §7.1）。

> ⚠️ 目前 `gen_route.mjs` 顶部的 `ALIGN` / `GRADE` 两个表是**写死的**（就是
> alpine_pass 那条路线）。换一条路要先改那两个表，别的文件不用动。

**③ 照着 alpine_pass 填其余段**，顺序是：

| 段 | 先写什么 | 最小可用版本 |
| --- | --- | --- |
| `materials` | 路面 + 地形用到的贴图 | asphalt + gravel 两三个就够 |
| `cross_section` | 路面横截面 | 一条沥青 + 两侧碎石肩 |
| `routes` | 粘 `gen_route.mjs` 的输出 | — |
| `terrain` | 左右各一个**平坦**剖面 | 跑通之后再雕悬崖 / 山坡 |
| `biomes` | 群系 + 密度 + 模型 | 一种群系铺满 |
| `structures` | 护栏 | 全程 `side: both` |
| `features` / `branches` / `props` / `settlements` | 有余力再加 | — |

**④ 编译 → 预览 → 门禁**（§1.3 的四条命令）。

**⑤ 注册进游戏**（`scripts/game/car_specs.gd`）：在 `TRACKS` 里加一条，

```gdscript
"my_pass": {
    "display": "MY PASS",
    "cn": "我的赛道",
    "thumb": "res://generated/ui/map_my_pass.png",
    "game_spawn": Vector3(0, 0.87, 30),
    "game_yaw": -3.14159,
    # 天空 / 雾 / 太阳参数照抄 alpine_pass
},
```

并在 `TRACK_ORDER` 末尾加 `"my_pass"`。`thumb` 指向的缩略图由 `make art` 渲出来
（自研赛道的缩略图画的是**整条路线 + 走廊带地形**，不是前 150 m）。

### 1.6 描述分段速查表

| 段 | 干什么 | 必填 |
| --- | --- | --- |
| `id` / `display` | 赛道 id / 选图页显示名 | ✅ |
| `spacing` | 中线采样间距（m），默认 2.0 | |
| `checkpoint_spacing` | 检查点间距（m），默认 100 | |
| `start_s` | 起跑线在路线上的位置（m） | |
| `closed` | 路线是否首尾相接 | |
| `materials` | 贴图表（路面与地形共用一张） | ✅ |
| `cross_section` | 路面横截面 | ✅ |
| `routes` | 主线控制点（**只能一条**） | ✅ |
| `terrain` | 路两边的地面（命名剖面 + 分段） | |
| `structures` | 护栏 | |
| `biomes` | 生物群系与植被 | |
| `features` | 桥 / 隧道 | |
| `branches` | 支线 | |
| `props` | 沿路小件 | |
| `settlements` | 建筑群 | |
| `highways` | 平行高速路 | |

---

## 2. 地图能放哪些资产

分两类：**程序化生成的**（不用素材，改参数就有）和**素材库里现成的**（模型 / 贴图）。

### 2.1 程序化生成的（十几样，全都不用素材）

| 东西 | 怎么生成 | 描述里对应 | 能调什么 |
| --- | --- | --- | --- |
| 路面 + 路肩 | 横截面的材质带沿中线扫 | `cross_section` | 材质带、宽度、路肩高低 |
| 走廊带地形 | 坡折点剖面沿中线扫，**左右各一套** | `terrain` | 坡折点（离路缘多远 / 多高 / 什么材质） |
| 护栏 | W 型横梁断面沿路缘拖 + 每 4 m 一根立柱 | `structures` | 覆盖范围、哪一侧 |
| 桥 | 箱梁（下挂 1.2 m）+ 桥墩 + 防撞墙 + 两端桥台 | `features: bridge` | 范围、墩距、护栏 |
| 隧道 | 拱形内壁 + 外壳 + 洞门环 + 洞门套环 + 灯带 + 洞内光源 | `features: tunnel` | 范围、要不要灯 |
| 支线路面 | 烘成独立路线后用**同一个铺路器**铺 | `branches` | 偏移、范围 |
| 平行高速路 | 路面 + 箱梁 + 混凝土护栏 + 桥墩 | `highways` | 横向距离、高度、护栏、墩距 |
| 跨路龙门架 | `sign_highway` 模型跨在路中线上方（牌面朝来车） | `props: mount: gantry` / `highways.gantries` | 位置、间距、角度 |
| 背景车流 | 程序化方块车（车身 / 玻璃 / 4 轮 / 尾灯 / 大灯） | `highways.traffic` | 辆数、速度、车道、方向 |
| 植被 | 位置与数量按群系密度散布（**模型**是素材） | `biomes` | 四类植物各自的密度 |
| 碰撞体 | 路面三角网 / 护栏解析盒 / 建筑盒 | —— | 自动 |

> **隧道不是在地形上挖洞**，是套在路外面的壳；地形不动，隧道段把地形换成陡起的
> 山体剖面、把壳埋进山坡就行。**桥是「一段地面掉下去的路」**：桥段的地形必须真的
> 掉下去，桥墩才有地可落。

### 2.2 贴图：21 套 PBR

每套三张：`albedo`（颜色）+ `normal`（法线）+ `orm`（AO / 粗糙度 / 金属度打包在
R / G / B）。路径是 `res://assets/scenery/textures/<组>/<组>_<通道>.jpg`。

| 组 | 典型用途 | 现在用到 |
| --- | --- | --- |
| `asphalt` | 沥青路面 | ✅ 两条赛道 |
| `asphalt_old` | 旧沥青 | — |
| `asphalt_wet` | 湿沥青 | — |
| `road_damaged` | 破损路面 | — |
| `gravel` | 碎石路肩 | ✅ |
| `concrete` | 混凝土（隧道壁、桥台、护栏） | ✅ |
| `dirt` | 土路 / 泥地 | ✅ |
| `grass` | 草皮（地面） | ✅ |
| `grass_tuft` | 草丛 | — |
| `pebbles` | 砂砾 / 河滩 | — |
| `rock` | 岩石 | ✅ |
| `rock_ground` | 地面碎石 | — |
| `cliff` | 岩壁 | ✅（直道测试道） |
| `moss` | 苔藓 | — |
| `snow` | 积雪 | — |
| `brick` | 砖墙 | — |
| `plaster` | 灰泥墙 | — |
| `planks` | 木板 | — |
| `roof_tiles` | 屋瓦 | — |
| `tiles` | 瓷砖 | — |
| `metal` | 镀锌钢 | —（护栏用的是程序化材质，不是贴图） |

> 护栏的材质是**程序化**的（金属度 0.75 / 粗糙度 0.38，没有贴图），所以 `metal`
> 这套贴图目前没人用。

### 2.3 模型：99 个 / 5 组

来源是 CC0 素材（Kenney 模型）加两件**用户挑的 BlendKit 素材**（`tree_palm`、`grass_a`），
逐文件的来源、许可、SHA-256
与缩放系数记在 [`assets/scenery/MANIFEST.json`](../assets/scenery/MANIFEST.json)，
说明在 [`assets/scenery/README.md`](../assets/scenery/README.md)。

| 组 | 数量 | 缩放 | **能放在哪** | 名字 |
| --- | ---: | --- | --- | --- |
| `vegetation` | 21 | 树 8（棕榈 0.8）/ 灌木 3 / 草 4.8 / 石 4 / 花 2 / 木 3 | `biomes.models` 的四类 | tree_autumn, tree_broad_a, tree_broad_b, tree_oak, tree_palm（BlendKit）, tree_palm_bend, tree_pine_a, tree_pine_b, tree_spruce_a, tree_spruce_b, bush_a, bush_b, bush_c, grass_a（BlendKit）, rock_a, rock_b, rock_c, flower_a, flower_b, wood_log, wood_stump |
| `structures` | 15 | 10 | `props[].model`（龙门架固定 `sign_highway`） | barrier_curve, barrier_new_jersey, barrier_straight, bridge_pier, bridge_pier_wide, cone, dumpster, fence_construction, lamp_curved, lamp_square, pole, sign_highway, sign_stop, sign_warning, traffic_light |
| `houses` | 24 | 10 | `settlements[].models` | fence_wood, house_01 … house_21, tree_village_large, tree_village_small |
| `buildings` | 19 | 10 | `settlements[].models` | building_01 … building_14, tower_01 … tower_05 |
| `industrial` | 20 | 10 | `settlements[].models` | industrial_01 … industrial_20 |

**四条硬规则**（编译器替你查，写错直接报错）：

1. `props[].model` **只能**取 `structures` 组。
2. `settlements[].models` **只能**取 `houses` / `buildings` / `industrial` 组。
3. `biomes.models` 只认 `trees` / `bushes` / `rocks` / `grass` 四类，**每类都要给且
   至少一个模型**。
4. 名字必须**逐字**在 `MANIFEST.json` 里（编译器查清单，不查文件系统）。

> ⚠️ **`biomes.models` 只查「在不在清单」，不查组。** 把 `house_01` 写进 `trees`
> 不会报错，但运行时它会按「树」的规则长 —— 离路 3 m 内不长、坡度 > 0.7 不长、
> 9 m 高、带实体碰撞。
>
> ⚠️ **`flower_*` / `wood_log` / `wood_stump` 目前没有入口**：`biomes.models` 只有
> 四类，`props` 只收 `structures` 组。`bridge_pier*` 也一样（桥是程序化生成的，
> 用不上模型），只能当普通路边摆件。

### 2.4 换素材

| 场景 | 怎么做 |
| --- | --- |
| 重新拉一遍全部素材 | `make scenery`（**要联网**） |
| 只重新挑一遍模型（不联网） | `make scenery-models` |
| 换掉某个模型的**外观**（名字不变） | 替换文件 → 改 `MANIFEST.json` 里的 `sha256` / `bytes` → YAML 不用动（BlendKit 模型走 `make scenery-bk`，别手改清单） |
| 加一个 BlendKit 素材 | 下载放进 `bk_assets/` → 在 `tools/import_bk_assets.mjs` 的表里加一行（`slug` / `id` / `group` / `kind` / 量出来的 `scale`）→ `make scenery-bk`（顶掉同名旧 id、写清单） |
| 换掉某个模型的**大小** | 改 `MANIFEST.json` 里的 `scale` → 重新编译赛道（缩放系数会被写进赛道数据，运行时不再读清单） |
| 换掉某个模型的**名字** | 改 `MANIFEST.json` 的 `id` → 同步改 YAML 里的 `props.model` / `settlements.models` / `biomes.models` → 重新编译 |
| 换贴图 | 改 `materials[].tex` / `normal` / `orm` → `u_scale` 按新贴图的物理尺寸调 |

**缩放系数从哪来**：清单里写死（Kenney 的模型按自己的单位定，树 = 8、建筑 = 10）。
换模型必须重定这个数 —— 运行时不再读清单，只读赛道数据里编好的 `scale`。

---

## 3. YAML 参考

> 权威定义在 [`tools/compile_tracks.mjs`](../tools/compile_tracks.mjs) 顶部的注释。
> 下面只列「怎么用」和「哪些是硬规则」。

### 3.1 头部

```yaml
id: alpine_pass        # 必须和文件名一致
display: ALPINE PASS   # 选图页显示的名字
spacing: 2.0           # 中线采样间距（m），默认 2.0
checkpoint_spacing: 100.0
start_s: 30.0          # 起跑线在路线上的位置（m）
closed: false
```

### 3.2 `materials` —— 路面与地形共用一张表

```yaml
materials:
  - name: asphalt
    tex:    "res://assets/scenery/textures/asphalt/asphalt_albedo.jpg"
    normal: "res://assets/scenery/textures/asphalt/asphalt_normal.jpg"
    orm:    "res://assets/scenery/textures/asphalt/asphalt_orm.jpg"
    u_scale: 0.1667
```

- `u = 横向距离 × u_scale`，`v = 弧长 × v_scale`。
- `orm` 的 **R = AO / G = 粗糙度 / B = 金属度**（Godot 的约定）。不给就按单张
  albedo 走。
- 地形里用到但没定义的材质，编译器会补成「没有贴图」的条目。
- **硬规则**：每个材质的 `normal` / `orm` 都会写进产物，文件必须存在。

### 3.3 `cross_section` —— 路面横截面

从左边缘到右边缘的材质带：

```yaml
cross_section:
  - { mat: gravel,  from: -5.0,       to: left_edge,  dz: -0.15, dz_to: 0.0 }
  - { mat: asphalt, from: left_edge,  to: right_edge, dz: 0.0 }
  - { mat: gravel, from: right_edge, to: 5.0,        dz: 0.0, dz_to: -0.15 }
```

- `from` / `to` 是离中线的横向距离（米，**右为正**），或 `left_edge` /
  `right_edge`（跟着该处的路宽走）。
- `dz` 是这条带**左边缘**的高度偏移，`dz_to` 是右边缘的（不给就整条平的）。
- **硬规则**：相邻两条带的边缘必须接得上（`left_edge` / `right_edge` 按名字比，
  数字按值比）。留了缝车会从缝里掉下去。

### 3.4 `routes` —— 主线（只能一条）

```yaml
routes:
  - id: main
    control_points:
      - { pos: [0.0, 0.0, 0.0], width: 9.0 }
      - { pos: [0.0, 3.0, 200.0], width: 9.0 }
```

- `pos` 是 `[x, y, z]`（Y 朝上），`width` 是该处的路宽（米）。
- **硬规则**：`routes` 只能有一条。写多条会报错并指路到 `branches`。
- 控制点用**向心 Catmull-Rom** 样条连接，再按弧长等距烘焙（不是等参数）。
- 路线长度是**三维**距离（爬坡的赛道弧长比平面长）。

### 3.5 `terrain` —— 路两边的地面

```yaml
terrain:
  blend: 30.0            # 两段地形交界处混合过去的长度（m）
  profiles:
    cliff_l:                      # 命名剖面：一串坡折点
      - { out: 0.0,   dz: -0.15, mat: gravel }   # out = 离路缘多远
      - { out: 1.5,   dz: -7.0,  mat: cliff }    # dz = 相对路面多高（负 = 下）
      - { out: 6.0,   dz: -30.0, mat: cliff }
      - { out: 220.0, dz: -46.0, mat: cliff }
  segments:               # 沿路线的分段：每段给左右各一个剖面名
    - { s0: 0.0,   s1: 700.0,   left: farm_l,  right: farm_r }
    - { s0: 700.0, s1: 1209.6,  left: cliff_l, right: slope_r }
```

- 两个坡折点之间是一块地形面 —— `out` 差得多、`dz` 差得多的时候那块就是悬崖。
  **没有单独的「悬崖」开关**，全看剖面怎么画。
- **硬规则**：
  - 坡折点数**按侧**一致：左侧的剖面彼此一样多，右侧的彼此一样多（交界处要一个
    坡折点对一个坡折点地混合）。**左右可以不同**（左边 4 个、右边 3 个都行）。
  - 分段必须**首尾相接**并铺到路线末端；中间留缺口会报错。
- 材质**不能混合**，交界处取更近的那一侧。
- 地形是**走廊带**：只铺路两侧 ±220 m。走廊半宽和路线的最小曲率半径是硬约束
  （§7.1）。

### 3.6 `structures` —— 护栏

```yaml
structures:
  - { type: guardrail, from_s: 0.0, to_s: 3933.0, side: both }
```

只有 `guardrail` 一种。护栏是**扫出来的**（W 型横梁断面 + 每 4 m 一根立柱），
不是模型 —— 路怎么弯它就怎么弯。

### 3.7 `biomes` —— 生物群系与植被

```yaml
biomes:
  blend: 30.0
  models:
    trees:  [tree_spruce_a, tree_pine_a, tree_oak, tree_pine_b]
    bushes: [bush_a, bush_b, bush_c]
    rocks:  [rock_a, rock_b, rock_c]
    grass:  [grass_a]
  kinds:
    forest:    { trees: 120, bushes: 70, rocks: 15, grass: 60 }
    cliffside: { trees: 0,   bushes: 15, rocks: 90, grass: 0 }
  segments:
    - { s0: 0.0,    s1: 700.0,  kind: farmland }
    - { s0: 700.0,  s1: 1700.0, kind: forest }
```

- 密度是**每公顷株数**。四类植物各自的生长规则（运行时按这个走）：

| 类 | 离路缘最少 | 离路缘最多 | 最陡坡度 | 可撞 | 碰撞半径 |
| --- | ---: | ---: | ---: | --- | ---: |
| `trees` | 3.0 m | 整片 | 0.7 | 是 | 1.4 m |
| `bushes` | 2.0 m | 整片 | 1.2 | 否 | 0.9 m |
| `rocks` | 1.5 m | 整片 | 1.6 | 是 | 1.2 m |
| `grass` | 0.6 m | **40 m** | 2.5 | 否 | — |

> 草只长在离路缘 40 m 以内：0.6 m 高的一丛草在 40 m 外只有几个像素，可 BlendKit
> 的草一丛 1088 个三角（比一棵 Kenney 树还贵 8 倍）—— 放开整片 220 m 时两条赛道的
> 布景三角面顶到预算的 124 % / 106 %，收进 40 m 后回到 89 % / 81 %。

- 散布是**确定性**的：种子来自赛道 id 的哈希 —— 同一条赛道每次长出来的是同一片
  林子。
- **硬规则**：`kinds` 与 `segments` 里的群系名要对得上；分段必须首尾相接并铺到末端。

### 3.8 `features` —— 桥与隧道

```yaml
features:
  - { type: bridge, from_s: 1680.9, to_s: 2130.0, pier_spacing: 30.0, railings: both }
  - { type: tunnel, from_s: 2670.0, to_s: 2950.0, lights: true }
```

- 桥：可以用 `piers: [s, ...]` 显式给墩位，或用 `pier_spacing` 自动等距
  （≥ 6 m，默认 25 m）。
- 隧道：`lights: true` → 每 15 m 一盏洞内点光 + 自发光灯带。
- **硬规则**：特征**互不重叠**、每段 ≥ 10 m、不认得的类型直接报错。
- 桥段的地形必须真的掉下去（不然桥墩没地可落）；隧道段的地形建议换成山体剖面。

### 3.9 `branches` —— 支线

```yaml
branches:
  - id: old_road
    from_s: 3509.0
    to_s: 3749.0
    points:
      - { s: 3509.0, lateral: 0.0 }    # 首点必须在主线中线上
      - { s: 3525.0, lateral: 6.0 }    # 往右偏 6 m（负 = 往左）
      - { s: 3749.0, lateral: 0.0 }    # 末点必须回到主线中线
```

- 控制点是**相对主线**写的：`s` 是主线弧长，`lateral` 是往右的米数。
- 路宽默认跟着主线（`s` 处的路宽），分叉口和主线一样宽。
- **硬规则**：≥ 20 m、最远至少离开主线 4 m、中间点只能在一侧、不能和桥 / 隧道 /
  另一条支线重叠。
- **限制**：支线要铺在**平地上**（地形走廊带只铺主线两侧，起伏地形会穿出支线路面）；
  支线的高度等于主线（不单独爬坡）；分叉口是「两条路叠一片」（支线抬高 2 cm），
  不是一块连续曲面。

### 3.10 `props` —— 沿路小件

```yaml
props:
  - { model: lamp_curved, side: right, from_s: 40.0, to_s: 3909.0, spacing: 80.0, offset: 1.4, facing: out }
  - { model: sign_warning, side: right, from_s: 660.0, to_s: 660.0, spacing: 30.0, offset: 2.0, facing: along, yaw: 90 }
  - { model: sign_highway, mount: gantry, from_s: 60.0, to_s: 60.0, spacing: 30.0, yaw: 0.0 }
```

- 位置由「主线 + 侧 + 路缘 + `offset`」算出来 —— 改路宽小件跟着走。
- `facing` 说**模型本地 +Z** 指向哪：`along` 顺行车 / `against` 逆行 /
  `road` 朝路面中线 / `out` 背离路面；`yaw` 在它之上再转（度）。
- `mount: gantry` → 模型**跨在路中线上方**，牌面朝来车，没有碰撞盒；这时
  `side` / `offset` 没有意义。
- **硬规则**：`model` 必须是 `structures` 组；`spacing ≥ 2 m`；`offset ≥ 0`；
  `side` ∈ `left` / `right` / `both`。
- **自动跳过**（不报错）：桥上、隧道里、支线上、坡度 > 0.8 的位置。
- 每个小件都带一个盒子碰撞（模型包围盒 × 缩放）。

### 3.11 `settlements` —— 建筑群

```yaml
settlements:
  - models: [house_02, house_06, house_11, house_15, house_19]
    side: left
    from_s: 3449.0
    to_s: 3789.0
    spacing: 26.0
    offset: [26.0, 42.0]     # 离路缘的米数带
    facing: road
```

- 每 `spacing` 米扎一栋，模型从池子里挑、位置在 `offset` 带里挑 —— 都是**确定性
  的**（种子 = 赛道 id + 规则 + 侧 + 格位置），同一格永远是同一栋楼。
- **硬规则**：`models` 必须在 `houses` / `buildings` / `industrial` 组；
  `spacing ≥ 8 m`；`offset` 的最小值 ≥ 5 m。
- **自动跳过**：桥上、隧道里、支线 10 m 内、坡度 > 0.3（自己 + 前后左右各 5 m
  都查）的位置。

### 3.12 `highways` —— 平行高速路

```yaml
highways:
  - id: highway_left
    side: left            # 只在主线的一侧
    from_s: 0.0
    to_s: 280.0
    lateral: 60.0         # 离主线中线的横向距离（m）
    width: 8.0
    height: 12.0          # 相对主线路面的高度（负 = 在下面）
    railings: both        # both / left / right / none
    pier_spacing: 25.0
    traffic:
      count: 6
      speed: 24.0
      lane_offset: 2.4    # 车得留在沥青上
      direction: both     # both / forward / backward
    gantries:
      from_s: 20.0
      to_s: 260.0
      spacing: 60.0
      yaw: 0.0
```

- 高速路被烘成**自己的**采样 + 横截面，运行时用同一个铺路器铺；桥面下挂箱梁、
  两侧混凝土护栏，比地面高的地方双柱桥墩落到主线地形上。
- **硬规则**：≥ 40 m；`lateral` 要离主线边缘 ≥ 1 m（不能压住主线）；不能和隧道
  重叠；`pier_spacing ≥ 6 m`；`width > 1`。
- 车流是**装饰**：恒速、无碰撞、无 AI、到头循环。

---

## 4. 运行时：描述怎么变成场景

### 4.1 管线

```
source/tracks/<id>.yaml
        │  tools/compile_tracks.mjs（Node）
        ▼
generated/tracks/<id>.json  +  generated/minimap/<id>.json
        │
        ▼  scripts/core/track_data.gd（TrackData）
        │
        ▼  scripts/game/session.gd（装配）
   路面 / 地形 / 护栏 / 桥隧 / 支线 / 高速路 / 植被 / 小件 / 建筑 / 车流
```

`TrackData` 是运行时唯一的查询入口（`scripts/core/track_data.gd`）：

| 想知道 | 调 |
| --- | --- |
| 某个弧长处的左右剖面 | `terrain_at(s)` |
| 某个弧长、某个横向距离的地面高度 | `terrain_surface_height(s, out, side)` |
| 投影到中线（判断「在不在路上」） | `project(pos)` |
| 路面边缘 | `road_extent(s)` |
| 某个弧长处的群系 | `biome_at(s)` |
| 某个弧长处是不是桥 / 隧道 | `feature_at(s)` / `feature_type_at(s)` |
| 支线 / 高速路（当成独立路线查） | `branch_routes()` / `highway_routes()` / `side_roads()` |

> ⚠️ `point_at(s)` 取的是**最近采样**，不是插值 —— 2 m 采样下能差 1 m。要精确
> 就在两个采样之间插值（门禁里就是这么做的）。

### 4.2 地形：走廊带扫掠

- 每个采样点读一次左右剖面，相邻两个采样的坡折点缝成条带（每段一个四边形）。
- **法线按条带平直**（一个带共用一个法线）：平滑法线会把悬崖边缘磨圆，而悬崖的
  棱线正是要看得见的东西。
- 材质按坡折点的 `mat` 分桶 → 每个材质一个 surface。
- 地形材质用**世界空间 triplanar**（`RenfsMesh.make_map_material(..., true)`）：
  悬崖 / 斜坡不拉伸，相邻条带没有 UV 接缝。路面仍用 UV（车道线要能对位）。

### 4.3 桥 / 隧道

- **桥**：路面下挂 1.2 m 箱梁（断面是上宽下窄的梯形）、每个墩位两根墩柱、两侧
  混凝土防撞墙（0.32 m 宽、0.95 m 高）、两端各一个桥台（挡墙）。墩底高度 =
  地形在桥下补出来的谷底。
- **隧道**：拱形内壁（直墙 2.2 m + 椭圆拱 3.6 m 高）+ 外壳（外扩 2.2 m 的同类拱，
  岩体材质）+ 两端洞门环 + 洞门套环（沿开口外扩 0.8 m、伸出山体 1.0 m 的混凝土
  短管）+ 两侧 1.75~1.95 m 高的自发光灯带 + 每 15 m 一盏洞内点光。
- 桥段由地形补一块谷底（`_across`）；**隧道段地形不动**。

### 4.4 布景

- 植被 / 小件 / 建筑都是 MultiMesh（一个模型一批，几百棵就是几次 draw call）。
- **站在网格上，不是站在剖面上**：剖面按坡折点自己的比例插值，地形网格按四个
  角点在世界空间里插值 —— 两者是**两个不同的面**。散布 / 小件 / 建筑都走
  `TrackTerrain.band_point()` / `surface_point()`，高度以**脚下那张网格**为准。
- 龙门架站在路**中线**上（脚下是路面），牌面朝来车，**没有碰撞盒**。

### 4.5 分块与剔除

- 路面 / 地形 / 护栏 / 植被 / 高速路全按 **50 m 一块**（`CHUNK_SAMPLES = 25` 个
  采样），每块一个节点，带 `visibility_range_end`（远处整块不画）+ **淡出**
  （`visibility_range_end_margin` + `FADE_SELF`，远处化在雾里而不是「啪」地不见）。
- 路面和地形**一起消失**（路面先没了、地面还在是明显的 bug）。
- 碰撞跟着块走：路面每块一个 `ConcavePolygonShape3D`；护栏不用三角网，改成每
  4 m 一个**解析盒**；桥隧只留**混凝土**（隧道的岩壳是山，不碰）；远处的 chunk
  关掉碰撞层（`collision_layer = 0`）和阴影。

---

## 5. 工具链

| 命令 | 干什么 | 要窗口 |
| --- | --- | --- |
| `make tracks-yaml` | 编译全部赛道 | — |
| `node tools/compile_tracks.mjs <id>` | 只编一条 | — |
| `node tools/test_track_yaml.mjs` | 编译侧门禁 | — |
| `node tools/gen_route.mjs [--yaml]` | 按路线要素表算控制点 | — |
| `make test-track` | 运行时门禁（全部赛道） | — |
| `make test-tracks` | 全赛道批量验证（开车一圈 + 截图） | — |
| `make track-stats TRACK=<id>` | 三角面预算表（子系统 / draw call / 碰撞） | — |
| `make test-chunks TRACK=<id>` | 分块剔除门禁 | — |
| `make preview-track TRACK=<id> MODE=top\|eye` | 预览（俯视 / 驾驶位） | **要** |
| `make art` | 重渲菜单与赛道缩略图 | **要** |
| `make test` | 全部门禁 | — |

**相关文件**：

| 文件 | 干什么 |
| --- | --- |
| `source/tracks/<id>.yaml` | 手写的赛道描述 |
| `tools/compile_tracks.mjs` | 编译器（**头部注释 = 权威 schema**） |
| `tools/lib/yaml.mjs` | YAML 子集读取器（不引第三方依赖） |
| `tools/lib/spline.mjs` | 向心 Catmull-Rom + 弧长表 + 等弧长烘焙 |
| `tools/gen_route.mjs` | 路线生成器（两条硬约束） |
| `scripts/core/track_data.gd` | 运行时的赛道数据与查询 |
| `scripts/game/track_*.gd` | 地形 / 护栏 / 桥隧 / 支线 / 高速路 / 散布 / 小件 / 建筑 / 车流 |
| `scripts/game/session.gd` | 场景装配 |
| `tools/test_track.gd` / `test_track_yaml.mjs` / `test_chunks.gd` | 门禁 |
| `tools/track_stats.gd` | 三角面量表 |
| `tools/preview_track.gd` | 预览 |

---

## 6. 门禁

### 6.1 三层

| 层 | 脚本 | 查什么 |
| --- | --- | --- |
| 编译侧 | `tools/test_track_yaml.mjs` | YAML 能不能读、字段合不合法、模型在不在清单、材质齐不齐 |
| 运行时 | `tools/test_track.gd` | 场景对不对：路面连续、地形不翻面不侵路、植被小件建筑站在地上、桥墩落地、隧道封闭、预算 |
| 分块 | `tools/test_chunks.gd` | 剔除有没有生效、碰撞有没有漏、淡出对不对 |

完整清单见 [`docs/testing.md`](testing.md)。

### 6.2 运行时门禁逐项（`tools/test_track.gd`）

| 域 | 查什么 |
| --- | --- |
| 路面 | 路线下连续（0 洞）、逐点法线朝上、检查点在路面上、起跑线在路面上 |
| 地形 | 地面能建出来、**不侵路面**、**没有翻面**、每个采样点都接到路缘 |
| 护栏 | 立在路缘上（横向偏差 < 1.5 m）、有横梁（0.35~0.95 m）、不高于 1.3 m |
| 植被 | 能散布、**不在路面上**、**不在陡坡上**、**站在网格上**（容差 0.25 m）、每次一样 |
| 桥 | 有箱梁、不高于防撞墙、两侧有防撞墙、**每个桥墩落在地形网格上**（≤ 0.3 m） |
| 隧道 | 两侧有墙、拱顶封住路面、有外壳、两端有朝外的洞门、有灯带、洞里不长植被 |
| 支线 | 两端接主线（≤ 0.1 m）、中线连续、**真的离开主线**、每个采样点都有路面、支线上不长植被 |
| 小件 | 能建出来、不在路上 / 不在桥隧 / 不在支线 / 不在陡坡、**站在地上**、沿规则等间距、该有的侧都有 |
| 建筑 | 同上，另外加「落在规则给的 offset 带里」 |
| 高速路 | 路面与桥面有面、墩柱数 > 0、在指定一侧、**不压主线**、桥面高于地面、**植被不长在高速路上**、墩脚落地 / 墩顶接箱梁 |
| 龙门架 | 站在中线上、脚下是路面、**牌面朝来车**、不在隧道里、**没有碰撞盒** |
| 车流 | 都在自己的高速路上、在自己的车道里、站在路面上、没跑到比赛主线上、每辆都在动、每次一样 |
| 预算 | 静态几何 ≤ 35,000 三角/km、实例化布景 ≤ 650,000 三角/km |

### 6.3 预算

| 项 | 上限 | alpine_pass 实测 | 用掉 |
| --- | ---: | ---: | ---: |
| 静态几何 | 35,000 三角/km | 25,316/km | 72 % |
| 实例化布景 | 650,000 三角/km | 566,946/km | 87 % |

alpine_pass 全场 2,327,815 三角（静态 99,518 + 实例化 2,228,297）、462 draw call、
碰撞 40,566 三角 + 1,966 个盒。

**植被占全场 95%**，静态几何只占 4.3%。改密度前先看 `make track-stats`。

---

## 7. 硬约束与坑

### 7.1 路线的两条硬约束（`tools/gen_route.mjs` 会替你查）

| # | 约束 | 后果 |
| --- | --- | --- |
| 1 | **最小曲率半径 > 走廊半宽 + 20 m** | 走廊带是 ±220 m 的一条带子，带子内侧的半径是 `R − 220`。R 比它小的时候，带子从弯心穿过去**对折** —— 上面的路被下面的地形埋掉，地形自己叠自己 |
| 2 | **最小自接近距离 > 走廊半宽** | 路从带子宽以内绕回自己，另一段路的地形会盖住这一段的路 |

**怎么满足第 1 条**：弯段必须带**缓和段**（clothoid）。曲率在「直段 ↔ 圆弧」处直接
跳变，样条会在那个尖角处把半径切得比设计值还紧 —— 标称 R=250，样条实际的最小半径
只有 **156 m**。加缓和段（R=280 + 缓和段 120 m）之后，样条的最小半径回到
**249 m**（alpine_pass 实测）。

**代价**：**发夹弯做不了**（半径几十米，必然小于走廊半宽），只能做回头弯。回头弯
两条腿相距 560 m，带子之间会露出一条 ~120 m 的缝 —— 从驾驶位上看不出来（被山坡
挡住），俯视能看见。

> 改路线时别忘了：`terrain` 剖面最后一个坡折点的 `out`（220 m）必须和
> `gen_route.mjs` 顶部的 `CORRIDOR_HALF` 一致。走廊变宽 → 弯半径门槛跟着变高。

### 7.2 编译器的硬规则（写错直接报错）

| 规则 | 段 |
| --- | --- |
| `routes` 只能有一条（分支写 `branches`） | `routes` |
| 相邻材质带的边缘必须接得上 | `cross_section` |
| 同一侧的剖面坡折点数一致；分段首尾相接并铺到末端 | `terrain` |
| 群系分段首尾相接并铺到末端；`kinds` 与 `segments` 对得上 | `biomes` |
| 特征互不重叠、每段 ≥ 10 m、类型合法 | `features` |
| 支线 ≥ 20 m、最远 ≥ 4 m、首尾回主线、不能与特征 / 其它支线重叠 | `branches` |
| `props.model` 在 `structures` 组；`spacing ≥ 2`；`offset ≥ 0` | `props` |
| `settlements.models` 在 `houses` / `buildings` / `industrial` 组；`spacing ≥ 8`；`offset` 最小 ≥ 5 | `settlements` |
| 高速路 ≥ 40 m；离主线边缘 ≥ 1 m；不与隧道重叠；`pier_spacing ≥ 6` | `highways` |
| 材质的 `normal` / `orm` 文件必须存在 | `materials` |

### 7.3 运行时才会暴露的坑

| 坑 | 症状 | 原因 / 修法 |
| --- | --- | --- |
| 植物埋进地里 / 浮在半空 | 一半植物看不见 | 散布按剖面放、地形是网格 —— 两个不同的面。必须走 `TrackTerrain.band_point()` |
| 弯心地形自己叠自己 | 上一段路被下一段地形埋掉 | 走廊半宽 > 弯半径（§7.1） |
| 桥墩悬空 | 墩子悬在谷里 | 桥段的地形没真的掉下去；地形要写成深谷剖面 |
| 隧道里长树 | 树从没有的山里长出来 | 隧道段不散布植被（自动） |
| 小件 / 房子浮空 | 摆在坡上悬空 | 高度以地形**网格**为准，不是剖面 |
| 支线被地面穿过 | 支线路面埋在地里 | 支线段的地形要换成**平面**剖面 |
| 门禁误报「植物没落地」 | 误差好几米 | 门禁量的是投影近似，不是网格三角面 |
| 改完 YAML 场景没变 | 跑起来还是旧赛道 | 忘了 `make tracks-yaml`；而且 `generated/` 是入库的，JSON 要一起提交 |

### 7.4 还没做的

- **分叉口的真实三角化**：现在是「两条路叠一片」（支线抬高 2 cm），不是一块连续曲面。
- **发夹弯**：被走廊半宽卡死（§7.1）。
- **城市街区规划**（沿街面、路口转角、围墙 / 停车场）：`settlements` 只沿路排一排。
- **支线单独爬坡**：支线高度等于主线。
- **植物 LOD**：远处的树还是近处的树。

---

**相关文档**：[资源与资产流水线](assets.md) · [测试与验证](testing.md) ·
[已解决的问题](solved.md) · [遗留问题](known-issues.md) ·
[开发日志 M0~M7](track-history.md)
