#!/usr/bin/env python3
"""《霓虹街区》原创像素素材生成器（脚本绘制 PNG，无外部素材）。

规格：地块 32x32，角色帧 32x48，整数缩放使用。
调色：停电黑蓝 / 通电暖橙 + 青粉霓虹。
运行：python3 tools/generate_pixel_art.py
输出：assets/pixel/*.png 与 docs/art/animation_sheet.png
"""
import os
import random
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.join(os.path.dirname(__file__), "..")
OUT = os.path.join(ROOT, "assets", "pixel")
os.makedirs(OUT, exist_ok=True)
random.seed(20270101)

# ---------- 调色板 ----------
INK = (10, 12, 24, 255)
DARK_BLUE = (18, 24, 44, 255)
ASPHALT = (26, 30, 48, 255)
ASPHALT_WET = (20, 26, 46, 255)
SIDEWALK = (52, 58, 82, 255)
SIDEWALK_EDGE = (34, 40, 64, 255)
WALL_DARK = (30, 34, 58, 255)
WALL_LIT = (74, 62, 78, 255)
WARM = (255, 166, 66, 255)
WARM_LIGHT = (255, 214, 140, 255)
CYAN = (64, 224, 255, 255)
PINK = (255, 84, 196, 255)
RED = (255, 72, 72, 255)
SKIN = (238, 190, 150, 255)
WHITE = (240, 246, 255, 255)


def img(w, h):
    return Image.new("RGBA", (w, h), (0, 0, 0, 0))


def rect(d, x, y, w, h, c):
    d.rectangle([x, y, x + w - 1, y + h - 1], fill=c)


def speckle(d, w, h, colors, n, y0=0):
    for _ in range(n):
        x, y = random.randrange(w), y0 + random.randrange(h - y0)
        d.point((x, y), fill=random.choice(colors))


# ---------- 地块图集 32x32 ----------
def tile_asphalt(wet=False):
    im = img(32, 32); d = ImageDraw.Draw(im)
    rect(d, 0, 0, 32, 32, ASPHALT_WET if wet else ASPHALT)
    speckle(d, 32, 32, [(36, 42, 66, 255), (16, 20, 38, 255)], 60)
    if wet:
        for _ in range(5):
            x, y = random.randrange(24), random.randrange(28)
            rect(d, x, y, random.randrange(4, 9), 1, (70, 110, 160, 160))
    return im


def tile_sidewalk():
    im = img(32, 32); d = ImageDraw.Draw(im)
    rect(d, 0, 0, 32, 32, SIDEWALK)
    rect(d, 0, 0, 32, 2, (70, 78, 106, 255))
    rect(d, 0, 30, 32, 2, SIDEWALK_EDGE)
    rect(d, 15, 0, 2, 32, SIDEWALK_EDGE)
    speckle(d, 32, 32, [(62, 70, 96, 255), (42, 48, 72, 255)], 36)
    return im


def tile_crosswalk():
    im = tile_asphalt(True); d = ImageDraw.Draw(im)
    rect(d, 3, 2, 10, 28, (150, 162, 190, 170))
    rect(d, 19, 2, 10, 28, (150, 162, 190, 170))
    speckle(d, 32, 32, [ASPHALT], 26)
    return im


def tile_wall(lit=False):
    im = img(32, 32); d = ImageDraw.Draw(im)
    rect(d, 0, 0, 32, 32, WALL_LIT if lit else WALL_DARK)
    for y in range(0, 32, 8):
        rect(d, 0, y, 32, 1, (0, 0, 0, 70))
    rect(d, 0, 31, 32, 1, (0, 0, 0, 80))
    speckle(d, 32, 32, [(255, 255, 255, 26), (0, 0, 0, 60)], 22)
    return im


def tile_window(lit=False):
    im = tile_wall(lit); d = ImageDraw.Draw(im)
    rect(d, 6, 5, 20, 22, (14, 18, 34, 255))
    if lit:
        rect(d, 8, 7, 16, 18, WARM_LIGHT)
        rect(d, 8, 7, 16, 5, (255, 236, 190, 255))
        rect(d, 15, 7, 2, 18, (120, 80, 50, 255))
        # 窗内人影
        rect(d, 11, 15, 5, 10, (90, 58, 44, 255))
        rect(d, 12, 12, 3, 3, (90, 58, 44, 255))
    else:
        rect(d, 8, 7, 7, 8, (40, 56, 92, 255))
        rect(d, 15, 7, 2, 18, (24, 30, 52, 255))
    rect(d, 6, 5, 20, 2, (90, 96, 124, 255))
    return im


