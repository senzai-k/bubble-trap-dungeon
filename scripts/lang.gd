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

static var lang := "ja"
static var _tr: Translation = null


# 起動時に呼ぶ。load_saved = false (自動テストなど) のときは日本語にする
static func setup(load_saved: bool) -> void:
	var want := "ja"
	if load_saved:
		var cf := ConfigFile.new()
		if cf.load(SETTINGS_PATH) == OK:
			want = String(cf.get_value("general", "lang", "ja"))
	set_lang(want)


static func set_lang(l: String) -> void:
	lang = "en" if l == "en" else "ja"
	# 前に登録した英語の翻訳をすべて外す (タイトルへ戻ってスクリプトが読み直されても重ならないように)
	var old: Translation = TranslationServer.get_translation_object("en")
	while old != null:
		TranslationServer.remove_translation(old)
		old = TranslationServer.get_translation_object("en")
	if lang == "en":
		if _tr == null:
			_tr = Translation.new()
			_tr.locale = "en"
			# 「…」は日本語の字形 (真ん中の点) になるので、英語では "..." にする
			for k in EN:
				_tr.add_message(k, String(EN[k]).replace("…", "..."))
		TranslationServer.add_translation(_tr)
	TranslationServer.set_locale(lang)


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
	"C : 体についた泡をぜんぶ解除": "C : Clear all bubbles stuck to you",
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
	"WASD 移動 / マウス 視点 / クリック 針 / SPACE ジャンプ / SHIFT ダッシュ / E 調べる / Q 護符 / V 視点切替 / ホイール ズーム / ESC ポーズ":
		"WASD Move / Mouse Look / Click Needle / SPACE Jump / SHIFT Dash / E Interact / Q Charm / V View / Wheel Zoom / ESC Pause",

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
	"見本の泡 その2\n宝箱とミミック": "Sample Bubbles 2\nTreasure chests and mimics",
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
}
