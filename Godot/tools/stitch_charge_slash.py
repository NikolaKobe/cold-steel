#!/usr/bin/env python3
"""把 bake_swordsman_charge_slash.gd --mode=row 逐朝向烘出的 8 张行图纵向拼成 swordsman-charge-slash.png。
用法：python3 tools/stitch_charge_slash.py row0.png row1.png ... row7.png out.png"""
import sys
from PIL import Image

def main() -> None:
    *rows, out = sys.argv[1:]
    if len(rows) != 8:
        raise SystemExit("需要 8 张朝向行图（k0..k7）+ 输出路径")
    imgs = [Image.open(p).convert("RGBA") for p in rows]
    w = imgs[0].width
    atlas = Image.new("RGBA", (w, sum(i.height for i in imgs)), (0, 0, 0, 0))
    y = 0
    for im in imgs:
        atlas.paste(im, (0, y))
        y += im.height
    atlas.save(out)
    print("stitched", out, atlas.size)

if __name__ == "__main__":
    main()
