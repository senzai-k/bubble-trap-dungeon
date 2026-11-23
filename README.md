# 泡沫の迷宮 〜 Bubble Trap Dungeon 〜

シャボン玉の罠だらけのダンジョンを進む 3D アクションゲームです。
シャボン玉に閉じ込められたり、手足を泡でくっつけられたり、坂を転がされたりしながら、いちばん奥で待つ「泡の魔女」を目指します。迷宮の形は遊ぶたびに変わります。

## 遊ぶ

| | |
|---|---|
| **ブラウザで遊ぶ** (PC のみ・インストール不要) | **https://senzai-k.github.io/bubble-trap-dungeon/** |
| **Windows 版をダウンロード** | [Releases](https://github.com/senzai-k/bubble-trap-dungeon/releases/latest) から zip をダウンロード → 「すべて展開」→ `BubbleTrapDungeon.exe` |

- キーボードとマウスで遊ぶゲームです (スマホ・タブレットには対応していません)。
- Windows 版で「Windows によって PC が保護されました」と出たら「詳細情報」→「実行」で起動できます。
- ブラウザ版は描画のしくみがちがうので、光や泡の見え方が Windows 版と少しちがいます。

### 操作

| キー | 動作 |
|---|---|
| W A S D / マウス | 移動 / 視点 |
| 左クリック | 針を投げる (シャボン玉を割る) |
| SPACE / SHIFT | ジャンプ / ダッシュ |
| E / Q | 調べる / 泡除けの護符 |
| V / ホイール | 一人称・三人称の切り替え / ズーム |
| ESC | ポーズ |
| L | 日本語 / English |
| C (ギャラリー) | 体についた泡をぜんぶ解除 |
| K (タイトル・ポーズ画面) | キャラクターの見た目の切り替え |

タイトル画面 (ホーム画面) の **ゲーム開始 / ギャラリー / オプション** から選びます。オプションでは、泡がくっついている時間 (999 で消えない)・泡の魔女の強さ・敵や罠の数・シャボン玉の膜のかたさ・閉じ込め中の気力の減りを変えられます。

くわしくは [遊び方.txt](遊び方.txt) を見てください。

### 好きなキャラクターで遊ぶ

MMD (.pmx)・VRM・glb のモデルをプレイヤーの見た目にできます。

- Windows 版: exe と同じ場所の `skins` フォルダにモデルを入れて、K で選ぶ
- ブラウザ版: タイトル画面でモデル (.pmx はフォルダごと / zip) をゲーム画面にドラッグ&ドロップ

モデルの利用規約は各自で確認してください。

## 改変・再配布ご自由にどうぞ

このゲームは Claude Code (AI) で作りました。画像・音声ファイルは使っておらず、見た目も音もすべてプログラムで作っています。

- ライセンスは [CC0](LICENSE) です。改変・再配布自由、連絡やクレジットも不要です (同梱の Godot Engine とフォントはそれぞれのライセンスに従います)。
- Godot 4.7 で `project.godot` を開けば動かせます。AI に頼んで改変するときは、このフォルダを開けば [CLAUDE.md](CLAUDE.md) を読んでくれます。
- くわしくは [はじめに.txt](はじめに.txt) と [開発メモ.txt](開発メモ.txt) を見てください。

---

## English

A 3D action game where you make your way through a dungeon full of soap-bubble traps — get trapped in bubbles, stuck by sticky foam and rolled down slopes on your way to the Bubble Witch in the deepest floor. The dungeon changes every time you play.

- **Play in your browser** (desktop only): https://senzai-k.github.io/bubble-trap-dungeon/
- **Windows version**: download the zip from [Releases](https://github.com/senzai-k/bubble-trap-dungeon/releases/latest), extract it and run `BubbleTrapDungeon.exe`.
- The home screen has **Start Game / Gallery / Options**. Options let you set how long bubbles stay stuck to you (999 = forever), the Bubble Witch's difficulty, the number of enemies and traps, bubble film toughness and Spirit loss while trapped. In the Gallery, **C** clears every bubble stuck to you.
- Press **L** on the title screen to switch to English. See [How to Play.txt](How%20to%20Play.txt) for details.
- Requires a keyboard and mouse. Phones and tablets aren't supported.
- License: [CC0](LICENSE) — free to modify and redistribute, no credit needed (the bundled Godot Engine and font keep their own licenses).
