extends RefCounted
# 部屋づくりで作った部屋の保存・共有コード・層の設定への変換 (user://rooms.json)。
#  部屋 1 つ: {"name", "w", "h", "rows": [h 行 × w 文字], "theme": 0〜, "pose": ゲームオーバーの部屋の主人公の状態}
#  文字は層の地図と同じ記号 (levels.gd の先頭)。外側の壁は自動でつく。
#  浮ける敵や天井の仕掛けは、穴の上に置くと床を作らずに浮かぶ ("air" に "x,z" を入れる)。
#  スポナー (記号 9) の中身は "spawners" の {"x,z": {"enemy", "every", "max", "break"}}。
#  キャラクター (記号 0) の中身は "chars" の {"x,z": {"who", "pose", "dir"}}。who はモデルの名前だけで、モデル自体は入らない。
#  ルール ("rules"): {"goal": ゴールのしかた, "cond": 次へ進む条件, "enemy": 条件の敵の記号, "count": 条件の数, "gimmick": 部屋の異変}。clean_rules() を通す。
#  ゲート (記号 |) の中身は "gates" の {"x,z": {"to": 行き先の部屋の名前}}。"to" が空なら、部屋の一覧の次の部屋。
#   行き先がない (一覧のいちばん最後・名前の部屋がない) ゲームは、出口と同じ (クリア)。部屋をゲートでつなげれば、自分のダンジョンになる。
#  共有コードや保存ファイルは、人から受け取ったり手で書き換えたりできるので、必ず clean() で確かめてから使う。

const OverRooms = preload("res://scripts/over_rooms.gd")
const PATH := "user://rooms.json"
const PREFIX := "AWA1:"            # 共有コードの先頭
const DPREFIX := "AWD1:"           # ゲートでつながった部屋をまとめた共有コードの先頭
const MIN_SIZE := 5
const MAX_W := 28
const MAX_H := 24
const DEF_W := 13
const DEF_H := 11
const NAME_MAX := 24
const MAX_ROOMS := 60
const CODE_MAX := 60000            # 共有コードの長さの上限 (ゲートでつないだ部屋のまとめも入る)
const DATA_MAX := 32768            # 中身を開いたときの大きさの上限
const MAX_ENEMIES := 30
const MAX_THINGS := 220            # 床・壁・穴などの地形のほかに置ける数
const MAX_LAMPS := 12
const MAX_GATES := 4
const CEIL_MIN := 4.0                # 部屋の天井の高さ (m)。ボス別のゲームオーバーの部屋だけが決める
const CEIL_MAX := 14.0
const DUNGEON_ROOMS := 12          # 共有コードにまとめる部屋の数の上限 (ゲートでつながった部屋)

