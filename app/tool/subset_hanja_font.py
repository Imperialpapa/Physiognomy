"""사주 화면에 쓰는 한자만 추린 글꼴을 만든다 (개발할 때만 돌린다).

  pip install fonttools
  python tool/subset_hanja_font.py <NotoSerifKR[wght].ttf>     (app 폴더에서)

원본: Noto Serif KR (SIL Open Font License 1.1), github.com/google/fonts 의 ofl/notoserifkr.
lib/features/saju 아래의 소스에 나오는 한자를 모두 모아, 굵기 700 으로 굳힌 뒤 추린다.
새 한자를 화면에 쓰게 되면 다시 돌린다 (빠진 글자는 기기의 기본 글꼴로 그려진다).
"""

import glob
import os
import sys

from fontTools import subset
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer

APP = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def main():
    source = sys.argv[1]
    chars = set("?")
    for path in glob.glob(os.path.join(APP, "lib", "features", "saju", "**", "*.dart"),
                          recursive=True):
        with open(path, encoding="utf-8") as f:
            chars.update(c for c in f.read() if "一" <= c <= "鿿")
    font = TTFont(source)
    font = instancer.instantiateVariableFont(font, {"wght": 700})
    options = subset.Options()
    options.layout_features = []
    options.name_IDs = [0, 1, 2, 3, 4, 6, 13, 14]
    options.notdef_outline = True
    sub = subset.Subsetter(options)
    sub.populate(unicodes=sorted(ord(c) for c in chars))
    sub.subset(font)
    out = os.path.join(APP, "assets", "fonts", "GisaekHanja.ttf")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    font.save(out)
    hanja = "".join(sorted(c for c in chars if c != "?"))
    print(f"{len(hanja)}자 → {out} ({os.path.getsize(out)} bytes)")
    print(hanja)


if __name__ == "__main__":
    main()
