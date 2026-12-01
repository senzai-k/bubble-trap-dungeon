extends RefCounted
# 言語の切り替え (日本語 ⇔ 英語)。タイトル / ポーズ画面の L キーで切り替わり、settings.cfg に保存される。
#
# しくみ: ゲーム内の文はすべて日本語のまま書き、下の EN 表 (日本語 → 英語) を Godot の翻訳に登録する。
#  ・Label / Label3D に入れた文は、表にあれば自動で英語になる (切り替えた瞬間に表示も変わる)。
#  ・"%d" などで組み立てる文は、組み立てる前の型を tr() で訳してから % する。
#      例: tr("泡の繭の膜がたわんだ! あと %d 回!") % hp
#  ・static 関数の中では tr() が使えないので Lang.t() を使う。
#  ・文を追加・変更したら EN にも英訳を足す。抜けは次のコマンドで確認できる:
#      godot --headless --path . --script res://scripts/lang_check.gd
#
# 日本語のときは英語の翻訳を外しておく (Godot は見つからない文を英語の翻訳で代用してしまうため)。

const SETTINGS_PATH := "user://settings.cfg"
const Wording = preload("res://scripts/wording.gd")
const Book = preload("res://scripts/line_book.gd")

static var lang := "ja"
static var oxygen := false     # ゲージの呼び方が「酸素」(wording.gd の文に差し替える)
static var _current: Translation = null    # いま登録している翻訳 (候補の選び直しに使う)


# 起動時に呼ぶ。load_saved = false (自動テストなど) のときは日本語にする
static func setup(load_saved: bool) -> void:
	var want := "ja"
	oxygen = false
	if load_saved:
		var cf := ConfigFile.new()
		if cf.load(SETTINGS_PATH) == OK:
			want = String(cf.get_value("general", "lang", "ja"))
	set_lang(want)


static func set_lang(l: String) -> void:
	lang = "en" if l == "en" else "ja"
	_apply()


static func set_oxygen(on: bool) -> void:
	if on == oxygen:
		return
	oxygen = on
	_apply()


# いまの言語と呼び方に合わせて、翻訳を登録し直す
static func _apply() -> void:
	# 前に登録した翻訳をすべて外す (タイトルへ戻ってスクリプトが読み直されても重ならないように)
	for code in ["en", "ja"]:
		var old: Translation = TranslationServer.get_translation_object(code)
		while old != null:
			TranslationServer.remove_translation(old)
			old = TranslationServer.get_translation_object(code)
	var table := {}
	if lang == "en":
		# 「…」は日本語の字形 (真ん中の点) になるので、英語では "..." にする
		for k in EN:
			table[k] = String(EN[k]).replace("…", "...")
	if oxygen:
		var col := 1 if lang == "en" else 0
		for k in Wording.OXY:
			table[k] = String(Wording.OXY[k][col]).replace("…", "..." if lang == "en" else "…")
	# 自分で書き換えた文 (オプションの「セリフの変更」) は、いちばん上に重ねる
	var mine: Dictionary = Book.over[lang]
	for k in mine:
		table[k] = String(mine[k][0])
	_current = null
	if not table.is_empty():
		var tr_new := Translation.new()
		tr_new.locale = lang
		for k in table:
			tr_new.add_message(k, table[k])
		TranslationServer.add_translation(tr_new)
		_current = tr_new
		reroll()
	TranslationServer.set_locale(lang)
	# 言語が同じまま呼び方だけ変わったときも、画面の文字を作り直させる
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		tree.root.propagate_notification(Node.NOTIFICATION_TRANSLATION_CHANGED)


# セリフを書き換えたあとに、画面の文を作り直す
static func refresh() -> void:
	_apply()


# 候補が2つ以上ある文を、どれかに選び直す (メッセージを出すたびに呼ぶ)
static func reroll() -> void:
	if _current == null:
		return
	var mine: Dictionary = Book.over[lang]
	for k in mine:
		var c: Array = mine[k]
		if c.size() > 1:
			_current.add_message(k, String(c[randi() % c.size()]))


# 書き換える前の、いまの言語と呼び方での文
static func base_text(k: String) -> String:
	if oxygen and Wording.OXY.has(k):
		return String(Wording.OXY[k][1 if lang == "en" else 0])
	return String(EN.get(k, k)) if lang == "en" else k


static func toggle(save: bool) -> void:
	set_lang("ja" if lang == "en" else "en")
	if save:
		var cf := ConfigFile.new()
		cf.load(SETTINGS_PATH)
		cf.set_value("general", "lang", lang)
		cf.save(SETTINGS_PATH)


static func is_en() -> bool:
	return lang == "en"


static func t(s: String) -> String:
	return String(TranslationServer.translate(s))


# 手足の名前などを訳して並べる (日本語は「・」、英語は「, 」でつなぐ)
static func join(parts: Array) -> String:
	var out: PackedStringArray = []
	for p in parts:
		out.append(t(String(p)))
	return (", " if is_en() else "・").join(out)


