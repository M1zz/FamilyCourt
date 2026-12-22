# -*- coding: utf-8 -*-
"""앱 클립 카드 그림 1800x1200 — 앱 아이콘과 같은 웃는 의사봉 · 받침 · 반짝이. 제목 · 부제는 iOS 가 카드 아래에 그린다."""
from pathlib import Path
from PIL import Image, ImageDraw

S, W, H = 2, 1800, 1200
TOP, BOTTOM = (253, 229, 160), (245, 168, 72)
WOOD, DARK, BAND, HANDLE = (222, 142, 72), (186, 100, 42), (255, 205, 110), (176, 108, 52)
column = Image.new("RGB", (1, H * S))
for y in range(H * S):
    t = y / (H * S - 1)
    column.putpixel((0, y), tuple(round(a + (b - a) * t) for a, b in zip(TOP, BOTTOM)))
card = column.resize((W * S, H * S)).convert("RGBA")
d = ImageDraw.Draw(card)
px = lambda *v: [round(x * S) for x in v]

# 받침
d.ellipse(px(560, 930, 1120, 990), fill=(226, 150, 70, 255))
d.rounded_rectangle(px(600, 860, 1080, 960), radius=40 * S, fill=(176, 100, 44, 255))
d.rounded_rectangle(px(600, 860, 1080, 900), radius=20 * S, fill=(214, 136, 70, 255))

# 의사봉 — 가로로 그린 뒤 기울인다
g = Image.new("RGBA", (1400 * S, 1400 * S), (0, 0, 0, 0))
q = ImageDraw.Draw(g)
cx, cy = 700, 560
q.rounded_rectangle(px(cx - 40, cy, cx + 40, cy + 560), radius=40 * S, fill=HANDLE)
q.rounded_rectangle(px(cx - 330, cy - 170, cx + 330, cy + 170), radius=110 * S, fill=DARK)
q.rectangle(px(cx - 230, cy - 170, cx + 230, cy + 170), fill=WOOD)
for x in (cx - 230, cx + 230):
    q.rectangle(px(x - 14, cy - 170, x + 14, cy + 170), fill=BAND)
q.rounded_rectangle(px(cx - 200, cy - 130, cx + 120, cy - 96), radius=17 * S, fill=(240, 186, 130))
for ex in (cx - 80, cx + 80):  # 눈 · 볼
    q.ellipse(px(ex - 30, cy - 40, ex + 30, cy + 24), fill=(66, 34, 20))
    q.ellipse(px(ex - 8, cy - 30, ex + 12, cy - 10), fill=(255, 255, 255))
    q.ellipse(px(ex - 50 + (0 if ex < cx else 60), cy + 40, ex + 10 + (0 if ex < cx else 60), cy + 80), fill=(240, 140, 110))
q.arc(px(cx - 50, cy - 10, cx + 50, cy + 70), 20, 160, fill=(66, 34, 20), width=14 * S)
g = g.rotate(28, resample=Image.BICUBIC, center=(cx * S, cy * S))
card.alpha_composite(g, (round((900 - cx - 40) * S), round((470 - cy) * S)))

# 반짝이
def sparkle(x, y, r):
    pts = [(x, y - r), (x + r * .25, y - r * .25), (x + r, y), (x + r * .25, y + r * .25),
           (x, y + r), (x - r * .25, y + r * .25), (x - r, y), (x - r * .25, y - r * .25)]
    d.polygon([(round(a * S), round(b * S)) for a, b in pts], fill=(255, 247, 222, 255))
sparkle(430, 300, 70); sparkle(1390, 250, 95); sparkle(1450, 720, 45)
for x, y, r in ((560, 180, 18), (1300, 520, 22)):
    d.ellipse(px(x - r, y - r, x + r, y + r), fill=(255, 247, 222, 255))
card.convert("RGB").resize((W, H), Image.LANCZOS).save(Path(__file__).with_name("card.png"))
