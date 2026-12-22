# assets/scenery —— 赛道两侧的美术素材

自研赛道的布景素材（贴图 / 结构件 / 植被 / 建筑）。**全部是 CC0 1.0**：
Poly Haven 的 PBR 贴图 + Kenney 的低模模型，都可以直接商用、改、不用署名。

> 上游来源与逐文件的 SHA-256 记在 [`MANIFEST.json`](MANIFEST.json) 里；
> 许可证原文在 [`licenses/`](licenses/) 下。

## 目录

```
assets/scenery/
├── MANIFEST.json          逐文件的来源 / 许可证 / SHA-256 / 缩放系数
├── licenses/              上游许可证原文
├── packs/                 上游整包（下载件原样保存，便于重跑筛选）
├── textures/<set>/        PBR 贴图：albedo / normal / orm 三张 JPG
└── models/<group>/        模型：GLB，按组分目录
```

| 组 | 内容 | 来源包 |
| --- | --- | --- |
| `vegetation/` | 树、灌木、草丛、石头、枯木、花 | Nature Kit 2.1 |
| `structures/` | 隔离墩、护栏段、围挡、路锥、路灯、路牌、桥墩、电杆、交通灯 | City Kit (Roads) 2.2 |
| `buildings/` | 商业楼 ×14、高层 ×5 | City Kit (Commercial) 2.1 |
| `houses/` | 郊区房 ×21、木栅栏、村树 | City Kit (Suburban) 2.0 |
| `industrial/` | 工业建筑 ×20 | City Kit (Industrial) 2.0 |

## 贴图

每套三张：

| 文件 | 通道 | 说明 |
| --- | --- | --- |
| `<set>_albedo.jpg` | 基础色 | sRGB |
| `<set>_normal.jpg` | 法线 | OpenGL 约定（+Y 向上），Godot 直接用 |
| `<set>_orm.jpg` | AO / 粗糙度 / 金属度 | 打包在 R / G / B 三通道 —— **Godot 的 ORM 约定** |

分辨率 1024×1024。文件名即材质名，与赛道描述里的材质名一一对应：

| 材质名 | 用途 |
| --- | --- |
| `asphalt` / `asphalt_wet` / `asphalt_old` | 路面 |
| `road_damaged` | 施工路面 / 破损路面 |
| `gravel` | 碎石路肩 |
| `concrete` / `tiles` | 混凝土、隧道瓷砖 |
| `grass` / `grass_tuft` | 草地、路肩草皮 |
| `dirt` | 泥土 / 土路肩 |
| `rock` / `rock_ground` / `cliff` | 岩壁、岩石地面、悬崖岩面 |
| `pebbles` | 砂砾 |
| `snow` / `moss` | 积雪、苔藓 |
| `metal` | 镀锌钢（结构件） |
| `brick` / `plaster` / `planks` / `roof_tiles` | 建筑墙面 |

## 尺度

Kenney 的包**不是米制**，统一缩放系数写在 `MANIFEST.json` 的 `scale` 字段里，
散布时按这个系数放大。定这个系数时用的是现实尺寸：

| 包 | 系数 | 换算结果 |
| --- | --- | --- |
| City Kit | 10 | 路面块 1 → 10 m（正好是自研赛道的路宽）、路灯 0.6 → 6 m、商业楼 1.29 → 12.9 m |
| Nature Kit 树 | 8 | 橡树 1.23 → 9.8 m、云杉 1.43 → 11.4 m |
| Nature Kit 灌木 / 草 / 石 / 枯木 | 3 / 2.5 / 4 / 3 | 灌木 1.2 m、草 0.6 m、石 3.1 m、树桩 0.8 m |

## 重新拉取

```bash
node tools/fetch_scenery_assets.mjs all    # 贴图 + 素材包（已存在则跳过）
node tools/import_scenery_models.mjs       # 从包里挑出模型、改名、写清单
```

两个脚本都是幂等的：文件在且大小对得上就跳过下载，筛选表在
`tools/import_scenery_models.mjs` 顶部。

## 还缺什么

下面这些**没有现成的 CC0 源**，计划自研（和护栏一样，沿路扫出来）：

| 缺件 | 打算 |
| --- | --- |
| 隧道洞门 / 洞内灯槽 | **M3 已做**：沿路线扫出来的拱形内壁 + 外壳 + 洞门套环 + 门脸环 + 灯带 + 洞内光源（`scripts/game/track_features.gd`） |
| 桥箱梁 / 桥台 / 栏杆 | **M3 已做**：箱梁 + 墩柱 + 防撞墙 + 两端桥台（同文件） |
| 里程碑 / 里程桩 / 排水沟盖板 | 还没做；M5a 的沿路小件已经用上 `structures/` 里的路灯 / 路牌 / 隔离墩 / 围挡 / 路锥 / 电杆（`props` 段），M5b 建筑群用上了 `houses/` 与 `buildings/`（`settlements` 段） |
| 河面 / 水面泡沫 | 自研平面 + 着色器 |
| 枯树（光杆） | 现在用「老树桩 + 倒木」代替 |

W 型钢护栏不用素材：它是**沿路缘扫出来的**（`scripts/game/track_structures.gd`），
跟着路走，不用美术逐段画。
