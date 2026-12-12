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
- オプション (ホーム画面 / ポーズの「オプション」) の値は `main.gd` の `opts` (`OPT_DEFAULTS`。settings.cfg の [options] に保存)、画面は `hud.gd` の `_build_options` (6 ページ。ページの番号は 0 遊びやすさ / 1 敵と泡の出現 / 2 見た目と言葉 / 3 挟まれ / 4 音量 / 5 キャラクター。タブの並びだけキャラクターが 3 番目。ページ 4 は音量 "bgm_vol" / "se_vol" で、`sfx.gd` が読む。行は `_opt_row` / `_opt_choice` / `_opt_button` で足す。1 ページは 9 行まで (下のボタンにかぶる)。ボタン 1 つで開く画面は、見出し → ボタン → 説明 の行にそろえる。出現率の高度な設定は `_build_rates` と `main.gd` の `rates` / [rates])。各スクリプトからは `game.opt("名前")` で読む。
- ギャラリー (ホーム画面の「ギャラリー」) の展示は `scripts/gallery.gd`。新しい罠・敵はギャラリーにも置くと確認しやすい。部屋を足したら `warp_groups()` (T キーのワープ。1 つの分類は 9 個まで) に入るかも確かめる。
- 部屋づくりの飾りのキャラクターは記号 `0` (`room_char.gd`、中身は "chars")。モデルは名前が一致するものだけを読み込み、共有コードの値をファイルのパスとしては使わない。
- 「気力」の入った文を足したら、酸素版も `scripts/wording.gd` に足す (オプションの「ゲージの呼び方」。翻訳のしくみで差し替わるので、使う側は「気力」の文のまま書く。抜けは `lang_check.gd` が OXYGEN で知らせる)。酸素版でも苦しい・溺れる表現はしない。
- 画面の文の差し替えは `lang.gd` の `_apply` に重ねる形: 英訳 → 酸素の言い方 (`wording.gd`) → プレイヤーが書き換えた文 (`line_book.gd`、オプションの「セリフの変更」)。書き換えた文に候補が複数あるときは `hud.show_message` が出すたびに選び直す。ゲームにメッセージを足したら `scripts/line_catalog.gd` の合う分類にも足す。主人公のひとりごとは `game.say("場面")` (場面は `line_book.gd` の `EVENTS`)。
- 待機・歩き・もがき・挟まれ・大の字 (`spread`。触手に手足をつかまれて広げられている姿勢。`squeeze.spread` のとき `_animate_squeeze` が使う) の動きは `scripts/motion.gd` の表 (`player.motion`)。変えられる画面は `motion_editor.gd`。
  触手の当て方 (`motion["tentacle"]`。`Motion.tent()`。`TENT_KEYS` = 巻きつく高さ・輪の大きさと、手足 4 本ごとの つかむ位置・左右/高さ/前後のずれ (`TENT_LIMBS`。ゲームは `player.tent_grip(i)` を使う)。画面は関節の並びの「触手の当て方」) は、ステージの触手 (`pit_tentacle.gd`) もボスの足の触手も同じ値を読む (`_tent()`)。それ以外の状態 (浮遊・ジャンプなど) は `player._animate` に直接書く。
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
  呑まれている間の気力の減りを増やしたい相手は `drain_factor()` を持つ (1 より大きいと速く減る。シャボンオクトパスは 1.5)。
- タコ: 体 (頭・8本の足・吸盤・漏斗) は `octo_body.gd`、中ボスの `octo_boss.gd` (記号 `}`) が使う。顔は目だけ。漏斗 (墨を出す管) は正面の目の下にしまってあり、泡を吐く・吐き出すときだけ出る (`funnel_hold`。`mouth_pos()` は漏斗の先)。取り込み中は目を細める (`squint`)。ザコのタコは作らない (作者の判断で削除した)。
  近づいたときは大きな膜ではなく、ボス自身の足 2 本 (ときどき 4 本 = 大の字) が `octo_boss._grab_snap` で `PitTentacle` の coil (`leg_root` つき) になって絡めとる。
  取り込んだあとは、スライムのときのように **ほとんど動かさない** (頭の揺れは小さく、足はその場の歩き。`belly_pos()` も動かない)。吐き出すのは漏斗 (正面) から (`spit` で正面を開けた側へ回す)。
  戦いの場の床は石の床 `y` (`trapdoor.gd` の mode 2。層の `"tile_ground": true`)。**生成後、`level.rows` の `y` は `t` に書きかわる**ので、崩せる床は `level.tiles` (mode == 2) で探す。
  ステージの仕掛け (`pit_tentacle.gd`): `octo_boss.gd` の `_pit_attack` が `_do_pit(種類, 位置)` → `_crack` で床をひび割れさせ (`trapdoor.warn`)、崩れたら `_erupt` で穴から触手 (`pit_tentacle.gd`) が生える。
  触手が出ている間は `tile.hold` で穴を開けたまま、いなくなって少したつと元に戻る (`release_hold`)。戦いのやり直しは `level.reset_tiles()`。触手はグループ `boss_prop` (戦いが終わると片づく)。
  触手は 5 種類: sweep (薙ぎ払い。ふり抜く 0.3 秒前までプレイヤーを追う) / shoot (吸盤から泡) / snare (足首にからむ。`player.snare()`。ほとんど動けず、ジャンプ・ダッシュ不可。連打でほどける) /
  coil (3〜4 本が取りかこんで巻きつく。`Squeeze.make(..., "coil", ...)`。触手そのものが押す。`grip_limb` が 0〜3 の 4 本組 (右手・左手・右足・左足) は手足首にまきつき、`props["spread"]` で大の字にする (`octo_boss._do_pit("grip")`。体力が半分を切ってから)) /
  press (包囲。3〜4 本が穴から弧をえがいて、先の泡で上・横・斜めから挟む。`Squeeze.make(..., "tangle", ...)` の `dirs` が膜の向きで、触手は `sq.membranes[slot]` の泡のうしろを追う。向きの高さは `PRESS_ELEV`)。