# 置けるもの [記号, 名前, 分類, マス目の文字, 色]
const PALETTE := [
	[".", "床", "地形", "", Color(0.33, 0.31, 0.45)],
	["#", "壁", "地形", "", Color(0.72, 0.68, 0.82)],
	["~", "石けん床", "地形", "石", Color(0.45, 0.72, 0.85)],
	["f", "泡沼", "地形", "沼", Color(0.78, 0.85, 0.95)],
	[":", "泡風呂", "地形", "風", Color(0.95, 0.72, 0.86)],
	["p", "穴 (泡だまり)", "地形", "穴", Color(0.1, 0.12, 0.24)],
	["b", "細い橋", "地形", "橋", Color(0.62, 0.5, 0.36)],
	["o", "足場", "地形", "足", Color(0.45, 0.4, 0.3)],
	["q", "沈む足場", "地形", "沈", Color(0.4, 0.33, 0.3)],
	["u", "動く足場", "地形", "動", Color(0.36, 0.44, 0.34)],
	["a", "跳ねる泡", "地形", "跳", Color(0.82, 0.7, 0.24)],
	["z", "崩れる石けん床", "地形", "崩", Color(0.36, 0.56, 0.68)],
	["y", "崩れる石の床", "地形", "崩", Color(0.46, 0.4, 0.46)],
	["t", "落とし穴", "地形", "落", Color(0.24, 0.22, 0.3)],
	[",", "床のくぼみ", "地形", "凹", Color(0.28, 0.27, 0.38)],

	["^", "泡噴出孔", "仕掛け", "噴", Color(0.28, 0.58, 0.8)],
	["v", "天井の泡噴出孔", "仕掛け", "天", Color(0.28, 0.46, 0.72)],
	["C", "天井の待ち伏せ泡", "仕掛け", "待", Color(0.42, 0.42, 0.78)],
	["P", "感圧板", "仕掛け", "圧", Color(0.62, 0.42, 0.62)],
	["x", "隠しスイッチ", "仕掛け", "隠", Color(0.5, 0.36, 0.5)],
	["O", "巡回する大シャボン", "仕掛け", "巡", Color(0.4, 0.66, 0.86)],
	["W", "シャボン膜の輪っか", "仕掛け", "輪", Color(0.62, 0.5, 0.86)],
	["Q", "泡の壁 (割れる)", "仕掛け", "柱", Color(0.56, 0.76, 0.92)],
	["U", "泡の壁 (割れない)", "仕掛け", "剛", Color(0.4, 0.56, 0.78)],
	["&", "シャボン花", "仕掛け", "花", Color(0.86, 0.46, 0.7)],
	["@", "泡の繭", "仕掛け", "繭", Color(0.74, 0.6, 0.86)],
	["{", "寄せ集まる泡の罠", "仕掛け", "寄", Color(0.5, 0.7, 0.9)],
	["n", "泡砲台", "仕掛け", "砲", Color(0.6, 0.46, 0.34)],
	["r", "泡の竜巻", "仕掛け", "竜", Color(0.42, 0.7, 0.72)],
	["I", "天井の大泡", "仕掛け", "大", Color(0.62, 0.8, 0.95)],
	[">", "泡大砲 → (壁になる)", "仕掛け", "砲→", Color(0.66, 0.44, 0.3)],
	["<", "泡大砲 ← (壁になる)", "仕掛け", "←砲", Color(0.66, 0.44, 0.3)],
	["A", "泡大砲 ↑ (壁になる)", "仕掛け", "砲↑", Color(0.66, 0.44, 0.3)],
	["V", "泡大砲 ↓ (壁になる)", "仕掛け", "砲↓", Color(0.66, 0.44, 0.3)],
	["1", "送風機 ↑ (壁になる)", "仕掛け", "扇↑", Color(0.36, 0.54, 0.5)],
	["2", "送風機 → (壁になる)", "仕掛け", "扇→", Color(0.36, 0.54, 0.5)],
	["3", "送風機 ↓ (壁になる)", "仕掛け", "扇↓", Color(0.36, 0.54, 0.5)],
	["4", "送風機 ← (壁になる)", "仕掛け", "←扇", Color(0.36, 0.54, 0.5)],

	["s", "泡スライム", "敵", "ス", Color(0.24, 0.7, 0.54)],
	["d", "中泡スライム", "敵", "中ス", Color(0.2, 0.62, 0.48)],
	["m", "シャボン魔導士", "敵", "魔", Color(0.52, 0.36, 0.78)],
	["K", "泡吹き蟹", "敵", "蟹", Color(0.82, 0.42, 0.34)],
	["J", "泡クラゲ", "敵", "海", Color(0.86, 0.5, 0.78)],
	["Z", "泡コウモリ", "敵", "コ", Color(0.34, 0.3, 0.52)],
	["L", "シャボンの妖精", "敵", "妖", Color(0.9, 0.66, 0.86)],
	["w", "泡羊", "敵", "羊", Color(0.92, 0.88, 0.8)],
	["G", "泡ゴーレム (中ボス)", "敵", "岩", Color(0.55, 0.5, 0.62)],
	["H", "巨大泡スライム (中ボス)", "敵", "巨ス", Color(0.16, 0.55, 0.5)],
	["N", "泡ドラゴン (中ボス)", "敵", "龍", Color(0.72, 0.34, 0.5)],
	["Y", "泡クラゲの女王 (中ボス)", "敵", "女王", Color(0.76, 0.32, 0.72)],
	["}", "シャボンオクトパス (中ボス)", "敵", "蛸王", Color(0.78, 0.5, 0.9)],
	["F", "アルラウネ (中ボス)", "敵", "花王", Color(0.9, 0.5, 0.7)],
	["X", "シャボンガニ (中ボス)", "敵", "巨蟹", Color(0.86, 0.42, 0.4)],

	["S", "スタート (主人公の場所)", "置き物", "始", Color(0.95, 0.78, 0.3)],
	["E", "出口の魔法陣", "置き物", "出", Color(0.35, 0.65, 1.0)],
	["c", "泡除けの灯火", "置き物", "灯", Color(0.9, 0.62, 0.25)],
	["D", "虹の膜の扉", "置き物", "扉", Color(0.8, 0.55, 0.85)],
	["k", "虹のしずく (鍵)", "置き物", "鍵", Color(0.95, 0.85, 0.4)],
	["h", "気力の薬", "置き物", "薬", Color(0.9, 0.35, 0.5)],
	["l", "泡ほどきの香水", "置き物", "香", Color(0.68, 0.52, 0.95)],
	["R", "清めの泉", "置き物", "泉", Color(0.35, 0.72, 0.9)],
	["e", "灯火のかけら", "置き物", "片", Color(0.9, 0.55, 0.2)],
	["T", "宝箱", "置き物", "宝", Color(0.68, 0.46, 0.2)],
	["M", "ミミック", "置き物", "偽", Color(0.58, 0.36, 0.24)],
	["|", "ゲート (次の部屋へ)", "置き物", "門", Color(1.0, 0.62, 0.86)],

	["5", "飾りの泡の群れ", "飾り", "泡群", Color(0.6, 0.72, 0.95)],
	["6", "大きな飾り泡", "飾り", "大泡", Color(0.72, 0.62, 0.95)],
	["7", "灯りの泡", "飾り", "明", Color(0.98, 0.9, 0.6)],
	["8", "泡のクッション", "飾り", "寝", Color(0.92, 0.8, 0.92)],
	["i", "竜の卵", "飾り", "卵", Color(0.95, 0.86, 0.62)],
	["j", "牢の柵", "飾り", "柵", Color(0.5, 0.52, 0.6)],
	["g", "ゆれる触手", "飾り", "触", Color(0.8, 0.6, 0.95)],

	["9", "敵が沸くスポナー", "敵", "沸", Color(0.62, 0.3, 0.42)],
	["0", "キャラクター (飾り)", "置き物", "人", Color(0.95, 0.55, 0.6)],
]
const CATEGORIES := ["地形", "仕掛け", "敵", "置き物", "飾り"]
# 置けるものの説明 (部屋づくりの画面に出る。記号 → 説明)
const DESC := {
	".": "ふつうの床。",
	"#": "通れない壁。部屋のまわりには、自動で壁がつく。",
	"~": "つるつる滑る床。止まりにくく、少し速く走れる。",
	"f": "ふわふわの泡がたまった沼。歩くとかなり遅くなる。",
	":": "腰までの泡がたまった床。遅くなり、泡がくっつく。",
	"p": "落ちると泡に包まれて、近くの床へ運び戻される。",
	"b": "穴の上にかかる細い橋。踏みはずすと落ちる。",
	"o": "穴の上に浮かぶ足場。飛び移って渡る。",
	"q": "乗ると、少しずつ沈んでいく足場。",
	"u": "決まった道を行き来する足場。",
	"a": "踏むと、高く跳ね上がる泡。",
	"z": "つるつるの石けんの床。崩れて穴になり、しばらくして元に戻る。",
	"y": "石の床。崩れて穴になり、しばらくして元に戻る。",
	"t": "ふつうの床に見えるが、踏むと崩れて落ちる。",
	",": "ゆるくくぼんだ床。ときどき底が抜ける。",
	"^": "床から泡を吹き上げる。触れると包まれる。",
	"v": "天井から泡を降らせる。",
	"C": "天井にひそんでいて、近づくと落ちてくる泡。",
	"P": "踏むと、仕掛けが動く板。",
	"x": "見えない床のスイッチ。踏むと、仕掛けが動く。",
	"O": "通路を行き来する大きなシャボン玉。巻き込まれると転がされる。",
	"W": "くぐると、膜に触れて効果を受ける輪。",
	"Q": "針で割れる泡の壁。しばらくすると、また膨らむ。",
	"U": "針で割れない泡の壁。触れると包まれる。",
	"&": "乗ると開いて包み込む花。周期的に泡もばらまく。",
	"@": "近づくと、ドームに閉じ込める繭。",
	"{": "踏むと、まわりの泡が押し寄せてきて挟まれる罠。",
	"n": "床から生えたノズル。狙い撃ち・回転・打ち上げで泡を撃つ。",
	"r": "近づく人を吸い寄せる、泡の竜巻。",
	"I": "針で割ると落ちる大きな泡。真下の巨大泡スライムを下じきにできる。",
	">": "壁の中から、右へ泡を撃つ大砲。",
	"<": "壁の中から、左へ泡を撃つ大砲。",
	"A": "壁の中から、上へ泡を撃つ大砲。",
	"V": "壁の中から、下へ泡を撃つ大砲。",
	"1": "壁の中から、上へ風を送る送風機。",
	"2": "壁の中から、右へ風を送る送風機。",
	"3": "壁の中から、下へ風を送る送風機。",
	"4": "壁の中から、左へ風を送る送風機。",
	"s": "泡を撃ってくる、いちばん基本の敵。",
	"d": "跳ねて近づき、触れると丸呑みする。",
	"m": "魔法で泡を撃ってくる魔導士。",
	"K": "横歩きで近づいて、泡を吹く蟹。",
	"J": "宙に浮かぶクラゲ。縮んだ相手をかさの中に呑みこむ。",
	"Z": "飛びまわって、泡を当ててくるコウモリ。",
	"L": "泡の輪を閉じて、閉じ込めようとする妖精。",
	"w": "眠気シャボンと催眠シャボンを遠くから飛ばしてくる羊。眠気を何個も受けるとうとうとして、鼻ちょうちんに取りこまれる。体力は低い。",
	"G": "どっしりした岩の中ボス。1 部屋に 1 体まで。",
	"H": "巨大な中ボス。プレイヤーを丸呑みする。1 部屋に 1 体まで。",
	"N": "飛びまわって襲ってくる、ドラゴンの中ボス。1 部屋に 1 体まで。",
	"Y": "宙に浮かぶ女王の中ボス。穴の上に置くと、足もとの床を作らない。1 部屋に 1 体まで。",
	"}": "虹色の大ダコの中ボス。近くに「崩れる石の床」があると、床を崩して触手を生やす。1 部屋に 1 体まで。",
	"F": "植物の中ボス。広間の隅の「根」を壊すと本体に針が効く。部屋の大きさや穴の形で、技の効き方が変わる。1 部屋に 1 体まで。",
	"S": "主人公が最初に立つ場所。穴の上に置くと、穴の上からはじまる (ゲームオーバーの部屋の姿を、泡だまりの上に浮かべたいときに。ふつうの部屋では、すぐ泡だまりに落ちて運び戻される)。",
	"E": "乗ると、先へ進む魔法陣。",
	"c": "触れると、復活地点になる灯火。",
	"D": "虹のしずく (鍵) を 1 つ使うと開く扉。",
	"k": "扉を開けるための鍵。",
	"h": "気力を回復する薬。",
	"l": "R で使うと、体についた泡がほどける香水。",
	"R": "E を押すと、体についた泡を洗い流せる泉。1回だけ使える。",
	"e": "3 つ集めると、灯が 1 つ増える。",
	"T": "開けると、中身が出てくる宝箱。",
	"M": "宝箱に化けた罠。開けようとすると襲ってくる。",
	"|": "乗ると、ほかの部屋へ進むゲート。行き先は、置く前の設定で決まる。部屋をゲートでつなげて、自分のダンジョンを作れる。",
	"5": "ただ漂っている、飾りの泡。当たりも効果もない。",
	"6": "大きな飾りの泡。当たりも効果もない。",
	"7": "ほんのり光る泡。部屋の明かりになる。",
	"8": "ふかふかの泡のクッション。当たりも効果もない。",
	"X": "巨大な蟹の中ボス。足もとは崩れる石けん床になる。置く部屋の中で近づくと動き出す。",
	"i": "泡の巣に並ぶ、大きな竜の卵。当たりも効果もない。",
	"j": "牢獄の鉄の柵。見た目だけで、通り抜けられる。",
	"g": "床からのびて、ゆらゆらゆれる虹色の触手。当たりも効果もない。",
	"9": "一定の間隔で、敵を出すかご。出す敵・間隔・数は、置く前の設定で決まる。",
	"0": "モデルのキャラクターを飾る。ポーズと向きを選べる。",
}
const NOTE_AIR := "※ 穴の上に置くと、床を作らずに宙に浮かぶ"
const NOTE_ENEMY := "※ 「敵」の数の上限に数えられる"
const ENEMY_CH := "sdmKJZLwGHNY}FX"
const BOSS_CH := "GHNY}FX"
const TERRAIN_FREE := ".#pbfo~:"     # 数の上限に入れない地形
const AIR_CH := "JZLY56vCS"          # 穴の上に置ける (浮いている敵・天井の仕掛け・浮かぶ飾り・スタート。スタートは、ゲームオーバーの部屋の姿で浮かべる用)
const GATE := "|"
const SPAWNER := "9"
const MAX_SPAWNERS := 8
const SPAWN_ENEMIES := ["s", "d", "m", "K", "J", "Z", "L", "r", "w"]
const AIR_ENEMIES := ["J", "Z", "L"]    # 穴の上のスポナーから出せる敵
const SPAWN_EVERY := [2, 60]            # 何秒ごとか [いちばん短い, いちばん長い]
const SPAWN_MAX := [1, 6]               # 1 つのスポナーから同時にいる数
const SPAWN_STD := {"enemy": "s", "every": 6, "max": 2, "break": true}
const CHARA := "0"
const MAX_CHARS := 6                    # モデルは 1 体ずつ読み込むので、少なめ
const WHO_MAX := 160                    # モデルの名前の長さの上限
const CHAR_POSES := ["stand", "bubble", "sleep", "bound", "foot", "squeeze"]
const CHAR_POSE_NAMES := {"stand": "立っている", "bubble": "シャボン玉の中でぷかぷか", "sleep": "泡の中で眠っている",
	"bound": "手足に泡がついている", "foot": "両足が泡玉に包まれている", "squeeze": "膜にむにゅむにゅ挟まれている"}
