# 泡沫の迷宮 〜 Bubble Trap Dungeon 〜

シャボン玉の罠だらけのダンジョンを進む 3D アクションゲームです。
シャボン玉に閉じ込められたり、手足を泡でくっつけられたり、坂を転がされたりしながら、いちばん奥で待つ「泡の魔女」を目指します。迷宮の形は遊ぶたびに変わります。

## 遊ぶ

| | |
|---|---|
| **ブラウザで遊ぶ** (PC・スマホ。インストール不要) | **https://senzai-k.github.io/bubble-trap-dungeon/** |
| **Windows 版をダウンロード** | [Releases](https://github.com/senzai-k/bubble-trap-dungeon/releases/latest) から zip をダウンロード → 「すべて展開」→ `BubbleTrapDungeon.exe` |

- パソコンではキーボードとマウスで遊びます。**スマホ (iPhone などのブラウザ) でも、指の操作で遊べます** (画面は横向き。本編・ギャラリー・かんたんなオプションだけ。部屋づくりなどはパソコンで)。
- Windows 版で「Windows によって PC が保護されました」と出たら「詳細情報」→「実行」で起動できます。
- ブラウザ版は描画のしくみがちがうので、光や泡の見え方が Windows 版と少しちがいます。

### 操作

| キー | 動作 |
|---|---|
| W A S D / マウス | 移動 / 視点 |
| 左クリック | 針を投げる (シャボン玉を割る) |
| SPACE / SHIFT | ジャンプ / ダッシュ |
| E / Q / R | 調べる / 泡除けの護符 / 泡ほどきの香水 |
| V / ホイール | 一人称・三人称の切り替え / ズーム |
| ESC | ポーズ |
| L | 日本語 / English |
| C (ギャラリー・部屋づくりの「試しに遊ぶ」) | 体についた泡をぜんぶ解除 |
| X / Z (同じく) | いまの姿の分身を置く / 片づける |
| T (ギャラリー) | ワープの一覧 (数字キーで行き先を選ぶ) |
| F3 (ギャラリー・部屋づくりの「試しに遊ぶ」) | 空中飛行 (SPACE で上昇 / SHIFT で下降) |
| H / P / F / G | 撮影: UI を隠す / 時間を止める / フリーカメラ / カメラ固定 |
| F2 / F1 | 撮影: 画像を保存 / 撮影の操作の一覧 |
| K (タイトル・ポーズ画面) | キャラクターの見た目の切り替え (左上の「キャラクターの一覧」からも選べます) |

タイトル画面 (ホーム画面) の **ゲーム開始 / ギャラリー / 部屋づくり / オプション** から選びます。右がわのボタンで、冒険の道のり (ふつう / ハード / ボスラッシュ) も選べます。オプションでは、泡がくっついている時間 (999 で消えない)・泡効果の累積・泡の魔女の強さ・シャボン玉の膜のかたさ・閉じ込め中の気力の減り・スライムの自動解放・敵や罠の数・中泡スライム入りの罠泡の量・敵と泡の出現率 (よく出る敵・泡はいくつでも選べます。敵や罠ごとの細かい設定もできます)・出したくない泡 (出禁) を変えられます。

「挟まれ」のページでは、シャボン玉の膜に挟まれる遊びの長さや、天井の泡の包み方、スライム包囲、迫るシャボン玉の部屋の時間などを変えられます。手足をつかむ大の字の攻撃を止めたり、つかまっている間も敵が攻めてくるようにしたりもできます。「遊びやすさ」のページでは、ゲームオーバーの部屋を出すかどうかや、塔の足場の消える時間も変えられます。

「音量」のページでは、BGM と効果音の大きさを別々に変えられます。

「見た目と言葉」のページでは、次のことができます。

- 本編の迷宮の**説明の文** (案内板・階の見出し・仕掛けの説明・操作の案内) を出すかどうか (はじめは出しません。持ち物や灯の知らせは出ます)
- ゲージの呼び方を「気力」から「酸素」に変える (水の泡の見た目つき。水の高さは 頭まで / 腰まで / 満タン / オフ)
- **セリフの変更**: ゲームの文を書き換える / 主人公のひとりごとを足す (ファイルで書き出し・読み込み)

「キャラクター」のページでは、キャラクターの選択と、次の設定ができます (どれもモデルごとに保存されます)。

- **モーションの設定**: 待機・歩き・横歩き (泡壁の細道)・もがき・挟まれ・大の字の動きを、関節ごとに変える (数字の入力もできます)。触手の当たる位置 (手足 1 本ずつ) や、モデルの中心と大きさも合わせられます
- **タイムラインの動き**: 関節を時間に沿って動かす「クリップ」を作って、待機・歩き・もがきなどの場面に当てはめる (キーのコピー・貼りつけつき)。泡の魔女のモデルの動きもここで作れます
- **表情の設定**: 読み込んだモデルの表情を、場面ごと (泡の中・挟まれ・丸呑みなど) に変える (まばたきつき)
- **泡のあわせ方**: モデルの大きさと、体につく泡の大きさ・位置・動き・色を、1 つずつ合わせる (泡を足すこともできます)。泡から抜けたあと体に残る小さな泡も、ランダムのままにするか、体の好きな位置に 1 つずつ付けるかを選べます
- **設定の共有**: 上の設定は、ほかのモデルからコピーしたり、コードやファイルで受け渡したりできます

### 部屋づくりとゲームオーバー

- **部屋づくり**: 上から見たマス目に地形・罠・敵・飾りを置いて、自分の部屋を作って遊べます。置いたものは 3D の見た目と説明で確かめられます。**ルール設定**で、ゴール・次へ進む条件 (指定の敵を倒す・虹のしずくを集める・時間まで生き残るなど)・部屋の異変も決められます。「この部屋で遊ぶ」は本編と同じで、灯が尽きるとゲームオーバーです。**ゲート**でつないだ部屋は、1 つの共有コードで渡せます。浮く敵は穴の上に置け、一定時間ごとに敵が沸く**スポナー**もあるので、弾幕をよける遊びも作れます。飾りの**キャラクター**も置けます (読み込んだモデル・ようす・向きを選べます)。短い**共有コード**で、作った部屋を渡したりもらったりできます。
- 灯がすべて消えると**ゲームオーバーの部屋**へ。泡に抱きとめられたようすを眺められます (抜け出せません。Enter で最初から)。この部屋も部屋づくりで作りかえられます。泡の魔女に敗れたときは、コンティニューかこの部屋へ行くかを選べます。
- **中ボスに敗れたときは、その中ボスの戦いの広間の複製**が舞台です。スライムに取りこまれたまま広間を歩かれる / アルラウネの前に花のシャボン玉が差し出される / ドラゴンが泡のまわりに丸まって眠る / ゴーレムに運ばれて泡の海に沈められる、など。ボスごとの部屋も部屋づくりで編集できます。

くわしくは [遊び方.txt](遊び方.txt) を見てください。

### 好きなキャラクターで遊ぶ

MMD (.pmx)・VRM・glb のモデルをプレイヤーの見た目にできます (泡の魔女や、中ボス アルラウネの上半身にも使えます)。

- Windows 版: exe と同じ場所の `skins` フォルダにモデルを入れて、K で選ぶ
- ブラウザ版: タイトル画面でモデル (.pmx はフォルダごと / zip) をゲーム画面にドラッグ&ドロップ

ひじ・ひざ・背骨・頭も動くモデルでは、「モーションの設定」で動きを調整できます。表情の入ったモデル (MMD のモーフ / VRM / glb のシェイプキー) は、「表情の設定」で顔も変えられます。モデルの利用規約は各自で確認してください。

## 改変・再配布ご自由にどうぞ

このゲームは Claude Code (AI) で作りました。画像・音声ファイルは使っておらず、見た目も音もすべてプログラムで作っています。

- ライセンスは [CC0](LICENSE) です。改変・再配布自由、連絡やクレジットも不要です (同梱の Godot Engine とフォントはそれぞれのライセンスに従います)。
- Godot 4.7 で `project.godot` を開けば動かせます。AI に頼んで改変するときは、このフォルダを開けば [CLAUDE.md](CLAUDE.md) を読んでくれます。
- くわしくは [はじめに.txt](はじめに.txt) と [開発メモ.txt](開発メモ.txt) を見てください。

---

## English

A 3D action game where you make your way through a dungeon full of soap-bubble traps — get trapped in bubbles, stuck by sticky foam and rolled down slopes on your way to the Bubble Witch in the deepest floor. The dungeon changes every time you play.

- **Play in your browser** (desktop and phone): https://senzai-k.github.io/bubble-trap-dungeon/
- **Windows version**: download the zip from [Releases](https://github.com/senzai-k/bubble-trap-dungeon/releases/latest), extract it and run `BubbleTrapDungeon.exe`.
- The home screen has **Start Game / Gallery / Room Maker / Options**. The dungeon has 6 floors, including the Great Bubble Tower, plus Hard and Boss Rush courses (pick them on the title screen). Options let you set how long bubbles stay stuck to you (999 = forever), whether bubble effects stack, the Bubble Witch's difficulty, bubble film toughness, Spirit loss while trapped, whether the Giant Slime lets you go, the number of enemies and traps, the amount of decoy slime bubbles, the spawn rates of enemies and bubbles (down to each enemy and trap), banned bubble types, and how you get squeezed between bubble films. In the Gallery, **C** clears every bubble stuck to you, **X** / **Z** place or remove doubles of your character, and **T** opens a warp list. **F3** lets you fly there. An option decides whether foes keep attacking while you are caught.
- **Room Maker**: build rooms on a top-down grid (with a 3D preview of every piece) and swap them with short **share codes**. Set a **goal, a condition to go on** (defeat a chosen enemy, collect drops, survive a while...) and a **room anomaly**; "Play this room" works like the main dungeon (flames run out, then the Game Over room), and **gates** link rooms into your own dungeon. Flying enemies can hover over pits, and **spawners** let out enemies at intervals, so you can build dodge games. You can also place decorative **characters** (pick a model, state and facing). If the Bubble Witch defeats you, you can continue or go to the Game Over room. If a mid-boss defeats you, the Game Over room is a copy of that boss's battle hall (held by the slime, shown to Alraune, guarded by the curled-up dragon, dropped into the golem's bubble sea...), and each can be rebuilt in the Room Maker. Losing your last flame now takes you to a **Game Over room** (press Enter to start again), which you can rebuild too.
- Load a model with morphs (MMD), VRM expressions or glb shape keys and set its **face** for each situation.
- The main dungeon keeps on-screen text to a minimum (signs, floor titles, gimmick explanations and key help are hidden; item and flame notices still show). Turn them on under **Looks & words**.
- Music and sound effect volumes can be set separately on the **Sound** page.
- Under **Looks & words** you can call the gauge "Oxygen" instead of "Spirit" (with a water-bubble look) and **edit the game's text** or give your character lines to say (export / import as a file). The **Character** page has per-model **motions** (joint by joint, with number input, tentacle placement and model center / size, and sharing between models), **timeline motions** (clips with copy / paste, also for a witch model), **faces**, and **Bubble Fitting** (size, position and color of the bubbles on your body, plus the small bubbles that cling after you escape: random, or placed one by one wherever you like).
- Photo mode works anywhere: **H** hides the HUD, **P** freezes time, **F** free camera, **G** locks the camera, **F2** saves a picture and **F1** lists all the controls.
- Press **L** on the title screen to switch to English. See [How to Play.txt](How%20to%20Play.txt) for details.
- On a desktop you play with keyboard and mouse. **Phones (e.g. iPhone browsers) work with touch controls too** (landscape; the main game, Gallery and simple options only — Room Maker and the like are desktop only).
- License: [CC0](LICENSE) — free to modify and redistribute, no credit needed (the bundled Godot Engine and font keep their own licenses).