def tile_roof():
    im = img(32, 32); d = ImageDraw.Draw(im)
    rect(d, 0, 0, 32, 32, (24, 28, 48, 255))
    rect(d, 2, 2, 28, 28, (30, 36, 60, 255))
    speckle(d, 32, 32, [(44, 52, 82, 255)], 30)
    return im


def tile_puddle():
    im = img(32, 32); d = ImageDraw.Draw(im)
    d.ellipse([1, 8, 31, 25], fill=(36, 64, 110, 210))
    d.ellipse([5, 11, 27, 22], fill=(56, 96, 150, 190))
    rect(d, 8, 14, 9, 1, (150, 210, 255, 200))
    rect(d, 18, 18, 7, 1, (255, 170, 220, 170))
    return im


def tile_manhole():
    im = tile_asphalt(True); d = ImageDraw.Draw(im)
    d.ellipse([6, 6, 26, 26], fill=(38, 44, 68, 255), outline=(70, 80, 110, 255))
    d.ellipse([11, 11, 21, 21], outline=(70, 80, 110, 255))
    return im


TILES = [
    ("asphalt", tile_asphalt()), ("asphalt_wet", tile_asphalt(True)),
    ("sidewalk", tile_sidewalk()), ("crosswalk", tile_crosswalk()),
    ("wall_dark", tile_wall(False)), ("wall_lit", tile_wall(True)),
    ("window_dark", tile_window(False)), ("window_lit", tile_window(True)),
    ("roof", tile_roof()), ("puddle", tile_puddle()),
    ("manhole", tile_manhole()),
]


def save_tiles():
    atlas = img(32 * len(TILES), 32)
    for i, (_, t) in enumerate(TILES):
        atlas.paste(t, (i * 32, 0))
    atlas.save(os.path.join(OUT, "tiles.png"))
    with open(os.path.join(OUT, "tiles_index.txt"), "w") as f:
        for i, (name, _) in enumerate(TILES):
            f.write(f"{i} {name}\n")


# ---------- 道具：路灯 / 招牌 / 店面 / 变电箱 / 电芯 ----------
def lamp(on):
    im = img(32, 96); d = ImageDraw.Draw(im)
    rect(d, 14, 22, 4, 74, (44, 50, 76, 255))
    rect(d, 14, 22, 4, 74, (0, 0, 0, 0))
    rect(d, 15, 22, 1, 74, (96, 108, 148, 255))
    rect(d, 8, 90, 16, 6, (30, 36, 60, 255))
    rect(d, 4, 10, 24, 14, (24, 30, 52, 255))
    if on:
        rect(d, 7, 12, 18, 10, WARM_LIGHT)
        rect(d, 10, 13, 12, 8, (255, 244, 210, 255))
        for r, a in ((15, 60), (11, 90)):
            d.ellipse([16 - r, 18 - r, 16 + r, 18 + r], fill=(255, 180, 80, a))
    else:
        rect(d, 7, 12, 18, 10, (52, 66, 100, 255))
        rect(d, 10, 15, 5, 3, (90, 116, 160, 255))
    return im


def sign(on, color):
    im = img(32, 96); d = ImageDraw.Draw(im)
    rect(d, 4, 4, 24, 88, (16, 20, 40, 255))
    border = color if on else (54, 64, 96, 255)
    d.rectangle([4, 4, 27, 91], outline=border, width=2)
    # 原创字形块（抽象笔画，不临摹任何现有招牌）
    glyphs = [[(10, 14, 12, 3), (15, 11, 3, 14), (10, 30, 12, 3)],
              [(10, 44, 3, 16), (19, 44, 3, 16), (10, 51, 12, 3)],
              [(15, 68, 3, 16), (9, 74, 14, 3), (11, 84, 10, 3)]]
    gc = color if on else (70, 84, 120, 255)
    for g in glyphs:
        for x, y, w, h in g:
            rect(d, x, y, w, h, gc)
    if on:
        glow = img(32, 96); gd = ImageDraw.Draw(glow)
        gd.rectangle([1, 1, 30, 94], outline=(color[0], color[1], color[2], 70), width=3)
        im = Image.alpha_composite(glow, im)
    return im