const CHAR_AIR_POSES := ["bubble", "sleep"]    # 穴の上に浮かべられるようす
const CHAR_DIR_NAMES := ["上", "右上", "右", "右下", "下", "左下", "左", "左上"]
const CHAR_STD := {"who": "@", "pose": "stand", "dir": 4}

# 部屋のルール
#  goal: "exit" 出口の魔法陣・ゲートに着いたら終わり / "clear" 条件を満たしたら、その場で終わり (条件が「なし」のときは exit と同じ)
#  cond: 出口とゲートが開く条件。"none" なし / "all" 置いた敵をすべて倒す / "type" 指定の敵を count 体倒す / "keys" 虹のしずくを count 個集める /
#        "pop" シャボン玉を count 個割る / "time" count 秒たつ
#  gimmick: 部屋の異変 ("" なし。main.gd の GIMMICKS のキー)
const RULES_STD := {"goal": "exit", "cond": "none", "enemy": "s", "count": 3, "gimmick": ""}
const GOALS := ["exit", "clear"]
const GOAL_NAMES := {"exit": "出口の魔法陣・ゲートに着く", "clear": "条件を満たすとすぐ終わる"}
const CONDS := ["none", "all", "type", "keys", "pop", "time"]
const COND_NAMES := {"none": "条件なし (いつでも出口へ行ける)", "all": "置いた敵をすべて倒す", "type": "指定した敵を倒す",
	"keys": "虹のしずくを集める", "pop": "シャボン玉を割る", "time": "時間がたつまで生き残る"}
