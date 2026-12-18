"""웹 화면용 한글 폰트(web/fonts/*.ttf)를 만든다.

    python -m pip install fonttools brotli
    python tool/make_web_fonts.py

앱에 들어 있는 Noto Sans KR(assets/fonts, PDF 용)은 한자까지 있어 한 파일이 6MB 가 넘는다.
웹은 첫 화면 전에 폰트를 내려받아야 하므로 한글·영문·자주 쓰는 기호만 남기고
woff2(brotli 압축)로 저장해 크기를 줄인다. (6MB → 약 1MB, Flutter 웹 렌더러는 woff2 를 읽는다)
"""
import os

from fontTools import subset

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, 'assets', 'fonts')
OUT = os.path.join(ROOT, 'web', 'fonts')

# 남길 문자 범위
UNICODES = [
    (0x0020, 0x007E),  # 영문·숫자·기본 기호
    (0x00A0, 0x00FF),  # Latin-1 (· ½ ° 등)
    (0x1100, 0x11FF),  # 한글 자모
    (0x2000, 0x206F),  # 문장 부호 (… ‘’ “” •)
    (0x2100, 0x214F),  # 글자 모양 기호 (℃ №)
    (0x2150, 0x218F),  # 분수 (⅓ ⅔)
    (0x2190, 0x21FF),  # 화살표 (→ ↔)
    (0x2460, 0x24FF),  # 원 숫자 (① ②)
    (0x25A0, 0x25FF),  # 도형 (■ ○ ◆)
    (0x2600, 0x26FF),  # 기타 기호 (★ ☆)
    (0x3000, 0x303F),  # 한중일 문장 부호 (「」 〜)
    (0x3130, 0x318F),  # 호환 자모 (입력 중 ㄱ ㅏ)
    (0x3200, 0x32FF),  # 원 문자 (㉠)
    (0x3380, 0x33FF),  # 단위 기호 (㎖ ㎏ ㎎)
    (0xAC00, 0xD7A3),  # 한글 음절 11,172자
    (0xFF01, 0xFF5E),  # 전각 영문·기호
]


def main():
    os.makedirs(OUT, exist_ok=True)
    unicodes = [c for start, end in UNICODES for c in range(start, end + 1)]
    for weight in ('Regular', 'Bold'):
        src = os.path.join(SRC, f'NotoSansKR-{weight}.ttf')
        dst = os.path.join(OUT, f'NotoSansKR-{weight}.woff2')
        options = subset.Options()
        options.hinting = False  # 화면 렌더러(CanvasKit)는 힌팅을 쓰지 않는다
        options.desubroutinize = False
        options.layout_features = ['*']
        options.name_IDs = ['*']
        options.flavor = 'woff2'
        font = subset.load_font(src, options)
        sub = subset.Subsetter(options)
        sub.populate(unicodes=unicodes)
        sub.subset(font)
        subset.save_font(font, dst, options)
        print(f'{dst}: {os.path.getsize(src) // 1024} KB -> {os.path.getsize(dst) // 1024} KB')


if __name__ == '__main__':
    main()