def shopfront(open_):
    im = img(128, 96); d = ImageDraw.Draw(im)
    rect(d, 0, 0, 128, 96, WALL_LIT if open_ else WALL_DARK)
    for y in range(0, 96, 8):
        rect(d, 0, y, 128, 1, (0, 0, 0, 60))
    # 雨棚
    awn = (196, 84, 96, 255) if open_ else (70, 54, 72, 255)
    for i in range(8):
        rect(d, i * 16, 26, 16, 10, awn if i % 2 == 0 else (240, 226, 210, 255) if open_ else (88, 76, 92, 255))
    rect(d, 0, 36, 128, 3, (0, 0, 0, 90))
    if open_:
        rect(d, 10, 42, 72, 50, (255, 214, 150, 255))
        rect(d, 10, 42, 72, 10, (255, 238, 196, 255))
        # 货架与店员剪影
        for x in (16, 34, 52):
            rect(d, x, 58, 14, 30, (150, 96, 60, 255))
            for yy in (62, 72, 82):
                rect(d, x + 2, yy, 10, 4, random.choice([CYAN, PINK, WARM, (120, 230, 160, 255)]))
        rect(d, 88, 42, 30, 50, (120, 76, 52, 255))
        rect(d, 92, 46, 22, 30, (255, 226, 176, 255))
        rect(d, 99, 56, 8, 20, (96, 62, 48, 255))
        rect(d, 100, 51, 6, 6, SKIN)
    else:
        # 卷帘门
        rect(d, 10, 42, 108, 50, (58, 66, 92, 255))
        for y in range(44, 92, 5):
            rect(d, 10, y, 108, 2, (36, 42, 66, 255))
            rect(d, 10, y + 2, 108, 1, (96, 108, 148, 255))
        rect(d, 56, 78, 16, 5, (24, 30, 52, 255))
        # 停电告示
        rect(d, 92, 50, 22, 28, (206, 210, 220, 255))
        for i, w in enumerate((16, 12, 16, 8)):
            rect(d, 95, 55 + i * 6, w, 2, (70, 76, 96, 255))
    return im


def transformer(on):
    im = img(64, 80); d = ImageDraw.Draw(im)
    rect(d, 6, 10, 52, 66, (36, 58, 72, 255))
    rect(d, 6, 10, 52, 8, (58, 92, 110, 255))
    d.rectangle([6, 10, 57, 75], outline=(110, 170, 190, 255), width=2)
    for x in (14, 26, 38):
        rect(d, x, 24, 6, 34, (24, 40, 52, 255))
        rect(d, x + 1, 25, 2, 32, CYAN if on else (52, 78, 96, 255))
    rect(d, 24, 62, 16, 8, WARM if on else (80, 74, 60, 255))
    if on:
        glow = img(64, 80); gd = ImageDraw.Draw(glow)
        gd.ellipse([2, 6, 62, 78], fill=(64, 224, 255, 46))
        im = Image.alpha_composite(glow, im)
    return im


def power_cell():
    im = img(32, 32); d = ImageDraw.Draw(im)
    rect(d, 11, 6, 10, 20, (20, 34, 52, 255))
    d.rectangle([11, 6, 20, 25], outline=CYAN, width=2)
    rect(d, 13, 10, 6, 12, CYAN)
    rect(d, 14, 11, 2, 10, WHITE)
    rect(d, 13, 3, 6, 3, (150, 170, 200, 255))
    glow = img(32, 32); gd = ImageDraw.Draw(glow)
    gd.ellipse([4, 2, 28, 30], fill=(64, 224, 255, 60))
    return Image.alpha_composite(glow, im)


