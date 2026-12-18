"""앱 아이콘 원본(assets/icon/*.png)을 그린다.

    python tool/make_app_icon.py
    dart run flutter_launcher_icons      # Android / iOS / 웹 아이콘 생성

- app_icon.png            : 1024px, 주황 바탕 + 그릇 (iOS, 웹, 구형 Android)
- app_icon_foreground.png : 1024px 투명 바탕, Android 적응형 아이콘 전경 (안전 영역 안)
- app_icon_monochrome.png : Android 13 테마 아이콘용 단색 실루엣
"""
import math
import os

from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, 'assets', 'icon')
SIZE = 1024
SS = 4  # 4배로 그린 뒤 줄여서 가장자리를 매끄럽게
TOP = (0xF2, 0x7D, 0x42)  # 바탕 위쪽
BOTTOM = (0xE0, 0x55, 0x1F)  # 바탕 아래쪽 (가운데가 앱 색 #E8642C 근처)
CREAM = (0xFF, 0xF7, 0xEE, 255)


def motif(scale: float) -> Image.Image:
    """투명 바탕 위의 그릇 + 김. scale 은 캔버스 대비 크기 배율."""
    n = SIZE * SS
    img = Image.new('RGBA', (n, n), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)

    def p(x, y):  # 1024 기준 좌표 → 중심 기준으로 확대 후 슈퍼샘플 좌표
        y -= 28  # 그림 전체(김 꼭대기~굽)를 세로 가운데로
        return ((512 + (x - 512) * scale) * SS, (512 + (y - 512) * scale) * SS)

    def w(v):
        return int(v * scale * SS)

    # 그릇 몸통: 아래쪽 반타원
    x0, y0 = p(262, 360)
    x1, y1 = p(762, 790)
    d.pieslice((x0, y0, x1, y1), 0, 180, fill=CREAM)
    # 그릇 테두리
    x0, y0 = p(236, 548)
    x1, y1 = p(788, 600)
    d.rounded_rectangle((x0, y0, x1, y1), radius=w(26), fill=CREAM)
    # 굽
    x0, y0 = p(432, 770)
    x1, y1 = p(592, 812)
    d.rounded_rectangle((x0, y0, x1, y1), radius=w(16), fill=CREAM)
    # 그릇 장식 띠 (투명하게 뚫어서 단색 아이콘에도 남게)
    x0, y0 = p(300, 648)
    x1, y1 = p(724, 670)
    d.rounded_rectangle((x0, y0, x1, y1), radius=w(11), fill=(0, 0, 0, 0))

    # 김 세 줄: 사인 곡선
    for cx, top, amp in ((404, 312, 26), (512, 268, 30), (620, 312, 26)):
        # 굵은 곡선을 원으로 촘촘히 찍어 이음새 없이 그린다 (끝도 둥글게)
        bottom = 500
        r = w(34) / 2
        for i in range(601):
            t = i / 600
            y = bottom - (bottom - top) * t
            x = cx + amp * math.sin(t * math.pi * 2)
            px, py = p(x, y)
            d.ellipse((px - r, py - r, px + r, py + r), fill=CREAM)
    return img


def background() -> Image.Image:
    n = SIZE * SS
    bg = Image.new('RGBA', (n, n))
    d = ImageDraw.Draw(bg)
    for y in range(n):
        t = y / (n - 1)
        c = tuple(round(a + (b - a) * t) for a, b in zip(TOP, BOTTOM))
        d.line(((0, y), (n, y)), fill=c + (255,))
    return bg


def save(img: Image.Image, name: str, rgb: bool = False):
    img = img.resize((SIZE, SIZE), Image.LANCZOS)
    if rgb:
        img = img.convert('RGB')  # iOS 아이콘은 투명 채널이 없어야 한다
    img.save(os.path.join(OUT, name), optimize=True)
    print('saved', name)


def main():
    os.makedirs(OUT, exist_ok=True)
    full = background()
    full.alpha_composite(motif(1.18))
    save(full, 'app_icon.png', rgb=True)
    # 적응형 아이콘: flutter_launcher_icons 가 전경 둘레를 16% 씩 줄여(inset) 넣으므로
    # 이 이미지는 보이는 영역(72dp)에 해당한다. 마스크(66dp 원) 안에 여유 있게 들어가도록 키운다.
    fg = motif(1.25)
    save(fg, 'app_icon_foreground.png')
    mono = Image.new('RGBA', fg.size, (255, 255, 255, 0))
    mono.putalpha(fg.getchannel('A'))
    save(mono, 'app_icon_monochrome.png')


if __name__ == '__main__':
    main()
