extends RefCounted
# ギャラリー (タイトル画面の G から): 泡と罠を自由に見て、さわって、体験できる見学用の層。
#  ゲームオーバーはない (気力が尽きても満タンに戻る)。ESC → T でタイトルへ。
#
#  並び (7列 × 4段。1部屋は 7x7、部屋どうしは1マスの壁で区切られる):
#    上の段 (ロビー) : 灯火と薬 | 宝箱・泉 | 床の罠 | 頭上と宙の罠 | 地形と風 | 撮影コーナー | 挟まれの見本
#    2・3段目        : 坂 (2部屋ぶん) | アスレチック/跳ねる泡 | 追跡の間/分岐路 | 細い橋/風の渡り廊下 | 狭い通路/泡の林
#                      | 巡回の回廊/泡風呂の間 | 泡壁の細道/迫るシャボン玉の部屋
#    いちばん下の段  : 敵の部屋 (3部屋ぶん) | ボスの間 (2部屋ぶん)
#  2・3段目の部屋は、ふだんの迷宮の仕掛け部屋のテンプレート (dungeon_gen.gd) をそのまま使う。
#  敵の部屋: はじめは誰もいない。敵の名前が書かれたボタンを踏む (乗ったまま E でもう1体) とその敵が出てくる。
#  ボスの間: 光に触れると、中ボス / ラスボスの本来の戦いの場へ移動する (main.gallery_travel)。
#  はじまりは「スタートの部屋」(START_ORG。いちばん下の段の右がわ)。光だけの部屋で、敵の部屋・ボスの間・泡の大塔・ゲームオーバーの部屋・
#  ワープ部屋・泡だまりの海へひとっ飛びできる (光は 6 つだけ)。見本の泡の部屋 (見本は壁ぞいに並ぶ) はスタートの部屋の東どなりで、歩いて行ける (ロビーの上の段からは見本をなくした)。
#  スタートの部屋は、ワープ部屋 (西)・ボスの間 (北)・見本の泡の部屋 (東) と歩いてつながり、ワープ部屋は敵の部屋 (北) ともつながる。
#  泡だまりの海 (POOL_ORG) は見本の泡の部屋のさらに東。足場のほかはぜんぶ泡だまり。F3 の空中飛行・オプション「泡だまりに落ちたとき」で試す。
#  いちばん下に「ワープ部屋」(HUB_ORG) がある。ギャラリーのすべての行き先 (warp_groups と同じ) の光が、分類ごとの列になって並ぶ。
#  スタートの部屋・敵の部屋・ボスの間の光から行ける。
#  ゲームオーバーの部屋 (部屋づくりで決めたもの) へも光で行ける。そこでは分身を置いて、全滅のような場面を作れる (main.gallery_over_pose)。

const Gen = preload("res://scripts/dungeon_gen.gd")
const OverRooms = preload("res://scripts/over_rooms.gd")
const CELL := 4.0
const N := 7
const STEP := 8
const COLS := 7
const ROWS := 4