# ---------- 角色 32x48：待机/行走/攻击/受击 x 4 帧 ----------
def _hero_frame(anim, f):
    im = img(32, 48); d = ImageDraw.Draw(im)
    bob = [0, -1, 0, -1][f] if anim in ("idle", "walk") else 0
    lean = 2 if anim == "hurt" else 0
    leg = [0, 3, 0, -3][f] if anim == "walk" else 0
    # 腿与靴
    rect(d, 11 + leg, 34 + bob, 5, 10, (34, 40, 66, 255))
    rect(d, 17 - leg, 34 + bob, 5, 10, (26, 32, 56, 255))
    rect(d, 10 + leg, 43 + bob, 7, 4, (16, 18, 34, 255))
    rect(d, 16 - leg, 43 + bob, 7, 4, (16, 18, 34, 255))
    # 背包电芯（发光）
    rect(d, 21 + lean, 16 + bob, 7, 14, (24, 44, 64, 255))
    rect(d, 23 + lean, 19 + bob, 3, 8, CYAN)
    # 躯干：连帽夹克
    rect(d, 9 + lean, 15 + bob, 14, 20, (28, 92, 110, 255))
    rect(d, 9 + lean, 15 + bob, 14, 4, (36, 124, 146, 255))
    rect(d, 14 + lean, 19 + bob, 3, 16, CYAN)
    rect(d, 9 + lean, 31 + bob, 14, 4, (18, 60, 78, 255))
    # 手臂
    if anim == "attack":
        ext = [2, 8, 12, 6][f]
        rect(d, 22 + lean, 18 + bob, 4 + ext, 5, (28, 92, 110, 255))
        rect(d, 26 + ext, 18 + bob, 4, 5, SKIN)
        # 电弧
        for i in range(3):
            rect(d, 28 + ext + i * 2, 14 + bob + i * 4, 2, 2, CYAN)
        rect(d, 5 + lean, 18 + bob, 5, 12, (22, 74, 92, 255))
    else:
        swing = [0, 2, 0, -2][f] if anim == "walk" else 0
        rect(d, 4 + lean, 17 + bob + swing, 5, 13, (22, 74, 92, 255))
        rect(d, 23 + lean, 17 + bob - swing, 5, 13, (22, 74, 92, 255))
        rect(d, 4 + lean, 29 + bob + swing, 5, 4, SKIN)
        rect(d, 23 + lean, 29 + bob - swing, 5, 4, SKIN)
    # 头与兜帽
    rect(d, 9 + lean, 3 + bob, 14, 13, (20, 66, 86, 255))
    rect(d, 11 + lean, 6 + bob, 10, 9, SKIN)
    rect(d, 11 + lean, 6 + bob, 10, 3, (30, 26, 44, 255))
    rect(d, 13 + lean, 10 + bob, 2, 2, INK)
    rect(d, 18 + lean, 10 + bob, 2, 2, INK)
    if anim == "hurt":
        rect(d, 12 + lean, 13 + bob, 8, 2, RED)
    return im


def _guard_frame(anim, f):
    im = img(32, 48); d = ImageDraw.Draw(im)
    bob = [0, -1, 0, -1][f] if anim in ("idle", "walk") else 0
    lean = -2 if anim == "hurt" else 0
    leg = [0, 3, 0, -3][f] if anim == "walk" else 0
    rect(d, 10 + leg, 34 + bob, 6, 10, (52, 48, 62, 255))
    rect(d, 17 - leg, 34 + bob, 6, 10, (42, 38, 54, 255))
    rect(d, 9 + leg, 43 + bob, 8, 4, (20, 18, 28, 255))
    rect(d, 16 - leg, 43 + bob, 8, 4, (20, 18, 28, 255))
    # 重甲躯干
    rect(d, 7 + lean, 14 + bob, 18, 21, (96, 88, 104, 255))
    rect(d, 7 + lean, 14 + bob, 18, 5, (128, 118, 138, 255))
    rect(d, 12 + lean, 21 + bob, 8, 8, (60, 54, 72, 255))
    rect(d, 14 + lean, 23 + bob, 4, 4, WARM)
    rect(d, 7 + lean, 31 + bob, 18, 4, (54, 48, 64, 255))
    if anim == "attack":
        ext = [2, 7, 11, 5][f]
        rect(d, 24 + lean, 17 + bob, 4 + ext, 6, (96, 88, 104, 255))
        rect(d, 27 + ext, 14 + bob, 3, 12, (170, 180, 200, 255))  # 电棍
        rect(d, 27 + ext, 14 + bob, 3, 3, WARM)
        rect(d, 2 + lean, 17 + bob, 6, 13, (80, 72, 90, 255))
    else:
        swing = [0, 2, 0, -2][f] if anim == "walk" else 0
        rect(d, 2 + lean, 16 + bob + swing, 6, 14, (80, 72, 90, 255))
        rect(d, 24 + lean, 16 + bob - swing, 6, 14, (80, 72, 90, 255))
        rect(d, 25 + lean, 28 + bob - swing, 3, 9, (170, 180, 200, 255))
    # 头盔与橙色面罩
    rect(d, 9 + lean, 2 + bob, 14, 13, (70, 64, 84, 255))
    rect(d, 9 + lean, 2 + bob, 14, 3, (128, 118, 138, 255))
    rect(d, 11 + lean, 8 + bob, 10, 4, WARM)
    rect(d, 11 + lean, 8 + bob, 10, 1, WARM_LIGHT)
    if anim == "hurt":
        rect(d, 10 + lean, 12 + bob, 12, 2, RED)
    return im


