# ブラウザ版用の日本語フォントを作る: Noto Sans JP (可変) を太字 700 に固定し、使う文字だけに減らす
# 使い方 (プロジェクトのフォルダで):
#   python tools/make_web_font.py C:\Windows\Fonts\NotoSansJP-VF.ttf . fonts/NotoSansJP-Bold-subset.ttf
#   Noto Sans JP が無ければ https://fonts.google.com/noto/specimen/Noto+Sans+JP から入手 (要 pip install fonttools)
import glob, os, sys
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer
from fontTools import subset

src, proj, out = sys.argv[1:4]
chars = set()
# スクリプト・説明書の文字
for p in glob.glob(os.path.join(proj, "scripts", "*.gd")):
    chars |= set(open(p, encoding="utf-8").read())
# JIS X 0208 の記号・かな (1〜8 区) と第一水準漢字 (16〜47 区): モデルのファイル名などにも対応
for row in list(range(1, 9)) + list(range(16, 48)):
    for cell in range(1, 95):
        try:
            chars.add(bytes([0xA0 + row, 0xA0 + cell]).decode("euc_jp"))
        except UnicodeDecodeError:
            pass
chars |= {chr(c) for c in range(0x20, 0x7F)}
chars |= {chr(c) for c in range(0xFF61, 0xFFA0)}  # 半角カナ
chars = {c for c in chars if c >= " "}

f = TTFont(src)
f = instancer.instantiateVariableFont(f, {"wght": 700})
opt = subset.Options()
opt.layout_features = ["*"]
opt.name_IDs = ["*"]
opt.notdef_outline = True
ss = subset.Subsetter(opt)
ss.populate(text="".join(chars))
ss.subset(f)
f.save(out)
print(len(chars), "chars", os.path.getsize(out), "bytes")