const COUNT_SPAN := {"type": [1, 30], "keys": [1, 12], "pop": [1, 99], "time": [5, 600]}
const COUNT_UNIT := {"type": "体 (敵)", "keys": "個", "pop": "個", "time": "秒"}
const GIMMICK_KEYS := ["fog", "allure", "hypno", "rain", "slick", "damp"]

# 部屋の見た目
const THEMES := [
	{"name": "石の迷宮", "ambient": Color(0.34, 0.36, 0.55), "fog": Color(0.08, 0.10, 0.20), "light": Color(1.0, 0.82, 0.6),
		"wall": Color(0.36, 0.36, 0.48), "wall2": Color(0.48, 0.42, 0.62), "floor": Color(0.30, 0.30, 0.38), "floor2": Color(0.40, 0.38, 0.50)},
	{"name": "泡の庭園", "ambient": Color(0.28, 0.46, 0.44), "fog": Color(0.05, 0.15, 0.14), "light": Color(0.6, 1.0, 0.85),
		"wall": Color(0.24, 0.42, 0.40), "wall2": Color(0.40, 0.56, 0.44), "floor": Color(0.22, 0.34, 0.34), "floor2": Color(0.32, 0.46, 0.40)},
	{"name": "虹の深層", "ambient": Color(0.46, 0.30, 0.52), "fog": Color(0.16, 0.06, 0.18), "light": Color(1.0, 0.65, 0.95),
		"wall": Color(0.40, 0.24, 0.46), "wall2": Color(0.58, 0.34, 0.58), "floor": Color(0.32, 0.20, 0.38), "floor2": Color(0.46, 0.28, 0.50)},
	{"name": "泡の寝床", "ambient": Color(0.52, 0.42, 0.60), "fog": Color(0.20, 0.12, 0.24), "light": Color(1.0, 0.78, 0.9),
		"wall": Color(0.50, 0.38, 0.58), "wall2": Color(0.68, 0.50, 0.70), "floor": Color(0.46, 0.34, 0.52), "floor2": Color(0.60, 0.46, 0.66)},
	{"name": "明るい見学室", "ambient": Color(0.40, 0.40, 0.56), "fog": Color(0.08, 0.10, 0.18), "light": Color(1.0, 0.9, 0.75),
		"wall": Color(0.40, 0.38, 0.50), "wall2": Color(0.56, 0.48, 0.64), "floor": Color(0.34, 0.32, 0.42), "floor2": Color(0.46, 0.42, 0.54)},
]

# ゲームオーバーの部屋での主人公のようす
const POSES := ["bubble", "sleep", "bound", "squeeze", "slime", "jelly", "giant", "queen", "octo", "flower", "carry", "curl"]
const POSE_NAMES := {"bubble": "大きなシャボン玉の中でぷかぷか", "sleep": "泡の中でうとうと眠る", "bound": "手足に泡をつけたまま (歩ける)",
	"squeeze": "膜にむにゅむにゅ挟まれたまま", "slime": "中泡スライムの中でぷかぷか", "jelly": "小さくなってクラゲのかさの中",
	"giant": "巨大泡スライムの中 (動かない相手の餌)", "queen": "小さくなって泡クラゲの女王のかさの中",
	"octo": "シャボンオクトパスの頭の中", "flower": "アルラウネの天井の花のシャボン玉の中",
	"carry": "泡ゴーレムにかかげられて運ばれ、泡の海に沈められる", "curl": "泡ドラゴンが丸まって守るシャボン玉の中"}
# 中ボスに敗れたときに行く、ボス別のゲームオーバーの部屋 (中身は over_rooms.gd。ここで作りかえた分は over_by に入る)
const OVER_KEYS := OverRooms.KEYS

static var rooms: Array = []
static var over: Dictionary = {}       # 自分で作りかえたゲームオーバーの部屋 (空なら、はじめの形)
static var over_by: Dictionary = {}    # 自分で作りかえたボス別のゲームオーバーの部屋 {OVER_KEYS の 1 つ: 部屋} (なければ、はじめの形)
static var go_edit_over_key := ""     # 同じとき、どのボス別の部屋を開くか ("" = ふつうの部屋)
static var go_edit_over := false      # ギャラリーのゲームオーバーの部屋から「部屋づくり」へ移るとき、次の起動で編集画面を開く
static var persist := false            # 自動テスト中は読み書きしない


static func info(ch: String) -> Array:
	for p in PALETTE:
		if p[0] == ch:
			return p
	return []


static func new_room(name: String, w: int = DEF_W, h: int = DEF_H) -> Dictionary:
	var rows: Array = []
	for z in h:
		rows.append(".".repeat(w))
	var room := {"name": name, "w": w, "h": h, "rows": rows, "theme": 0, "pose": "bubble", "air": [], "spawners": {}, "chars": {}, "gates": {}, "rules": RULES_STD.duplicate()}
	set_cell(room, w / 2, h - 2, "S")
	set_cell(room, w / 2, 1, "E")
	return room


# はじめのゲームオーバーの部屋「泡の寝床」
static func default_over() -> Dictionary:
	var rows := [
		"7..5..6..5..7",
		".............",
		".5.&.....&.5.",
		"..s.......s..",
		"6....888....6",
		".....8S8.....",
		"6....888....6",
		"..L.......s..",
		".5.&.....&.5.",
		".............",
		"7..5..6..5..7",
	]
	return {"name": "泡の寝床", "w": 13, "h": 11, "rows": rows, "theme": 3, "pose": "bubble", "air": [], "spawners": {}, "chars": {}, "gates": {}, "rules": RULES_STD.duplicate()}


# key が OVER_KEYS のどれかなら、そのボスに敗れたときの部屋。それ以外は、ふつうのゲームオーバーの部屋
static func over_room(key: String = "") -> Dictionary:
	if OVER_KEYS.has(key):
		return (over_by[key] if over_by.has(key) else default_over_for(key)).duplicate(true)
	return (default_over() if over.is_empty() else over).duplicate(true)


static func default_over_for(key: String) -> Dictionary:
	return clean(OverRooms.default_for(key))


