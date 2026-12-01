extends RefCounted
# 部屋づくりで作った部屋の保存・共有コード・層の設定への変換 (user://rooms.json)。
#  部屋 1 つ: {"name", "w", "h", "rows": [h 行 × w 文字], "theme": 0〜, "pose": ゲームオーバーの部屋の主人公の状態}
#  文字は層の地図と同じ記号 (levels.gd の先頭)。外側の壁は自動でつく。
#  浮ける敵や天井の仕掛けは、穴の上に置くと床を作らずに浮かぶ ("air" に "x,z" を入れる)。
#  スポナー (記号 9) の中身は "spawners" の {"x,z": {"enemy", "every", "max", "break"}}。
#  キャラクター (記号 0) の中身は "chars" の {"x,z": {"who", "pose", "dir"}}。who はモデルの名前だけで、モデル自体は入らない。
#  共有コードや保存ファイルは、人から受け取ったり手で書き換えたりできるので、必ず clean() で確かめてから使う。

const PATH := "user://rooms.json"
const PREFIX := "AWA1:"            # 共有コードの先頭
const MIN_SIZE := 5
const MAX_W := 28
const MAX_H := 24
const DEF_W := 13
const DEF_H := 11
const NAME_MAX := 24
const MAX_ROOMS := 60
const CODE_MAX := 20000            # 共有コードの長さの上限
const DATA_MAX := 32768            # 中身を開いたときの大きさの上限
const MAX_ENEMIES := 30
const MAX_THINGS := 220            # 床・壁・穴などの地形のほかに置ける数
const MAX_LAMPS := 12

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
	["G", "泡ゴーレム (中ボス)", "敵", "岩", Color(0.55, 0.5, 0.62)],
	["H", "巨大泡スライム (中ボス)", "敵", "巨ス", Color(0.16, 0.55, 0.5)],
	["N", "泡ドラゴン (中ボス)", "敵", "龍", Color(0.72, 0.34, 0.5)],
	["Y", "泡クラゲの女王 (中ボス)", "敵", "女王", Color(0.76, 0.32, 0.72)],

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

	["5", "飾りの泡の群れ", "飾り", "泡群", Color(0.6, 0.72, 0.95)],
	["6", "大きな飾り泡", "飾り", "大泡", Color(0.72, 0.62, 0.95)],
	["7", "灯りの泡", "飾り", "明", Color(0.98, 0.9, 0.6)],
	["8", "泡のクッション", "飾り", "寝", Color(0.92, 0.8, 0.92)],

	["9", "敵が沸くスポナー", "敵", "沸", Color(0.62, 0.3, 0.42)],
	["0", "キャラクター (飾り)", "置き物", "人", Color(0.95, 0.55, 0.6)],
]
const CATEGORIES := ["地形", "仕掛け", "敵", "置き物", "飾り"]
const ENEMY_CH := "sdmKJZLGHNY"
const BOSS_CH := "GHNY"
const TERRAIN_FREE := ".#pbfo~:"     # 数の上限に入れない地形
const AIR_CH := "JZLY56vC"           # 穴の上に置ける (浮いている敵・天井の仕掛け・浮かぶ飾り)
const SPAWNER := "9"
const MAX_SPAWNERS := 8
const SPAWN_ENEMIES := ["s", "d", "m", "K", "J", "Z", "L", "r"]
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
const POSES := ["bubble", "sleep", "bound", "squeeze", "slime", "jelly"]
const POSE_NAMES := {"bubble": "大きなシャボン玉の中でぷかぷか", "sleep": "泡の中でうとうと眠る", "bound": "手足に泡をつけたまま (歩ける)",
	"squeeze": "膜にむにゅむにゅ挟まれたまま", "slime": "中泡スライムの中でぷかぷか", "jelly": "小さくなってクラゲのかさの中"}

static var rooms: Array = []
static var over: Dictionary = {}       # 自分で作りかえたゲームオーバーの部屋 (空なら、はじめの形)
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
	var room := {"name": name, "w": w, "h": h, "rows": rows, "theme": 0, "pose": "bubble", "air": [], "spawners": {}, "chars": {}}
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
	return {"name": "泡の寝床", "w": 13, "h": 11, "rows": rows, "theme": 3, "pose": "bubble", "air": [], "spawners": {}, "chars": {}}


static func over_room() -> Dictionary:
	return (default_over() if over.is_empty() else over).duplicate(true)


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


