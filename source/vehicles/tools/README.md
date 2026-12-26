# tools — 车模工具箱（驾驶位人体工学 / 座舱渲染 / 联系表）

`source/vehicles/` 下五辆车的**人工工具脚本**：驾驶位人体工学解算与验收、座舱参考图渲染、
联系表拼图。五车的建模脚本（`<车>/source/scripts/`）**不 import 这里**（各自的 `lib.py` /
`materials.py` / `studio.py` 仍各自一份）；这里只放需要单独跑的工具。

所有脚本都按自身位置解析路径（`ROOT = 上一级` = `source/vehicles/`），在仓库任意目录运行都行。

## 驾驶位人体工学工具（2026-12-22 起）

五车内饰原本没有人体工学联调（座椅够不着方向盘、头盔穿顶棚），这些脚本是修正与验收工具，车辆侧与角色侧共用同一套人体基准。**F40 驾驶员兼容自 2026-12-26 起暂缓（后期重做）**：`solve_cockpit_fit.py` / `solve_seat_frame.py` / `dump_cockpit_table.py` / `verify_cockpit_fit.py` 的 F40 条目已注释（`verify_cockpit_fit.py` 另有 `DEFERRED` 记录、`HEADROOM_MIN` 特例已删），默认只处理其余四车；`render_cockpit.py --car f40` 仍可出图（座舱视角参考，不依赖驾驶者解算）。

| 脚本 | 作用 | 用法 |
|---|---|---|
| `ergonomics.py` | 参考驾驶者模型（Dr_170 + 低矮车用短盔）、座舱几何类、座椅位姿求解器。**无 bpy 依赖**，可被普通脚本导入 | `import ergonomics as ERG` |
| `solve_cockpit_fit.py` | 读车辆 .blend，解算目标座椅位姿并打印 `SEAT_DY` / `SEAT_DZ`（四车；F40 暂缓） | `Blender -b --python source/vehicles/tools/solve_cockpit_fit.py` |
| `solve_seat_frame.py` | 读车辆 .blend，解算靠背高度 / 中心与头枕沿倾轴偏移（座椅框架按参考驾驶者重做；四车，F40 暂缓） | `Blender -b --python source/vehicles/tools/solve_seat_frame.py` |
| `verify_cockpit_fit.py` | 读车辆 .blend，判定肩→腕可达性、头盔净空、**靠背/头枕与肩线·头心的对齐**、大腿与膝部余量，输出 PASS / FAIL（四车；F40 在 `DEFERRED`） | `Blender -b --python source/vehicles/tools/verify_cockpit_fit.py` |
| `render_cockpit.py` | 按驾驶者眼位渲座舱视角 → `renders/05_interior_driver_view.png`；`--roof-clearance`（默认 0.065 m）把高于「车顶 − 余量」的眼位钳下来（F40 暂缓后靠它把参考眼位 z 1.084 钳到 1.052，其余四车不触发） | `Blender -b --python source/vehicles/tools/render_cockpit.py -- --car 996_turbo` |
| `dump_cockpit_table.py` | 导出驾驶位几何表（角色资产 `poses.py` 的数据源；四车，F40 暂缓） | `Blender -b --python source/vehicles/tools/dump_cockpit_table.py` |

参考驾驶者的数值定义在 `ergonomics.py` 的 `DRIVER` 字典里，是车辆侧与角色侧的**唯一事实源**：改了它，四车驾驶位验收与角色的挂点计算会同步变化（F40 暂缓）。

## 交付图工具

| 脚本 | 作用 | 用法 |
|---|---|---|
| `make_contact_sheet.py` | 把 01–04 四视图拼成 3200×1676 联系表 `renders/00_contact_sheet.jpg`（深色底 + 每格左上角标签） | `python3 source/vehicles/tools/make_contact_sheet.py`（不带参数则处理五车） |

依赖 Pillow（仅该脚本需要，车辆资产本身不依赖）。

## 约定

跨车统一规范与五车审计对照见 [`source/vehicles/README.md`](../README.md)。