# 作りかえた部屋を覚える (はじめの形と同じなら、覚えない)。key は "" (ふつう) か OVER_KEYS のどれか
static func over_store(key: String, room: Dictionary) -> void:
	if OVER_KEYS.has(key):
		if room == default_over_for(key):
			over_by.erase(key)
		else:
			over_by[key] = room.duplicate(true)
	else:
		over = {} if room == default_over() else room.duplicate(true)


# その部屋を、はじめの形から作りかえてあるか
static func over_changed(key: String) -> bool:
	return over_by.has(key) if OVER_KEYS.has(key) else not over.is_empty()


static func over_reset(key: String) -> void:
	if OVER_KEYS.has(key):
		over_by.erase(key)
	else:
		over = {}


static func cell(room: Dictionary, x: int, z: int) -> String:
	return String(room["rows"][z])[x]


static func set_cell(room: Dictionary, x: int, z: int, ch: String) -> void:
	var row := String(room["rows"][z])
	room["rows"][z] = row.substr(0, x) + ch + row.substr(x + 1)


static func count_of(room: Dictionary, chars: String) -> int:
	var n := 0
	for row in room["rows"]:
		for c in String(row):
			if chars.contains(c):
				n += 1
	return n


static func things(room: Dictionary) -> int:
	var n := 0
	for row in room["rows"]:
		for c in String(row):
			if not TERRAIN_FREE.contains(c):
				n += 1
	return n


static func key(x: int, z: int) -> String:
	return "%d,%d" % [x, z]


# そのマスのものが、穴の上に浮いているか
static func is_air(room: Dictionary, x: int, z: int) -> bool:
	return (room.get("air", []) as Array).has(key(x, z))


static func spawner_at(room: Dictionary, x: int, z: int) -> Dictionary:
	return (room.get("spawners", {}) as Dictionary).get(key(x, z), {})


# 穴の上に置けるか (スポナーは出す敵が浮けるとき、キャラクターは泡の中のときだけ)
#  extra: スポナーやキャラクターの中身
static func floats(ch: String, spawner: Dictionary = {}) -> bool:
	if ch == CHARA:
		return CHAR_AIR_POSES.has(String(spawner.get("pose", CHAR_STD["pose"])))
	if ch == SPAWNER:
		return AIR_ENEMIES.has(String(spawner.get("enemy", SPAWN_STD["enemy"])))
	return AIR_CH.contains(ch)


# スポナーの中身を、使える値にそろえる
static func clean_spawner(d) -> Dictionary:
	var out := SPAWN_STD.duplicate()
	if not (d is Dictionary):
		return out
	var enemy := str(d.get("enemy", ""))
	if SPAWN_ENEMIES.has(enemy):
		out["enemy"] = enemy
	for pair in [["every", SPAWN_EVERY], ["max", SPAWN_MAX]]:
		var v = d.get(pair[0])
		if v is float or v is int:
			out[pair[0]] = clampi(int(v), pair[1][0], pair[1][1])
	var br = d.get("break", true)
	out["break"] = br if br is bool else true
	return out


static func char_at(room: Dictionary, x: int, z: int) -> Dictionary:
	return (room.get("chars", {}) as Dictionary).get(key(x, z), {})


static func gate_at(room: Dictionary, x: int, z: int) -> Dictionary:
	return (room.get("gates", {}) as Dictionary).get(key(x, z), {})


# そのマスに置いたものの中身 (スポナー・キャラクター・ゲート。なければ空)
static func extra_at(room: Dictionary, x: int, z: int) -> Dictionary:
	var ch := cell(room, x, z)
	if ch == CHARA:
		return char_at(room, x, z)
	if ch == GATE:
		return gate_at(room, x, z)
	return spawner_at(room, x, z)


static func clean_gate(d) -> Dictionary:
	var out := {"to": ""}
	if d is Dictionary:
		var to = d.get("to", "")
		if to is String:
			var t: String = (to as String).strip_edges()
			for bad in ["\n", "\r", "\t"]:
				t = t.replace(bad, " ")
			out["to"] = t.substr(0, NAME_MAX)
	return out


# 部屋の一覧 (rooms) の中の、その名前の部屋の番号 (なければ -1)
static func index_of(name: String) -> int:
	if name == "":
		return -1
	for i in rooms.size():
		if String(rooms[i]["name"]) == name:
			return i
	return -1


# ゲートの行き先の部屋 (一覧の中の)。from_room = いまの部屋。見つからないとき (最後の部屋・名前がない) は空
static func gate_target(from_room: Dictionary, cfg: Dictionary) -> Dictionary:
	var to := String(cfg.get("to", ""))
	if to != "":
		var i := index_of(to)
		return (rooms[i] as Dictionary).duplicate(true) if i >= 0 else {}
	# 行き先を決めていない: 一覧の、いまの部屋の次
	var at := index_of(String(from_room.get("name", "")))
	if at < 0 or at + 1 >= rooms.size():
		return {}
	return (rooms[at + 1] as Dictionary).duplicate(true)


# 受け取ったルールを、使える値にそろえる
static func clean_rules(d) -> Dictionary:
	var out := RULES_STD.duplicate()
	if not (d is Dictionary):
		return out
	var goal := str(d.get("goal", ""))
	if GOALS.has(goal):
		out["goal"] = goal
	var cond := str(d.get("cond", ""))
	if CONDS.has(cond):
		out["cond"] = cond
	var enemy := str(d.get("enemy", ""))
	if ENEMY_CH.contains(enemy) and enemy.length() == 1:
		out["enemy"] = enemy
	var n = d.get("count")
	if n is float or n is int:
		var span: Array = COUNT_SPAN.get(out["cond"], [1, 99])
		out["count"] = clampi(int(n), span[0], span[1])
	else:
		out["count"] = clampi(int(RULES_STD["count"]), 1, 99)
	var gm := str(d.get("gimmick", ""))
	if GIMMICK_KEYS.has(gm):
		out["gimmick"] = gm
	if out["cond"] == "none":
		out["goal"] = "exit"       # 条件がなければ、出口に着くしかない
	return out


static func rules_of(room: Dictionary) -> Dictionary:
	return clean_rules(room.get("rules", {}))


