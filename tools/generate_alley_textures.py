#!/usr/bin/env python3
"""原创程序化贴图：霓虹灯箱文字、蒸汽柔边噪声、积水不规则遮罩。"""
import math
import os
import random

from PIL import Image, ImageDraw, ImageFilter, ImageFont

OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "alley")
FONT = "/usr/share/fonts/opentype/noto/NotoSerifCJK-Bold.ttc"
random.seed(20270101)


def sign(filename, text, color, symbol):
    img = Image.new("RGB", (256, 1024), (8, 10, 18))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([10, 10, 246, 1014], 26, outline=color, width=7)
    font = ImageFont.truetype(FONT, 148)
    y = 70
    for ch in text:
        bbox = d.textbbox((0, 0), ch, font=font)
        d.text(((256 - bbox[2]) / 2, y), ch, font=font, fill=color)
        y += 205
    # 原创图形符号：圆环 + 闪电/波浪
    cx, cy = 128, 880
    d.ellipse([cx - 62, cy - 62, cx + 62, cy + 62], outline=color, width=8)
    if symbol == "bolt":
        d.polygon([(cx + 12, cy - 46), (cx - 26, cy + 8), (cx + 2, cy + 8),
                   (cx - 12, cy + 46), (cx + 28, cy - 10), (cx - 2, cy - 10)], fill=color)
    elif symbol == "wave":
        pts = [(cx - 44 + i * 4, cy + int(20 * math.sin(i / 4.5))) for i in range(23)]
        d.line(pts, fill=color, width=9)
    else:
        d.ellipse([cx - 26, cy - 26, cx + 26, cy + 26], fill=color)
    img.filter(ImageFilter.GaussianBlur(1.2)).save(os.path.join(OUT, filename))


def steam():
    size = 256
    img = Image.new("L", (size, size), 0)
    px = img.load()
    blobs = [(random.uniform(60, 196), random.uniform(60, 196),
              random.uniform(28, 74), random.uniform(0.35, 1.0)) for _ in range(46)]
    for y in range(size):
        for x in range(size):
            v = 0.0
            for bx, by, r, a in blobs:
                dist2 = ((x - bx) ** 2 + (y - by) ** 2) / (r * r)
                v += a * math.exp(-dist2 * 2.4)
            edge = max(0.0, 1.0 - math.hypot(x - 128, y - 128) / 126.0)
            px[x, y] = int(min(1.0, v) * edge ** 1.6 * 255)
    mask = img.filter(ImageFilter.GaussianBlur(6))
    rgba = Image.new("RGBA", (size, size), (255, 255, 255, 0))
    rgba.putalpha(mask)
    rgba.save(os.path.join(OUT, "steam_soft.png"))


def puddle():
    size = 512
    img = Image.new("L", (size, size), 0)
    d = ImageDraw.Draw(img)
    pts = []
    for i in range(72):
        ang = i / 72 * math.tau
        r = 185 + 52 * math.sin(ang * 3 + 1.2) + 34 * math.sin(ang * 7) \
            + random.uniform(-16, 16)
        pts.append((256 + r * math.cos(ang), 256 + r * 0.72 * math.sin(ang)))
    d.polygon(pts, fill=255)
    mask = img.filter(ImageFilter.GaussianBlur(13))
    rgba = Image.new("RGBA", (size, size), (255, 255, 255, 0))
    rgba.putalpha(mask)
    rgba.save(os.path.join(OUT, "puddle_mask.png"))


def main():
    os.makedirs(OUT, exist_ok=True)
    sign("sign_noodle.png", "栖光面馆", (255, 64, 170), "wave")
    sign("sign_repair.png", "阿铆修理", (40, 220, 255), "bolt")
    sign("sign_power.png", "夜电小卖", (255, 150, 40), "bolt")
    sign("sign_bar.png", "沉市酒馆", (120, 255, 150), "dot")
    steam()
    puddle()
    print("alley textures done")


if __name__ == "__main__":
    main()
