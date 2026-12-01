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
- 本編の迷宮では、説明の文を出さないのが標準 (`main.quiet()`。オプション「ダンジョンの説明の文」)。`main.message()` はそのとき表示されないので、**持ち物・灯・鍵・キーを押した返事など、知らせないと困る文は `main.notice()`** を使う。泡の魔女の言葉も `notice()`。迷宮の中の 3D の文字は `level.dungeon_text()` (`_make_sign` は呼んでくれる) を通す。自動テスト中は「出す」にしてある。
- オプション (ホーム画面 / ポーズの「オプション」) の値は `main.gd` の `opts` (`OPT_DEFAULTS`。settings.cfg の [options] に保存)、画面は `hud.gd` の `_build_options` (5 ページ。5 ページ目は音量 "bgm_vol" / "se_vol" で、`sfx.gd` が読む。出現率の高度な設定は `_build_rates` と `main.gd` の `rates` / [rates])。各スクリプトからは `game.opt("名前")` で読む。
- ギャラリー (ホーム画面の「ギャラリー」) の展示は `scripts/gallery.gd`。新しい罠・敵はギャラリーにも置くと確認しやすい。部屋を足したら `warp_groups()` (T キーのワープ。1 つの分類は 9 個まで) に入るかも確かめる。
- 部屋づくりの飾りのキャラクターは記号 `0` (`room_char.gd`、中身は "chars")。モデルは名前が一致するものだけを読み込み、共有コードの値をファイルのパスとしては使わない。
- 「気力」の入った文を足したら、酸素版も `scripts/wording.gd` に足す (オプションの「ゲージの呼び方」。翻訳のしくみで差し替わるので、使う側は「気力」の文のまま書く。抜けは `lang_check.gd` が OXYGEN で知らせる)。酸素版でも苦しい・溺れる表現はしない。
- 画面の文の差し替えは `lang.gd` の `_apply` に重ねる形: 英訳 → 酸素の言い方 (`wording.gd`) → プレイヤーが書き換えた文 (`line_book.gd`、オプションの「セリフの変更」)。書き換えた文に候補が複数あるときは `hud.show_message` が出すたびに選び直す。ゲームにメッセージを足したら `scripts/line_catalog.gd` の合う分類にも足す。主人公のひとりごとは `game.say("場面")` (場面は `line_book.gd` の `EVENTS`)。
- 待機・歩き・もがき・挟まれの動きは `scripts/motion.gd` の表 (`player.motion`)。変えられる画面は `motion_editor.gd`。それ以外の状態 (浮遊・ジャンプなど) は `player._animate` に直接書く。
- 敵や罠が泡の種類を選ぶときは、層の一覧をそのまま使わず `game.bubble_kinds("対象", 一覧)` を通す (出現率の設定。対象は `scripts/rates.gd` の `TARGETS`)。返るのは割合どおりに並んだ一覧なので、`randi() % size()` でも順番に使ってもよい。ふだん決まった泡を使う撃ち方は `game.custom_kinds("対象")` なら一覧から選ぶ。新しい敵を足したら `ENEMIES` / `TARGETS` と、ランダム生成の敵の表にも入れる。

## 作品の方針 (本家の方針。改変版では自由に変えてよい)
- シャボン玉に閉じ込められる・手足に泡がくっつく・転がされる、を楽しむゲーム。泡をつけたままゆっくり味わえる要素 (ギャラリー・オプション) を大事にする。
- やらないこと: 主人公をシャボン玉そのものに変える / 体がふくらむ表現 / プレイヤーを宙に打ち上げたり強く引っぱったりして振り回す効果。
- 泡の魔女以外のボスは言葉をしゃべらない (泡の音・鳴き声で表す)。
- 要望は箇条書きでまとめて来ることが多い。量が多いときは何回かに分けて実装してよい (できた分と残りを伝える)。

## コードの要点
- 画面は `hud.gd` の `_screen(名前)` で作り、`show_screen(名前)` で切り替える (title / pause / options / over / clear)。
  ボタンは `_button()` (見た目は `_button_theme`)。ホーム画面はキーでは始まらず、ボタンで選ぶ。オプション画面が開いている間 (`main.gd` の `options_open`) は ESC 以外のキーを見ない。
- オプションを足す手順: `OPT_DEFAULTS` にキー → `_build_options` に行 (`_opt_choice` など) → 使う側で `game.opt("キー")` → 英訳 → 説明書 2 つ。
  ランダム生成に効くものは `dungeon_gen.gd` の `apply_options` に足す (`--gentest` が極端な値でも作れるかを確かめる)。