# 敵の部屋 (いちばん下の段の左3部屋ぶん) とボスの間 (右2部屋ぶん)
const ARENA_ORG := Vector2i(1, 25)
const ARENA_SIZE := Vector2i(23, 7)
const HALL_ORG := Vector2i(25, 25)
const HALL_SIZE := Vector2i(17, 7)
# スタートの部屋 (光だけの部屋)。ワープ部屋の右どなり
const START_ORG := Vector2i(28, 33)
const START_SIZE := Vector2i(11, 9)
const LOBBY_BACK := Vector2i(33, 37)   # スタートへ戻る光の行き先 (スタートの部屋のまん中。start_pos と同じ場所)
# 見本の泡の部屋 (スタートの部屋の東どなり。歩いて行ける。見本のスタンドは 1 マスおきにつめて並べる)
const SAMPLE_ORG := Vector2i(40, 33)
const SAMPLE_SIZE := Vector2i(15, 9)
# 見本の泡の部屋のまん中に並べる道具 (部屋の左上から数えたマス, 記号)。宝箱・ミミック・清めの泉・泡除けの灯 / 薬・香水・灯火のかけら
const SAMPLE_TOOLS := [
	[Vector2i(6, 2), "T"], [Vector2i(8, 2), "M"], [Vector2i(10, 2), "R"], [Vector2i(12, 2), "c"],
	[Vector2i(6, 6), "h"], [Vector2i(8, 6), "l"], [Vector2i(10, 6), "e"],
]
# 泡だまりの海 (見本の泡の部屋の東どなり。西のはしの足場のほかは、ぜんぶ泡だまり。F3 の空中飛行・「戻さない」の設定で遊ぶ)
const POOL_ORG := Vector2i(SAMPLE_ORG.x + SAMPLE_SIZE.x + 2, 33)
const POOL_SIZE := Vector2i(15, 9)
# ワープ部屋 (いちばん下の、敵の部屋の下)。光は 5 列 (分類ごと) に並び、いちばん北のまん中に着く
const HUB_ORG := Vector2i(1, 33)
const HUB_SIZE := Vector2i(25, 14)
const HUB_ARRIVE := Vector2i(12, 0)  # 部屋の中の、着く場所 (部屋の左上から数える)
const HUB_ROW_Z := [2, 4, 6, 8, 10, 12]
const HUB_X0 := 3
const HUB_DX := 3
# ワープ部屋の分類の名前 (warp_groups の分類と並びは同じ。ただし「広間」にはワープ部屋そのものは入らない)
const HUB_ROW_NAMES := ["見本と撮影", "仕掛け部屋
(上の段)", "仕掛け部屋
(下の段)", "広間とほか", "中ボス・ラスボス", "ゲームオーバーの部屋"]

# 敵の部屋のボタン: [記号, 名前]。記号は level.spawn_enemy と同じ (k = 子ガニ)
const ENEMY_BUTTONS := [
	["s", "泡スライム"], ["m", "シャボン魔導士"], ["K", "泡吹き蟹"], ["k", "子ガニ"],
	["J", "泡クラゲ"], ["Z", "泡コウモリ"], ["r", "泡の竜巻"], ["L", "シャボンの妖精"],
	["d", "中泡スライム"], ["w", "泡羊"],
]
# ボスの間の光: [行き先, 名前]
const BOSS_LIGHTS := [
	["mid0", "中ボス\nシャボンガニ (特大)"], ["mid1", "中ボス\n泡クラゲの女王"], ["mid2", "中ボス\n泡ゴーレム"],
	["mid3", "中ボス\n泡ドラゴン"], ["mid4", "中ボス\n巨大泡スライム"], ["mid5", "中ボス\nシャボンオクトパス"], ["mid6", "中ボス\nアルラウネ"], ["boss", "ラスボス\n泡の魔女"],
]
# 光を置く列 (ボスの間の左端から)。案内の文字が重ならないように、高さも交互に変える
const BOSS_LIGHT_X := [1, 3, 5, 7, 9, 11, 13, 15]

# ワープ部屋の光に書く短い名前 (ロビーの部屋と、仕掛け部屋)
const LOBBY_SHORT := ["見本の泡と道具","宝箱・泉", "床の罠", "頭上と宙の罠", "地形と風", "撮影コーナー", "挟まれの見本"]
const EXHIBIT_SHORT := {
	"slope": "転がる坂", "athletic": "アスレチック", "athletic_bounce": "跳ねる泡のアスレチック", "trail": "追跡の間", "fork": "分岐路",
	"bridge": "細い橋", "wind": "風の渡り廊下", "chase": "狭い通路", "bubblemaze": "泡の林", "loop": "巡回の回廊",
	"bath": "泡風呂の間", "squeezeway": "泡壁の細道", "crusher": "迫るシャボン玉の部屋",
}

# 見本の泡の並び (見本の泡の部屋 SAMPLE_* に順番に置く)
const STAND_KINDS := ["capture", "bind", "heavy", "confuse", "float", "blind", "shrink", "hiccup",
	"dark", "allure", "sticky", "hypno", "return", "bounce", "rainbow"]
const KIND_TEXT := {
	"capture": "透明の泡\n閉じ込め (連打で割って脱出)",
	"bind": "水色の泡\n泡の手錠・足かせ",
	"heavy": "青い泡\n鈍足",
	"confuse": "ピンクの泡\n混乱 (操作が逆さま)",
	"float": "緑の泡\n浮遊",
	"blind": "白い泡\n泡視界",
	"shrink": "紫の泡\n縮小 (針が小さくなる)",
	"hiccup": "赤い泡\nしゃっくり",
	"dark": "黒い泡\n暗闇",
	"allure": "桜色の泡\n泡魅了 (閉じ込められると気力の減りが速い)",
	"sticky": "クリーム色の泡\n粘着 (ダッシュ・ジャンプが鈍い)",
	"hypno": "藤色の泡\n催眠 (閉じ込められると抜けにくい)",
	"return": "オレンジの泡\n帰還 (割らないと灯火へ戻される)",
	"bounce": "黄色の泡\n弾力 (弾き飛ばされる)",
	"rainbow": "虹色の泡\n何かが起こる",
}

# ロビーの部屋 (7x7)。記号は levels.gd と同じ。(見本の泡のスタンド i は見本の泡の部屋だけ)
const LOBBY := [
	{"title": "灯火と薬
泡除けの灯火 (復活地点) と回復の薬 (見本の泡はスタートの東どなりの部屋)", "rows": [
		".......",
		".......",
		".......",
		".......",
		"c.....h",
		".......",
		".......",
	]},
	{"title": "宝箱とミミック・清めの泉", "rows": [
		".......",
		".......",
		".......",
		".......",
		"..lh.R.",
		".......",
		"T.....M",
	]},
	{"title": "床の罠", "rows": [
		".^...v.",
		".......",
		".P.t.x.",
		".......",
		".^.t.P.",
		".......",
		".......",
	]},
	{"title": "頭上と宙の罠", "rows": [
		"..C...C",
		".......",
		".&...@.",
		".......",
		".O.....",
		".......",
		".n...W.",
	]},
	{"title": "床の地形と風", "rows": [
		"~~~.fff",
		"~~~.fff",
		".......",
		"...r...",
		".......",
		"2.ppp..",
		".......",
	]},
	{"title": "撮影コーナー\nH 画面の表示 / P 時間を止める / F フリーカメラ / G カメラ固定 / F2 撮影して保存\nF1 で撮影の操作の一覧。ギャラリーでは数字キー 1〜9 で好きな泡をつけられる (0 で全部はずす)", "rows": [
		".......",
		".......",
		".......",
		".......",
		".......",
		".......",
		".......",
	]},
	{"title": "挟まれの見本\n寄せ集まる泡と、天井の大泡。包まれ方や長さは、オプションの「挟まれ」で変えられる\n(スライム包囲は、敵の部屋で泡スライムを何体も呼ぶと試せる)", "rows": [
		".......",
		".{...{.",
		".......",
		".......",
		".......",
		".C...C.",
		".......",
	]},
]

