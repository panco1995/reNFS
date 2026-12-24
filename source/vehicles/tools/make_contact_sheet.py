"""Build the four-view contact sheet of a vehicle asset.

The delivery renders (01..04) are tiled into a single 3200x1676 contact sheet
(`renders/00_contact_sheet.jpg`) with a dark background and a label in the
top-left of every cell.

Run:
  python3 source/vehicles/tools/make_contact_sheet.py 911_gt1
  python3 source/vehicles/tools/make_contact_sheet.py            # all five cars

Needs Pillow (the vehicle assets themselves do not depend on it).
"""
import os
import sys

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)  # source/vehicles
VEHICLES = ROOT

CARS = {
    "911_gt1": "Porsche_911_GT1",
    "996_turbo": "Porsche_996_Turbo",
    "f40": "Ferrari_F40",
    "tesla_model_y": "Tesla_Model_Y",
    "santana_2003": "Volkswagen_Santana_2003",
}

VIEWS = [
    ("01_front_three_quarter.png", "01 Front 3/4"),
    ("02_rear_three_quarter.png", "02 Rear 3/4"),
    ("03_side_profile.png", "03 Side profile"),
    ("04_top_plan.png", "04 Top plan"),
]

CELL_W, CELL_H = 1600, 838
SHEET = (CELL_W * 2, CELL_H * 2)
BG = (26, 29, 33)
LABEL = (232, 234, 238)
MARGIN = 36
LABEL_TOP = 18
FONT_PATH = "/System/Library/Fonts/Avenir Next Condensed.ttc"


def load_font(size):
    try:
        return ImageFont.truetype(FONT_PATH, size)
    except OSError:
        return ImageFont.load_default()


def build(key):
    rdir = os.path.join(VEHICLES, key, "renders")
    sheet = Image.new("RGB", SHEET, BG)
    draw = ImageDraw.Draw(sheet)
    font = load_font(30)
    for i, (fn, label) in enumerate(VIEWS):
        path = os.path.join(rdir, fn)
        if not os.path.exists(path):
            raise SystemExit(f"missing render: {path}")
        img = Image.open(path).convert("RGB")
        cw = CELL_W - 2 * MARGIN
        ch = CELL_H - 2 * MARGIN - 46
        scale = min(cw / img.width, ch / img.height)
        img = img.resize((max(1, int(img.width * scale)), max(1, int(img.height * scale))),
                         Image.LANCZOS)
        cx = (i % 2) * CELL_W
        cy = (i // 2) * CELL_H
        x = cx + (CELL_W - img.width) // 2
        y = cy + MARGIN + 46 + (ch - img.height) // 2
        sheet.paste(img, (x, y))
        draw.text((cx + MARGIN + 6, cy + LABEL_TOP), label, font=font, fill=LABEL)
    out = os.path.join(rdir, "00_contact_sheet.jpg")
    sheet.save(out, quality=92)
    print(f"{key}: {out}  {sheet.size[0]}x{sheet.size[1]}")


if __name__ == "__main__":
    keys = sys.argv[1:] or list(CARS)
    for k in keys:
        if k not in CARS:
            raise SystemExit(f"unknown car key: {k}")
        build(k)
