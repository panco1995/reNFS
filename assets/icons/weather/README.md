# 天气图标（Meteocons）

选图页右列天气图标卡用的 5 张静态 SVG，取自 [Meteocons](https://meteocons.com)（作者 Bas Milius，MIT 许可，许可全文见同目录 `LICENSE.txt`）。

| 文件 | 天气 id | Meteocons 图标名 |
| --- | --- | --- |
| `day.svg` | `day` | `clear-day` |
| `dawn.svg` | `dawn` | `sunrise` |
| `sunset.svg` | `sunset` | `sunset` |
| `overcast.svg` | `overcast` | `overcast` |
| `night.svg` | `night` | `clear-night` |
| `night.svg`（复用） | `city_night` | `clear-night`（城市夜景档 `WEATHERS["city_night"]` 共用同一张图标） |

来源：`https://cdn.meteocons.com/3.0.0-next.10/svg-static/fill/<icon>.svg`（静态版，不含 SMIL 动画；128×128 viewBox）。
路径配在 `scripts/game/car_specs.gd` 的 `WEATHERS[<id>]["icon"]`，由 `scripts/ui/map_select.gd` 的天气图标卡加载。
