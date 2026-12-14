"""웹 아이콘(홈 화면 바로가기에 쓰이는 그림)을 만든다.

흑칠 바탕에 금빛 윤도 테두리, 가운데에 氣. 글꼴은 Noto Serif KR (OFL).

쓰는 법 (app 폴더에서):
  python tool/make_web_icons.py <NotoSerifKR[wght].ttf>
필요: pip install fonttools pillow
"""
import io
import math
import os
import sys

from fontTools.ttLib import TTFont
from fontTools.varLib import instancer
from PIL import Image, ImageDraw, ImageFilter, ImageFont

APP = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LACQUER = (15, 10, 11)
GOLD = (210, 174, 109)
GOLD_SOFT = (132, 108, 68)
GLOW = (92, 66, 22)
GLYPH_COLOR = (243, 229, 196)
GLYPH = "\u6c23"  # 氣


def static_font(source):
    font = instancer.instantiateVariableFont(TTFont(source), {"wght": 700})
    buf = io.BytesIO()
    font.save(buf)
    return buf.getvalue()


def draw(size, content, font_bytes, ticks=True):
    """content: 그림이 차지하는 비율. 마스크형은 가운데 80% 안에 들어가게 줄인다."""
    s = size * 4  # 크게 그려서 줄인다
    c = s / 2
    img = Image.new("RGB", (s, s), LACQUER)
    # 가운데의 은은한 금빛
    glow = Image.new("L", (s, s), 0)
    r = s * content * 0.30
    ImageDraw.Draw(glow).ellipse([c - r, c - r, c + r, c + r], fill=170)
    glow = glow.filter(ImageFilter.GaussianBlur(s * content * 0.10))
    img.paste(Image.new("RGB", (s, s), GLOW), mask=glow)

    d = ImageDraw.Draw(img)
    outer = s * content * 0.455
    inner = s * content * 0.385
    w = max(3, round(s * content * 0.011))

    def ring(radius, color, width):
        d.ellipse([c - radius, c - radius, c + radius, c + radius],
                  outline=color, width=width)

    ring(outer, GOLD, w)
    if ticks:
        ring(inner, GOLD_SOFT, max(2, w // 2))
        for i in range(24):  # 24방위 눈금
            a = math.radians(i * 15)
            r1 = outer if i % 2 == 0 else inner + (outer - inner) * 0.5
            d.line([c + inner * math.sin(a), c - inner * math.cos(a),
                    c + r1 * math.sin(a), c - r1 * math.cos(a)],
                   fill=GOLD if i % 6 == 0 else GOLD_SOFT, width=max(2, w // 2))
    font = ImageFont.truetype(io.BytesIO(font_bytes),
                              round(s * content * (0.50 if ticks else 0.60)))
    box = d.textbbox((0, 0), GLYPH, font=font)
    d.text((c - (box[0] + box[2]) / 2, c - (box[1] + box[3]) / 2), GLYPH,
           font=font, fill=GLYPH_COLOR)
    return img.resize((size, size), Image.LANCZOS)


def main():
    font_bytes = static_font(sys.argv[1])
    web = os.path.join(APP, "web")
    jobs = [
        ("icons/Icon-192.png", 192, 1.0, True),
        ("icons/Icon-512.png", 512, 1.0, True),
        ("icons/Icon-maskable-192.png", 192, 0.74, True),
        ("icons/Icon-maskable-512.png", 512, 0.74, True),
        ("favicon.png", 48, 1.0, False),
    ]
    for name, size, content, ticks in jobs:
        path = os.path.join(web, name)
        draw(size, content, font_bytes, ticks).save(path, optimize=True)
        print(f"{name}: {size}px, {os.path.getsize(path)} bytes")


if __name__ == "__main__":
    main()