const EN := {
	# ---- hud.gd: タイトル / ポーズ / ゲームオーバー / クリア ----
	"泡沫の迷宮": "Bubble Trap Dungeon",
	"〜 Bubble Trap Dungeon 〜": "〜 泡沫の迷宮 〜",
	"シャボン玉の罠だらけの迷宮へようこそ。迷宮の形は入るたびに変わる。\n閉じ込められ、くっつかれ、転がされながら、最深部の「泡の魔女」を目指そう。":
		"Welcome to a dungeon full of bubble traps. Its layout changes every time you enter.\nTrapped, stuck and rolled around, fight your way down to the Bubble Witch in the deepest depths.",
	"ゲーム開始": "Start Game",
	"オプション": "Options",
	"ギャラリー : 泡と罠を自由に見学・体験できる部屋 (ゲームオーバーなし)": "Gallery : freely view and try out the bubbles and traps (no game over)",
	"L : English": "L : 日本語",
	"W A S D : 移動      マウス : 視点      左クリック : 針を投げる (シャボン玉を割る)\nSPACE : ジャンプ      SHIFT : ダッシュ      E : 調べる      Q : 泡除けの護符\nV : 一人称 / 三人称      ホイール : ズーム      ESC : ポーズ      M : 音のON/OFF      F11 : フルスクリーン":
		"W A S D : Move      Mouse : Look      Left click : Throw a needle (pops bubbles)\nSPACE : Jump      SHIFT : Dash      E : Interact      Q : Bubbleward Charm\nV : First / third person      Wheel : Zoom      ESC : Pause      M : Sound on/off      F11 : Fullscreen",
	"【シャボン玉の色】 透明:閉じ込め  水色:手錠・足かせ  青:鈍足  ピンク:混乱  緑:浮遊  白:泡視界  紫:縮小  クリーム:粘着  藤色:催眠\nオレンジ:帰還 (時間内に割らないと灯火へ戻される)  黄:弾力 (弾き飛ばす)  赤:しゃっくり  黒:暗闇  桜色:泡魅了 (包まれると気力の減りが速い)  虹:何かが起こる\n金の縞のシャボン玉は針で割れない!":
		"[Bubble colors]  Clear: Trapped   Light blue: Cuffs & shackles   Blue: Slow   Pink: Confused   Green: Float\nWhite: Bubble Vision   Purple: Shrunk   Cream: Sticky   Lavender: Hypnosis   Red: Hiccups   Black: Darkness\nOrange: Return (pop it in time or you're carried back to the lantern)   Yellow: Bounce (knocks you flying)\nCherry pink: Allure (your spirit drains faster while trapped)   Rainbow: Something happens\nGold-striped bubbles can't be popped by needles!",
	"ポーズ": "PAUSED",
	"ゲームに戻る (ESC)": "Resume (ESC)",
	"この層をやり直す (R)": "Restart this floor (R)",
	"タイトルへ戻る (T)": "Back to title (T)",

	# ---- オプション画面 ----
	"泡がくっついている時間 (秒)": "Bubble stick time (sec)",
	"0 = 泡ごとの標準の時間   999 = 消えない\n(手錠・足かせ、鈍足・混乱などの状態異常)": "0 = each bubble's normal time   999 = never wears off\n(cuffs & shackles, and effects like Slowed or Confused)",
	"ラスボス (泡の魔女) の強さ": "Final boss (Bubble Witch)",
	"やさしい": "Easy",
	"ふつう": "Normal",
	"むずかしい": "Hard",
	"攻撃の間隔・追いかけてくる泡の数・体力が変わる": "Changes her attack pace, chasing bubbles and HP",
	"敵の数": "Enemies",
	"少ない": "Few",
	"多い": "Many",
	"とても多い": "Lots",
	"次に作られる層から反映 (ランダムの層)": "Applies from the next floor generated (random floors)",
	"罠の数": "Traps",
	"シャボン玉の膜のかたさ": "Bubble film toughness",
	"やわらかい": "Soft",
	"かたい": "Tough",
	"とてもかたい": "Very tough",
	"閉じ込められたとき、割るのに必要な連打の数": "How much mashing it takes to pop a bubble you're trapped in",
	"キャラクター変更 (K)": "Change character (K)",
	"※ ギャラリーでは C キーで、体についた泡をいつでもぜんぶ解除できる": "* In the Gallery, press C at any time to clear every bubble stuck to you",
	"もどる (ESC)": "Back (ESC)",
	"● %s  (消えない)": "● %s  (never wears off)",
	"体についた泡をぜんぶはじいた! (C : 泡を全解除)": "Popped every bubble stuck to you! (C : clear all bubbles)",
	"体に泡はついていない。(C : 泡を全解除)": "No bubbles are stuck to you. (C : clear all bubbles)",
	"両手両足がぜんぶ泡に包まれた! (次に泡を受けると、全身を包み込まれてしまう…)": "All four limbs are wrapped in bubbles! (One more bubble and your whole body will be engulfed…)",
	"迷宮の種: %d   (この層: %s)": "Dungeon seed: %d   (this floor: %s)",
	"泡に囚われてしまった…": "Captured by the bubbles…",
	"すべての灯が消えた…": "All your flames have gone out…",
	"気力が尽き、胸の灯がひとつ消えた…  (残りの灯 %d)": "Your spirit ran out, and one of the flames in your heart went out…  (Flames left: %d)",
	"シャボン玉の中でぷかぷかと漂いつづける…  迷宮はまた姿を変えてしまった。": "You drift on and on inside the bubble…  The dungeon has changed its shape again.",
	"クリック または Enter : 灯火からやり直す": "Click or Enter : Continue from the lantern",
	"クリック または Enter : 迷宮の入口からやり直す": "Click or Enter : Start over from the dungeon entrance",
	"泡の魔女を打ち破り、迷宮のシャボン玉はすべてはじけて消えた。": "You defeated the Bubble Witch, and every bubble in the dungeon popped and vanished.",
	"Enter : タイトルへ戻る": "Enter : Back to title",

	# ---- hud.gd: プレイ中の表示 ----
	"気力": "Spirit",
	"灯": "Flames",
	"かけら %d/3": "Shards %d/3",
	"針": "Needles",
	"虹のしずく × %d": "Rainbow Drops × %d",
	"泡除けの護符 × %d  [Q]": "Bubbleward Charms × %d  [Q]",
	"層の異変": "Floor anomaly",
	"ガチャガチャ!  SPACE / クリック / 移動キー 連打で脱出!": "Struggle!  Mash SPACE / click / move keys to break free!",
	"ころころ… シャボン玉ごと運ばれている!": "Roll, roll… you're being carried off, bubble and all!",
	"あと %.1f 秒で魔女に吸い込まれる! 連打で割れ!": "%.1f s until the witch draws you in! Mash to pop it!",
	"あと %.1f 秒で灯火まで戻される! 連打で割れ!": "%.1f s until you're carried back to the lantern! Mash to pop it!",
	"● 閉じ込め中!  気力が減っていく…": "● Trapped!  Your spirit is draining…",
	"  (足の泡玉: 歩くだけ)": "  (foot bubbles: walk only)",
	"  (泡のグローブ: 針不可)": "  (bubble gloves: no needles)",
	"● 泡の手錠・足かせ: %s%s": "● Bubble cuffs & shackles: %s%s",
	"● %s  (この層の間ずっと)": "● %s  (for this whole floor)",
	"● %s  %d秒": "● %s  %ds",
	"● 泡除け中": "● Bubble-warded",
	"◆ 散弾針  %d秒": "◆ Spread Needles  %ds",
	"◆ 泡の盾 × %d": "◆ Bubble Shield × %d",
	"WASD 移動 / マウス 視点 / クリック 針 / SPACE ジャンプ / SHIFT ダッシュ / E 調べる / Q 護符 / V 視点切替 / ホイール ズーム / ESC ポーズ / F1 撮影":
		"WASD Move / Mouse Look / Click Needle / SPACE Jump / SHIFT Dash / E Interact / Q Charm / V View / Wheel Zoom / ESC Pause / F1 Photo",

	# ---- player.gd ----
	"右手": "Right hand",
	"左手": "Left hand",
	"右足": "Right foot",
	"左足": "Left foot",
	"鈍足": "Slow",
	"混乱": "Confused",
	"浮遊": "Float",
	"泡視界": "Bubble Vision",
	"縮小": "Shrunk",
	"しゃっくり": "Hiccups",
	"暗闇": "Darkness",
	"泡魅了": "Bubble Allure",
	"粘着": "Sticky",
	"催眠": "Hypnosis",
	"昏睡 (動けない)": "Stupor (can't move)",
	"青い泡がまとわりつく… 体が重い!【鈍足】": "Blue bubbles cling to you… your body feels heavy! [Slow]",
	"ピンクの泡がはじけた… 方向感覚がおかしい!【混乱】": "A pink bubble popped… your sense of direction is all wrong! [Confused]",
	"緑の泡に包まれて体がふわりと浮いた… 足もとがふわふわ滑る!【浮遊】": "Wrapped in green bubbles, you drift up softly… you slide around as you float! [Float]",
	"体がふわふわ浮いていて踏ん張れない… ダッシュできない!": "You're floating and can't get any footing… you can't dash!",
	"頭がシャボン玉にすっぽり覆われた!【泡視界】": "Your head is completely covered by a bubble! [Bubble Vision]",
	"赤い泡を吸いこんだ… ひっく! 勝手に体が跳ねる!【しゃっくり】": "You breathed in a red bubble… hic! You keep hopping on your own! [Hiccups]",
	"黒い泡がはじけて、あたりが真っ暗に!【暗闇】": "A black bubble popped and everything went dark! [Darkness]",
	"甘い香りの泡… 頭がぼうっとする… シャボン玉に包まれると気力がどんどん減る!【泡魅了】": "A sweet-scented bubble… your head feels fuzzy… getting trapped in a bubble will drain your spirit fast! [Bubble Allure]",
	"とろりとした泡が手足と体にぺたりと貼りついた… ダッシュもジャンプも鈍い!【粘着】": "Gooey foam is stuck all over your arms, legs and body… dashing and jumping are sluggish! [Sticky]",
	"藤色の泡がはじけて、まぶたが重い… 閉じ込められると抜け出しにくい!【催眠】": "A lavender bubble popped and your eyelids grow heavy… it'll be hard to break free if you're trapped! [Hypnosis]",
	"催眠ガスを吸いこんでしまった… 体が動かない…!【昏睡】": "You breathed in hypnotic gas… you can't move…! [Stupor]",
	"一人称視点に切り替えた (V で戻す)": "Switched to first-person view (V to switch back)",
	"三人称視点に切り替えた (V で一人称)": "Switched to third-person view (V for first-person)",
	"床に残った泡の膜を踏んでしまった… ねばねばが足にからみつく!【粘着】": "You stepped on leftover foam… the goo clings to your feet! [Sticky]",
	"泡の盾がシャボン玉をはじき返した!": "Your Bubble Shield deflected the bubble!",
	"(盾が消えた)": "(the shield is gone)",
	"着地した足が泡の膜でねばっと床にくっつく…!": "Your feet land and stick to the floor with goo…!",
	"両足が大きな泡玉に包まれている… ジャンプできない!": "Both feet are wrapped in big bubbles… you can't jump!",
	"両足の泡玉を引きずっていて、ダッシュできない!": "You're dragging bubbles on both feet, so you can't dash!",
	"坂の上では踏ん張りがきかず、ダッシュできない!": "You can't get your footing on the slope, so you can't dash!",
	"泡沼の泡が手足にまとわりつく…": "Foam from the bog clings to your limbs…",
	"両手が泡のグローブに包まれていて、針をつかめない!": "Your hands are wrapped in bubble gloves, so you can't grab a needle!",
	"泡除けの護符が輝き、シャボン玉がはじけ飛んだ!": "The Bubbleward Charm shone and the bubble burst apart!",
	"護符を持っていない!": "You don't have a charm!",
	"パチンッ! シャボン玉を割って脱出した!": "Pop! You burst the bubble and broke free!",
	"シャボン玉が止まった! 連打で割って脱出しよう!": "The bubble stopped! Mash to pop it and escape!",
	"オレンジの泡に包まれた! 魔女の方へ吸い寄せられていく…!": "Wrapped in an orange bubble! You're being drawn toward the witch…!",
	"オレンジの泡に包まれた! 早く割らないと灯火まで運び戻される!": "Wrapped in an orange bubble! Pop it fast or you'll be carried back to the lantern!",
	"ぼよよんっ! 弾むシャボン玉に弾き飛ばされた!": "Boing! A bouncy bubble knocked you flying!",
	"虹色のシャボン玉… 何が起こるかはお楽しみ!": "A rainbow bubble… what happens is a surprise!",
	"ぷるんっ… シャボン玉に閉じ込められた!": "Blub… you're trapped in a bubble!",
	"(泡魅了で気力の減りが速い!)": "(Allure: your spirit drains faster!)",
	"(催眠でもがく力が抜けていく…)": "(Hypnosis: your strength to struggle is fading…)",
	"泡が重なって、シャボン玉の膜が厚くなった…!": "More bubbles piled on, and the bubble's film got thicker…!",
	"両手両足の泡がふくらんで… 全身を包み込んでしまった!": "The bubbles on your hands and feet swelled… and wrapped up your whole body!",
	"泡が手足にくっついた!": "Bubbles stuck to your limbs!",
	"【%sに泡の%s】": " [%s caught in bubble %s]",
	"手錠": "cuffs",
	"足かせ": "shackles",
	"手錠と足かせ": "cuffs & shackles",
	"両足が大きな泡玉に包まれた! 引きずって歩くことしかできない (ジャンプ・ダッシュ不可)": "Both feet are wrapped in big bubbles! You can only drag yourself along (no jumping or dashing)",
	"両手が泡のグローブに包まれた! 針が投げられない!": "Both hands are wrapped in bubble gloves! You can't throw needles!",
	"泡の呪いを受けた!": "You've been cursed by a bubble!",

	# ---- main.gd ----
	"泡の霧": "Bubble Fog",
	"細かな泡が霧のように立ちこめて、見通しが悪い…": "Fine bubbles hang in the air like fog, and it's hard to see…",
	"甘い泡の香り": "Sweet Bubble Scent",
	"甘い香りが満ちている… この層にいる間はずっと【泡魅了】(閉じ込められると気力の減りが速い)": "A sweet scent fills the air… [Bubble Allure] for as long as you're on this floor (your spirit drains faster when trapped)",
	"まどろみの泡": "Drowsy Bubbles",
	"眠気を誘う泡の香り… この層にいる間はずっと【催眠】(閉じ込められると連打ゲージの戻りが速い)": "A drowsy bubble scent… [Hypnosis] for as long as you're on this floor (the struggle gauge slips back faster when trapped)",
	"泡の雨": "Bubble Rain",
	"天井からときどき大きなシャボン玉が降ってくる! 床の桃色の輪に注意": "Big bubbles sometimes fall from the ceiling! Watch for pink rings on the floor",
	"石けんの床": "Soapy Floors",
	"床一面に石けん水が流れている… どこもつるつる滑る!": "Soapy water covers every floor… everything is slippery!",
	"湿った空気": "Damp Air",
	"空気が湿って針がふやける… 針が戻ってくるのが遅い": "The damp air softens your needles… they come back more slowly",
	"ギャラリー": "Gallery",
	"(ギャラリー: 力尽きない。スタート横の紫の光、または倒すと出る魔法陣でギャラリーへ戻れる)": "(Gallery: you can't be defeated. Return through the purple light next to the start, or the magic circle that appears when you win)",
	"ギャラリーに戻ってきた。": "Back in the Gallery.",
	"ギャラリーへ戻る": "Back to Gallery",
	"前回のキャラクターを読み込めませんでした: ": "Couldn't load your last character: ",
	"K : キャラクター変更   【 %s 】  (%d / %d)": "K : Change character   [ %s ]  (%d / %d)",
	"K : キャラクター変更   【 標準 】   ※ skins フォルダに MMD (.pmx) / VRM / glb を入れると選べます": "K : Change character   [ Default ]   * Put MMD (.pmx) / VRM / glb models in the skins folder to choose them",
	"モデルが見つかりません。次のフォルダに入れてください: ": "No models found. Put them in this folder: ",
	"読み込み中… ": "Loading… ",
	"読み込めませんでした: ": "Couldn't load: ",
	"K : キャラクター変更   【 標準 】   ※ MMD (.pmx のフォルダ) / VRM / glb をこの画面にドラッグ&ドロップすると使えます": "K : Change character   [ Default ]   * Drag & drop an MMD (.pmx folder) / VRM / glb model onto this screen to use it",
	"Delete : このモデルを消す": "Delete : Remove this model",
	"モデル (.pmx / .vrm / .glb) が見つかりませんでした": "No model (.pmx / .vrm / .glb) was found",
	"モデルを追加しました。タイトルかポーズ画面の K で選べます": "Model added. Choose it with K on the title or pause screen",
	"モデルを消しました: %s": "Removed model: %s",
	"zip を開けませんでした": "Couldn't open the zip",
	"zip の中に読めないファイルがありました。うまく表示されないときは、zip を展開してフォルダごとドロップしてください": "Some files in the zip couldn't be read. If the model looks wrong, unzip it and drop the whole folder instead",
	"《層の異変: %s》 %s": "《Floor anomaly: %s》 %s",
	"帰還の泡はふわふわと漂い… 灯火のところまで運び戻されてしまった!": "The return bubble drifted along… and carried you all the way back to the lantern!",
	"ギャラリーでは力尽きない… 気力が満タンに戻った。": "You can't be defeated in the Gallery… your spirit is back to full.",
	"灯火のかけらが3つそろった! 胸の灯が1つ増えた (残りの灯 %d)": "Three Flame Shards! The flames in your heart grew by one (Flames: %d)",
	"灯火のかけらが3つそろった! (灯はもういっぱい… 気力が回復した)": "Three Flame Shards! (Your flames are already full… spirit restored instead)",
	"「灯火のかけら」を手に入れた! (%d / 3)  3つ集めると灯が1つ増える。": "Got a Flame Shard! (%d / 3)  Collect 3 for one more flame.",
	"灯火の力で目を覚ました。もう一度挑もう!  (残りの灯 %d)": "The lantern's power woke you up. Try again!  (Flames left: %d)",
	"泡の魔女「そんな… わたしのシャボンが…!」  魔女は無数の泡になってはじけた!": "Bubble Witch: “No… my bubbles…!”  The witch burst into countless bubbles!",
	"S  シャボン玉マスター": "S  Bubble Master",
	"A  泡まみれの冒険者": "A  Bubble-Soaked Adventurer",
	"B  シャボン玉のお気に入り": "B  The Bubbles' Favorite",
	"クリアタイム   %d分 %02d秒\n閉じ込められた回数   %d 回\n自力で脱出した回数   %d 回\n割ったシャボン玉   %d 個\n倒した敵   %d 体\n力尽きた回数   %d 回\n迷宮の種   %d\n\nランク :  %s":
		"Clear time   %dm %02ds\nTimes trapped   %d\nTimes you broke free   %d\nBubbles popped   %d\nEnemies defeated   %d\nTimes defeated   %d\nDungeon seed   %d\n\nRank :  %s",

	# ---- levels.gd ----
	"ギャラリー 泡と罠の見学室": "Gallery: Bubble & Trap Exhibit",
	"ここはギャラリー。泡や罠に自由にさわって体験できる (力尽きても気力が満タンに戻る)。C で体についた泡をぜんぶ解除。ESC → T でタイトルへ。": "This is the Gallery. Touch and try out the bubbles and traps freely (if your spirit runs out, it refills). C clears every bubble stuck to you. ESC → T returns to the title.",
	"第1層 泡立ちの回廊": "Floor 1: The Foaming Corridors",
	"長い坂を転がるシャボン玉、色のちがう石畳、天井にひそむ泡… 足元にも頭上にも気をつけて進もう。": "Bubbles rolling down long slopes, oddly colored flagstones, bubbles lurking on the ceiling… watch your feet and your head.",
	"第2層 シャボンの庭園": "Floor 2: The Soap Garden",
	"泡だまりの上のアスレチック、背後から迫る巨大シャボン、壁の送風機。オレンジの泡は灯火へ連れ戻す!": "Obstacle courses over bubble pools, giant bubbles closing in from behind, fans on the walls. Orange bubbles carry you back to the lantern!",
	"中層 シャボンガニの浮き島": "Mid-Floor: Soap Crab Island",
	"泡だまりに浮かぶ石けんの島。弾き飛ばされたら泡の底へ真っ逆さまだ!": "A soap island floating on a bubble pool. Get knocked off and you'll plunge into the foam!",
	"中層 泡クラゲの女王の浮島": "Mid-Floor: The Jelly Queen's Isles",
	"泡だまりに浮かぶ石の浮島。頭上から女王が見下ろしている…": "Stone isles floating on a bubble pool. The queen gazes down from above…",
	"中層 泡ゴーレムの機関室": "Mid-Floor: The Bubble Golem's Engine Room",
	"泡の大砲が並ぶ機械じかけの広間。泡のかたまりでできた巨人が眠っている… 正面は固い、回り込め!": "A mechanical hall lined with bubble cannons. A giant made of foam lies dormant… its front is hard, so get around behind it!",
	"中層 泡ドラゴンの巣": "Mid-Floor: The Bubble Dragon's Nest",
	"天井の高い大きな洞穴。床のあちこちから泡が噴き出している… 巣の主が眠っているようだ。": "A huge, high-ceilinged cavern. Bubbles gush up all over the floor… the master of the nest seems to be asleep.",
	"第3層 虹泡の深層": "Floor 3: The Rainbow Depths",
	"あらゆる泡の罠が待ち受ける最深部。虹のしずくは2つ。細い橋では黄色い泡に注意!": "The depths, where every kind of bubble trap awaits. You'll need two Rainbow Drops. Watch out for yellow bubbles on the narrow bridges!",
	"最深部 泡の魔女の間": "Deepest Floor: The Bubble Witch's Chamber",
	"泡の魔女が待っている。魔女の金の泡は割れない! オレンジの泡に包まれると魔女に吸い寄せられる!": "The Bubble Witch awaits. Her gold bubbles can't be popped! Get caught in an orange bubble and you'll be drawn to her!",

	# ---- gallery.gd / gallery_button.gd ----
	"泡スライム": "Bubble Slime",
	"シャボン魔導士": "Soap Mage",
	"泡吹き蟹": "Bubble Crab",
	"子ガニ": "Baby Crab",
	"泡クラゲ": "Bubble Jelly",
	"泡コウモリ": "Bubble Bat",
	"泡の竜巻": "Bubble Tornado",
	"シャボンの妖精": "Soap Fairy",
	"中ボス\nシャボンガニ (特大)": "Midboss\nGiant Soap Crab",
	"中ボス\n泡クラゲの女王": "Midboss\nBubble Jelly Queen",
	"中ボス\n泡ゴーレム": "Midboss\nBubble Golem",
	"中ボス\n泡ドラゴン": "Midboss\nBubble Dragon",
	"ラスボス\n泡の魔女": "Final Boss\nBubble Witch",
	"透明の泡\n閉じ込め (連打で割って脱出)": "Clear bubble\nTraps you (mash to pop it and escape)",
	"水色の泡\n泡の手錠・足かせ": "Light blue bubble\nBubble cuffs & shackles",
	"青い泡\n鈍足": "Blue bubble\nSlow",
	"ピンクの泡\n混乱 (操作が逆さま)": "Pink bubble\nConfused (controls reversed)",
	"緑の泡\n浮遊": "Green bubble\nFloat",
	"白い泡\n泡視界": "White bubble\nBubble Vision",
	"赤い泡\nしゃっくり": "Red bubble\nHiccups",
	"黒い泡\n暗闇": "Black bubble\nDarkness",
	"桜色の泡\n泡魅了 (閉じ込められると気力の減りが速い)": "Cherry pink bubble\nBubble Allure (spirit drains faster when trapped)",
	"クリーム色の泡\n粘着 (ダッシュ・ジャンプが鈍い)": "Cream bubble\nSticky (sluggish dash and jump)",
	"藤色の泡\n催眠 (閉じ込められると抜けにくい)": "Lavender bubble\nHypnosis (harder to escape when trapped)",
	"オレンジの泡\n帰還 (割らないと灯火へ戻される)": "Orange bubble\nReturn (pop it or you're sent back to the lantern)",
	"黄色の泡\n弾力 (弾き飛ばされる)": "Yellow bubble\nBounce (knocks you flying)",
	"虹色の泡\n何かが起こる": "Rainbow bubble\nSomething happens",
	"見本の泡 その1\n触れるとその泡の効果を受ける (針で割っても少しすると元に戻る)": "Sample Bubbles 1\nTouch one to get its effect (popped ones come back after a while)",
	"見本の泡 その2\n宝箱とミミック・清めの泉": "Sample bubbles 2\nChests, a mimic and a Cleansing Spring",
	"床の罠": "Floor traps",
	"頭上と宙の罠": "Overhead and midair traps",
	"床の地形と風": "Terrain and wind",
	"転がるシャボン玉の坂\n坂の上から大きなシャボン玉が次々に転がってくる。左右のくぼみが安全地帯。坂ではダッシュできない":
		"Rolling Bubble Slope\nBig bubbles keep rolling down from the top. The alcoves on both sides are safe. You can't dash on the slope",
	"アスレチック\n沈む足場 (苔の色) と動く足場。落ちると泡だまりから運び戻される":
		"Obstacle Course\nSinking platforms (moss-colored) and moving platforms. Fall off and the bubble pool carries you back",
	"跳ねるシャボン玉\n乗るとぼよんと跳ねる。跳ねる瞬間に SPACE でもっと高く":
		"Bouncy Bubbles\nLand on one to bounce. Press SPACE as you bounce to go even higher",
	"追跡の間\nまん中に入ると泡の繭に包まれる。自分の足あとを追うシャボン玉に追いつかれると、部屋の外へ転がし出される。ときどき泡があふれる (高いブロックへ)":
		"Chase Chamber\nStep into the middle and a bubble cocoon seals the room. A bubble follows your footsteps, and if it catches you, you're rolled out of the room. Foam floods in now and then (climb the high blocks)",
	"分岐路\nボタンを踏むとその道の膜が開く (宝箱か罠)。片方を開けると、もう片方は閉ざされる":
		"Forked Path\nStep on a button to open that path's film (treasure or a trap). Open one and the other seals shut",
	"細い橋\n両側の大砲から弾むシャボン玉。当たると弾かれて落ちる":
		"Narrow Bridge\nCannons on both sides fire bouncy bubbles. Get hit and you'll be knocked off",
	"風の渡り廊下\nランプが黄色に点滅したら風が来る。緑の「風よけの泡」の中は安全":
		"Windy Walkway\nWhen the lamp blinks yellow, the wind is coming. You're safe inside the green windbreak bubbles",
	"狭い通路\n入ると後ろから巨大なシャボン玉が転がってくる。止まるな!":
		"Narrow Corridor\nStep in and a giant bubble rolls after you. Don't stop!",
	"泡の林\n泡の柱に触れると、その色の効果を受ける。金の縞の柱は割れない":
		"Bubble Grove\nTouch a bubble pillar to get its color's effect. Gold-striped pillars can't be popped",
	"泡噴出孔\n吸い寄せてから泡の柱を噴き上げる": "Bubble Vent\nPulls you in, then shoots up a pillar of bubbles",
	"天井の泡噴出孔": "Ceiling Bubble Vent",
	"感圧板\n踏むと泡がふくらむ / 追いかけてくる": "Pressure Plate\nStep on it and a bubble swells up / chases you",
	"隠しスイッチ\n1枚だけ色がほんのり違う石畳": "Hidden Switch\nThe one flagstone with a slightly different color",
	"落とし穴\n少し暗い石畳": "Pitfall\nA slightly darker flagstone",
	"天井の待ち伏せシャボン\n真下を通ると落ちてくる": "Ceiling Ambush Bubble\nDrops when you pass underneath",
	"巡回する大シャボン": "Patrolling Big Bubble",
	"シャボン膜の輪っか\n膜を針で割ってからくぐる": "Soap Film Hoop\nPop the film with a needle, then go through",
	"泡砲台\n光ったら撃ってくる。針で詰まらせられる": "Bubble Turret\nFires when it glows. A needle can clog it",
	"シャボン花\n乗ると開いて包む。ときどき泡をばら撒く": "Bubble Flower\nOpens and wraps you up if you step on it. Scatters bubbles now and then",
	"泡の繭\n近づくとドームに閉じ込める (針で4回)": "Bubble Cocoon\nTraps you in a dome when you get close (4 needle hits)",
	"泡の竜巻\n走れば振り切れる。針4回で散る": "Bubble Tornado\nRun to shake it off. 4 needle hits scatter it",
	"石けん床 (つるつる滑る)": "Soap Floor (very slippery)",
	"泡沼\n立っていると手足に泡がまとわりつく": "Foam Bog\nStand in it and foam clings to your limbs",
	"泡だまり\n落ちると運び戻される": "Bubble Pool\nFall in and you're carried back",
	"送風機\n穴の方へ押し流す": "Fan\nBlows you toward the pits",
	"宝箱": "Treasure Chest",
	"ミミック\nふたの隙間から泡が漏れている": "Mimic\nBubbles leak from the gap under its lid",
	"気力の薬": "Spirit Potion",
	"泡除けの灯火 (復活地点)": "Warding Lantern (respawn point)",
	"おかたづけ\n(呼んだ敵をみんな消す)": "Clean Up\n(removes all summoned enemies)",
	"ロビーへ戻る": "Back to Lobby",
	"敵の部屋\nはじめは誰もいない。南の壁ぎわのボタンを踏むと、上に書かれた敵が出てくる。\n乗ったまま E でもう1体… 押せば押すほど出てくる":
		"Enemy Room\nEmpty at first. Step on a button along the south wall and the enemy named above it appears.\nPress E while standing on it for one more… the more you press, the more appear",
	"ボスの間\n光に触れると、その中ボス / ラスボスの本来の戦いの場へ移動する\n(向こうでも力尽きない。スタート横の光か、倒すと出る魔法陣で戻ってこられる)":
		"Boss Hall\nTouch a light to travel to that midboss / final boss's real arena\n(You can't be defeated there either. Come back through the light next to the start, or the magic circle that appears when you win)",
	"敵の部屋へ": "To Enemy Room",
	"ボスの間へ": "To Boss Hall",
	"%s\n(いま %d 体)": "%s\n(now: %d)",
	"E : もう1体呼ぶ": "E : Summon one more",
	"E : もう一度おかたづけ": "E : Clean up again",

	# ---- level.gd ----
	"落ちた先は泡だまり! シャボン玉に包まれて運び戻される…": "You fell into a bubble pool! Wrapped in a bubble, you're carried back…",
	"風よけの泡\n(中は風が来ない)": "Windbreak Bubble\n(no wind inside)",
	"これ以上は呼べない… (一度に %d 体まで)  「おかたづけ」のボタンで消せる": "Can't summon any more… (up to %d at once)  The Clean Up button clears them",
	"ぱちん! 呼んだ敵 %d 体を泡にして消した。": "Pop! Turned %d summoned enemies into bubbles.",
	"いまは誰もいない。": "There's nobody here right now.",
	"虹の膜が道をふさいでいる… 「虹のしずく」が必要だ": "A rainbow film blocks the way… you need a Rainbow Drop",
	"虹のしずくで膜がはじけ、道が開いた!": "The Rainbow Drop popped the film and opened the way!",

	# ---- ボス・中ボスの名前 ----
	"泡の魔女": "Bubble Witch",
	"泡ドラゴン": "Bubble Dragon",
	"泡ゴーレム": "Bubble Golem",
	"泡クラゲの女王": "Bubble Jelly Queen",
	"シャボンガニ (特大)": "Giant Soap Crab",

	# ---- boss.gd (泡の魔女) ----
	"泡の魔女「ようこそ、わたしのシャボンの間へ… わたしの泡は割れないわよ♪」": "Bubble Witch: “Welcome to my bubble chamber… my bubbles never pop, you know♪”",
	"泡の魔女「泡の柱よ… 道をふさぎなさい。触れたら… ふふ」": "Bubble Witch: “Pillars of bubbles… block the way. And if you touch them… hehe”",
	"泡の魔女「泡の檻よ… 逃げられるかしら?」": "Bubble Witch: “A cage of bubbles… can you escape?”",
	"泡の魔女「大きな泡は好き? 壁で跳ねて、どこまでも追いかけるわよ」": "Bubble Witch: “Do you like big bubbles? This one bounces off the walls and chases you anywhere”",
	"泡の魔女「「「どれが本物か、わかるかしら?」」」": "Bubble Witches: “““Can you tell which one is real?”””",
	"泡の魔女「「「逃げ場はないわ…!」」」  針の効かない幻影に取り囲まれた!": "Bubble Witches: “““There's nowhere to run…!”””  You're surrounded by phantoms that needles can't touch!",
	"泡の魔女「おいで、わたしの可愛い泡たち」": "Bubble Witch: “Come, my lovely bubbles”",
	"泡の魔女「いただきまーす♪」  魔女に気力を吸い取られた! (魔女の体力が少し回復)": "Bubble Witch: “Thanks for the meal♪”  The witch drained your spirit! (She recovered a little health)",
	"泡の魔女「この泡の守りは破れないわ!」  (周りを回る泡の核を割ろう!)": "Bubble Witch: “You can't break my bubble barrier!”  (Pop the bubble cores circling her!)",
	"バリアが砕けた! 魔女が目を回している、今のうちに攻撃だ!": "The barrier shattered! The witch is dizzy. Attack now!",
	"泡の魔女「…やるじゃない。本気で包んであげる!」": "Bubble Witch: “…Not bad. Now I'll wrap you up for real!”",
	"泡の魔女「許さない… 泡の底に沈めてあげる!!」": "Bubble Witch: “Unforgivable… I'll sink you to the bottom of the foam!!”",

	# ---- 中ボス ----
	"泡ドラゴン「グルルル… ブシュウゥゥゥ!!」  巣の主が目を覚ました!": "Bubble Dragon: “Grrrr… FWSHHHH!!”  The master of the nest has awoken!",
	"泡ドラゴンが急降下の構え! 光る輪から離れろ!": "The Bubble Dragon is about to dive! Get away from the glowing ring!",
	"急降下してきた泡ドラゴンの下じきに… 泡に包まれてしまった!": "Pinned under the diving Bubble Dragon… you got wrapped in bubbles!",
	"泡ドラゴンの体当たり! 泡がまとわりついた!": "The Bubble Dragon rammed you! Bubbles cling to you!",
	"泡ドラゴンが舞い上がった! 降りてくるまでは針が届かない!": "The Bubble Dragon took to the air! Needles can't reach it until it lands!",
	"泡ドラゴンが泡のたまごを産み落とした! 何か出てきそうだ…": "The Bubble Dragon laid a bubble egg! Something's about to hatch…",
	"泡ドラゴン「ギュオオオォォ…!!」  ドラゴンの泡のうろこが逆立った!": "Bubble Dragon: “GYOOOOOH…!!”  The dragon's bubble scales bristle!",
	"泡ドラゴン「グルル… ブク……」  ドラゴンは無数のシャボン玉になってはじけた!": "Bubble Dragon: “Grrr… blub……”  The dragon burst into countless bubbles!",
	"泡ゴーレム「ゴゴゴ… ブクブク…」  泡の巨人が動き出した!": "Bubble Golem: “Rumble… blub blub…”  The foam giant has started to move!",
	"ゴーレムが壁にぶつかって、ひざをついた!": "The golem slammed into the wall and fell to its knees!",
	"ゴーレムの泡の体に突き飛ばされ、泡がまとわりついた!": "The golem's foamy body knocked you back, and bubbles cling to you!",
	"泡ゴーレムの体から、泡のスライムがこぼれ落ちた!": "Bubble Slimes spilled out of the Bubble Golem's body!",
	"カキン! 石の仮面に針がはじかれた。背中の核を狙え!": "Clink! The stone mask deflected your needle. Aim for the core on its back!",
	"泡ゴーレム「ゴゴゴゴ…!!」  ゴーレムの泡がふくれ上がった!": "Bubble Golem: “RUMBLE…!!”  The golem's foam is swelling up!",
	"泡ゴーレム「ブク… ブク…」  巨人はただの泡の山になってくずれ落ちた!": "Bubble Golem: “Blub… blub…”  The giant collapsed into a plain heap of foam!",
	"泡クラゲの女王「ポコ… ポコポコ…♪」  女王がゆらりと見下ろしている…": "Bubble Jelly Queen: “Poko… poko poko…♪”  The queen sways, gazing down at you…",
	"女王の触手に絡めとられ、泡で包まれた!": "Caught in the queen's tentacles and wrapped in bubbles!",
	"泡クラゲの女王「ポコポコポコ…」  子クラゲが集まってきた!": "Bubble Jelly Queen: “Poko poko poko…”  Baby jellies are gathering!",
	"女王が急降下してくる!": "The queen is swooping down!",
	"泡クラゲの女王「プルルルルンッ!!」  女王の体が怪しく光り出した!": "Bubble Jelly Queen: “PURURURUN!!”  The queen's body begins to glow ominously!",
	"泡クラゲの女王「ポコ… ポ……」  女王はきらきらと泡になって消えた!": "Bubble Jelly Queen: “Poko… po……”  The queen sparkled away into bubbles!",
	"シャボンガニ (特大)「ブクブクブク…!!」  巨大な蟹がハサミを振り上げた!": "Giant Soap Crab: “Blub blub blub…!!”  The huge crab raises its claws!",
	"シャボンガニ (特大) は急停止して目を回している! 今だ!": "The Giant Soap Crab stopped short and is dizzy! Now's your chance!",
	"突進に弾き飛ばされた!": "The charge knocked you flying!",
	"シャボンガニ (特大)「ブクブクブクッ!」  子分の蟹が集まってきた!": "Giant Soap Crab: “Blub blub blub!”  Its crab minions are gathering!",
	"シャボンガニ (特大)「ブクブクブクブクッ!!!」  甲羅が真っ赤に燃え上がった!": "Giant Soap Crab: “BLUB BLUB BLUB BLUB!!!”  Its shell blazes bright red!",
	"シャボンガニ (特大)「ブク… ブク……」  巨大な蟹は無数の泡になってはじけた!": "Giant Soap Crab: “Blub… blub……”  The huge crab burst into countless bubbles!",

	# ---- 罠・敵 ----
	"巨大なシャボン玉に追いつかれた! 通路の入口まで転がし戻される…": "The giant bubble caught you! You're rolled back to the corridor entrance…",
	"ふう… 巨大シャボン玉から逃げ切った!": "Phew… you outran the giant bubble!",
	"ゴロゴロゴロ… 背後から巨大なシャボン玉が転がってくる! 止まるな!": "Rumble rumble… a giant bubble is rolling up behind you! Don't stop!",
	"E : 宝箱を開ける": "E : Open the chest",
	"ミミックだ! 箱の中からシャボン玉が膨れ上がる…! 離れろ!": "It's a mimic! A bubble is swelling out of the box…! Get away!",
	"「泡除けの護符」を手に入れた! (Q: 閉じ込められたとき即脱出)": "Got a Bubbleward Charm! (Q: escape instantly when trapped)",
	"「散弾針」を手に入れた! 30秒間、針を3本ずつ投げられる!": "Got Spread Needles! Throw 3 needles at a time for 30 seconds!",
	"「泡の盾」を手に入れた! シャボン玉を %d 回はじき返せる。": "Got a Bubble Shield! It can deflect bubbles %d times.",
	"ミミックの吐いた分厚いシャボン玉に閉じ込められた!": "You're trapped in a thick bubble the mimic spat out!",
	"間一髪、ミミックのシャボン玉をかわした!": "Close call! You dodged the mimic's bubble!",
	"ミミックを見破って倒した! 気力の薬を落とした。": "You saw through the mimic and beat it! It dropped a Spirit Potion.",
	"ミミックを見破って倒した!": "You saw through the mimic and beat it!",
	"パチンッ! 泡の繭の膜を突き破った!": "Pop! You broke through the bubble cocoon's film!",
	"泡の繭の膜がたわんだ! あと %d 回!": "The cocoon's film sagged! %d more!",
	"泡の膜が閉じて、シャボン玉のドームに閉じ込められた! 膜を針で %d 回突いて破れ!": "The film closed and you're trapped in a bubble dome! Hit the film with needles %d times to break it!",
	"泡の繭の膜が薄くなって、ぱちんとはじけた…": "The cocoon's film thinned out and popped…",
	"蟹のハサミで泡を手足に塗りつけられた!": "The crab's claws smeared bubbles onto your limbs!",
	"天井から降ってきた大きなシャボン玉に包まれた!": "A big bubble dropped from the ceiling and wrapped you up!",
	"シャボンの妖精の「泡の輪」! 輪がすぼまる前に、切れ目から抜け出せ! (輪の泡を針で割って穴をあけてもいい)": "The Soap Fairy's Bubble Ring! Slip out through the gap before it closes! (Or pop the ring's bubbles with needles to make a hole)",
	"泡の輪がきゅっと閉じて… まん中でひとつの大きなシャボン玉になって包み込まれた!": "The ring squeezed shut… and became one big bubble around you in the middle!",
	"ゴボゴボ… 床のすき間から泡がわき出してきた! 泡だまりの水位が上がる… 高いブロックに乗れ!": "Glub glub… foam is welling up through cracks in the floor! The foam level is rising… get on the high blocks!",
	"あふれた泡に足を取られる…! 高いブロックの上へ!": "The overflowing foam drags at your feet…! Get on top of the high blocks!",
	"あふれた泡に飲み込まれた! 泡だまりの中でシャボン玉に閉じ込められる…": "The overflowing foam swallowed you! You're trapped in a bubble in the pool…",
	"足元のシャボン花がぱっと開いて… 花の中からふくらんだシャボン玉に包まれた!": "The bubble flower underfoot burst open… and a bubble swelling out of it wrapped you up!",
	"カチッ! 膜がはじけて道が開いた… ボタンの横に宝箱が現れた! (当たり)\nもう片方の道の膜は、固く閉ざされてしまった。": "Click! The film popped and the way opened… a treasure chest appeared next to the button! (Lucky)\nThe film on the other path sealed shut.",
	"もう片方の道の膜は、固く閉ざされてしまった。": "The film on the other path sealed shut.",
	"カチッ! 膜がはじけた… と同時に、壁のすき間から追いかけてくる泡があふれ出した! (はずれ)": "Click! The film popped… and at the same moment, chasing bubbles poured out of cracks in the walls! (Unlucky)",
	"カチッ! 膜がはじけた… 頭上にシャボン玉の影が! 走れ! (はずれ)": "Click! The film popped… a bubble's shadow looms overhead! Run! (Unlucky)",
	"カチッ! 膜がはじけた… と思ったら、足元から別の泡の膜がせり上がってきた! (はずれ)": "Click! The film popped… or so you thought, but another bubble film rose up from under your feet! (Unlucky)",
	"カチッ! 膜がはじけた… ボタンの下から泡スライムがわらわら出てきた! (はずれ)": "Click! The film popped… and Bubble Slimes swarmed out from under the button! (Unlucky)",
	"天井から噴き下ろした泡に包まれた!": "A blast of bubbles from the ceiling wrapped you up!",
	"床から噴き上がった泡に包まれた!": "A blast of bubbles from the floor wrapped you up!",
	"輪っかをくぐった瞬間、膜が体を包んでシャボン玉になった!": "The moment you went through the hoop, the film wrapped around you and became a bubble!",
	"オレンジの大シャボン玉に取り込まれた! 早く割らないと灯火まで運び戻される!": "Swallowed by a big orange bubble! Pop it fast or you'll be carried back to the lantern!",
	"漂ってきた大きなシャボン玉に取り込まれた!": "A big drifting bubble swallowed you up!",
	"「虹のしずく」を手に入れた! 虹の膜の扉を開けられる。": "Got a Rainbow Drop! It can open a rainbow film door.",
	"気力は満タンだ (薬はあとで取りに来られる)": "Your spirit is full (you can come back for the potion later)",
	"気力の薬を飲んだ。気力が回復した!": "You drank a Spirit Potion. Spirit restored!",
	"「泡除けの灯火」をともした。力尽きたときはここから再開できる。": "You lit the Warding Lantern. If you're defeated, you'll start again from here.",
	"感圧板から膨らんだ泡のドームに包み込まれた!": "A bubble dome swelled up from the pressure plate and enclosed you!",
	"カチッ… 隠しスイッチだ! 足元からシャボン玉が膨らんで包み込まれた!": "Click… a hidden switch! A bubble swelled up from underfoot and wrapped you up!",
	"転がってきたシャボン玉に巻き込まれた! ころころ… 坂の下まで転がされる!": "Caught up by a rolling bubble! Roll, roll… you're rolled down to the bottom of the slope!",
	"泡スライムがまとわりつき、手足に泡がくっついた!": "A Bubble Slime clung to you and stuck bubbles to your limbs!",
	"泡の竜巻に巻き込まれた! ぐるぐる回されて… シャボン玉に閉じ込められた!": "Caught in the Bubble Tornado! Spun round and round… and trapped in a bubble!",
	"泡の竜巻が散った! …でも、しばらくするとまた渦を巻きそうだ。": "The Bubble Tornado scattered! …but it looks like it'll swirl up again before long.",
	"部屋じゅうが巨大な泡の繭に包まれた! 自分の通った跡をシャボン玉が追いかけてくる… 追いつかれたら部屋の外へ転がし出される! %d 秒耐えろ!":
		"The whole room is sealed in a giant bubble cocoon! A bubble follows the trail you leave… if it catches you, you'll be rolled out of the room! Survive for %d seconds!",
	"追跡の間  残り %d 秒": "Chase Chamber  %d s left",
	"追跡のシャボン玉に追いつかれた! ころころ… シャボン玉ごと部屋の外まで転がし出される!": "The chasing bubble caught you! Roll, roll… you're rolled out of the room, bubble and all!",
	"耐えきった! 泡の繭がはじけた。": "You survived! The bubble cocoon popped.",
	"耐えきった! 泡の繭がはじけて出られるようになった。部屋のまん中にごほうびの宝箱が現れた!": "You survived! The cocoon popped and you can leave. A reward chest appeared in the middle of the room!",

	# ---- skin_loader.gd (キャラクターモデルの読み込み) ----
	"標準": "Default",
	"ファイルを読めませんでした": "Couldn't read the file",
	"glTF の読み込みに失敗しました (エラー %d)": "Failed to load the glTF (error %d)",
	"モデルを組み立てられませんでした": "Couldn't build the model",
	"PMX ファイルではありません (PMD 形式は非対応です。PMXエディタで PMX に変換してください)": "Not a PMX file (PMD isn't supported. Convert it to PMX with PMX Editor)",
	"PMX のヘッダーが壊れています": "The PMX header is broken",
	"未対応の頂点ウェイト形式です (%d)": "Unsupported vertex weight format (%d)",
	"表示できる面がありませんでした": "No visible faces found",
	# ---- 第8弾: 気力の減り (%) / 泡のグローブ / 小さな針 / 巨大泡スライム ----
	"閉じ込め中の気力の減り (%)": "Spirit loss while trapped (%)",
	"100 = ふつう   0 = 減らない   大きいほど速い": "100 = normal   0 = none   higher = faster",
	"いまは、閉じ込められても気力が減らない": "Now: no spirit is lost while trapped",
	"いまは、満タンから約 %d 秒で尽きる": "Now: a full bar runs out in about %d s",
	"両手が泡のグローブに包まれていて、宝箱を開けられない": "Your hands are in bubble gloves. You can't open the chest",
	"泡のグローブがふたの上をつるんと滑った… 宝箱を開けられない!": "Your bubble gloves just slide over the lid… you can't open it!",
	"両手が泡のグローブに包まれていて、灯火のかけらをつかめない": "Your hands are in bubble gloves. You can't grab the Flame Shard",
	"紫の泡で体が縮んでしまった! 針も小さくなって、効きが弱い…【縮小】": "The purple bubble shrank you! Your needles are tiny and weak… [Shrunk]",
	"紫の泡\n縮小 (針が小さくなる)": "Purple bubble\nShrunk (your needles get tiny)",
	"小さな針は、シャボン玉にぷにっと弾かれた… (縮小中はシャボン玉を割れない)": "The tiny needle just boinged off the bubble… (you can't pop bubbles while shrunk)",
	"巨大泡スライム": "Giant Bubble Slime",
	"中ボス\n巨大泡スライム": "Midboss\nGiant Bubble Slime",
	"中層 巨大泡スライムの沼": "Mid-Floor: The Giant Slime's Swamp",
	"ぬるぬるの泡の広間。大きなかたまりに近づくと取り込まれる! 天井の大きな泡は使えそうだ…": "A slippery foam hall. Get close to the huge blob and it swallows you! Those ceiling bubbles look useful…",
	"巨大泡スライム「ぶるぶるっ… ぼちゃぼちゃっ!」  泡沼がばらまかれる! (白い輪が落ちる場所)": "Giant Bubble Slime: “Brrr… splosh splosh!”  It flings foam bogs around! (White rings show where they land)",
	"大泡が金色に光った! 真下に巨大泡スライムがいる。今、針で割れば落とせる!": "A big bubble is glowing gold! The slime is right under it. Pop it now to drop it!",
	"どぱーんっ! 大泡の下じきになって、巨大泡スライムが潰れた! 今だ!": "KA-SPLOOSH! The big bubble flattened the Giant Bubble Slime! Now!",
	"天井の大泡がどっと落ちてきて、包み込まれた!": "A ceiling bubble came crashing down and wrapped you up!",
	"巨大泡スライム「ぽよ… ぷるるるん!」  大きなかたまりが、ゆっくりと身を起こした…": "Giant Bubble Slime: “Boing… blublublub!”  The huge blob slowly rears up…",
	"ずぶぶっ… 巨大泡スライムの中に取り込まれた! (中にいる間も気力は減る)": "Gloop… the Giant Bubble Slime swallowed you! (Your spirit still drains inside)",
	"巨大泡スライム「ぷるっ… ぽこんっ!」  体がちぎれて、小さな泡スライムが生まれた!": "Giant Bubble Slime: “Wobble… plop!”  Bits of it break off into little Bubble Slimes!",
	"べしゃっ! 巨大泡スライムは潰れて動けない。今だ!": "Splat! The Giant Bubble Slime is flattened and can't move. Now!",
	"巨大泡スライム「ぼこ… ぼこぼこぼこっ!」  体の色が変わって、泡立ちはじめた!": "Giant Bubble Slime: “Glub… glubglubglub!”  It changes color and starts to froth!",
	"巨大泡スライム「ぷるる… ぱちんっ!」  大きな体は、たくさんの泡になってはじけた!": "Giant Bubble Slime: “Blubub… POP!”  Its huge body burst into countless bubbles!",
	"● スライムの中!  気力が減っていく…": "● Inside the slime!  Spirit is draining…",
	"● スライムの中!": "● Inside the slime!",
	"● 閉じ込め中!": "● Trapped!",
	"スライムの中でぷかぷか… 連打すると、少し早く吐き出される": "Bobbing inside the slime… mash and it spits you out a bit sooner",
	"泡除けの護符が輝いて、スライムの中から飛び出した!": "The Bubbleward Charm shone and you burst out of the slime!",
	"ぷはっ… シャボン玉に包まれて吐き出された!": "Phwah… it spat you out, wrapped in a bubble!",
	"ぷはっ… シャボン玉に包まれて吐き出された! 体には【%s】の泡が残っている…": "Phwah… it spat you out in a bubble! Some [%s] foam is still on you…",
	# ---- 第10弾: 撮影モード / 出現率 / 累積 / 丸呑み / 巡回の回廊 / 泡風呂 ----
	"巡回の回廊! 大きなシャボン玉が回っている。横のくぼみか床のくぼみに隠れるか、切れ目を見て走り抜けろ!\n(くぼみは、ときどき床が抜ける。赤く光ったら出よう)": "The Patrol Cloister! Big bubbles circle around. Hide in a side nook or a dip in the floor, or run through when there's a gap!\n(Nook floors sometimes give way. Get out when they flash red)",
	"撮影コーナー\nH 画面の表示 / P 時間を止める / F フリーカメラ / G カメラ固定 / F2 撮影して保存\nF1 で撮影の操作の一覧。ギャラリーでは数字キー 1〜9 で好きな泡をつけられる (0 で全部はずす)": "Photo Corner\nH HUD / P freeze time / F free camera / G lock camera / F2 save a picture\nF1 lists the photo controls. In the gallery, keys 1-9 put bubbles on you (0 removes all)",
	"巡回の回廊\n大きなシャボン玉が回り続ける。くぼみに隠れるか走り抜ける。くぼみはときどき抜ける。巻き込まれると転がされつづける (もがいて割れる)": "Patrol Cloister\nBig bubbles keep circling. Hide in nooks or run through. Nook floors sometimes give way. If caught you keep rolling (struggle to pop it)",
	"泡風呂の間\n腰まで泡がたまった床。歩きにくく、中にいると泡が少しずつ体にくっつく": "Foam Bath Room\nWaist-deep foam. It slows you down, and bubbles slowly stick to you while you're in it",
	"撮影 : H 画面の表示    P 時間を止める    F フリーカメラ    G カメラ固定    F2 画面を保存    F1 くわしい操作": "Photo : H HUD    P freeze time    F free camera    G lock camera    F2 save picture    F1 all controls",
	"遊びやすさ": "Play settings",
	"敵と泡の出現": "Enemy & bubble rates",
	"泡効果の累積": "Stack bubble effects",
	"オフ": "Off",
	"オン": "On",
	"オン: 同じ泡をもう一度受けると、残り時間が足されて延びる": "On: getting hit by the same bubble again adds to the time left",
	"スライムの自動解放": "Slime lets you go",
	"巨大泡スライム・中泡スライムに丸呑みされたとき。オフ: もがかないと\n出られず、抜けてもシャボン玉の中 (ゲージを2回ためる)": "When a big slime swallows you. Off: struggle to get out,\nthen you're still in a bubble (fill the bar twice)",
	"よく出る敵": "Favored enemy",
	"選んだ敵が出やすくなる (次に作られる層から)": "The chosen enemy shows up more (from the next floor made)",
	"よく出る敵の割合": "How much (enemy)",
	"少し多め": "A bit more",
	"多め": "A lot more",
	"そればかり": "Only that",
	"よく出る泡": "Favored bubble",
	"敵や罠が使う泡のうち、選んだ泡が増える": "Enemies and traps use the chosen bubble more",
	"よく出る泡の割合": "How much (bubble)",
	"高度な設定…": "Advanced…",
	"出現率の高度な設定": "Advanced Rates",
	"この項目を標準に戻す": "Reset this one",
	"すべて標準に戻す": "Reset all",
	"%s が使う泡": "Bubbles used by: %s",
	"数は割合の重み (0〜100)。たとえば 60 と 40 を入れると 6 : 4 になる。ぜんぶ 0 の項目は標準のまま。": "Numbers are weights (0-100). For example, 60 and 40 make a 6 : 4 mix. All zeros = standard.",
	"すでにいる敵や仕掛けには、次の層 (この層のやり直し) から反映されるものがある。": "Some enemies and traps already placed change from the next floor (or when you restart this one).",
	"ランダムに作られる層に、どの敵をどれくらい出すか。次に作られる層から反映される (敵の数はオプションの「敵の数」)。": "Which enemies appear on random floors, from the next floor made (the amount is set by “Number of enemies”).",
	"次に作られる層から反映される。細い橋の大砲は、仕掛けのために弾力の泡のまま。": "Applies from the next floor made. The narrow bridge cannons keep bouncy bubbles, as the room needs them.",
	"中ボスと泡の魔女の、色がいろいろな攻撃に使う泡。決まった泡を使う技は変わらない。": "Bubbles in the mixed-color attacks of midbosses and the witch. Attacks with a fixed bubble don't change.",
	"いまは: 標準 (かんたん設定の「よく出る…」を反映)": "Now: standard (plus your “Favored” setting)",
	"いまは: 標準のまま": "Now: standard",
	"いまは: %s": "Now: %s",
	"スライムの中! 連打でゲージをためて、体の外へ抜け出せ!": "Inside the slime! Mash to fill the bar and break out of its body!",
	"ころころ… 回りつづける! 転がりながら連打で割れ!": "Round and round you roll! Mash while rolling to pop it!",
	"スロー: %s 倍速": "Slow motion: %sx speed",
	"画面の表示: ぜんぶ表示": "Display: everything shown",
	"画面の表示: 文字とゲージを隠した (H で次へ)": "Display: text and gauges hidden (H for next)",
	"画面の表示: 泡の膜などの効果も隠した (H で戻す)": "Display: screen effects hidden too (H to restore)",
	"時間を止めた (P で動かす / N でコマ送り)": "Time frozen (P to resume / N to step)",
	"時間が動き出した": "Time is moving again",
	"敵と仕掛けを止めた (I で動かす)": "Enemies and traps stopped (I to resume)",
	"敵と仕掛けが動き出した": "Enemies and traps are moving again",
	"自分の体を隠した (O で戻す)": "Your body is hidden (O to show)",
	"自分の体を表示した": "Your body is shown",
	"撮影の明かり: %s": "Photo light: %s",
	"なし": "None",
	"弱": "Low",
	"強": "High",
	"カメラをもどした": "Camera restored",
	"フリーカメラ (WASD・SPACE・SHIFT で移動 / F でもどる)": "Free camera (move with WASD, SPACE, SHIFT / F to return)",
	"カメラを固定した (G で「自分を追う」固定へ)": "Camera locked (G for “locked, following you”)",
	"カメラの位置を固定して、自分を追う (G でもどる)": "Camera position locked, following you (G to return)",
	"画像を保存した (ブラウザのダウンロード)": "Picture saved (browser downloads)",
	"画像を保存した (ピクチャ フォルダの「泡沫の迷宮」)": "Picture saved (in the 泡沫の迷宮 folder inside Pictures)",
	"画像を保存できなかった": "Couldn't save the picture",
	"フリー": "Free",
	"固定": "Locked",
	"固定して自分を追う": "Locked, following",
	"【撮影】  F1 : この一覧を出す / 隠す": "[Photo]  F1 : show / hide this list",
	"H : 画面の表示を隠す    F2 : 画面を保存": "H : hide the display    F2 : save a picture",
	"P : 時間を止める [%s]    N : コマ送り": "P : freeze time [%s]    N : frame step",
	"B : スロー [%s 倍速]    I : 敵と仕掛けを止める [%s]": "B : slow motion [%sx]    I : stop enemies & traps [%s]",
	"F : フリーカメラ    G : カメラ固定    [%s]": "F : free camera    G : lock camera    [%s]",
	"ホイール : ズーム    Z / X : 傾き    R : もどす": "Wheel : zoom    Z / X : tilt    R : reset",
	"フリーカメラ中: WASD・SPACE・SHIFT で移動 (右クリックでゆっくり)": "Free camera: move with WASD, SPACE, SHIFT (hold right click to go slow)",
	"O : 自分を隠す    Y : 明かり    U : 構図の線": "O : hide yourself    Y : light    U : composition grid",
	"ギャラリー: 1 閉じ込め / 2 手錠・足かせ / 3 鈍足 / 4 浮遊 / 5 縮小": "Gallery: 1 trap / 2 shackles / 3 slow / 4 float / 5 shrink",
	"6 粘着 / 7 泡視界 / 8 泡魅了 / 9 催眠 / 0 ぜんぶはずす": "6 sticky / 7 foam blind / 8 allure / 9 hypnosis / 0 remove all",
	"泡風呂の泡が手足にくっついた…": "Foam from the bath stuck to your limbs…",
	"巡回するシャボン玉に巻き込まれた! ころころ… 回廊をぐるぐる転がされる! (転がりながら、もがいて割れる)": "A patrol bubble caught you! Roll, roll… around and around the cloister! (You can struggle while rolling)",
	"ずぼっ! もがいてスライムの体から抜け出した! …けれど、シャボン玉に包まれたままだ!": "Splorch! You struggled out of the slime's body! …but you're still wrapped in a bubble!",
	"ずぼっ! もがいてスライムの体から抜け出した! …けれどシャボン玉に包まれたまま。【%s】の泡も残っている…": "Splorch! You struggled out of the slime! …still wrapped in a bubble, with some [%s] foam on you…",
	"(前からの泡の時間も延びた)": "(the bubbles already on you last longer too)",
	"同じ泡が重なって【%s】の時間が延びた! (のこり %d 秒)": "The same bubble stacked up: [%s] lasts longer! (%d s left)",
	"閉じ込め": "Trapping",
	"手錠・足かせ": "Shackles",
	"帰還": "Return",
	"弾力": "Bouncy",
	"虹色": "Rainbow",
	"敵の出やすさ": "Enemy mix",
	"泡大砲・泡砲台": "Cannons & turrets",
	"そのほかの罠": "Other traps",
	"中ボス・ラスボス": "Midbosses & witch",

	# ---- 第11弾: 中泡スライム / 罠泡 / 清めの泉 / 酸素と水の泡 ----
	"中泡スライム": "Medium Bubble Slime",
	"ずぶっ… 中泡スライムの中に取り込まれた! (中にいる間も気力は減る)": "Gloop… a Medium Bubble Slime swallowed you! (Your spirit still drains inside)",
	"ぷるんっ… 割れた泡の中から、中泡スライムが飛び出した!": "Boing… a Medium Bubble Slime popped out of the burst bubble!",
	"中泡スライム入りの罠泡\nときどき中に目が浮かぶ。針で割ると飛び出す": "Decoy bubble with a Medium Slime inside\nEyes sometimes show in it. Pop it and out it jumps",
	"清めの泉は、もうかれている…": "The Cleansing Spring has run dry…",
	"清めの泉 : 体に泡がついているときに使える (1回だけ)": "Cleansing Spring : use it when bubbles are stuck to you (once only)",
	"E : 清めの泉の水で、体の泡を洗い流す (1回だけ)": "E : wash the bubbles off in the Cleansing Spring (once only)",
	"さぁっ… 澄んだ泉の水が、体の泡を洗い流した! (泉の水はかれてしまった)": "Swish… the clear spring water washed the bubbles off! (The spring has run dry)",
	"清めの泉\nE で体の泡を洗い流す (ふだんは1回だけ。ここでは湧き直す)": "Cleansing Spring\nE washes your bubbles off (normally once; here it refills)",
	"見た目と言葉": "Looks & words",
	"中泡スライム入りの罠泡": "Decoy slime bubbles",
	"割れる泡の壁や大シャボンに、ひそむことがある (次に作られる層から)": "Hides in some poppable walls & big bubbles (next floor)",
	"ゲージの呼び方": "Name of the gauge",
	"気力 (標準)": "Spirit (standard)",
	"酸素": "Oxygen",
	"「酸素」を選ぶと、ゲージやメッセージが酸素の言い方になる\n(ゲームの難しさは変わらない)": "With “Oxygen”, the gauge and messages talk about oxygen\n(the difficulty doesn't change)",
	"水の泡の見た目 (酸素のとき)": "Water bubble look (with Oxygen)",

	# ---- 第12弾: モーションの設定 / セリフの変更 / アイテムを戻す ----
	"モーションの設定": "Motion settings",
	"セリフの変更": "Edit text",
	"頭まで": "Up to the head",
	"腰まで": "Waist high",
	"閉じ込められた泡に水が入り、口もとから泡がのぼる\n(見た目だけ。水の高さを選べる)": "Water fills your bubble and little bubbles rise from your mouth\n(looks only; choose how high the water is)",
	"モーションの設定…": "Motion settings...",
	"待機・歩き・もがきの動きを、関節ごとに変える": "Change the idle, walk and struggle motions, joint by joint",
	"キャラクターの動き": "Character motion",
	"ゲームの文": "Game text",
	"セリフの変更…": "Edit text...",
	"ゲームの文を書き換える / 主人公のひとりごとを足す": "Rewrite the game's text / give your character lines to say",
	"シャボン玉に閉じ込められた": "Trapped in a bubble",
	"もがいている": "Struggling",
	"抜け出した": "Broke free",
	"手足に泡がくっついた": "A bubble stuck to a hand or foot",
	"状態異常がついた": "Got a status effect",
	"スライムに丸呑みされた": "Swallowed by a slime",
	"スライムから吐き出された": "Spat out by a slime",
	"清めの泉を使った": "Used a Cleansing Spring",
	"灯火で目を覚ました": "Woke up at a lantern",
	"ファイルが大きすぎます": "The file is too big",
	"セリフのファイルではないか、形がくずれています": "This isn't a text file from this game, or it's damaged",
	"主人公のひとりごと": "Your character's lines",
	"そのほかの文": "Other text",
	"変えた文": "Changed text",
	"文をさがす (すべての分類から)": "Search all text",
	"候補を足す": "Add a variation",
	"この文を元に戻す": "Restore this text",
	"ファイルに書き出す": "Export to a file",
	"ファイルから読み込む": "Import from a file",
	"ぜんぶ元に戻す": "Restore everything",
	"いまの言語: 日本語。ここで変えた文は、日本語で遊ぶときに使われます (英語は、英語に切り替えてから変えます)": "Language: English. Changes made here are used when playing in English (switch to Japanese to edit the Japanese text)",
	"左の一覧から文を選んでください": "Pick a line from the list on the left",
	"場面: %s": "When: %s",
	"この場面で主人公が言う言葉を書くと、ふきだしで出ます。空欄なら何も言いません。\n候補をいくつか足すと、毎回どれかになります。": "What you write here appears in a speech bubble at this moment. Leave it empty to stay silent.\nAdd several variations and one is picked each time.",
	"もとの文": "Original text",
	"下の欄を書き換えます。候補をいくつか足すと、出るたびにどれかになります。": "Rewrite it in the box below. Add several variations and one is picked each time it appears.",
	"この文の %s は数字などが入る場所です。同じものを、同じ順番で残してください。": "The %s in this text is where numbers or names go. Keep the same ones, in the same order.",
	"消す": "Remove",
	"入力欄を開く": "Type in popup",
	"候補は %d 個までです": "Up to %d variations",
	"元に戻した": "Restored",
	"保存した": "Saved",
	"もとのまま": "Unchanged",
	"長すぎる候補は使えません (%d 文字まで)": "A variation that's too long isn't used (%d characters max)",
	"%s の数や順番がもとの文と合わない候補は、使いません (直すと保存されます)": "A variation whose %s don't match the original isn't used (fix it and it will be saved)",
	"もう一度押すと、ぜんぶ消えます": "Press again to erase everything",
	"ぜんぶ元に戻した (ひとりごとも消した)": "Everything restored (your character's lines were erased too)",
	"セリフを入力してください (改行は \\n と書きます)": "Type the line (write \\n for a line break)",
	"まだ何も変えていないので、書き出す内容がありません": "Nothing has been changed yet, so there's nothing to export",
	"ダウンロードしました (bubble_lines.json)": "Downloaded (bubble_lines.json)",
	"書き出した .json ファイルを、このゲーム画面にドラッグ&ドロップすると読み込みます": "Drag & drop an exported .json file onto the game screen to import it",
	"書き出せませんでした": "Couldn't export",
	"書き出しました": "Exported",
	"%d 件読み込みました": "Imported %d entries",
	"(%d 件は使えないので読み飛ばしました)": "(skipped %d that can't be used)",
	"(使ったアイテムは元に戻っている)": "(the items you used are back)",
	"待機": "Idle",
	"歩き": "Walk",
	"もがき": "Struggle",
	"右腕": "Right arm",
	"左腕": "Left arm",
	"右ひじ": "Right elbow",
	"左ひじ": "Left elbow",
	"右ひざ": "Right knee",
	"左ひざ": "Left knee",
	"背骨": "Spine",
	"頭": "Head",
	"おとなしい": "Gentle",
	"大きく動く": "Lively",
	"ぐったり": "Limp",
	"正面": "Front",
	"横": "Side",
	"後ろ": "Back",
	"基本の向き": "Basic pose",
	"前後": "Forward / back",
	"前後 (+で反る)": "Fwd / back (+ back)",
	"ひねり": "Twist",
	"開き": "Spread",
	"揺れの幅": "Swing amount",
	"揺れ方": "Rhythm",
	"速さ": "Speed",
	"タイミングのずれ": "Timing offset",
	"連打したときに加わる向き": "Added while mashing",
	"ゆっくりした揺れ (連打しなくても動く)": "Slow sway (even without mashing)",
	"全身の回り方": "Body tumble",
	"前後の揺れ": "Rock forward / back",
	"回る速さ (1秒あたり)": "Spin speed (per second)",
	"左右の揺れ": "Rock side to side",
	"ななめ": "Angled",
	"ドラッグで回転 / ホイールでズーム": "Drag to turn / wheel to zoom",
	"全身を回して見る": "Show the tumble",
	"キャラクター変更": "Change character",
	"左右を一緒に変える (ずれは別々)": "Change both sides (timing stays separate)",
	"揺れを片側だけにする (ひじ・ひざが逆に折れないように)": "Swing one way only (no backward bend)",
	"この関節を標準に戻す": "Reset this joint",
	"この動きを標準に戻す": "Reset this motion",
	"ぜんぶ標準に戻す": "Reset everything",
	"この動きにまとめて適用:": "Apply to this motion:",
	"待機: 立ち止まっているときの動き。\n基本の向き = いつもの姿勢。揺れの幅 = そこから動く大きさ。": "Idle: how you move while standing still.\nBasic pose = your usual posture. Swing amount = how far you move from it.",
	"歩き: 歩いている間の動き。速く歩くほど大きく揺れます。\n速さは足どりに対する倍率です (1 = 一歩で 1 回)。\n左右のずれを半分 (180°) 変えると、交互に動きます。": "Walk: how you move while walking. The faster you go, the bigger the swing.\nSpeed is relative to your stride (1 = once per step).\nOffset the two sides by half (180°) to make them alternate.",
	"プレビューの歩く速さ": "Preview walk speed",
	"プレビューの連打の勢い": "Preview mashing",
	"(変更あり)": "(changed)",
	"モデル: %s  (動きはモデルごとに保存されます)": "Model: %s  (motions are saved per model)",
	"このモデルは、10か所の関節をぜんぶ動かせます。": "All 10 joints can be moved on this model.",
	"標準の体には、ひじ・ひざ・背骨・頭の関節がありません (腕と足だけ動きます)。": "The standard body has no elbow, knee, spine or head joints (only arms and legs move).",
	"このモデルで見つからなかった関節 (動かしても変わりません): %s": "Joints not found on this model (changing them does nothing): %s",
	"中ボス": "Midbosses",
	"閉じ込めと脱出": "Trapped & escaping",
	"泡の効果": "Bubble effects",
	"罠と敵": "Traps & enemies",
	"アイテムと仕掛け": "Items & objects",
	"層とゲームの進行": "Floors & progress",
	"キャラクターの一覧": "Character list",
	"出る泡・出禁の泡…": "Banned bubbles…",
	"左: 敵と泡の割合を数で決める\n中: 出したくない泡をまとめて止める": "Left: set enemy and bubble ratios\nMiddle: ban bubbles you don't want",
	"出る泡・出禁の泡": "Allowed and banned bubbles",
	"ボタンを押すと切り替わる。出禁の泡は、敵・罠・仕掛け・層の異変のどこからも出てこない (代わりに、出る泡のどれかになる)。\nすでに置かれている敵や仕掛けの見た目は、次の層 (この層のやり直し) から変わるものがある。ギャラリーの見本の泡と、撮影で自分につける泡は別。": "Press a button to switch. Banned bubbles never come from enemies, traps, objects or floor anomalies (an allowed bubble appears instead).\nSome placed enemies and objects change from the next floor (or on restart). Gallery samples and bubbles you add for photos are not affected.",
	"すべて出す": "Allow all",
	"すべて出禁 (閉じ込めだけ)": "Ban all (capture only)",
	"○ %s (いつも出る)": "○ %s (always)",
	"× %s : 出禁": "× %s : banned",
	"○ %s : 出る": "○ %s : allowed",
	"いまは: 出禁の泡はなし": "Now: nothing is banned",
	"出禁: %s": "Banned: %s",
	"出禁の泡: %d 種類…": "Banned: %d kinds…",
	"ファイルが見つかりません": "File not found",
	"封印の泡 あと %d つ": "Seal bubbles left: %d",
	"封印の泡が割れた! 魔法陣から泡の波紋が広がってくる… ジャンプで跳びこえよう!": "A seal bubble popped! Ripples of foam spread from the magic circle… jump over them!",
	"封印はあと %d つ! 波紋に気をつけて": "%d more to go! Watch out for the ripples",
	"魔法陣が開いた!": "The circle is open!",
	"虹の膜がはじけた! 魔法陣に入れるようになった!": "The rainbow film burst! You can enter the magic circle now!",
	"魔法陣は虹の膜に封じられている… まわりの 3 つの「封印の泡」を針で割ろう!": "The magic circle is sealed in rainbow film… pop the 3 seal bubbles around it with your needles!",
	"虹の膜に ぷるんと押し返された。先に「封印の泡」を割らないと入れない": "The rainbow film bounces you back. Pop the seal bubbles first",
	"名前で絞り込み": "Filter by name",
	"★ だけ表示": "★ only",
	"このキャラクターにする": "Use this character",
	"標準の体": "Standard body",
	"← いま使っている": "← in use",
	"%d 件 (モデルは全部で %d 件)": "%d shown (%d in total)",
	"モデルがまだありません。skins フォルダに入れると、ここに並びます": "No models yet. Put them in the skins folder to list them here",
	"★ お気に入りからはずす": "★ Remove favorite",
	"☆ お気に入りに入れる": "☆ Add favorite",
	"このキャラクターに切り替えた": "Switched to this character",
	"まわりから泡が寄ってくる! 輪の外へ走り出るか、針で泡を割れ!": "Bubbles are closing in! Run out of the ring or pop them with needles!",
	"むぎゅぎゅっ… 寄り集まった泡がひとつに合体して、まるごと包み込まれた!": "Squish, squish… the gathered bubbles merged into one and swallowed you whole!",
	"むぎゅっ! まわりの泡に挟まれた! 連打で押し返せ!": "Squish! You're squeezed by the bubbles! Mash to push back!",
	"迫るシャボン玉の部屋! 床の線が光ったら、泡の群れが両側から寄ってくる。離れたすきに渡ろう!": "The Closing Bubbles! When the floor lines glow, swarms of bubbles drift in from both sides. Cross while they're apart!",
	"むぎゅうぅぅっ… 両側から寄ってきた泡に挟まれて、身動きがとれない…!": "Squiiish… pinned by the bubbles from both sides, you can't move at all…!",
	"泡の群れがゆるんで… ぷるんっとシャボン玉に包まれたまま、入口まで運び戻される…": "The bubbles loosen their hug… wrapped in a wobbly bubble, you're carried back to the entrance…",
	"むにゅうぅぅ… 上からのしかかった大きなシャボン玉に、まるごと包み込まれた!": "Smoosh… the big bubble pressing down from above swallowed you whole!",
	"ぷるんっ! 上の泡を押しのけて、起き上がった!": "Boing! You shoved the bubble off and got back up!",
	"むにゅっ! 大きなシャボン玉に押し倒された! 連打で押し返せ!": "Squish! A big bubble knocked you down! Mash to push it off!",
	"ぎゅむぎゅむの見本\n寄せ集まる泡と、天井の大泡。包まれ方や長さは、オプションの「ぎゅむぎゅむ」で変えられる\n(スライム包囲は、敵の部屋で泡スライムを何体も呼ぶと試せる)": "Squeeze samples\nGathering bubbles and ceiling bubbles. Change how they wrap you in the \"Squeeze\" options\n(for the slime surround, call several Bubble Slimes in the enemy room)",
	"泡壁の細道\n両側が泡の壁の通路を、横歩きで進む。迫ってくる膜を押し返せないと、壁の泡に取り込まれて入口へ戻される": "Bubble Wall Passage\nSidestep between walls of bubbles. If you can't push back the closing film, a wall bubble takes you back to the entrance",
	"迫るシャボン玉の部屋\n床の線が光ると、泡の群れが両側から寄ってくる。挟まれると少しのあいだ動けず、入口へ戻される": "Closing Bubbles\nWhen the floor lines glow, swarms of bubbles close in. If squeezed, you're stuck for a while, then sent back",
	"寄せ集まる泡の罠\n踏むとまわりの泡が押し寄せる。走って出るか、針で割る": "Gathering bubble trap\nStep on it and bubbles rush in. Run out, or pop them",
	"ぎゅむぎゅむ": "Squeeze",
	"挟まれている長さ": "Squeeze length",
	"ゆっくり": "Slow",
	"とてもゆっくり": "Very slow",
	"自分で抜けるまで": "Until you break free",
	"何もしないと膜が閉じて包まれるまでの時間。「自分で抜けるまで」は閉じきらないので、\nじっくり味わえる (連打で抜け出せる)": "How long until the film closes if you do nothing. \"Until you break free\" never closes\nall the way, so you can take your time (mash to get out)",
	"天井の泡の包み方": "Ceiling bubbles",
	"すぐ包む": "Wrap at once",
	"押し倒してむにゅっと": "Knock down and squish",
	"「押し倒して…」は、天井から降る泡に押し倒され、上から押しつぶされる (連打で抜け出せる)": "\"Knock down\": falling bubbles push you over and squish you from above (mash to escape)",
	"スライム包囲": "Slime surround",
	"3体で囲む": "3 slimes",
	"2体で囲む": "2 slimes",
	"4体で囲む": "4 slimes",
	"泡スライムが集まると、まわりを取り囲んで挟んでくる": "When Bubble Slimes gather, they circle you and squeeze in",
	"泡壁の細道の抜け方": "Wall passage controls",
	"連打": "Mash",
	"キー入力 (QTE)": "Key prompts (QTE)",
	"QTE: 出たキー (W A S D SPACE) を順に 4 つ押す。2 回まちがえるか、時間切れで取り込まれる": "QTE: press 4 shown keys (W A S D SPACE) in order. 2 mistakes or time-outs and you're taken in",
	"迫る泡に挟まれる時間 (秒)": "Closing bubbles hold (sec)",
	"迫るシャボン玉の部屋で挟まれたとき、入口へ戻されるまでの秒数 (はじめは 8 秒)": "Seconds you're held when squeezed in the Closing Bubbles (default 8)",
	"むぎゅうっ… シャボン玉に挟まれて動けない (あと %d 秒)": "Squished between the bubbles (%d sec left)",
	"光ったキーを順に押して抜け出せ!  %d / %d": "Press the shown keys to slip out!  %d / %d",
	"ぎゅむむ… 好きなだけ挟まれていられる。連打で膜を押し返して抜け出そう": "Squeeze… stay as long as you like. Mash to push the film back and get out",
	"ぎゅむむ… 膜が閉じてくる! 連打で押し返せ!  (ゲージ = 膜の閉じぐあい)": "Squeeze… the film is closing! Mash to push back!  (gauge = how closed it is)",
	"● 膜に挟まれている!": "● Squeezed by film!",
	"膜に挟まれた": "Squeezed by film",
	"挟まれ": "Squeezed",
	"両側の膜にぎゅっと挟まれていて、針を投げられない!": "Squeezed between the films, you can't throw needles!",
	"スライムの輪がくずれた!": "The slime ring broke apart!",
	"スライムの輪から抜け出した!": "You slipped out of the slime ring!",
	"泡スライムたちに取り囲まれる! 輪が閉じる前に走り抜けるか、倒して数を減らせ!": "Bubble Slimes are surrounding you! Run through before the ring closes, or defeat some!",
	"むぎゅうぅ… スライムたちの泡がひとつに溶け合って、色とりどりの泡に包まれた!": "Squiiish… the slimes' foam melted together and wrapped you in a colorful bubble!",
	"ぷるるんっ! スライムたちを押し返して、輪の外へ抜け出した!": "Boing! You pushed the slimes back and broke out of the ring!",
	"むぎゅむぎゅっ! スライムたちに挟まれた! 連打で押し返せ!": "Squish squish! The slimes are squeezing you! Mash to push back!",
	"むぎゅうぅ… 膜がぴったり閉じて、シャボン玉の中に包まれてしまった!": "Squiiish… the film closed tight and wrapped you up in a bubble!",
	"ぷるんっ! 膜を押し返して、すき間から抜け出した!": "Pop! You pushed the film back and slipped out through the gap!",
	"泡壁の細道": "Bubble Wall Passage",
	"泡壁の細道! 膜を押し分けて横歩きで進もう。膜が迫ってきたら、押し返せ!": "Bubble Wall Passage! Sidestep through the film. When it closes in, push back!",
	"ぷはっ… 膜のすき間をすり抜けた!": "Phew… you slipped through the gap in the film!",
	"むぎゅうっ! 両側の膜が迫ってきた! 押し返せ!": "Squish! The film closes in from both sides! Push back!",
	"とぷんっ… 壁の泡に取り込まれた! 泡の中をぷかぷかと、入口まで押し戻されていく…": "Bloop… a wall bubble took you in! You bob inside it all the way back to the entrance…",
	"泡の大塔": "The Great Bubble Tower",
	"泡の水で満たされた、深い塔。水面が下がるにつれて足場が現れる。いちばん下の魔法陣の先が中層だ。": "A deep tower filled with foamy water. Platforms appear as the water goes down. The magic circle at the bottom leads to the midboss floor.",
	"泡の大塔\n水面が下がると足場が出てくる。いちばん下の魔法陣を目指そう": "The Great Bubble Tower\nPlatforms appear as the water drops. Head for the circle at the bottom",
	"泡の水面がゆっくり下がっていく… 出てきた足場を乗り継いで、いちばん下の魔法陣を目指そう!": "The foamy water is slowly going down… hop across the platforms that appear, down to the circle at the bottom!",
	"泡の水が引ききった! 底の魔法陣へ降りよう": "The water has drained away! Head down to the circle at the bottom",
	"高さ %d m  /  水面 %d m": "Height %d m  /  Water %d m",
	"上昇するシャボン玉に包まれた! ぷかぷかと、上の足場まで戻されていく…": "A rising bubble caught you! You bob gently back up to a higher platform…",
	"とぷんっ… 泡の水に落ちた! シャボン玉に包まれて、さっきの足場へ運び戻される…": "Bloop… you fell into the foamy water! Wrapped in a bubble, you're carried back to your last platform…",
	"泡の大塔へ": "To the Bubble Tower",
	"C : 体についた泡をぜんぶ解除    X : いまの姿の分身を置く    Z : 近くの分身を片づける": "C : Clear bubbles    X : Leave a double of yourself    Z : Remove the nearest double",
	"分身は %d 体まで。Z で近くの分身を片づけられる": "Up to %d doubles. Press Z to remove one nearby",
	"いまの姿の分身を置いた (%d / %d)。少し歩くと見える。Z で近くの分身を片づける": "Placed a double of yourself (%d / %d). Step away to see it. Z removes the nearest one",
	"近くに分身はいない。(X : いまの姿の分身を置く)": "No double nearby. (X : leave a double of yourself)",
	"分身を片づけた (のこり %d 体)": "Removed a double (%d left)",
}