- プレイヤーの状態異常は `player.status` (名前 → 残り秒)、泡の手錠・足かせは `player.limb_t` (右手・左手・右足・左足)。
  長さは `stick_dur()` を通す (オプションの「泡がくっついている時間」。昏睡 `sleep` は除く)。層の異変の allure / hypno は毎フレーム `status` に入れ直している。
  手錠・足かせは 4 つ全部ついた状態で、次の泡を受けると全身が包まれる (`add_bind`)。ギャラリーの C キーは `clear_bubbles()`。
- 針で割れる「シャボン玉」を足すときは `target` に加えて `bubble_target` グループにも入れる (縮小中の小さな針 `needle.gd` の `tiny` は、シャボン玉を割れず、ほかの的は 2 回で 1 回ぶん)。
- 中泡スライム (`mid_slime.gd`、記号 `d`) も同じ丸呑みを使う。呑む側は `belly_pos()` / `spit(broke)` / `exit_point()` / `on_player_left()` を持つ。
- 中泡スライム入りの罠泡は `bubble_wall.gd` / `patrol.gd` の `hide_slime()` (目印は `mimic_eyes.gd`)。どれに入れるかは `level.gd` の `_place_mimics`、出てくる所は `release_mimic`。
- 敗北して戻る / 層をやり直すときは、使ったアイテムを戻す (`main.keep_items` / `restore_items`、薬と泉は `level.restore_supplies`)。使うと減る持ち物や置き物を足したら、ここにも足す。
- 清めの泉は `fountain.gd` (記号 `R`。ランダムの層の数は `levels.gd` の "fountains")。E を押したときだけ使う (泡をつけたまま楽しみたい人のため、触れただけでは使わない)。
- 水の泡の見た目は `water_look.gd` + `shaders/water.gdshader` (酸素のときだけ。水の高さは頭まで / 腰まで。苦しがる・溺れる表現はしない)。
- 丸呑み (巨大泡スライム `giant_slime.gd`) は `player.swallow()` → `spit_out()`。中にいる間は `captured` と `swallowed` が両方 true (ほかの泡は効かない)。抜けるのは `escape()` でもよく、そのとき `exit_point()` に出る。
- 膜に挟まれる状態は `squeeze.gd` (`Squeeze.make(game, 形, 場所, 設定)` → `player.start_squeeze()`)。挟まれている間は `player.squeeze` があり `captured` も true (ほかの泡は効かない)。終わりは `on_end("free" / "wrapped" / "released")`、包むのを自分でやる場合は `wrap = false`。**体は変形させず、膜のほうをへこませる** (`shaders/squeeze.gdshader`。部屋の泡は `Squeeze.membrane_mat` と `set_body` を使えば同じようにへこむ)。
- 塔で失敗する (天井に追いつかれる / 力尽きる) たびに、天井の下りる速さが少しゆるくなる (`main.tower_fails` と `tower.ceil_speed()`)。**遊ぶ人には知らせない** (説明書やリリースの文にも書かない)。天井に追いつかれると気力が `CEIL_DAMAGE` 減り、泡に包まれたまま てっぺんへ戻る (`main.restart_tower` → `tower.wrap_at_top`)。灯が減るのは、ほかの泡と同じで気力が 0 になったときだけ。
- 泡の大塔 (`tower.gd`) は `levels.gd` の "tower" のある層 (第3層と魔女の間のあいだ)。上から泡の天井が下り、追いつかれると `main.restart_tower()` で層の最初から (`player.swept` の間は抜け出せない)。壁の大砲・踊り場の砲台は `band` で近い高さのときだけ動き、回る泡の腕 (`ArmBubble`) もある。足場は種類 (solid / stone / fragile / bounce) で消えたり弾んだりする (消えるまでの秒数はオプション)。戻す先は `_pad_for` (水面より上・消えていない・天井の下)。足場は「下からすり抜け、上には乗れる」(足が上にある間だけ当たりを有効にする。当たりの層は 4)。高さのある層では `level.floor_h` が `level.tower.floor_at` を使う。魔法陣や灯火 (`pickup.gd`) は高さが離れていると届かない。
- 層を進む順番は `levels.gd` の `ORDER` (`FLOORS` の番号)。層を足すときは番号がずれないように `FLOORS` の後ろに置いて `ORDER` に入れる。
- ランダムの層の出口の部屋はいつも「封印の間」(`dungeon_gen.gd` の "seal" テンプレート)。出口の魔法陣は `pickup.sealed` の間は使えない (テストは `sg.open_now()`)。
- 出禁の泡 (`main.bans`): 泡の一覧は `bubble_kinds` が抜き、種類を直接決める所は `level.shoot` / `spawn_*` / `_allow` と `game.sub_kind()` が置きかえる。最後の確認は `player.hit_by_bubble` / `apply_status` / `add_bind` (自分で選んでつける泡は `player.ban_free`)。新しい泡の出し方を足したら、このどれかを通す。
- ギャラリーの分身は `doll.gd` (`main.place_doll` / `remove_doll`)。体につく見た目を足したら `copy_from` にも足す。
- 「力尽きない見学の部屋」(ギャラリー / 部屋づくりの部屋) の判定は `main.sandbox()`。`gallery_mode` はギャラリーそのものの話だけに使う。
- 部屋づくり: 置けるものは `room_book.gd` の `PALETTE` (新しい罠・敵はここにも足し、英訳とマス目の略字も足す)。部屋は `make_def` で層の設定 (`"custom_room": true`) になり、`level.gd` がそのまま組み立てる。
  共有コードと保存ファイルは人から受け取れるので、必ず `RoomBook.clean()` を通す (数の上限もここ)。
  穴の上に浮けるものは `AIR_CH` / `AIR_ENEMIES` ("air" に置いたマス。地図では穴になり、`level._spawn(..., over=true)` で置く。移動は `level.fly`)。スポナー (記号 `9`、`spawner.gd`) の中身は "spawners"。
