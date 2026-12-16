"""Draws the Expressive Lyric Studio logo (rounded blue square, beamed notes, two lyric lines, a pen)."""
import math
from PIL import Image, ImageDraw, ImageFilter

S = 2048          # supersampled canvas
U = S / 1024      # design units are 1024 based


def u(v):
    return v * U


def rr(d, box, r, fill):
    d.rounded_rectangle([u(box[0]), u(box[1]), u(box[2]), u(box[3])], radius=u(r), fill=fill)


def line(d, a, b, w, fill):
    d.line([u(a[0]), u(a[1]), u(b[0]), u(b[1])], fill=fill, width=int(u(w)))
    for p in (a, b):
        d.ellipse([u(p[0] - w / 2), u(p[1] - w / 2), u(p[0] + w / 2), u(p[1] + w / 2)], fill=fill)


def ellipse_rot(layer_size, cx, cy, rx, ry, angle, fill):
    im = Image.new("RGBA", layer_size, (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.ellipse([u(cx - rx), u(cy - ry), u(cx + rx), u(cy + ry)], fill=fill)
    return im.rotate(angle, center=(u(cx), u(cy)), resample=Image.BICUBIC)


BLUE_TOP, BLUE_BOT = (84, 145, 255), (36, 96, 232)
LIGHT = (234, 240, 255, 255)
SOFT = (198, 214, 255, 255)
AMBER = (255, 205, 112, 255)
AMBER_D = (240, 170, 60, 255)

# --- background: rounded square with a soft vertical gradient
bg = Image.new("RGBA", (S, S), (0, 0, 0, 0))
grad = Image.new("RGBA", (S, S))
gd = ImageDraw.Draw(grad)
for y in range(S):
    t = y / (S - 1)
    gd.line([(0, y), (S, y)], fill=tuple(int(BLUE_TOP[i] + (BLUE_BOT[i] - BLUE_TOP[i]) * t) for i in range(3)) + (255,))
mask = Image.new("L", (S, S), 0)
ImageDraw.Draw(mask).rounded_rectangle([0, 0, S - 1, S - 1], radius=int(u(236)), fill=255)
bg.paste(grad, (0, 0), mask)
img = bg.copy()

# --- two lyric lines (the second one shorter)
d = ImageDraw.Draw(img)
rr(d, (172, 668, 584, 740), 36, LIGHT)
rr(d, (172, 780, 446, 852), 36, SOFT)

# --- beamed eighth notes (everything rounded)
note = Image.new("RGBA", (S, S), (0, 0, 0, 0))
nd = ImageDraw.Draw(note)
head1, head2 = (268, 560), (470, 504)
stem1x, stem2x = head1[0] + 52, head2[0] + 52
line(nd, (stem1x, head1[1] - 10), (stem1x, 268), 46, LIGHT)
line(nd, (stem2x, head2[1] - 10), (stem2x, 212), 46, LIGHT)
line(nd, (stem1x, 262), (stem2x, 206), 80, LIGHT)  # beam with round ends
img.alpha_composite(note)
for hx, hy in (head1, head2):
    img.alpha_composite(ellipse_rot((S, S), hx, hy, 78, 58, 24, LIGHT))

# --- pen (right side), very rounded
pen = Image.new("RGBA", (S, S), (0, 0, 0, 0))
pd = ImageDraw.Draw(pen)
px, pw = 60, 120
cx = px + pw / 2
rr(pd, (px, 150, px + pw, 560), 46, LIGHT)             # body
rr(pd, (px, 70, px + pw, 220), 46, AMBER)              # cap
rr(pd, (px + 18, 244, px + pw - 18, 274), 15, SOFT)    # grip line
pd.polygon([(u(px + 8), u(540)), (u(px + pw - 8), u(540)), (u(cx), u(730))], fill=SOFT)
pd.polygon([(u(cx - 27), u(668)), (u(cx + 27), u(668)), (u(cx), u(734))], fill=AMBER_D)
pd.ellipse([u(cx - 14), u(720 - 14), u(cx + 14), u(720 + 14)], fill=AMBER_D)
pen = pen.crop(pen.getbbox())
pen = pen.rotate(-36, expand=True, resample=Image.BICUBIC)
img.alpha_composite(pen, (int(u(948)) - pen.width, int(u(935)) - pen.height))

img = img.resize((1024, 1024), Image.LANCZOS)
img.save("logo.png")
sizes = [16, 24, 32, 48, 64, 128, 256]
img.save("app_icon.ico", sizes=[(s, s) for s in sizes])
img.resize((512, 512), Image.LANCZOS).save("logo_512.png")
print("ok")