- 「よく出る敵・泡」はいくつでも選べる (`main.favs`、`set_fav` / `clear_favs` / `fav_keys`。画面は hud の "favs"。settings.cfg の [favs])。割合は `…_rate`。`Rates.kinds` / `enemy_table` は選んだ一覧 (Array) を受け取る。
  v1.6 までの 1 つだけ選ぶ設定 (`fav_enemy` / `fav_kind`) は `read_options` で引き継ぐ。
- 冒険の道のり (オプション "course"。選ぶのはタイトル画面のボタン `hud.course_buttons`。オプション画面にはない): `main.make_course()` / `begin_course()`。`course` が空ならふつう (`Levels.ORDER`)。ハード・ボスラッシュは `[層の番号, 中ボスの種類]` の並びで、
  `next_floor` が `course_pos` を進める。ボスラッシュの中ボスの順は冒険の種でシャッフルする。中ボスの種類は `course_var` (`floor_def` が使う。`force_variant` が先)。ギャラリー・部屋づくりでは使わない。
- 中泡スライム入りの罠泡は `bubble_wall.gd` / `patrol.gd` の `hide_slime()` (目印は `mimic_eyes.gd`)。どれに入れるかは `level.gd` の `_place_mimics`、出てくる所は `release_mimic`。
- フーセンガムの呪い (偽宝箱 `chest.gd` の `GUM_CHANCE`。`player.apply_gum`): `status["gum"]` が包まれるまでの残り秒。`gum_big()` (`GUM_POP_AT` 以上) のとき `_use_shield()` が先にガムを割って攻撃を受けない (敵の攻撃は必ずここを通る)。時間切れは `_gum_engulf`。
  包まれている間 (captured / swallowed / squeeze) は減らない。**時間で何か起きる状態は `FIXED_STATUS` に入れる** (泡がくっついている時間のオプションで変えず、重ねて延ばさない)。
- 脱出後の泡 (`fit.gd` の `cling`、画面は `cling_panel.gd`。泡のあわせ方の画面の「脱出後の泡…」): 泡の中から抜けたあと体に残る小さな泡 (`player._start_cling` / `_update_cling`)。`mode` 0 = ランダム (標準。個数・大きさ・付く場所 `CLING_ZONES`・形 `CLING_SHAPES`・色) / 1 = 自作 (`items` の泡を決めた位置に。60 個まで)。残る時間 (`life`) は両方に効き、消える順番はいつもランダム。
  編集中の人形は `cling_frozen` で消える前の完全な形のまま止める (`cling_sel` = 選んだ泡を黄色に)。「消えるようすを見る」だけ止めを外す。受け取る値は `Fit.cling_from` で範囲に収める (数は JSON を通しても同じになるよう float で持つ)。