- 泡の魔女の間 (`"return_to_boss"` の層) で力尽きると、灯の数に関係なく選択画面 (`_witch_choice`: コンティニュー / 最後の部屋)。
- ゲームオーバー: 灯が 0 で `main.enter_game_over()` → ゲームオーバーの部屋 (`ending` が true、`room_play` が "over")。主人公のようすは `_apply_ending`。
  `player.ending_hold` の間は抜け出せない (`held_forever()`)。新しい脱出のしかたを足したら、ここで止まるか確かめる。この部屋では `main.message` は出ない。
- 表情: `face_rig.gd` (PMX の頂点・材質・グループモーフはブレンドシェイプと材質の色で、VRM / glb はシェイプキーで動かす)。場面の一覧は `face_book.gd`、場面の判定は `player.face_situation()`。
- 泡に運ばれる移動 (`carry` で `roll` なし) は、道の角を丸めてふわふわ漂う (`player.smooth_path` / `_drift_carry`)。瞬間移動や直線の移動にしない。
- 迫るシャボン玉の部屋 (`crusher.gd`) は、根元の壁から手前の面まで泡がすき間なくつながって見えること (`shaders/foam_wall.gdshader` のかたまり + 表面の泡)。ばらばらに漂わせない。
- 挟まれの膜は、はじめから体に密着させる (`squeeze.gd` の near / far)。連打の手ざわりは `kick()` のばねの揺れで出し、膜を体から遠ざけない。
- クラゲの丸呑みは `jelly_gulp.gd` (相手が「縮小」のときだけ)。呑む側はグループ `jelly` で、`belly_pos()` / `spit()` / `exit_point()` / `on_player_left()` を持つ。
- 泡ほどきの香水 (記号 `l`、ランダムの層の数は "remedies") は R で使う持ち物。勝手には使わない。敗北で戻る分は `keep_items` と `level.taken_remedies`。
- 撮影モードは `photo.gd` (main の子。ALWAYS)。時間停止は `get_tree().paused`。カメラを借りている間は `player.locked()` / `player.view_fp()` を使う (`Input.is_action_just_pressed` や `first_person` を直接見ない → `player._just()`)。`H` で隠す 3D の案内板はグループ `sign3d`。層の移動などでは `photo.reset_camera()`。
- 巡回の回廊で転がされている間は `player.ride` が回廊 (`bubble_loop.gd`) を指し、`captured` も true (転がりながら、もがける)。やめるときは `escape()` / `clear_effects()` が `release()` を呼ぶ。通路の当たりは距離ではなく「通路のマスの中で、道のり上の近さ」で見る (壁ぎわでもすり抜けない)。
- 天井の高さが違うマスの境目の「段差の壁」は、見た目だけでなく当たり判定も必要 (ないと天井の上に出られる)。
- 時間で消える泡沼は `foam_patch.gd` (グループ `foam_pool` の `covers()` を `level.floor_type_at` が見て、床の泡沼 `f` と同じ扱いにする)。針の自動の狙いは、的に `aim_bias()` があれば足して決める (小さいほど優先。天井の大泡 `big_bubble.gd`)。