# 下の段: [列, 段, テンプレート名, 案内]
const EXHIBITS := [
	[0, 1, "slope", "転がるシャボン玉の坂\n坂の上から大きなシャボン玉が次々に転がってくる。左右のくぼみが安全地帯。坂ではダッシュできない"],
	[1, 1, "athletic", "アスレチック\n沈む足場 (苔の色) と動く足場。落ちると泡だまりから運び戻される"],
	[1, 2, "athletic_bounce", "跳ねるシャボン玉\n乗るとぼよんと跳ねる。跳ねる瞬間に SPACE でもっと高く"],
	[2, 1, "trail", "追跡の間\nまん中に入ると泡の繭に包まれる。自分の足あとを追うシャボン玉に追いつかれると、部屋の外へ転がし出される。ときどき泡があふれる (高いブロックへ)"],
	[2, 2, "fork", "分岐路\nボタンを踏むとその道の膜が開く (宝箱か罠)。片方を開けると、もう片方は閉ざされる"],
	[3, 1, "bridge", "細い橋\n両側の大砲から弾むシャボン玉。当たると弾かれて落ちる"],
	[3, 2, "wind", "風の渡り廊下\nランプが黄色に点滅したら風が来る。緑の「風よけの泡」の中は安全"],
	[4, 1, "chase", "狭い通路\n入ると後ろから巨大なシャボン玉が転がってくる。止まるな!"],
	[4, 2, "bubblemaze", "泡の林\n泡の柱に触れると、その色の効果を受ける。金の縞の柱は割れない"],
	[5, 1, "loop", "巡回の回廊\n大きなシャボン玉が回り続ける。くぼみに隠れるか走り抜ける。くぼみはときどき抜ける。巻き込まれると転がされつづける (もがいて割れる)"],
	[5, 2, "bath", "泡風呂の間\n腰まで泡がたまった床。歩きにくく、中にいると泡が少しずつ体にくっつく"],
	[6, 1, "squeezeway", "泡壁の細道\n両側が泡の壁の通路を、横歩きで進む。迫ってくる膜を押し返せないと、壁の泡に取り込まれて入口へ戻される"],
	[6, 2, "crusher", "迫るシャボン玉の部屋\n床の線が光ると、泡の群れが両側から寄ってくる。挟まれると少しのあいだ動けず、入口へ戻される"],
]

const CHAR_TEXT := {
	"^": "泡噴出孔\n吸い寄せてから泡の柱を噴き上げる",
	"v": "天井の泡噴出孔",
	"P": "感圧板\n踏むと泡がふくらむ / 追いかけてくる",
	"x": "隠しスイッチ\n1枚だけ色がほんのり違う石畳",
	"t": "落とし穴\n少し暗い石畳",
	"C": "天井の待ち伏せシャボン\n真下を通ると落ちてくる",
	"O": "巡回する大シャボン",
	"W": "シャボン膜の輪っか\n膜を針で割ってからくぐる",
	"n": "泡砲台\n光ったら撃ってくる。針で詰まらせられる",
	"&": "シャボン花\n乗ると開いて包む。ときどき泡をばら撒く",
	"@": "泡の繭\n近づくとドームに閉じ込める (針で4回)",
	"r": "泡の竜巻\n走れば振り切れる。針4回で散る",
	"~": "石けん床 (つるつる滑る)",
	"f": "泡沼\n立っていると手足に泡がまとわりつく",
	"p": "泡だまり\n落ちると運び戻される",
	"2": "送風機\n穴の方へ押し流す",
	"T": "宝箱",
	"M": "ミミック\nふたの隙間から泡が漏れている",
	"h": "気力の薬",
	"l": "泡ほどきの香水
R で使う。体の泡がランダムに 1 つ〜全部ほどける",
	"c": "泡除けの灯火 (復活地点)",
	"e": "灯火のかけら\n3つ集めると灯が1つ増える",
	"R": "清めの泉\nE で体の泡を洗い流す (ふだんは1回だけ。ここでは湧き直す)",
	"{": "寄せ集まる泡の罠\n踏むとまわりの泡が押し寄せる。走って出るか、針で割る",
}