# ルールの組み合わせでうまく遊べない所があれば、その理由の文 (訳す前)。なければ ""
static func rule_warning(room: Dictionary) -> String:
	var r := rules_of(room)
	match String(r["cond"]):
		"all":
			if count_of(room, ENEMY_CH) == 0:
				return "敵が 1 体も置かれていないので、はじめから条件を満たしています"
		"type":
			var foe := String(r["enemy"])
			var placed := count_of(room, foe)
			var from_spawner := false
			for k in (room.get("spawners", {}) as Dictionary):
				if room["spawners"][k].get("enemy", "") == foe:
					from_spawner = true
			if placed == 0 and not from_spawner:
				return "その敵が部屋に置かれていないので、条件を満たせません"
			if placed < int(r["count"]) and not from_spawner:
				return "その敵は、置いてある数より多くは倒せません"
		"keys":
			if count_of(room, "k") < int(r["count"]):
				return "虹のしずくが、条件の数ぶん置かれていません"
	if String(r["goal"]) == "exit" and String(r["cond"]) != "none" and count_of(room, "E") + count_of(room, GATE) == 0:
		return "出口の魔法陣もゲートもないので、条件を満たしても進めません"
	return ""


static func clean_char(d) -> Dictionary:
	var out := CHAR_STD.duplicate()
	if not (d is Dictionary):
		return out
	var who = d.get("who", "@")
	if who is String and (who as String).length() <= WHO_MAX:
		out["who"] = who
	var pose := str(d.get("pose", ""))
	if CHAR_POSES.has(pose):
		out["pose"] = pose
	var dir = d.get("dir")
	if dir is float or dir is int:
		out["dir"] = posmod(int(dir), 8)
	return out


# その記号を置いてよいか。だめなら理由の文 (訳す前)
static func why_not(room: Dictionary, x: int, z: int, ch: String) -> String:
	var now := cell(room, x, z)
	if now == ch:
		return ""
	if now == "S" and ch != "S":
		return "スタートは消せない (別の場所に置くと、そこへ移る)"
	if ENEMY_CH.contains(ch) and not ENEMY_CH.contains(now) and count_of(room, ENEMY_CH) >= MAX_ENEMIES:
		return "敵はこれ以上置けない"
	if BOSS_CH.contains(ch) and not BOSS_CH.contains(now) and count_of(room, BOSS_CH) >= 1:
		return "中ボスは 1 つの部屋に 1 体まで"
	if ch == "7" and count_of(room, "7") >= MAX_LAMPS:
		return "灯りの泡はこれ以上置けない"
	if ch == SPAWNER and count_of(room, SPAWNER) >= MAX_SPAWNERS:
		return "スポナーはこれ以上置けない"
	if ch == GATE and count_of(room, GATE) >= MAX_GATES:
		return "ゲートはこれ以上置けない"
	if ch == CHARA and count_of(room, CHARA) >= MAX_CHARS:
		return "キャラクターはこれ以上置けない"
	if not TERRAIN_FREE.contains(ch) and TERRAIN_FREE.contains(now) and things(room) >= MAX_THINGS:
		return "置けるものの数がいっぱいです"
	return ""


# 塗る。何か変わったら true。スタートは 1 つだけ (置くと移る)
#  extra: スポナーやキャラクターを置くときの中身 / erase: 右クリック (穴の上のものは、穴を残して消す)
static func paint(room: Dictionary, x: int, z: int, ch: String, extra: Dictionary = {}, erase: bool = false) -> bool:
	if x < 0 or z < 0 or x >= int(room["w"]) or z >= int(room["h"]):
		return false
	for field in ["air", "spawners", "chars", "gates"]:
		if not room.has(field):
			room[field] = [] if field == "air" else {}
	var k := key(x, z)
	var now := cell(room, x, z)
	var air: Array = room["air"]
	var over := air.has(k)
	if erase:
		if why_not(room, x, z, ".") != "":
			return false
		var back := "p" if over else "."
		if now == back:
			return false
		set_cell(room, x, z, back)
		air.erase(k)
		(room["spawners"] as Dictionary).erase(k)
		(room["chars"] as Dictionary).erase(k)
		(room["gates"] as Dictionary).erase(k)
		return true
	# 浮けるものが置いてあるマスに「穴」を塗ると、そのまま穴の上に浮かべる
	if ch == "p" and now != "p" and floats(now, extra_at(room, x, z)):
		if over:
			return false
		air.append(k)
		air.sort()
		return true
	if why_not(room, x, z, ch) != "":
		return false
	# 中身を持つもの (スポナー / キャラクター) の入れ物
	var box := "spawners" if ch == SPAWNER else ("chars" if ch == CHARA else ("gates" if ch == GATE else ""))
	var props := {}
	if ch == SPAWNER:
		props = clean_spawner(extra)
	elif ch == CHARA:
		props = clean_char(extra)
	elif ch == GATE:
		props = clean_gate(extra)
	if now == ch:
		# 同じものを塗り直すと、中身を入れ替える
		if box != "" and extra_at(room, x, z) != props:
			room[box][k] = props
			if over and not floats(ch, props):
				air.erase(k)
			return true
		return false
	if ch == "S":
		for zz in int(room["h"]):
			var srow := String(room["rows"][zz])
			var sx := srow.find("S")
			if sx >= 0:
				# 穴の上にあったスタートは、そのまま穴にもどす
				var sk := key(sx, zz)
				room["rows"][zz] = srow.replace("S", "p" if air.has(sk) else ".")
				air.erase(sk)
	var on_pit := now == "p" or over
	set_cell(room, x, z, ch)
	air.erase(k)
	(room["spawners"] as Dictionary).erase(k)
	(room["chars"] as Dictionary).erase(k)
	(room["gates"] as Dictionary).erase(k)
	if box != "":
		room[box][k] = props
	# 穴の上に浮けるものを置くと、床は作らずに穴のまま
	if on_pit and floats(ch, props):
		air.append(k)
		air.sort()     # 並びをそろえておく (同じ部屋は、同じ中身になるように)
	return true


# 大きさを変える (左上はそのまま)。スタートがはみ出たら置き直す
static func resize(room: Dictionary, w: int, h: int) -> void:
	w = clampi(w, MIN_SIZE, MAX_W)
	h = clampi(h, MIN_SIZE, MAX_H)
	var rows: Array = []
	for z in h:
		var row := String(room["rows"][z]) if z < (room["rows"] as Array).size() else ""
		rows.append((row + ".".repeat(w)).substr(0, w))
	room["rows"] = rows
	room["w"] = w
	room["h"] = h
	var inside := func(k: String) -> bool:
		var q := k.split(",")
		return int(q[0]) < w and int(q[1]) < h
	room["air"] = (room.get("air", []) as Array).filter(inside)
	for field in ["spawners", "chars", "gates"]:
		var kept := {}
		for k in room.get(field, {}):
			if inside.call(k):
				kept[k] = room[field][k]
		room[field] = kept
	if count_of(room, "S") == 0:
		var at := Vector2i(w / 2, h / 2)
		(room["air"] as Array).erase(key(at.x, at.y))
		(room["spawners"] as Dictionary).erase(key(at.x, at.y))
		(room.get("chars", {}) as Dictionary).erase(key(at.x, at.y))
		(room.get("gates", {}) as Dictionary).erase(key(at.x, at.y))
		set_cell(room, at.x, at.y, "S")