## 確認のしかた
- 文法チェック: `godot --headless --path . --check-only --script res://scripts/<file>.gd` (生成テストだけでは文法エラーが出ないことがある)
- 英訳の抜け: `godot --headless --path . --script res://scripts/lang_check.gd` (MISSING / UNUSED / FORMAT / OXYGEN / CATALOG が 0 になるまで直す)。英語の画面確認は `godot --path . -- --playtest=lang --shotdir=DIR`
- ランダム生成の検証: `godot --headless --path . -- --gentest=300`
- 自動プレイテスト (ウィンドウが必要): `godot --path . -- --playtest` (全体, 約10分) / `--playtest=new` (最新の追加分)
- ブラウザ版: `godot --headless --path . --export-release "Web" build/web/index.html` で書き出し、
  `python -m http.server 8060 --directory build/web` で http://127.0.0.1:8060 を開く (file:// では動かない)。
  ブラウザ版は Compatibility 描画 (1 物体あたりの光の数に上限 → `level.gd` の `_multi` で床・壁を区切っている)・
  スレッドなし (`sfx.gd` の BGM は本スレッドで作る)・ESC はブラウザがマウス固定の解除に使う (`main.gd` の `_web_pointer_check`)。
  `OS.has_feature("web")` で分岐する。モデルはドラッグ&ドロップで `user://skins` に取り込む (`skin_loader.gd` の `import_dropped`)。
- テストの書き方は `scripts/main.gd` の `_playtest_*` 関数を参照。`--shotdir=DIR` でスクリーンショットを保存できる。
  - 追加のたびに `_playtest_batchN` を作り、`--playtest=new` をそれに向ける。それまでのものは `prev` / `prev2` / … に 1 つずつずらす (`main.gd` の `_ready` の分岐。`開発メモ.txt` の説明も合わせる)。
  - タイマーなどから `Input.action_press` しても `is_action_just_pressed` は反応しない。`Input.parse_input_event` で送る (キーは `_tap_key(KEY_x)`、画面のボタンは `button.pressed.emit()`)。
  - 表情 (faces.json) と部屋 (rooms.json) も、自動テスト中は読み書きしない (`persist` が false のまま)。
  - 自動テスト中は settings.cfg を読み書きしない (オプションは既定値、言語は日本語、キャラクターは標準の体)。

## 配布・公開 (作者向け。改変するだけなら不要)
- 書き出しは必ずリリース版 (`--export-release`)。Windows 版は `build/BubbleTrapDungeon.exe` に書き出す。
- 配布フォルダ `build/泡沫の迷宮/`: exe・はじめに.txt・遊び方.txt・How to Play.txt・README (English).txt・ライセンス.txt (Godot のライセンス。必ず同梱)・
  skins/ (説明の txt だけ)・改変用プロジェクト/ (ソース一式 + CLAUDE.md + 開発メモ.txt。.godot/・.bat・モデルは入れない)。これを zip にする。
  - 「はじめに.txt」は作者が自分で書いた文 (英訳は README (English).txt)。AI が勝手に書き換えない。
  - 改変用プロジェクトの 開発メモ.txt は「※ 作者は Godot 4.7.2…」の 1 行を除いた版なので、そのまま上書きせずにその行を除いてコピーする。
- ブラウザ版は `build/web` に ライセンス.txt と font-license-OFL.txt (= fonts/OFL.txt) を入れて、gh-pages ブランチに置く (.nojekyll を入れた 1 コミットを毎回作り直して force push)。
- GitHub の Releases: タグ `vX.Y`、zip は ASCII 名 `BubbleTrapDungeon-vX.Y-windows.zip` (表示名「泡沫の迷宮 Windows版 (zip)」)、本文は日本語と英語。README のダウンロードは `releases/latest` を指している。
- 公開前に、本名・メールアドレス・PC のユーザー名やフォルダのパスがリポジトリ・zip・ブラウザ版・exe に入っていないかを検索する。
  export_presets.cfg の会社名・著作権は空欄のまま。git の作者名とアドレスは公開用のもの (このリポジトリだけに設定し、global は変えない)。