# T キーのワープの行き先: [{"name": 分類の名前, "items": [行き先]}]
#  行き先: {"title": 展示の案内文 (訳してから 1 行目を使う), "cell": 立つマス, "yaw": 向き} か {"title", "arena": 戦いの場}
#  1 つの分類は 9 個まで (数字キー 1〜9 で選ぶ)
static func warp_groups() -> Array:
	var lobby: Array = []
	for cx in COLS:
		if cx == 0:
			# 見本の泡の部屋 (スタートの東どなり)。いちばん上の段の左はしは灯火と薬だけなので、この行き先に置きかえた
			lobby.append({"title": "見本の泡と道具\n泡の効果の見本のほか、宝箱・ミミック・清めの泉・薬・灯もある", "short": LOBBY_SHORT[0],
				"cell": SAMPLE_ORG + Vector2i(4, 6), "yaw": 0.0})
		else:
			lobby.append({"title": LOBBY[cx]["title"], "short": LOBBY_SHORT[cx], "cell": Vector2i(cx * STEP + 4, 2), "yaw": PI})
	var rows_a: Array = []
	var rows_b: Array = []
	for ex in EXHIBITS:
		var cx: int = ex[0]
		var cy: int = ex[1]
		var tpl: Dictionary = Gen.TEMPLATES[ex[2]]
		# 部屋の北の入口の、ひとつ手前 (部屋の外) に立って、南を向く
		var top: Vector2i = Vector2i(cx * STEP + 1, cy * STEP + 1) + Gen.tpl_open_cell(tpl, 0)
		var item := {"title": ex[3], "short": EXHIBIT_SHORT[ex[2]], "cell": top + Vector2i(0, -1), "inner": top, "yaw": PI}
		if cy == 1:
			rows_a.append(item)
		else:
			rows_b.append(item)
	for list in [rows_a, rows_b]:
		list.sort_custom(func(a, b) -> bool: return (a["cell"] as Vector2i).x < (b["cell"] as Vector2i).x)
	var halls: Array = [
		{"title": "スタート地点", "start": true},
		{"title": "敵の部屋", "cell": ARENA_ORG + Vector2i(11, 4), "yaw": PI},
		{"title": "ボスの間", "cell": HALL_ORG + Vector2i(7, 2), "yaw": PI},
		{"title": "泡の大塔", "arena": "tower"},
		{"title": "ワープ部屋", "cell": HUB_ORG + HUB_ARRIVE, "yaw": PI, "hub": true},
		{"title": "泡だまりの海
F3 で空中飛行。ぜんぶ泡だまりの上に、ゲームオーバーの姿で浮かべる", "short": "泡だまりの海", "cell": POOL_ORG + Vector2i(1, 4), "yaw": -PI * 0.5},
	]
	var bosses: Array = []
	for bl in BOSS_LIGHTS:
		bosses.append({"title": bl[1], "arena": bl[0], "join": true})
	# ゲームオーバーの部屋: ふつうの部屋と、中ボスに敗れたときのボス別の部屋 (どれも部屋づくりで作りかえられる)
	var overs: Array = [{"title": "ゲームオーバーの部屋\nどの中ボスでもないときの部屋 (部屋づくりで作りかえられる)", "short": "ふつうの部屋", "arena": "over"}]
	for k in OverRooms.KEYS:
		overs.append({"title": OverRooms.TITLES[k], "short": OverRooms.SHORTS[k], "arena": "over:" + String(k)})
	return [
		{"name": "見本と撮影 (いちばん上の段)", "items": lobby},
		{"name": "仕掛け部屋 (2段目)", "items": rows_a},
		{"name": "仕掛け部屋 (3段目)", "items": rows_b},
		{"name": "スタート・敵の部屋・ボスの間・泡の大塔・ワープ部屋", "items": halls},
		{"name": "中ボス・ラスボスの戦いの場", "items": bosses},
		{"name": "ゲームオーバーの部屋 (中ボスごと)", "items": overs},
	]


# 見本の泡の部屋の、壁ぞいに並べる場所 (部屋の左上から数える。ドアのまわりの 3 マスはあける)。15 個ぶん
static func sample_ring() -> Array:
	var per: Array = []
	var w := SAMPLE_SIZE.x
	var h := SAMPLE_SIZE.y
	for x in w:
		per.append(Vector2i(x, 0))
	for z in range(1, h):
		per.append(Vector2i(w - 1, z))
	for x in range(w - 2, -1, -1):
		per.append(Vector2i(x, h - 1))
	for z in range(h - 2, 0, -1):
		per.append(Vector2i(0, z))
	var cand: Array = []
	for c in per:
		if (c.x == 0 or c.x == w - 1) and absi(c.y - 4) <= 1:
			continue     # 西と東のドアのまわり
		cand.append(c)
	var out: Array = []
	var n := STAND_KINDS.size()
	for i in n:
		out.append(cand[int(floor(float(i) * float(cand.size()) / float(n)))])
	return out


static func _w(c: Vector2i, y: float) -> Vector3:
	return Vector3((c.x + 0.5) * CELL, y, (c.y + 0.5) * CELL)


static func build() -> Dictionary:
	var W := maxi(COLS * STEP + 1, POOL_ORG.x + POOL_SIZE.x + 1)
	var H := HUB_ORG.y + HUB_SIZE.y + 1
	var grid: Array = []
	for z in H:
		var row: Array = []
		row.resize(W)
		row.fill("#")
		grid.append(row)
	var heights: Dictionary = {}
	var ceil: Dictionary = {}
	var cannon_kinds: Dictionary = {}
	var pieces: Array = []
	var signs: Array = []
	var rooms: Array = []   # [org, size]

	# ---- ロビー ----
	var stand_i := 0
	for cx in COLS:
		var lob: Dictionary = LOBBY[cx]
		var org := Vector2i(cx * STEP + 1, 1)
		rooms.append([org, Vector2i(N, N)])
		var seen := {}
		for tz in N:
			for tx in N:
				var ch := String(lob["rows"][tz])[tx]
				var c := org + Vector2i(tx, tz)
				if ch == "i":
					var k: String = STAND_KINDS[mini(stand_i, STAND_KINDS.size() - 1)]
					stand_i += 1
					pieces.append({"type": "stand", "cell": c, "kind": k})
					signs.append({"type": "sign", "pos": _w(c, 2.75), "text": KIND_TEXT[k], "size": 0.5})
					ch = "."
				elif CHAR_TEXT.has(ch) and not seen.has(ch):
					seen[ch] = true
					var y := 2.6
					if ch == "p":
						y = 1.6
					signs.append({"type": "sign", "pos": _w(c, y) + (Vector3(1.6, 0, 0) if ch == "2" else Vector3.ZERO), "text": CHAR_TEXT[ch], "size": 0.62})
				grid[c.y][c.x] = ch
		signs.append({"type": "sign", "pos": _w(org + Vector2i(3, 0), 3.9) + Vector3(0, 0, -1.4), "text": lob["title"], "size": 0.72})
		# ロビーどうし (東西) と、下の段への出入口
		if cx < COLS - 1:
			grid[4][cx * STEP + 8] = "."
		grid[8][cx * STEP + 4] = "."

	# ---- 仕掛け部屋 ----
	for ex in EXHIBITS:
		var cx: int = ex[0]
		var cy: int = ex[1]
		var nm: String = ex[2]
		var tpl: Dictionary = Gen.TEMPLATES[nm]
		var dims: Vector2i = Gen.tpl_dims(tpl)
		var org := Vector2i(cx * STEP + 1, cy * STEP + 1)
		var size := dims
		rooms.append([org, size])
		var gates: Array = []
		var buttons: Array = []
		var safe: Array = []
		var rows_t: Array = tpl["rows"]
		for tz in dims.y:
			for tx in dims.x:
				var ch := String(rows_t[tz])[tx]
				var c := org + Vector2i(tx, tz)
				match ch:
					"+":
						heights[c] = Vector3(1.3, 0, 0)
						ch = "."
					"=":
						gates.append(c)
						ch = "."
					"j":
						buttons.append(c)
						ch = "."
					"_":
						safe.append(c)
						ch = "."
					"?", "!", "g", "/":
						ch = "."
					"$":
						ch = "h"
					"w":
						ch = "W"
				grid[c.y][c.x] = ch
				if tpl.has("hrow") and not Gen.WALLISH.contains(ch):
					var hr: Array = tpl["hrow"][tz]
					var grad := Vector2.ZERO
					if int(hr[1]) >= 0:
						var sv: Vector2i = Gen.SIDES[int(hr[1])]
						grad = Vector2(sv.x, sv.y) * float(hr[2])
					heights[c] = Vector3(float(hr[0]), grad.x, grad.y)
				if tpl.has("ceil"):
					ceil[c] = float(tpl["ceil"])
				if tpl.has("cannon_kinds") and Gen.CANNON_CH.has(ch):
					cannon_kinds[c] = tpl["cannon_kinds"]
		# 大砲の候補 (*) は部屋の中を向く大砲に
		for tz in dims.y:
			for tx in dims.x:
				var c := org + Vector2i(tx, tz)
				if grid[c.y][c.x] == "*":
					grid[c.y][c.x] = Gen._cannon_dir(grid, c, false, org, size)
		# 2段目の部屋の上の出入口
		if cy == 2:
			grid[16][cx * STEP + 4] = "."
			# いちばん下の段 (敵の部屋 / ボスの間) への出入口
			var bc: Vector2i = Gen.tpl_open_cell(tpl, 2)
			var below := cx * STEP + 4
			if below < HALL_ORG.x + HALL_SIZE.x and (tpl["open"] as Array).has(2) and not Gen.WALLISH.contains(String(rows_t[bc.y])[bc.x]):
				grid[ARENA_ORG.y - 1][cx * STEP + 4] = "."
		var top := org + Gen.tpl_open_cell(tpl, 0)
		var bot := org + Gen.tpl_open_cell(tpl, 2)
		var hy := float((heights.get(top, Vector3.ZERO) as Vector3).x)
		signs.append({"type": "sign", "pos": _w(top, hy + 3.3) + Vector3(0, 0, 1.0), "text": ex[3], "size": 0.8})
		match tpl.get("set", ""):
			"slope":
				pieces.append({"type": "roller", "top": org + Vector2i(3, 2), "bottom": org + Vector2i(3, dims.y - 1), "top_h": 5.5, "org": org, "size": size})
			"chase":
				pieces.append({"type": "chase", "org": org, "a": top, "b": bot,
					"out_a": top + Gen.SIDES[0], "out_b": bot + Gen.SIDES[2]})
			"trail":
				var open: Array = []
				for s in tpl["open"]:
					var oc: Vector2i = org + Gen.OPEN_CELL[s]
					# つながっている出入口だけ (上と、下の段への出入口)
					if s == 0 or (s == 2 and cy == 1):
						open.append(oc)
				pieces.append({"type": "trail", "org": org, "open": open})
			"fork":
				pieces.append({"type": "fork", "org": org, "gates": gates, "buttons": buttons})
			"wind":
				pieces.append({"type": "wind", "org": org, "size": size, "safe": safe})
			"loop":
				pieces.append({"type": "loop", "org": org})
			"squeeze", "crusher":
				pieces.append({"type": tpl["set"], "org": org, "a": top, "b": bot})

	# ---- いちばん下の段: 敵の部屋とボスの間 ----
	for org_sz in [[ARENA_ORG, ARENA_SIZE], [HALL_ORG, HALL_SIZE]]:
		var o: Vector2i = org_sz[0]
		var sz: Vector2i = org_sz[1]
		rooms.append([o, sz])
		for z in sz.y:
			for x in sz.x:
				grid[o.y + z][o.x + x] = "."
	grid[ARENA_ORG.y + 3][HALL_ORG.x - 1] = "."      # 敵の部屋 ⇔ ボスの間
	# 敵の部屋: 隠れられる柱が3本。南の壁ぎわにボタンが並ぶ
	for x in [5, 11, 17]:
		grid[ARENA_ORG.y + 3][ARENA_ORG.x + x] = "#"
	for i in ENEMY_BUTTONS.size():
		var b: Array = ENEMY_BUTTONS[i]
		pieces.append({"type": "gbutton", "cell": ARENA_ORG + Vector2i(1 + i * 2, 6), "code": b[0], "label": b[1]})
	pieces.append({"type": "gbutton", "cell": ARENA_ORG + Vector2i(21, 6), "code": "clear", "label": "おかたづけ\n(呼んだ敵をみんな消す)"})
	pieces.append({"type": "gwarp", "cell": ARENA_ORG + Vector2i(21, 3), "to": LOBBY_BACK, "label": "スタートの部屋へ戻る"})
	for x in [4, 16]:
		signs.append({"type": "sign", "pos": _w(ARENA_ORG + Vector2i(x, 0), 3.9) + Vector3(0, 0, -1.4),
			"text": "敵の部屋\nはじめは誰もいない。南の壁ぎわのボタンを踏むと、上に書かれた敵が出てくる。\n乗ったまま E でもう1体… 押せば押すほど出てくる", "size": 0.72})
	# ボスの間: 光に触れると、その中ボス / ラスボスの戦いの場へ
	for i in BOSS_LIGHTS.size():
		var bl: Array = BOSS_LIGHTS[i]
		pieces.append({"type": "gwarp", "cell": HALL_ORG + Vector2i(BOSS_LIGHT_X[i], 5), "arena": bl[0], "label": bl[1],
			"label_y": 3.4 if i % 2 == 0 else 4.35})
	pieces.append({"type": "gwarp", "cell": HALL_ORG + Vector2i(16, 1), "to": LOBBY_BACK, "label": "スタートの部屋へ戻る"})
	signs.append({"type": "sign", "pos": _w(HALL_ORG + Vector2i(7, 0), 3.9) + Vector3(0, 0, -1.4),
		"text": "ボスの間\n光に触れると、その中ボス / ラスボスの本来の戦いの場へ移動する\n(向こうでも力尽きない。スタート横の光か、倒すと出る魔法陣で戻ってこられる)", "size": 0.72})
	# スタートの部屋: 光だけ。ふたつの列に、行き先の光が並ぶ
	rooms.append([START_ORG, START_SIZE])
	for z in START_SIZE.y:
		for x in START_SIZE.x:
			grid[START_ORG.y + z][START_ORG.x + x] = "."
	grid[START_ORG.y + 4][START_ORG.x + 5] = "S"
	signs.append({"type": "sign", "pos": _w(START_ORG + Vector2i(5, 0), 3.9) + Vector3(0, 0, -1.4),
		"text": "スタートの部屋\n光に触れると、その場所へ移動する\n(どこからでも T → 1〜9 でも行ける)", "size": 0.72})
	var sw := func(x: int, z: int) -> Vector2i: return START_ORG + Vector2i(x, z)
	pieces.append({"type": "gwarp", "cell": sw.call(2, 2), "to": ARENA_ORG + Vector2i(11, 4), "yaw": PI, "label": "敵の部屋へ", "label_y": 3.4})
	pieces.append({"type": "gwarp", "cell": sw.call(5, 2), "to": HALL_ORG + Vector2i(7, 2), "yaw": PI, "label": "ボスの間へ", "label_y": 3.4})
	pieces.append({"type": "gwarp", "cell": sw.call(8, 2), "arena": "tower", "label": "泡の大塔へ", "label_y": 3.4})
	pieces.append({"type": "gwarp", "cell": sw.call(2, 6), "arena": "over", "label": "ゲームオーバーの部屋へ
(分身を並べて全滅の場面も作れる)", "label_y": 3.4})
	pieces.append({"type": "gwarp", "cell": sw.call(8, 6), "to": POOL_ORG + Vector2i(1, 4), "yaw": -PI * 0.5, "label": "泡だまりの海へ
(空中飛行・落ちても戻さない)", "label_y": 3.4})
	pieces.append({"type": "gwarp", "cell": sw.call(5, 8), "to": SAMPLE_ORG + Vector2i(4, 6), "yaw": 0.0, "label": "見本の泡と道具の部屋へ
(宝箱・泉・薬・灯もある)", "label_y": 4.2})
	# 見本の泡の部屋: スタートの部屋の東どなり。ドアから歩いて行ける。見本のスタンドを 1 マスおきにつめて並べる
	rooms.append([SAMPLE_ORG, SAMPLE_SIZE])
	for z in SAMPLE_SIZE.y:
		for x in SAMPLE_SIZE.x:
			grid[SAMPLE_ORG.y + z][SAMPLE_ORG.x + x] = "."
	grid[START_ORG.y + 4][START_ORG.x + START_SIZE.x] = "."     # スタートの部屋 ⇔ 見本の泡の部屋のドア
	# 見本のスタンドは、部屋のぐるりの壁ぞいに並べる (ドアの前はあける)
	var ring := sample_ring()
	for si in ring.size():
		var sk: String = STAND_KINDS[mini(si, STAND_KINDS.size() - 1)]
		var sc: Vector2i = SAMPLE_ORG + (ring[si] as Vector2i)
		pieces.append({"type": "stand", "cell": sc, "kind": sk})
		# 案内の文字が重ならないように、高さを交互にずらす
		signs.append({"type": "sign", "pos": _w(sc, 2.55 + (0.0 if si % 2 == 0 else 0.7)), "text": KIND_TEXT[sk], "size": 0.42})
	# まん中には道具の島: 宝箱・ミミック・泉・泡除けの灯・薬・香水・灯火のかけら (どれも説明つき。宝箱は復活し、薬・香水は減らない)
	for ti in SAMPLE_TOOLS.size():
		var tc: Vector2i = SAMPLE_ORG + (SAMPLE_TOOLS[ti][0] as Vector2i)
		var tch: String = SAMPLE_TOOLS[ti][1]
		grid[tc.y][tc.x] = tch
		signs.append({"type": "sign", "pos": _w(tc, 2.45 + (0.0 if ti % 2 == 0 else 0.6)), "text": CHAR_TEXT[tch], "size": 0.5})
	# 泡だまりの海: 西の足場 (3x3) のほかはぜんぶ泡だまり。見本の泡の部屋の東のドアから歩いて行ける
	rooms.append([POOL_ORG, POOL_SIZE])
	for z in POOL_SIZE.y:
		for x in POOL_SIZE.x:
			grid[POOL_ORG.y + z][POOL_ORG.x + x] = "p"
	for z in range(3, 6):
		for x in range(0, 3):
			grid[POOL_ORG.y + z][POOL_ORG.x + x] = "."
	grid[SAMPLE_ORG.y + 4][SAMPLE_ORG.x + SAMPLE_SIZE.x] = "."       # 見本の泡の部屋 ⇔ 泡だまりの海 (壁 2 マス)
	grid[SAMPLE_ORG.y + 4][SAMPLE_ORG.x + SAMPLE_SIZE.x + 1] = "."
	signs.append({"type": "sign", "pos": _w(POOL_ORG + Vector2i(1, 1), 2.6), "size": 0.5,
		"text": "泡だまりの海
ここから先はぜんぶ泡だまり。F3 で空中飛行 (SPACE 上昇 / SHIFT 下降)
Enter でその場でゲームオーバーの姿になれる。オプションで「落ちても戻さない」も選べる"})
	# 部屋の行き来 (スタートの部屋は、ワープ部屋・敵の部屋・ボスの間とも歩いてつながる)
	grid[START_ORG.y + 4][START_ORG.x - 1] = "."                      # スタートの部屋 ⇔ ワープ部屋 (壁 2 マス)
	grid[START_ORG.y + 4][START_ORG.x - 2] = "."
	grid[HALL_ORG.y + HALL_SIZE.y][START_ORG.x + 5] = "."             # ボスの間 ⇔ スタートの部屋
	grid[HUB_ORG.y - 1][HUB_ORG.x + HUB_ARRIVE.x] = "."               # 敵の部屋 ⇔ ワープ部屋
	signs.append({"type": "sign", "pos": _w(SAMPLE_ORG + Vector2i(4, 0), 3.9) + Vector3(0, 0, -1.4),
		"text": "見本の泡\n触れるとその泡の効果を受ける (針で割っても少しすると元に戻る)\n西のドアが、スタートの部屋", "size": 0.72})
	signs.append({"type": "sign", "pos": _w(SAMPLE_ORG + Vector2i(10, 0), 3.9) + Vector3(0, 0, -1.4),
		"text": "道具の島\n宝箱・ミミック・清めの泉・泡除けの灯・薬・香水・灯火のかけら\n(宝箱は復活し、薬と香水は減らない)\n東のドアが、泡だまりの海", "size": 0.72})
	pieces.append({"type": "gwarp", "cell": SAMPLE_ORG + Vector2i(2, 2), "to": LOBBY_BACK, "label": "スタートの部屋へ戻る"})
	pieces.append({"type": "gwarp", "cell": POOL_ORG + Vector2i(2, 3), "to": SAMPLE_ORG + Vector2i(4, 6), "yaw": PI * 0.5, "label": "見本の泡の部屋へ戻る"})

	# ---- ワープ部屋: すべての行き先の光が、分類ごとの列になって並ぶ ----
	rooms.append([HUB_ORG, HUB_SIZE])
	for z in HUB_SIZE.y:
		for x in HUB_SIZE.x:
			grid[HUB_ORG.y + z][HUB_ORG.x + x] = "."
	var groups: Array = warp_groups()
	var hub_rows: Array = []
	for g in groups:
		var list: Array = []
		for it in g["items"]:
			if not it.get("hub", false):
				list.append(it)
		hub_rows.append(list)
	for r in hub_rows.size():
		var rz: int = HUB_ROW_Z[r]
		signs.append({"type": "sign", "pos": _w(HUB_ORG + Vector2i(1, rz), 2.3), "text": HUB_ROW_NAMES[r], "size": 0.55})
		var list: Array = hub_rows[r]
		for i in list.size():
			var it: Dictionary = list[i]
			var lc := HUB_ORG + Vector2i(HUB_X0 + i * HUB_DX, rz)
			var label: String = String(it.get("short", it["title"]))
			var ly := 3.0 if i % 2 == 0 else 4.0
			if it.has("arena"):
				pieces.append({"type": "gwarp", "cell": lc, "arena": it["arena"], "label": label, "label_y": ly})
			elif it.get("start", false):
				pieces.append({"type": "gwarp", "cell": lc, "to": LOBBY_BACK, "yaw": PI, "label": label, "label_y": ly})
			else:
				# 仕掛け部屋の入口の手前が壁のとき (つながっていない) は、入口のなかへ
				var dest: Vector2i = it["cell"]
				if grid[dest.y][dest.x] == "#" and it.has("inner"):
					dest = it["inner"]
				pieces.append({"type": "gwarp", "cell": lc, "to": dest, "yaw": float(it["yaw"]), "label": label, "label_y": ly})
	signs.append({"type": "sign", "pos": _w(HUB_ORG + Vector2i(HUB_ARRIVE.x, 0), 3.9) + Vector3(0, 0, -1.4),
		"text": "ワープ部屋
行きたい場所の光に触れると、そこへ移動する (T キーの一覧と同じ行き先)
どこからでも T → 1〜9 でも行ける", "size": 0.72})
	# ワープ部屋への光 (スタートの部屋・敵の部屋・ボスの間)
	var hub_to := HUB_ORG + HUB_ARRIVE
	pieces.append({"type": "gwarp", "cell": sw.call(5, 6), "to": hub_to, "yaw": PI, "label": "ワープ部屋へ
(行き先の光が並ぶ)", "label_y": 3.4})
	pieces.append({"type": "gwarp", "cell": ARENA_ORG + Vector2i(21, 1), "to": hub_to, "yaw": PI, "label": "ワープ部屋へ", "label_y": 3.4})
	pieces.append({"type": "gwarp", "cell": HALL_ORG + Vector2i(16, 3), "to": hub_to, "yaw": PI, "label": "ワープ部屋へ", "label_y": 3.4})

	var map: Array = []
	for z in H:
		map.append("".join(PackedStringArray(grid[z])))
	pieces.append_array(signs)
	return {"map": map, "heights": heights, "ceil": ceil, "cannon_kinds": cannon_kinds, "set_pieces": pieces, "rooms": rooms,
		"enemy_room": [ARENA_ORG, ARENA_SIZE]}