# 受け取った部屋を確かめて、使える形にする。使えなければ空の辞書
static func clean(d) -> Dictionary:
	if not (d is Dictionary):
		return {}
	var rows_in = d.get("rows")
	if not (rows_in is Array):
		return {}
	var h: int = (rows_in as Array).size()
	if h < MIN_SIZE or h > MAX_H or not (rows_in[0] is String):
		return {}
	var w: int = (rows_in[0] as String).length()
	if w < MIN_SIZE or w > MAX_W:
		return {}
	var out := {"name": "", "w": w, "h": h, "rows": [], "theme": 0, "pose": "bubble", "air": [], "spawners": {}, "chars": {}, "gates": {}, "rules": clean_rules(d.get("rules"))}
	var nm := str(d.get("name", "")).strip_edges()
	for bad in ["\n", "\r", "\t"]:
		nm = nm.replace(bad, " ")
	out["name"] = nm.substr(0, NAME_MAX)
	var th = d.get("theme", 0)
	if th is float or th is int:
		out["theme"] = clampi(int(th), 0, THEMES.size() - 1)
	var pose := str(d.get("pose", "bubble"))
	out["pose"] = pose if POSES.has(pose) else "bubble"
	var cl = d.get("ceil")
	if (cl is float or cl is int) and float(cl) >= CEIL_MIN:
		out["ceil"] = snappedf(clampf(float(cl), CEIL_MIN, CEIL_MAX), 0.1)       # 天井の高さ (m)。ない部屋はふつうの高さ
	if d.get("sea", false) is bool and d.get("sea", false):
		out["sea"] = true                                                         # 穴 (p) を、床の高さまでの深い泡の海にする (ゴーレムの部屋)
	for z in h:
		(out["rows"] as Array).append(".".repeat(w))
	var start := Vector2i(-1, -1)
	for z in h:
		if not (rows_in[z] is String) or (rows_in[z] as String).length() != w:
			return {}
		for x in w:
			var c: String = (rows_in[z] as String)[x]
			if info(c).is_empty():
				return {}
			if c == "S":
				if start.x < 0:
					start = Vector2i(x, z)
				continue
			# 数の上限を超える分は置かれず、床のままになる
			paint(out, x, z, c)
	if start.x < 0:
		start = Vector2i(w / 2, h / 2)
		(out["spawners"] as Dictionary).erase(key(start.x, start.y))
		(out["chars"] as Dictionary).erase(key(start.x, start.y))
		(out["gates"] as Dictionary).erase(key(start.x, start.y))
	set_cell(out, start.x, start.y, "S")
	# スポナーの中身と、穴の上に浮いているマス (ものがないマスや、浮けないものは捨てる)
	var given = d.get("spawners")
	var people = d.get("chars")
	var doors = d.get("gates")
	for z in h:
		for x in w:
			if cell(out, x, z) == SPAWNER:
				var src = (given as Dictionary).get(key(x, z)) if given is Dictionary else null
				out["spawners"][key(x, z)] = clean_spawner(src)
			elif cell(out, x, z) == CHARA:
				var who = (people as Dictionary).get(key(x, z)) if people is Dictionary else null
				out["chars"][key(x, z)] = clean_char(who)
			elif cell(out, x, z) == GATE:
				var door = (doors as Dictionary).get(key(x, z)) if doors is Dictionary else null
				out["gates"][key(x, z)] = clean_gate(door)
	var air_in = d.get("air")
	if air_in is Array:
		for z in h:
			for x in w:
				var k := key(x, z)
				if (air_in as Array).has(k) and floats(cell(out, x, z), extra_at(out, x, z)):
					(out["air"] as Array).append(k)
	(out["air"] as Array).sort()
	return out


# ---- 共有コード ----

static func _room_data(room: Dictionary) -> Dictionary:
	var d := {"name": room["name"], "rows": room["rows"], "theme": room["theme"], "pose": room["pose"],
		"air": room.get("air", []), "spawners": room.get("spawners", {}), "chars": room.get("chars", {}), "gates": room.get("gates", {}),
		"rules": rules_of(room)}
	if room.has("ceil"):
		d["ceil"] = room["ceil"]
	if room.get("sea", false):
		d["sea"] = true
	return d


static func _pack(prefix: String, data) -> String:
	var bytes := JSON.stringify(data).to_utf8_buffer()
	return prefix + Marshalls.raw_to_base64(bytes.compress(FileAccess.COMPRESSION_DEFLATE))


# ゲートでつながった部屋 (先頭が room。最大 DUNGEON_ROOMS)。「次の部屋」のゲートは、行き先の名前に書き直す
static func dungeon_of(room: Dictionary) -> Array:
	var out: Array = [room.duplicate(true)]
	var seen := {String(room["name"]): true}
	var i := 0
	while i < out.size():
		var r: Dictionary = out[i]
		for k in (r.get("gates", {}) as Dictionary):
			var cfg: Dictionary = r["gates"][k]
			var tgt := gate_target(r, cfg)
			if tgt.is_empty():
				continue
			cfg["to"] = String(tgt["name"])
			if not seen.has(tgt["name"]) and out.size() < DUNGEON_ROOMS:
				seen[tgt["name"]] = true
				out.append(tgt)
		i += 1
	return out


static func share_code(room: Dictionary) -> String:
	if (room.get("gates", {}) as Dictionary).is_empty():
		return _pack(PREFIX, _room_data(room))
	var list := dungeon_of(room)
	if list.size() <= 1:
		return _pack(PREFIX, _room_data(list[0]))
	var datas: Array = []
	for r in list:
		datas.append(_room_data(r))
	return _pack(DPREFIX, {"rooms": datas})