- 泡のあわせ方 (`fit.gd` / `fit_editor.gd`。オプション「泡のあわせ方…」。保存は user://bubble_fit.json、キーは `Motion.key_of`): モデルごとに、モデルの大きさ (`model.scale`) と泡の種類ごとの大きさ・位置・動き (`player.fit`) を持つ。
  体につく泡の見た目は `player._animate_bubbles` に集めてあり、大きさ・位置・動きは `fsz()` / `fpos()` / `fmv()` を通す (閉じ込めの泡は `cap_r()` / `_cap_at()`)。泡の見た目を足したら、ここを通して `fit.gd` の `GROUPS` にも足す。
  `doll.gd` の `copy_from` は `fit` と `model.scale` も写す。画面のプレビューは人形に `preview_group()` で 1 種類ずつ見せる。共有できる値ではないが、読み込むときは `Fit.from_data` で範囲に収める。
- ガム `gum_bubble` と鼻ちょうちん `nose_bubble` は、ふくらみきるとプレイヤーの背丈ほど (`GUM_MAX_R` / `NOSE_MAX_R`)。
- 魔女のモデル (`witch_skin.gd`。キャラクターの一覧の「魔女のモデルにする」。名前は settings.cfg の [player] witch_skin): `boss.gd` / `boss_clone.gd` が `WitchSkin.build` で人形を作り、ふだんの姿 (`look`) を隠す。見つからないときはふだんの魔女。
- 部屋づくりの詳細パネルは 3D の模型 (`room_preview.gd`。模型は `preview_models.gd` が記号ごとに作る。敵・罠のスクリプトは `preview_game.gd` の代用品の game で `_ready` だけ動かし、処理は止める)。新しい罠・敵を足したら `PreviewModels.SCRIPTS` にも足す。
- 泡羊 (`sheep.gd`、記号 `w`、泡の対象 "sheep"): 眠気シャボン ("sleepy"。`Rates.KINDS` の末尾、出禁にできる) を `SLEEPY_NEED` 個受けると `status["doze"]` (うとうと催眠。鼻ちょうちん `nose_bubble`。催眠 `hypno` も重なる)。終わると `_doze_engulf` で取りこまれる。
  ギャラリーの撮影キーは `-` がガム、`^` がうとうと催眠 (`photo.gd` の `GALLERY_KEYS`)。
- ギャラリーのゲームオーバーの部屋 (`gallery_arena == "over"`。`gallery_travel("over")`): 部屋づくりで決めたゲームオーバーの部屋を `custom_room` に入れて開くが、`ending` / `room_play` は使わない (ふつうの見学)。Enter で `_apply_ending_pose(true)` (その場で部屋の包まれ方になる) / 抜ける。分身は X のまま。出るときに `custom_room` を空に戻す。
- 水の泡の高さ "water_look": 0 頭まで / 1 腰まで / 2 オフ / 3 満タン。画面の並びは値と違う (`_opt_choice` の `ids`)。保存済みの値の意味は変えない。
- 敗北して戻る / 層をやり直すときは、使ったアイテムを戻す (`main.keep_items` / `restore_items`、薬と泉は `level.restore_supplies`)。使うと減る持ち物や置き物を足したら、ここにも足す。
- 清めの泉は `fountain.gd` (記号 `R`。ランダムの層の数は `levels.gd` の "fountains")。E を押したときだけ使う (泡をつけたまま楽しみたい人のため、触れただけでは使わない)。
- 水の泡の見た目は `water_look.gd` + `shaders/water.gdshader` (酸素のときだけ。水の高さは頭まで / 腰まで / 満タン。苦しがる・溺れる表現はしない)。
- 丸呑み (巨大泡スライム `giant_slime.gd`) は `player.swallow()` → `spit_out()`。中にいる間は `captured` と `swallowed` が両方 true (ほかの泡は効かない)。抜けるのは `escape()` でもよく、そのとき `exit_point()` に出る。
- 膜に挟まれる状態は `squeeze.gd` (`Squeeze.make(game, 形, 場所, 設定)` → `player.start_squeeze()`)。挟まれている間は `player.squeeze` があり `captured` も true (ほかの泡は効かない)。終わりは `on_end("free" / "wrapped" / "released")`、包むのを自分でやる場合は `wrap = false`。**体は変形させず、膜のほうをへこませる** (`shaders/squeeze.gdshader`。部屋の泡は `Squeeze.membrane_mat` と `set_body` を使えば同じようにへこむ)。
- 塔で失敗する (天井に追いつかれる / 力尽きる) たびに、天井の下りる速さが少しゆるくなる (`main.tower_fails` と `tower.ceil_speed()`)。**遊ぶ人には知らせない** (説明書やリリースの文にも書かない)。天井に追いつかれると気力が `CEIL_DAMAGE` 減り、泡に包まれたまま てっぺんへ戻る (`main.restart_tower` → `tower.wrap_at_top`)。灯が減るのは、ほかの泡と同じで気力が 0 になったときだけ。
- 泡の大塔 (`tower.gd`) は `levels.gd` の "tower" のある層 (第3層と魔女の間のあいだ)。上から泡の天井が下り、追いつかれると `main.restart_tower()` で層の最初から (`player.swept` の間は抜け出せない)。壁の大砲・踊り場の砲台は `band` で近い高さのときだけ動き、回る泡の腕 (`ArmBubble`) もある。足場は種類 (solid / stone / fragile / bounce) で消えたり弾んだりする (消えるまでの秒数はオプション)。戻す先は `_pad_for` (水面より上・消えていない・天井の下)。足場は「下からすり抜け、上には乗れる」(足が上にある間だけ当たりを有効にする。当たりの層は 4)。高さのある層では `level.floor_h` が `level.tower.floor_at` を使う。魔法陣や灯火 (`pickup.gd`) は高さが離れていると届かない。
- 層を進む順番は `levels.gd` の `ORDER` (`FLOORS` の番号)。層を足すときは番号がずれないように `FLOORS` の後ろに置いて `ORDER` に入れる。
- ランダムの層の出口の部屋はいつも「封印の間」(`dungeon_gen.gd` の "seal" テンプレート)。出口の魔法陣は `pickup.sealed` の間は使えない (テストは `sg.open_now()`)。
  封印の間 (`seal_gate.gd`) の波紋は、部屋に入ると拍 (`BEAT`) に乗って封印が解けるまで出つづける (間隔の並びは `GAPS`、速さは `SPEEDS`。封印を割るほど忙しく速くなる)。
- 出禁の泡 (`main.bans`): 泡の一覧は `bubble_kinds` が抜き、種類を直接決める所は `level.shoot` / `spawn_*` / `_allow` と `game.sub_kind()` が置きかえる。最後の確認は `player.hit_by_bubble` / `apply_status` / `add_bind` (自分で選んでつける泡は `player.ban_free`)。新しい泡の出し方を足したら、このどれかを通す。
- 泡のあわせ方の細かい調整 (`fit.gd` の `parts` / `extras` / `color`、画面は `fit_editor.gd`): 1 つずつの泡 (`PART_COUNT` の種類。番号は `Fit.mirror_of` で左右が対になる) の隠す・大きさ・位置・色、
  種類ごとに足せる泡 (`extras`。`EXTRA_MAX` 個まで。つける場所 `at` は体・腕・足。`sid` が同じ 2 つは左右の対で、`sym` のとき一緒に動く)。見た目は `player._apply_fit_look` が `_animate_bubbles` の最後で反映する
  (静的な群 hypno / confuse / sleep は `fit_base` メタで元の位置を覚えて、毎フレーム足し合わせない)。`Fit.look_sig` が変わったときだけ足した泡と色を作り直す。保存・受け取りは必ず `Fit.from_data` (型の違う値は捨てる。`x == true` のような型をまたぐ比較は書かない)。
- タイムラインの動き (`clips.gd` / `clip_editor.gd`。オプション「タイムラインの動き…」。保存は user://clips.json、キーは `Clips.key_of`): モデルごとに、関節のトラック (`TRACKS`。体の傾き "body"・高さ "lift" も) のキーを時間順に並べた「クリップ」と、
  場面 (`PLAYER_SLOTS` / `WITCH_SLOTS`) への当てはめ (`slots`)、魔女のモデルの大きさ・高さ・まわりの泡 (`witch`) を持つ (`player.clips`)。
  `player._animate` は場面の順 (もがき → 昏睡 → 浮遊 → 横歩き → 空中 → 歩き → 待機) で `slot_pose` を見て、クリップがあればモーション表より先に使う。歩き・横歩きはクリップの長さが「一歩ぶん」。
  体の傾き・高さは `clip_body` / `clip_lift` (ふつうの姿勢のときだけ)。魔女は `witch_skin.gd` の `animate` (場面の変わり目は `BLEND` 秒でつなぐ)。場面は `boss._witch_state()` (気絶 → 技 (`cast_t`) → 段階)。
  まわりの泡・バリアの大きさは `boss.aura_r` / `shield_r` (`WitchSkin.aura_mult`)。魔女の大きさ・高さは `WitchSkin.build` が `body.scale` / `position.y` に入れる。人から受け取る値は `Clips.from_data` で範囲に収める。
- ゲート (部屋づくりの記号 `|`、`room_book.gd` の `GATE` / `"gates"`: `"x,z" → {"to": 部屋の名前}`。空の `to` は一覧の次の部屋): `level._spawn` が `pickup.gd` (kind "gate") を置き、触れると `main.room_gate(cfg)` が `custom_room` を行き先に替えて `load_floor(0)`。
  出口の魔法陣で `_room_cleared`、`room_home` (はじめの部屋) に戻る。行き先がなければ出口と同じ。共有コードはゲートでつながった部屋をまとめて `AWD1:` (`dungeon_of` / `share_code` / `from_code` の `rooms`)、読み込みは `add_imported` (名前がぶつかると "(2)" をつけ、ゲートの `to` も直す)。
  部屋の中身を足したら `_room_data` / `_snapshot` / `clean` / `resize` にも足す。
- アルラウネ (植物の中ボス。`plant_boss.gd`、記号 `F`。層は `levels.gd` の中ボスの 7 番目 "中層 アルラウネの花園"): ステージのギミック型。本体は根 (`plant_root.gd`。広間のまん中から横 16m・縦 12m の 4 つの隅。針で壊せる `target`) に守られていて、
  根が 1 本でも生えている間は `on_needle` が本体にダメージを通さない。根をぜんぶ壊すと `_expose` (`EXPOSE_T` 秒むき出し。花がひらく)。体力は `STAGE_HP` ごとに段階 (`stage_of`) が上がり、同時に生える根が 1 → 4 本に増える (`_stage_up` / `_close_flower` が `_spawn_roots`)。
  目を覚ますのは `WAKE_R` まで近づいたとき (入口の灯火の知らせであいさつが消えないように)。説明の文を出すときは、あいさつと説明を 2 行で一緒に出す (`_wake`)。
  蔓は `pit_tentacle.gd` を `vine = true` で使い回し (緑のまっすぐなツタ。太さほぼ一定・ゆれ少なめ・吸盤のかわりに葉。`_mark_and_erupt` が床の輪を出してから `_erupt`。穴の床 (`tile`) は使わない)。
  風と泡の息は 床の扇 (`_make_wind_cone`。前兆 `WIND_TELE` 秒のはじめの 6 割は向きを追い、あとは固定 → `WIND_RUN` 秒)。"blow" は泡だけ (`_blow_bubble`。口もとから体の高さへ下ろす) / "feint" は風だけ (扇の中だけ `_physics_process` が `player.push`)。
  前兆の見た目もせりふ ("inhale") も同じにして、見分けられないようにする (作者の判断)。
  弾む泡 (`plant_bits.gd` の `BounceBubble`) は床から大量に湧いて上昇し (ときどき足もとにも。`wave_aim`)、`bounce_player` が跳ね上げる (床に降りるまでの回数 `bounce_chain` で高さ `BOUNCE_APEX`。落ちる速さは抑えない)。1〜2 回は天井の花に届かない。
  **花へ引き寄せたり、回数で強制的に入れたりしない** (作者の判断)。たくさん下がる天井の花 (`FLOWER_COUNT` 個。場所も茎の長さ `FLOWER_DROP` もばらばら) のシャボン玉に、実際に触れたら入る。
  天井の花 (`flowers`) は `_flower_catch` が `player.capture` + `player.pin_at` (包まれたまま宙の 1 点にとどめる。`escape` / `clear_effects` / `capture` で解除) で閉じ込める。閉じ込めている間、花びらは**開いたまま** (中の姿が見えるように)。
  根をぜんぶ壊しても (`_expose`)、出している技は止めない (作者の判断)。花粉の技は、息の 3 つめ `gas` (`PollenGas`。扇の中に残る。`player.breathe_pollen`) と、天井から眠気シャボンが降る `drowse`。出禁の催眠・眠気があるときは選ばない。
  本体の足もとのツタ (`PlantBits.FootVines`) は飾り。当たりを持たせない。
  壁の花 (`WallFlower`。`_start_wallflower` が `#` のマスの部屋側の面に、東西南北に分けて `WALL_FLOWERS` 個咲かせる) は 咲く → 何発も撃つ → しぼむ。足もとの花のツタ (`_start_rootvine`) は本体のまわりに見えない足場 (`_root_anchor`) を置いて `PitTentacle` の `leg_root` で伸ばす
  (巻きつき `coil` / 大の字 = `grip_limb` / 薙ぎ払い 2 本)。根を守るツタ (`RootGuard`。グループ `guard_vine` + `target`): `_spawn_roots` が生えた根の半分 (切り捨て) に `GUARD_VINES` 本ずつ立てる。立っているツタがある根は、`plant_root.on_needle` → `root_guard_hit` がツタに針を回す。
  引っこんだツタは `GUARD_REGROW` 秒で生え直す (ぜんぶ引っこめると `GUARD_OPEN` 秒は無防備)。近づくと `_tick_guards` が薙ぎ払いか足とりで反撃。本体を直接守るツタはない。
  花の爆弾 (`SeedBomb`) は `seed_burst` が `FoamPatch` (`life` で長く残す) と泡を作る。
  セリフは `LINES` (全文のまま。連結しない) を `say` が `game.notice` で出す。飾りのツタと天井の花は `_decorate` が最初の `_process` で作る (部屋づくりの模型は `_process` を止めるので作られない)。花びらの旋風は作らない (作者の判断)。
  モデルを使うとき (`plant_skin.gd`。キャラクターの一覧の「アルラウネのモデルにする」、settings.cfg の [player] plant_skin): 上半身 (`rig["upper"]`) をモデルにおきかえ、下半身は `plant_figure.gd` の花のまま。大きさ・高さ・花の大きさ・高さ・前後は `Clips` の "plant"、場面は `PLANT_SLOTS` (ふだん・技・むき出し。`Clips.plant_state_slot`)。
  `clip_editor.gd` の "plant" の画面は、モデルの人形と花 (`plant_rig`) を一緒に出す。新しい中ボスを足したときの確認: 層の `variants` (ボスラッシュ・ハードの数は `variants.size()` から決まる)・ギャラリーの `BOSS_LIGHTS` と `BOSS_LIGHT_X` (ボスの間の幅 `HALL_SIZE`)・`room_book.gd` の `ENEMY_CH` / `BOSS_CH` / `PALETTE` / `DESC`・`PreviewModels.SCRIPTS`・`main.gd` の `KILL_CH`。
- 連打のゲージ (閉じ込め以外: 挟まれ・丸呑み・足とり・触手の巻きつき) は、つかまっている時間 (`cap_time` / `snare_age` / `squeeze.t`) が長いほど 1 回の効きめが弱くなる (`player.mash_k(age)`。`MASH_FADE` / `MASH_MIN`)。新しい連打の状態を足したら、ここを通す。
- タコの触手の拘束 (`pit_tentacle.gd` の `grip_limb`) は、つかんでいる間プレイヤーがタコのほうを向く。ゲージが満タンのとき `squeeze.wrap_shot` (`octo_boss.shoot_wrap_bubble`) があれば、大きな泡を吹きつけてから包む (`shot_t`)。
  タコ本体の飛びかかりは、外すと `STUN_CHANCE` の割合で倒れ、残りはすぐ足で絡めとる (`_start_grab`)。足の絡めとりの届く距離は `GRAB_REACH`。
- 見学の「空中飛行」(ギャラリーと部屋づくりの「試しに遊ぶ」。`player.fly_mode`。`fly_active()` = `fly_mode and game.sandbox()`。F3 で `main.toggle_fly`。SPACE 上昇 / SHIFT 下降 / 穴の上で落ちない)。飛行中か、飛んだあとの姿勢 (`ending_hold`) のとき Enter が `gallery_over_pose` (穴の上では `_captured_move` が `air_hold_y` の高さで動かさない)。
  オプション "pool_return" (0 運び戻す / 1 戻さない。`sandbox()` のときだけ。`pool_rests()`): 「戻さない」は泡だまりの表面 (`PIT_Y`) に とどまり、ジャンプで `POOL_SPRING` の速さで跳ね上がる。本編では効かない。
  ギャラリーの泡だまりの海 (`gallery.gd` の `POOL_ORG` / `POOL_SIZE`。見本の泡の部屋の東) は、スタートの部屋の光とワープの一覧 (`warp_groups` の "泡だまりの海") から行く。見本の泡の部屋は壁ぎわのリング (`sample_ring`)。スタートの部屋・ワープ部屋・ロビーのあいだのドアを塞がない。
- オプション "onslaught" (0 ひかえる / 1 受けていない効果で / 2 おかまいなし)。敵が「泡の中の相手には手を出さない」判定は `p.captured` ではなく **`p.spared()`** を使う (新しい敵もそうする)。
  1 のときの置きかえは `level.shoot` が通す `game.fresh_kind()`。丸呑み・挟まれ・足とりは重ねない (`swallow` / `start_squeeze` / `snare` が断る)。
- オプション "grip4" (1 = なし) は、4 本で手足をつかむ大の字 (タコの本体の足・ステージの触手、アルラウネの足もとのツタ) を止める。大の字の攻撃を足したら、ここを見る。
- オプション "handed" (0 両利き / 1 右利き / 2 左利き。PC は「キャラクター」ページ、スマホは 2 ページ目): 利き手の手 (右 `limb_t[0]` / 左 `[1]`) だけが泡に包まれている (`player.dominant_bound()`。両手なら従来どおり針不可) とき、針の連射の間隔と投げる動き (`throw_len`) が `HAND_SLOW` 倍になる。投げる手は `throw_limb()` (右利き = 右、左利き = 左。利き手が包まれていれば空いているほう)。
  タイムラインの「投げ」のクリップは右手用のまま使い、左右は反転しない。片足の泡足枷には滑りがない (`legs_bound()` = 両足のときだけ。作者の判断で、そのまま)。
- ゲームオーバーの姿 (`ending_hold`) は、穴の上でも落ちない (包まれていない姿は `_free_move` が高さを保つ)。
- 部屋づくりのスタート `S` は穴の上に置ける (`AIR_CH` に含む。`paint` が古い S のマスを元の穴か床に戻す)。
- モーションの設定の「モデルの中心」(`motion["center"]` = x/y/z cm と size %。`Motion.center()` / `Motion.skin_size()`。`player._place_skin` が `skin_root` だけに反映) は、体の中心や大きさがずれたモデル用。大きさを変えても足もとの中心は動かない。
  骨の変形で画面の位置がもとの頂点とちがうモデルがあるので、基準は `SkinLoader.drawn_box` (変形をかけた頂点) で測る。「おすすめ」は `player.skin_recommend()`。読み込み時の自動の合わせ方は変えていない (保存済みの調整がずれるため)。
  モーション画面の「シャボン玉・触手を表示」は、挟まれ・大の字・もがきのプレビューに泡・触手 (`_update_props`) を出し入れする。大の字の触手はゲームの `pit_tentacle.gd` を見本モード (`preview` / `preview_grip`) で使い、虹色 (タコ) とツタを切りかえる。
  同じ画面の「アルラウネの花」(`joint == "flower"`) は、アルラウネのモデルの "plant" の値 (`clips.gd`) を編集する (タイムラインの画面と同じ値)。画面の編集中の値でプレビューするときは `PlantSkin.place(doll, rig, 値)` に渡す。ホイールのズームは `cam_dist` 0.45〜9.0。
- 泡魅了中に別の泡の効果を受けると効果時間が延びる (`player.extend_dur`。`ALLURE_EXTEND` 倍、`EXTEND_CAP` 秒まで。消えない設定 (`FOREVER_T`) は変えない)。`apply_status` / `add_bind` / `wrap_after_squeeze` が通す。寄せ集まる泡 (`converge_trap.gd`) は `Squeeze.dur_mult` を渡し、累積オンのときだけ種類が少ないほど長く (`DUR_TOTAL` 秒ぶん。最大 4 倍)。
  表情の場面は、`drowsy` (催眠・眠気・うとうと) と `allure` (泡魅了) を足した (`player._lean_situations`。2 つ重なると `face_target` が混ぜる)。泡のあわせ方の `wristb` (両足が大泡のときの手首) は位置だけ (`Fit.POS_ONLY`)。標準のままなら `wrist` の設定を使う。
- 設定の共有 (`share_panel.gd`。モーション・泡のあわせ方・表情・タイムラインの 4 つの画面から開く): ほかのモデルからコピー / コード (`BMOT1:` などの接頭辞 + 圧縮した JSON) / ファイル (デスクトップのみ)。受け取った値は必ず各 `from_data` を通す。入れかえの前に 1 回ぶん覚えて「ひとつ前に戻す」ができる。
- ギャラリーはスタートの部屋 (`gallery.gd` の `START_ORG`。光だけの部屋) から始まる。光は 6 つ (敵の部屋 / ボスの間 / 塔 / ゲームオーバー / ワープ部屋 / 見本の泡と道具)。見本の泡 15 個は東どなりの「見本の泡と道具の部屋」(`SAMPLE_ORG`、`SAMPLE_SIZE` 15x9。西のドアでつながる) の壁ぎわにあり、歩いて行ける。T の一覧の「見本の泡と道具」もここ。
  部屋のまん中の「道具の島」(`SAMPLE_TOOLS`。宝箱 T・ミミック M・清めの泉 R・灯火 c・薬 h・香水 l・灯火のかけら e を 1 つずつ) は、置く場所をここに足す。西はしの光でスタートの部屋へ、泡だまりの海の光でここへ戻れる。泡だまりの海の位置 (`POOL_ORG`) は見本の部屋の大きさから決まる。
- ギャラリーのワープ部屋 (`gallery.gd` の `HUB_*`。いちばん下の段): `warp_groups()` の全部の行き先 (`short` が光の名前) を 1 列 1 分類で並べた部屋。部屋・展示を足すと自動で光が増える (1 つの分類は 9 個まで)。
  ギャラリーの宝箱 (ミミックも) は `chest.gd` の `RENEW_T` 秒で復活し、香水・護符は `player.unlimited_items()` (= `gallery_mode`) で減らない。
- ギャラリーの分身は `doll.gd` (`main.place_doll` / `remove_doll`)。体につく見た目を足したら `copy_from` にも足す。
- 「力尽きない見学の部屋」(ギャラリー / 部屋づくりの「試しに遊ぶ」= `room_play == "test"`) の判定は `main.sandbox()`。`gallery_mode` はギャラリーそのものの話だけに使う。
  一覧の「この部屋で遊ぶ」(`room_play == "play"`) は本編と同じ遊び方 (`sandbox()` は false): 灯が減り、灯がすべて消えるとゲームオーバーの部屋 (`room_back_mode = "play"`)、そのあと `restart_room` でその部屋のはじめから (灯も持ち物も最初に戻す)。
- 部屋づくり: 置けるものは `room_book.gd` の `PALETTE` (選ぶ・マウスを乗せると、`room_editor.gd` の `show_detail` が見た目 (`Preview`) と説明 (`RoomBook.DESC`) を出す。新しいものは `DESC` にも足す) (新しい罠・敵はここにも足し、英訳とマス目の略字も足す)。部屋は `make_def` で層の設定 (`"custom_room": true`) になり、`level.gd` がそのまま組み立てる。
  共有コードと保存ファイルは人から受け取れるので、必ず `RoomBook.clean()` を通す (数の上限もここ)。
  部屋のルール (`room["rules"]`。`RoomBook.clean_rules` / `rules_of`。画面は `room_editor.gd` の「ルール設定…」): ゴール (`goal`: exit / clear)・次へ進む条件 (`cond`: none / all / type / keys / pop / time と `enemy` `count`)・部屋の異変 (`gimmick`。`main.GIMMICKS` のキー)。
  条件は `main.gd` の `room_locked()` / `room_progress()` / `_tick_room_rules` が見て、出口 (`pickup.gd` の portal) とゲートは満たすまで閉じる。倒した敵は各敵のスクリプトが `game.add_kill(self)` で数える (`stat_kills += 1` を直接書かない。敵の種類は `KILL_CH` のスクリプト名で決まる。新しい敵は `KILL_CH` と `FOE_KEYS` にも足す)。
  数える値 (`room_kills` / `room_keys` / `room_time`…) は `load_floor` のたびに `_reset_room_rules` で数えなおす。異変は `load_floor` が `def["gimmick"]` を `gimmick` に入れる。
  穴の上に浮けるものは `AIR_CH` / `AIR_ENEMIES` ("air" に置いたマス。地図では穴になり、`level._spawn(..., over=true)` で置く。移動は `level.fly`)。スポナー (記号 `9`、`spawner.gd`) の中身は "spawners"。
- 泡の魔女の間 (`"return_to_boss"` の層) で力尽きると、灯の数に関係なく選択画面 (`_witch_choice`: コンティニュー / 最後の部屋)。
- ゲームオーバー: 灯が 0 で `main.enter_game_over()` → ゲームオーバーの部屋 (`ending` が true、`room_play` が "over")。主人公のようすは `_apply_ending`。
  **中ボスに敗れて灯が尽きたときは、その中ボスの部屋** (`over_rooms.gd`。`KEYS` = slime / plant / jelly / octo / dragon / golem / crab。`BY_SCRIPT` が `level.boss` のスクリプト名から種類を決める。`main._defeat_over_key`。オプション "gameover" は 0 = 合わせる / 2 = ふつうの部屋だけ / 1 = 出さない。画面の並びは 0・2・1)。
  部屋は **その中ボスの戦いの広間の複製** (`levels.gd` の層 3 の variants の地図から広間だけを写した部屋。入口の通路・薬・灯火・大砲・送風機は除く。天井の高さは部屋の `"ceil"`、y の床は `make_def` が `tile_ground` にする)。ボスはその部屋にいて、自分で目を覚ましはしない (`main.over_quiet()` = 床の `over_room`。各ボスの目覚める条件が見る)。ボスは手出しをしない (どのボスも `ending_*` の動きで攻撃の処理を通らない。蟹は `over_quiet` で止める)。ほかの敵は、オプション「おかまいなし」(`spared()` が false) なら ふつうに攻撃してくる。
  包む相手 (スライム・クラゲ・タコ) はそのボス自身 (`_holder_boss`) で、取りこんだまま歩く / ただよう (タコは `_roam`、クラゲは穴の上も `lv.fly`)。
  ゴーレムは `pose: "carry"` (`start_carry` / `_carry`。シャボン玉を頭の上に `pin_at` でかかげて `CARRY_TIME` 秒歩いたあと、部屋の穴 `p` = 泡の海のふちへ行って放りこみ (carry → go → windup → toss)、`SINK_TIME` 秒かけて沈める (sink)。部屋の `"sea": true` で `level._build_sea` が穴を床の高さまでの深い泡の海にする。沈むあいだカメラは上から見おろす)、
  ドラゴンは `pose: "curl"` (`curl_around` / `_curl_anim`。シャボン玉は `pin_at` でその場に固定し、そのまわりに首としっぽを丸めて眠る。`uncurl` で戻す)、
  蟹は `_wake_ending_crab` で動きだす。アルラウネは `plant.hang_player_in_front` (`ending_view`。天井からツタが `VIEW_GROW` 秒で伸びて、花の泡を目の前 `VIEW_DIST` に置く。本体は泡のほうを向く)。見学をやめるときは `main._release_ending_boss`。
  部屋の中身は部屋づくりの部屋と同じ (`OverRooms.default_for`。保存は `RoomBook.over_by` の key → 部屋。はじめの形と同じなら覚えない。`over_room(key)` / `over_store` / `over_reset`)。部屋づくりの一覧の「ゲームオーバーの部屋」の欄 (`over_pick`) で選んで編集する。
  新しい包まれ方は `RoomBook.POSES` + `main._apply_ending_pose` の `match` に足す (巨大スライム・女王クラゲ・タコは、飾りのためにその場で動かない `ending_still` などで置く。持ち上げた相手は `ending_props` に入れる)。新しい中ボスを足したら `OverRooms` にも足す。
  ギャラリーは `gallery_arena == "over"` のまま `gallery_over_key` で種類を持つ (行き先は "over:<key>")。ギャラリーの Enter (`gallery_over_pose`) は無敵・盾を消してから丸呑みする。飾りの記号 i (竜の卵) / j (牢の柵) / g (ゆれる触手) は `decor.gd` の kind。蟹の中ボス X (`midboss.gd`) も部屋づくりの敵に足した (`BOSS_CH` / `KILL_CH` / `PreviewModels.SCRIPTS`。置いた部屋では近づくと動き出す)。
  `player.ending_hold` の間は抜け出せない (`held_forever()`)。新しい脱出のしかたを足したら、ここで止まるか確かめる。この部屋では `main.message` は出ない。
- 表情: `face_rig.gd` (PMX の頂点・材質・グループモーフはブレンドシェイプと材質の色で、VRM / glb はシェイプキーで動かす)。場面の一覧は `face_book.gd`、場面の判定は `player.face_situation()`。
  状態異常の場面 (hypno / allure / sleepy / doze。`FaceBook.OVERLAYS`) は、専用の表があるときだけ、ふだん・泡がついた・泡の中より先に使う (泡の中でも効く。挟まれ・丸呑みは変えない)。
  うとうと催眠で鼻ちょうちんに包まれたあとは、`player.doze_asleep` の間 (最初のもがきまで) 「ねむり」の表情。
- 泡に運ばれる移動 (`carry` で `roll` なし) は、道の角を丸めてふわふわ漂う (`player.smooth_path` / `_drift_carry`)。瞬間移動や直線の移動にしない。
- 迫るシャボン玉の部屋 (`crusher.gd`) は、根元の壁から手前の面まで泡がすき間なくつながって見えること (`shaders/foam_wall.gdshader` のかたまり + 表面の泡)。ばらばらに漂わせない。
- 挟まれの膜は、はじめから体に密着させる (`squeeze.gd` の near / far)。連打の手ざわりは `kick()` のばねの揺れで出し、膜を体から遠ざけない。
- クラゲの丸呑みは `jelly_gulp.gd` (相手が「縮小」のときだけ)。呑む側はグループ `jelly` で、`belly_pos()` / `spit()` / `exit_point()` / `on_player_left()` を持つ。
- 泡ほどきの香水 (記号 `l`、ランダムの層の数は "remedies") は R で使う持ち物。勝手には使わない。敗北で戻る分は `keep_items` と `level.taken_remedies`。
- 撮影モードは `photo.gd` (main の子。ALWAYS)。時間停止は `get_tree().paused`。カメラを借りている間は `player.locked()` / `player.view_fp()` を使う (`Input.is_action_just_pressed` や `first_person` を直接見ない → `player._just()`)。`H` で隠す 3D の案内板はグループ `sign3d`。層の移動などでは `photo.reset_camera()`。
- 巡回の回廊で転がされている間は `player.ride` が回廊 (`bubble_loop.gd`) を指し、`captured` も true (転がりながら、もがける)。やめるときは `escape()` / `clear_effects()` が `release()` を呼ぶ。通路の当たりは距離ではなく「通路のマスの中で、道のり上の近さ」で見る (壁ぎわでもすり抜けない)。
- 天井の高さが違うマスの境目の「段差の壁」は、見た目だけでなく当たり判定も必要 (ないと天井の上に出られる)。
- 時間で消える泡沼は `foam_patch.gd` (グループ `foam_pool` の `covers()` を `level.floor_type_at` が見て、床の泡沼 `f` と同じ扱いにする)。針の自動の狙いは、的に `aim_bias()` があれば足して決める (小さいほど優先。天井の大泡 `big_bubble.gd`)。

- スマホ (タッチ操作。ブラウザ版を指の端末で開くと自動。PC で確かめるときは起動に `--touch`、ブラウザ版は URL に `?touch=1`): `touch.gd` (プレイ中のボタン・スティック・道具とワープの一覧) / `touch_menu.gd` (タイトル・ポーズ・かんたんなオプションの大きさ直し) / `touch_wording.gd` (キーの案内文の差し替え)。
  タッチかどうかは `game.touch != null` (static では `TouchScript.on`)。ボタンは操作の名前 (`jump` など) を `InputEventAction` で送るだけ。**画面にふれると左クリックになる**ので、`attack` の左クリックは外し、マウスの固定は `main.grab_mouse()` を通す。
  **キーやマウスの名前が入った文を足したら `touch_wording.gd` にも足す。** キーでしかできない操作を本編・ギャラリーに足したら、`touch.gd` にボタンも足す。スマホでは部屋づくり・キャラクター・撮影の細かい機能は出さない (撮影は「表示を隠す」+ 端末のスクリーンショット)。
  新しい画面の記号 (◀▶ など) は、同梱フォントに入っているか確かめる。
  スマホは連打 1 回の効きめが大きい (`player.mash_boost()` = `TOUCH_MASH`)。連打の状態を足したら、`mash_k` と一緒に掛ける。
  スマホのオプションは `touch_menu.gd` の `PAGES` (2 ページ)。大きな文字 (`NAME_FONT` など) を 1 列に並べ、ページごとに `ScrollContainer` に入れてあるので項目数の上限はない (行を足してよい。足したら、1 行の大きさ `ROW_H` で指に押せるかを確かめる)。
  上下になぞるスクロールは自分で作ったもの (`touch_menu.gd` の `DragScroll`。Godot 標準は、ボタンの上から始めた指では動かない)。なぞっている間はボタンを押せなくして、離したあとに戻す。つまみ (HSlider) とバーの上から始めた指は、そちらに任せる。テストで枠の中の物を押すときは `_pt_reveal`。
  歩けないつかまり方の間は、左の指も見回し (`touch._stuck()`)。もがいている間は、押してすぐ離す指をズームの相手にしない。
  一人称の泡の中の見え方は `hud.gd` の `FP_*` と、オプション "fp_thick" / "fp_hole"。
  指の移動量は自分で覚えた位置の差で測る。**`InputEventScreenDrag.relative` は使わない** (ブラウザ版は指が 2 本あると、もう片方の指との差が入る)。

## 確認のしかた
- 文法チェック: `godot --headless --path . --check-only --script res://scripts/<file>.gd` (生成テストだけでは文法エラーが出ないことがある)
- 英訳の抜け: `godot --headless --path . --script res://scripts/lang_check.gd` (MISSING / UNUSED / FORMAT / OXYGEN / CATALOG が 0 になるまで直す)。英語の画面確認は `godot --path . -- --playtest=lang --shotdir=DIR`
- ランダム生成の検証: `godot --headless --path . -- --gentest=300`
- 自動プレイテスト (ウィンドウが必要): `godot --path . -- --playtest` (全体, 約10分) / `--playtest=new` (最新の追加分。約1分半)。`--speed=2` を付けると 2 倍の速さで流せる (半分の時間。経過時間を実時間で測る項目だけは誤差で落ちることがある)
- ブラウザ版: `godot --headless --path . --export-release "Web" build/web/index.html` で書き出し、
  `python -m http.server 8060 --directory build/web` で http://127.0.0.1:8060 を開く (file:// では動かない)。
  ブラウザ版は Compatibility 描画 (1 物体あたりの光の数に上限 → `level.gd` の `_multi` で床・壁を区切っている。灯りの数にも上限があり、見る向きで近くの灯りが抜けて暗くなるため、`level.gd` の `_update_light_budget` が近い灯り (グループ `scene_light`) だけを点ける。灯りを足すときは `scene_light` に入れる。確認は `--rendering-method gl_compatibility` で `--playtest=new --only=lights`)・
  スレッドなし (`sfx.gd` の BGM は本スレッドで作る)・ESC はブラウザがマウス固定の解除に使う (`main.gd` の `_web_pointer_check`)。
  `OS.has_feature("web")` で分岐する。モデルはドラッグ&ドロップで `user://skins` に取り込む (`skin_loader.gd` の `import_dropped`)。
- テストの書き方は `scripts/main.gd` の `_playtest_*` 関数を参照。`--shotdir=DIR` でスクリーンショットを保存できる。
  - 追加のたびに `_playtest_batchN` を作り (いまの最新は batch33)、`--playtest=new` をそれに向ける。それまでのものは `prev` / `prev2` / … に 1 つずつずらす (`main.gd` の `_ready` の分岐。`開発メモ.txt` の説明も合わせる)。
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
