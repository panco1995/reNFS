"""Dump an object inventory of the delivered map .blend as objects.json.

    blender -b source/maps/alpine/alpine.blend --python source/maps/alpine/scripts/inventory.py

Read-only on the .blend.  Families are grouped by object-name prefix (trailing numbers
stripped, with a few explicit rules for the gantry / distance-board families).
The body lives in source/maps/lib/inventory_kit.py (shared by all maps).
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
REPO = os.path.abspath(os.path.join(ROOT, "..", "..", ".."))
sys.path.insert(0, os.path.join(REPO, "source", "maps", "lib"))

import inventory_kit  # noqa: E402

if __name__ == "__main__":
    inventory_kit.main(ROOT, "source/maps/alpine/scripts/inventory.py")