def _drone_frame(anim, f):
    im = img(32, 48); d = ImageDraw.Draw(im)
    hover = [0, -2, -3, -1][f]
    tilt = [0, 1, 0, -1][f] if anim == "walk" else (2 if anim == "hurt" else 0)
    cy = 20 + hover
    # 旋翼
    for cx in (6, 26):
        rect(d, cx - 5, cy - 10, 11, 2, (150, 170, 200, 200))
        rect(d, cx - 1, cy - 8, 3, 5, (70, 80, 110, 255))
    # 机身
    rect(d, 8 + tilt, cy - 5, 16, 12, (58, 64, 92, 255))
    rect(d, 8 + tilt, cy - 5, 16, 4, (92, 102, 138, 255))
    rect(d, 12 + tilt, cy + 7, 8, 5, (40, 46, 72, 255))
    # 红眼
    eye = RED if anim != "hurt" else WHITE
    d.ellipse([13 + tilt, cy - 2, 19 + tilt, cy + 4], fill=eye)
    rect(d, 15 + tilt, cy, 2, 2, WHITE)
    if anim == "attack":
        for i in range(3):
            rect(d, 15 + tilt, cy + 13 + i * 5, 2, 4, RED)
        d.ellipse([10 + tilt, cy + 26, 22 + tilt, cy + 32], fill=(255, 72, 72, 110))
    # 探照灯锥
    cone = img(32, 48); cd = ImageDraw.Draw(cone)
    cd.polygon([(14 + tilt, cy + 12), (18 + tilt, cy + 12), (27, 47), (5, 47)],
               fill=(255, 220, 150, 44))
    return Image.alpha_composite(cone, im)


def _pedestrian_frame(color, f):
    im = img(32, 48); d = ImageDraw.Draw(im)
    bob = [0, -1, 0, -1][f]
    leg = [0, 3, 0, -3][f]
    rect(d, 11 + leg, 34 + bob, 5, 10, (44, 44, 62, 255))
    rect(d, 17 - leg, 34 + bob, 5, 10, (36, 36, 54, 255))
    rect(d, 9, 15 + bob, 14, 20, color)
    rect(d, 4, 17 + bob, 5, 12, color)
    rect(d, 23, 17 + bob, 5, 12, color)
    rect(d, 11, 5 + bob, 10, 10, SKIN)
    rect(d, 11, 5 + bob, 10, 4, (40, 34, 52, 255))
    # 购物袋
    rect(d, 24, 29 + bob, 7, 9, (240, 226, 210, 255))
    return im


ANIMS = ["idle", "walk", "attack", "hurt"]
BUILDERS = {"hero": _hero_frame, "guard": _guard_frame, "drone": _drone_frame}


def save_characters():
    sheets = {}
    for name, builder in BUILDERS.items():
        sheet = img(32 * 4, 48 * 4)
        for row, anim in enumerate(ANIMS):
            for f in range(4):
                sheet.paste(builder(anim, f), (f * 32, row * 48))
        sheet.save(os.path.join(OUT, f"{name}.png"))
        sheets[name] = sheet
    ped = img(32 * 4, 48)
    for f in range(4):
        ped.paste(_pedestrian_frame((196, 120, 140, 255), f), (f * 32, 0))
    ped.save(os.path.join(OUT, "pedestrian.png"))
    return sheets