# 戻り値: {"room": 部屋 (失敗なら空), "rooms": ゲートでつながった部屋ぜんぶ (先頭が room), "error": 理由の文 (訳す前)}
static func from_code(code: String) -> Dictionary:
	var s := code.strip_edges()
	for bad in [" ", "
", "
", "	"]:
		s = s.replace(bad, "")
	if s == "":
		return {"room": {}, "rooms": [], "error": "共有コードを入れてください"}
	var prefix := DPREFIX if s.begins_with(DPREFIX) else PREFIX
	if s.length() > CODE_MAX or not s.begins_with(prefix):
		return {"room": {}, "rooms": [], "error": "このゲームの部屋の共有コードではありません"}
	var body := s.substr(prefix.length())
	var re := RegEx.new()
	re.compile("^[A-Za-z0-9+/]+={0,2}$")
	if body.length() % 4 != 0 or re.search(body) == null:
		return {"room": {}, "rooms": [], "error": "共有コードが途中で切れているか、壊れています"}
	var packed := Marshalls.base64_to_raw(body)
	var raw := packed.decompress_dynamic(DATA_MAX * (DUNGEON_ROOMS if prefix == DPREFIX else 1), FileAccess.COMPRESSION_DEFLATE)
	if raw.is_empty():
		return {"room": {}, "rooms": [], "error": "共有コードが途中で切れているか、壊れています"}
	var json := JSON.new()
	if json.parse(raw.get_string_from_utf8()) != OK:
		return {"room": {}, "rooms": [], "error": "共有コードが途中で切れているか、壊れています"}
	var list: Array = []
	if prefix == DPREFIX:
		var given = json.data.get("rooms") if json.data is Dictionary else null
		if not (given is Array):
			return {"room": {}, "rooms": [], "error": "部屋の中身が読めません"}
		for d in given:
			var c := clean(d)
			if c.is_empty():
				return {"room": {}, "rooms": [], "error": "部屋の中身が読めません"}
			if list.size() < DUNGEON_ROOMS:
				list.append(c)
	else:
		var one := clean(json.data)
		if not one.is_empty():
			list.append(one)
	if list.is_empty():
		return {"room": {}, "rooms": [], "error": "部屋の中身が読めません"}
	return {"room": list[0], "rooms": list, "error": ""}


# 受け取った部屋 (先頭から) を一覧に足す。同じ名前の部屋があれば名前を変え、ゲートの行き先もそれに合わせる。足した先頭の番号を返す
static func add_imported(list: Array) -> int:
	var first := rooms.size()
	var taken: Dictionary = {}
	for r in rooms:
		taken[String(r["name"])] = true
	var rename := {}
	for r in list:
		var nm := String(r["name"])
		var nn := nm
		var n := 2
		while nn != "" and taken.has(nn):
			var tail := " (%d)" % n
			nn = nm.substr(0, NAME_MAX - tail.length()) + tail
			n += 1
		taken[nn] = true
		rename[nm] = nn
	for r in list:
		if rooms.size() >= MAX_ROOMS:
			break
		var c: Dictionary = r.duplicate(true)
		c["name"] = rename.get(String(r["name"]), r["name"])
		for k in (c.get("gates", {}) as Dictionary):
			var to := String(c["gates"][k].get("to", ""))
			if rename.has(to):
				c["gates"][k]["to"] = rename[to]
		rooms.append(c)
	return first


# ---- 保存 ----

static func load_book() -> void:
	persist = true
	rooms.clear()
	over = {}
	over_by = {}
	if not FileAccess.file_exists(PATH):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not (data is Dictionary):
		return
	for r in data.get("rooms", []):
		var c := clean(r)
		if not c.is_empty() and rooms.size() < MAX_ROOMS:
			rooms.append(c)
	over = clean(data.get("over", {}))
	var by = data.get("over_by", {})
	if by is Dictionary:
		for k in OVER_KEYS:
			var c := clean(by.get(k, {}))
			if not c.is_empty():
				over_by[k] = c


static func save_book() -> void:
	if not persist:
		return
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"rooms": rooms, "over": over, "over_by": over_by}, "\t"))


# ---- 層の設定にする (level.gd がそのまま組み立てる) ----

static func make_def(room: Dictionary, is_over: bool = false) -> Dictionary:
	var th: Dictionary = THEMES[clampi(int(room["theme"]), 0, THEMES.size() - 1)]
	var w: int = room["w"]
	var map: Array = ["#".repeat(w + 2)]
	var air := {}          # 穴の上に浮かべるもの {地図のマス: 記号}
	var spawners := {}     # {地図のマス: 中身}
	var chars := {}
	var gates := {}
	for z in (room["rows"] as Array).size():
		var row := String(room["rows"][z])
		var line := ""
		for x in row.length():
			var at := Vector2i(x + 1, z + 1)
			if row[x] == SPAWNER:
				spawners[at] = clean_spawner(spawner_at(room, x, z))
			elif row[x] == CHARA:
				chars[at] = clean_char(char_at(room, x, z))
			elif row[x] == GATE:
				gates[at] = clean_gate(gate_at(room, x, z))
			if is_air(room, x, z):
				air[at] = row[x]
				line += "p"
			else:
				line += row[x]
		map.append("#" + line + "#")
	map.append("#".repeat(w + 2))
	var d := {
		"name": room["name"] if String(room["name"]) != "" else "名前のない部屋",
		"intro": "" if is_over else "部屋づくりで作った部屋。ESC → 「部屋づくりにもどる」で戻れる。",
		"rules": rules_of(room), "gimmick": "" if is_over else String(rules_of(room)["gimmick"]),
		"custom_room": true, "bgm": "dungeon", "map": map, "light_spacing": 9.0, "air": air, "spawners": spawners, "chars": chars, "gates": gates,
		"cannon_kinds": ["bind", "heavy", "confuse", "sticky", "hypno", "capture"],
		"cannon_patterns": ["single", "burst", "aimed"],
		"debuffs": ["heavy", "confuse", "float", "blind", "shrink", "bind", "hiccup", "dark", "allure", "sticky", "hypno"],
		"slime_kinds": ["bind", "heavy", "sticky", "confuse"],
		"crab_kinds": ["bind", "heavy", "confuse", "sticky", "bounce"],
		"jelly_kinds": ["float", "confuse", "bind", "hypno", "shrink"],
		"bat_kinds": ["bind", "capture", "hypno", "dark"],
		"fairy_kinds": ["bind", "sticky", "heavy", "confuse", "hypno"],
		"geyser_kinds": ["capture"], "patrol_kinds": ["capture"], "turret_modes": ["track", "spin"],
	}
	for k in ["ambient", "fog", "light", "wall", "wall2", "floor", "floor2"]:
		d[k] = th[k]
	if room.has("ceil"):
		d["ceil"] = float(room["ceil"])
	if room.get("sea", false):
		d["sea"] = true
	# 崩れる石の床 (y) がある部屋は、崩れていない y をふつうの床として歩ける (シャボンオクトパスの浮島と同じ)
	for row in room["rows"]:
		if String(row).contains("y"):
			d["tile_ground"] = true
			break
	d["over_room"] = is_over
	return d
