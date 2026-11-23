# 泡沫の迷宮 (Bubble Trap Dungeon)

Godot 4.7 (GDScript, Forward+) の 3D アクションゲーム。シャボン玉の罠だらけのダンジョンを進む。

## 決まりごと
- 画像・音声ファイルは使わない。メッシュ・マテリアル・効果音はすべてコードで生成する (`scripts/fx.gd`, `scripts/sfx.gd`)。
  例外: ブラウザ版の日本語フォント `fonts/NotoSansJP-Bold-subset.ttf` (OFL。ブラウザは OS のフォントを使えないため。Windows 版の書き出しからは除外)。
  ゲームに新しい漢字を足したら作り直す (使う文字 + JIS 第一水準だけに減らしてある)。手順は `開発メモ.txt`。
- 画面の文字のフォントは `FX.ui_font()` を使う (SystemFont を直接作らない)。
- ゲーム内の文字・コメントは日本語。プレイヤー向けの説明書は `遊び方.txt` (英語版は `How to Play.txt`) で、ゲームの内容を変えたら両方を合わせて更新する。
- 英語モード (タイトル / ポーズで L): ゲーム内の文は日本語のまま書き、英訳を `scripts/lang.gd` の `EN` 表 (日本語 → 英語) に足す。Label / Label3D に入れた文は自動で訳される。`%d` などで組み立てる文は `tr("…%d…") % x` のように組み立てる前に訳す (static 関数では `Lang.t()`)。文字列の連結で 1 つの文を作らない。
- スクリプトは LF 改行・UTF-8 (BOM なし)。
- 1 種類の罠・敵ごとに 1 スクリプト (`scripts/*.gd`)。マップ記号の一覧は `scripts/levels.gd` の先頭にある。
- 罠・敵の配置は `scripts/level.gd` の `_spawn` (記号 → スクリプト)。ランダム生成の部屋テンプレートは `scripts/dungeon_gen.gd` の `TEMPLATES`。
- オプション (ホーム画面 / ポーズの「オプション」) の値は `main.gd` の `opts` (`OPT_DEFAULTS`。settings.cfg の [options] に保存)、画面は `hud.gd` の `_build_options`。各スクリプトからは `game.opt("名前")` で読む。
- ギャラリー (ホーム画面の「ギャラリー」) の展示は `scripts/gallery.gd`。新しい罠・敵はギャラリーにも置くと確認しやすい。

## 確認のしかた
- 文法チェック: `godot --headless --path . --check-only --script res://scripts/<file>.gd` (生成テストだけでは文法エラーが出ないことがある)
- 英訳の抜け: `godot --headless --path . --script res://scripts/lang_check.gd` (MISSING / UNUSED / FORMAT が 0 になるまで直す)。英語の画面確認は `godot --path . -- --playtest=lang --shotdir=DIR`
- ランダム生成の検証: `godot --headless --path . -- --gentest=300`
- 自動プレイテスト (ウィンドウが必要): `godot --path . -- --playtest` (全体, 約10分) / `--playtest=new` (最新の追加分)
- ブラウザ版: `godot --headless --path . --export-release "Web" build/web/index.html` で書き出し、
  `python -m http.server 8060 --directory build/web` で http://127.0.0.1:8060 を開く (file:// では動かない)。
  ブラウザ版は Compatibility 描画 (1 物体あたりの光の数に上限 → `level.gd` の `_multi` で床・壁を区切っている)・
  スレッドなし (`sfx.gd` の BGM は本スレッドで作る)・ESC はブラウザがマウス固定の解除に使う (`main.gd` の `_web_pointer_check`)。
  `OS.has_feature("web")` で分岐する。モデルはドラッグ&ドロップで `user://skins` に取り込む (`skin_loader.gd` の `import_dropped`)。
- テストの書き方は `scripts/main.gd` の `_playtest_*` 関数を参照。`--shotdir=DIR` でスクリーンショットを保存できる。