def save_portrait_and_icons():
    im = img(64, 64); d = ImageDraw.Draw(im)
    rect(d, 0, 0, 64, 64, (16, 28, 48, 255))
    d.rectangle([0, 0, 63, 63], outline=CYAN, width=3)
    rect(d, 14, 6, 36, 40, (20, 66, 86, 255))       # 兜帽
    rect(d, 20, 14, 24, 26, SKIN)
    rect(d, 20, 14, 24, 8, (30, 26, 44, 255))
    rect(d, 25, 27, 4, 4, INK)
    rect(d, 36, 27, 4, 4, INK)
    rect(d, 28, 36, 9, 2, (170, 110, 90, 255))
    rect(d, 12, 46, 40, 18, (28, 92, 110, 255))
    rect(d, 29, 46, 6, 18, CYAN)
    im.save(os.path.join(OUT, "portrait_hero.png"))
    power_cell().save(os.path.join(OUT, "icon_cell.png"))
    heart = img(32, 32); hd = ImageDraw.Draw(heart)
    hd.polygon([(16, 27), (4, 14), (7, 6), (13, 6), (16, 10), (19, 6), (25, 6), (28, 14)],
               fill=(255, 84, 120, 255))
    rect(hd, 9, 9, 5, 4, (255, 190, 205, 255))
    heart.save(os.path.join(OUT, "icon_heart.png"))


def save_animation_sheet(sheets):
    scale = 3
    label_w, row_h = 150, 48 * scale + 34
    W = label_w + 16 * (32 * scale // 2 + 4) + 4 * 14 + 20
    H = 60 + row_h * 3
    sheet = Image.new("RGBA", (W, H), (14, 18, 36, 255))
    d = ImageDraw.Draw(sheet)
    try:
        font = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 26)
        small = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", 19)
    except OSError:
        font = small = ImageFont.load_default()
    d.text((20, 14), "Neon District - Animation Sheet (32x48)",
           fill=WHITE, font=font)
    names = {"hero": "HERO", "guard": "GUARD", "drone": "DRONE"}
    for i, (name, sh) in enumerate(sheets.items()):
        y = 60 + i * row_h
        d.text((20, y + 60), names[name], fill=CYAN, font=font)
        for row, anim in enumerate(ANIMS):
            for f in range(4):
                frame = sh.crop((f * 32, row * 48, f * 32 + 32, row * 48 + 48))
                # 每行动画横排：4 个动画各取该帧并排展示更直观 -> 改为按动画分组
                pass
        # 按动画分组横排：idle x4 | walk x4 | attack x4 | hurt x4 分两行太宽，
        # 这里展示每种动画的 4 帧纵向压缩为一行四组（取每组全部帧缩小）
        x = label_w
        for row, anim in enumerate(ANIMS):
            for f in range(4):
                frame = sh.crop((f * 32, row * 48, f * 32 + 32, row * 48 + 48))
                frame = frame.resize((32 * scale // 2, 48 * scale // 2), Image.NEAREST)
                sheet.paste(frame, (x, y + 26), frame)
                x += 32 * scale // 2 + 4
            d.text((x - 4 * (32 * scale // 2 + 4), y), anim, fill=WARM_LIGHT, font=small)
            x += 14
    os.makedirs(os.path.join(ROOT, "docs", "art"), exist_ok=True)
    sheet.save(os.path.join(ROOT, "docs", "art", "animation_sheet.png"))


def main():
    save_tiles()
    lamp(False).save(os.path.join(OUT, "lamp_off.png"))
    lamp(True).save(os.path.join(OUT, "lamp_on.png"))
    sign(False, PINK).save(os.path.join(OUT, "sign_pink_off.png"))
    sign(True, PINK).save(os.path.join(OUT, "sign_pink_on.png"))
    sign(False, CYAN).save(os.path.join(OUT, "sign_cyan_off.png"))
    sign(True, CYAN).save(os.path.join(OUT, "sign_cyan_on.png"))
    shopfront(False).save(os.path.join(OUT, "shop_closed.png"))
    shopfront(True).save(os.path.join(OUT, "shop_open.png"))
    transformer(False).save(os.path.join(OUT, "transformer_off.png"))
    transformer(True).save(os.path.join(OUT, "transformer_on.png"))
    rain = img(4, 16); rd = ImageDraw.Draw(rain)
    rect(rd, 1, 0, 2, 16, (170, 210, 255, 220))
    rain.save(os.path.join(OUT, "rain_drop.png"))
    sheets = save_characters()
    save_portrait_and_icons()
    save_animation_sheet(sheets)
    print("pixel art generated:", sorted(os.listdir(OUT)))


if __name__ == "__main__":
    main()