# そのマスに置いたものの中身 (スポナーかキャラクター。なければ空)
static func extra_at(room: Dictionary, x: int, z: int) -> Dictionary:
	return char_at(room, x, z) if cell(room, x, z) == CHARA else spawner_at(room, x, z)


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
	for field in ["air", "spawners", "chars"]:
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
	var box := "spawners" if ch == SPAWNER else ("chars" if ch == CHARA else "")
	var props := {}
	if ch == SPAWNER:
		props = clean_spawner(extra)
	elif ch == CHARA:
		props = clean_char(extra)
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
			room["rows"][zz] = String(room["rows"][zz]).replace("S", ".")
	var on_pit := now == "p" or over
	set_cell(room, x, z, ch)
	air.erase(k)
	(room["spawners"] as Dictionary).erase(k)
	(room["chars"] as Dictionary).erase(k)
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
	for field in ["spawners", "chars"]:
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
	var out := {"name": "", "w": w, "h": h, "rows": [], "theme": 0, "pose": "bubble", "air": [], "spawners": {}, "chars": {}}
	var nm := str(d.get("name", "")).strip_edges()
	for bad in ["\n", "\r", "\t"]:
		nm = nm.replace(bad, " ")
	out["name"] = nm.substr(0, NAME_MAX)
	var th = d.get("theme", 0)
	if th is float or th is int:
		out["theme"] = clampi(int(th), 0, THEMES.size() - 1)
	var pose := str(d.get("pose", "bubble"))
	out["pose"] = pose if POSES.has(pose) else "bubble"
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
	set_cell(out, start.x, start.y, "S")
	# スポナーの中身と、穴の上に浮いているマス (ものがないマスや、浮けないものは捨てる)
	var given = d.get("spawners")
	var people = d.get("chars")
	for z in h:
		for x in w:
			if cell(out, x, z) == SPAWNER:
				var src = (given as Dictionary).get(key(x, z)) if given is Dictionary else null
				out["spawners"][key(x, z)] = clean_spawner(src)
			elif cell(out, x, z) == CHARA:
				var who = (people as Dictionary).get(key(x, z)) if people is Dictionary else null
				out["chars"][key(x, z)] = clean_char(who)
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

static func share_code(room: Dictionary) -> String:
	var data := JSON.stringify({"name": room["name"], "rows": room["rows"], "theme": room["theme"], "pose": room["pose"],
		"air": room.get("air", []), "spawners": room.get("spawners", {}), "chars": room.get("chars", {})}).to_utf8_buffer()
	return PREFIX + Marshalls.raw_to_base64(data.compress(FileAccess.COMPRESSION_DEFLATE))


# 戻り値: {"room": 部屋 (失敗なら空), "error": 理由の文 (訳す前)}
static func from_code(code: String) -> Dictionary:
	var s := code.strip_edges()
	for bad in [" ", "\n", "\r", "\t"]:
		s = s.replace(bad, "")
	if s == "":
		return {"room": {}, "error": "共有コードを入れてください"}
	if s.length() > CODE_MAX or not s.begins_with(PREFIX):
		return {"room": {}, "error": "このゲームの部屋の共有コードではありません"}
	var body := s.substr(PREFIX.length())
	var re := RegEx.new()
	re.compile("^[A-Za-z0-9+/]+={0,2}$")
	if body.length() % 4 != 0 or re.search(body) == null:
		return {"room": {}, "error": "共有コードが途中で切れているか、壊れています"}
	var packed := Marshalls.base64_to_raw(body)
	var raw := packed.decompress_dynamic(DATA_MAX, FileAccess.COMPRESSION_DEFLATE)
	if raw.is_empty():
		return {"room": {}, "error": "共有コードが途中で切れているか、壊れています"}
	var json := JSON.new()
	if json.parse(raw.get_string_from_utf8()) != OK:
		return {"room": {}, "error": "共有コードが途中で切れているか、壊れています"}
	var room := clean(json.data)
	if room.is_empty():
		return {"room": {}, "error": "部屋の中身が読めません"}
	return {"room": room, "error": ""}


# ---- 保存 ----

static func load_book() -> void:
	persist = true
	rooms.clear()
	over = {}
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


static func save_book() -> void:
	if not persist:
		return
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"rooms": rooms, "over": over}, "\t"))


# ---- 層の設定にする (level.gd がそのまま組み立てる) ----

static func make_def(room: Dictionary, is_over: bool = false) -> Dictionary:
	var th: Dictionary = THEMES[clampi(int(room["theme"]), 0, THEMES.size() - 1)]
	var w: int = room["w"]
	var map: Array = ["#".repeat(w + 2)]
	var air := {}          # 穴の上に浮かべるもの {地図のマス: 記号}
	var spawners := {}     # {地図のマス: 中身}
	var chars := {}
	for z in (room["rows"] as Array).size():
		var row := String(room["rows"][z])
		var line := ""
		for x in row.length():
			var at := Vector2i(x + 1, z + 1)
			if row[x] == SPAWNER:
				spawners[at] = clean_spawner(spawner_at(room, x, z))
			elif row[x] == CHARA:
				chars[at] = clean_char(char_at(room, x, z))
			if is_air(room, x, z):
				air[at] = row[x]
				line += "p"
			else:
				line += row[x]
		map.append("#" + line + "#")
	map.append("#".repeat(w + 2))
	var d := {
		"name": room["name"] if String(room["name"]) != "" else "名前のない部屋",
		"intro": "" if is_over else "部屋づくりで作った部屋。力尽きても気力が満タンに戻る。ESC → 「部屋づくりにもどる」で戻れる。",
		"custom_room": true, "bgm": "dungeon", "map": map, "light_spacing": 9.0, "air": air, "spawners": spawners, "chars": chars,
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
	return d
