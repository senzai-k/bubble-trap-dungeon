extends RefCounted
# モデルごとの「泡のあわせ方」: モデルの大きさと、体につく泡の大きさ・位置・動きの係数。
#  オプションの「泡のあわせ方」の画面 (fit_editor.gd) で変える。モデルによって体の形がちがうので、
#  泡が体にめり込んだり浮いたりしたときに、モデルごとに直せるようにする。変えた組は user://bubble_fit.json に保存する。
#
#  1 つの組 (set) は { "scale": モデルの大きさの倍率, "groups": {泡の種類: {"size", "x", "y", "z", "move"}} }
#    size : 大きさの倍率 (1.0 = 標準)
#    x / y / z : 標準の位置からのずれ (メートル)。x = 右 (+) / 左 (-)、y = 上 (+) / 下 (-)、z = 前 (+) / 後ろ (-)。
#                手首・足首・粘着・鈍足のように左右にある泡は、x を左右対称にずらす (右に +x なら、左は -x = 外側へ)
#    move : 動きの大きさ (0 = 止める、1 = 標準)。くるくる回る速さ・ぷるぷる揺れる幅・ふくらみ方の係数 (MOVE_GROUPS だけ)
#  泡は体の部品 (model の子) なので、モデルの大きさを変えると、泡の大きさと位置も一緒に変わる (閉じ込めの泡・ガム・鼻ちょうちんは別)。
#
#  泡の種類ごとの組には、そのほかに次のものもある:
#    color  : 泡の色 ("#rrggbb"。空なら、その泡の標準の色)
#    parts  : 1 つ 1 つの泡の調整 {番号: {"hide", "x", "y", "z", "size", "color"}} (標準から変えたものだけ)。番号は PART_COUNT の範囲。
#             x / y / z はその部品がある空間での、種類全体のずれに足されるずれ。左右対称にあたる泡 (PART_MIRROR) は、画面のチェックで一緒に動かせる
#    extras : 足した泡 [{"at": つける場所 (EXTRA_AT), "x", "y", "z", "r": 半径, "color", "sid": 左右の対の番号 (0 = 対なし)}]。その種類の泡が出ているときに、一緒に出る (足かせにもう 1 つ泡を足す、など)

const PATH := "user://bubble_fit.json"

const SCALE_MIN := 0.5
const SCALE_MAX := 2.0
const SIZE_MIN := 0.2
const SIZE_MAX := 3.0
const POS_LIM := 1.2
const MOVE_MAX := 3.0
const EXTRA_MAX := 12            # 1 つの種類に足せる泡の数
const EXTRA_R_MIN := 0.02
const EXTRA_R_MAX := 0.8
# 足した泡をつける場所 (体 / 右腕・左腕・右足・左足にくっついて動く)
const EXTRA_AT := ["body", "arm_r", "arm_l", "leg_r", "leg_l"]
const EXTRA_AT_NAMES := {"body": "体", "arm_r": "右腕", "arm_l": "左腕", "leg_r": "右足", "leg_l": "左足"}
# 1 つ 1 つ調整できる泡の数 (ない種類は、種類全体だけ)
const PART_COUNT := {"wrist": 2, "ankle": 2, "legball": 1, "sticky": 11, "heavy": 46, "hypno": 3, "confuse": 3, "sleep": 3}

# 泡の種類 (画面に並べる順)
const GROUPS := ["cap", "wrist", "wristb", "ankle", "legball", "sticky", "heavy", "ring", "head", "confuse", "hypno", "allure", "sleep", "gum", "nose"]
const GROUP_NAMES := {
	"cap": "閉じ込めの泡 (全身を包む泡)", "wrist": "手首の泡 (手錠・グローブ)", "wristb": "手首の泡 (両足が大泡のとき)", "ankle": "足首の泡 (足かせ)", "legball": "足の泡玉 (両足の足かせ)",
	"sticky": "粘着の泡", "heavy": "鈍足の泡", "ring": "浮き輪の泡 (浮遊)", "head": "頭の泡 (盲目)", "confuse": "混乱の泡と「?」",
	"hypno": "催眠の輪", "allure": "魅了の輪", "sleep": "昏睡の泡 (ぷくぷく)", "gum": "フーセンガム", "nose": "鼻ちょうちん (うとうと催眠)",
}
# 画面に出す短い名前
const GROUP_SHORT := {
	"cap": "閉じ込め", "wrist": "手首", "wristb": "手首 (両足大泡)", "ankle": "足首", "legball": "足の泡玉", "sticky": "粘着", "heavy": "鈍足", "ring": "浮き輪",
	"head": "頭 (盲目)", "confuse": "混乱", "hypno": "催眠", "allure": "魅了", "sleep": "昏睡", "gum": "ガム", "nose": "鼻ちょうちん",
}
# 動きの係数を持つ泡
const MOVE_GROUPS := ["legball", "sticky", "heavy", "ring", "confuse", "hypno", "allure", "sleep", "gum", "nose"]
# 動きの係数が何に効くか (画面の説明)
const MOVE_NOTES := {
	"legball": "ぷるぷる揺れる幅", "sticky": "ぷるぷる揺れる幅と速さ", "heavy": "ぷつぷつ揺れる幅", "ring": "回る速さと揺れる幅",
	"confuse": "回る速さと上下の揺れ", "hypno": "回る速さと上下の揺れ", "allure": "回る速さ", "sleep": "浮かび上がる速さ",
	"gum": "ぷるぷる揺れる幅と、ふくらむ音の間隔", "nose": "寝息でふくらむ・しぼむ幅",
}
# 左右にある泡 (x を左右対称にずらす)
const SIDE_GROUPS := ["wrist", "wristb", "ankle", "sticky", "heavy"]
# 大きさと位置だけの泡 (色・1 つずつの調整・足した泡は、同じ泡の「手首」のものを使う)。両足が大泡のときだけ、「手首」の大きさ・位置のかわりに使う。標準のままなら「手首」と同じ
const POS_ONLY := ["wristb"]
# 泡の種類ごとの、プレビューで見せるデバフ (player.preview_group が受け取る名前)
const PREVIEW_STATUS := {
	"cap": "", "wrist": "", "wristb": "", "ankle": "", "legball": "", "sticky": "sticky", "heavy": "heavy", "ring": "float", "head": "blind",
	"confuse": "confuse", "hypno": "hypno", "allure": "allure", "sleep": "sleep", "gum": "gum", "nose": "doze",
}

#  組には「脱出後の泡」(cling) もある。泡から出たあと、しばらく体に残る小さな泡の設定 (player._start_cling):
#    count : 個数 (0〜CLING_COUNT_MAX。標準 14)  size : 大きさの倍率  zones : 付く場所 (CLING_ZONES)  shape : 形 (CLING_SHAPES)
#    color : 色 ("#rrggbb"。空なら標準)  life : 残る時間 (CLING_LIFES の番号。0 標準 / 1 長め / 2 次の泡を受けるか解除するまで消えない)
const CLING_COUNT_MAX := 40
const CLING_SIZE_MIN := 0.3
const CLING_SIZE_MAX := 3.0
const CLING_ZONES := ["head", "torso", "arms", "hips", "legs"]
const CLING_ZONE_NAMES := {"head": "頭", "torso": "胸・背中", "arms": "腕", "hips": "腰", "legs": "脚"}
const CLING_SHAPES := ["sphere", "drop", "flat", "chain"]
const CLING_SHAPE_NAMES := {"sphere": "まるい泡", "drop": "しずく", "flat": "平たい膜", "chain": "数珠 (3 つつなぎ)"}
const CLING_LIFES := [0, 1, 2]
const CLING_LIFE_NAMES := ["ひとつずつ すぐ消える (標準)", "長めに残る (10〜20 秒)", "次に泡を受けるか、解除するまで消えない"]

static var book: Dictionary = {}     # 保存名 -> 組 (標準から変えたモデルだけ)


# mode 0 = ランダム (標準。個数・大きさ・付く場所・形・色から毎回つくる) / 1 = 自作 (items の泡を、決めた位置に付ける)
#   items : [{x, y, z (モデルの足もとの中心から。m。x = 右 / y = 上 / z = 前)、r (半径 m)、shape、color}] (CLING_ITEM_MAX 個まで)
#   消える順番はどちらもランダム。残る時間 (life) は両方に効く
const CLING_ITEM_MAX := 60
const CLING_X_MAX := 0.9
const CLING_Y_MIN := -0.1
const CLING_Y_MAX := 2.2
const CLING_R_MIN := 0.02
const CLING_R_MAX := 0.5
const CLING_ITEM_STD := {"x": 0.3, "y": 1.2, "z": 0.2, "r": 0.1, "shape": "sphere", "color": ""}


static func cling_std() -> Dictionary:
	return {"count": 14, "size": 1.0, "zones": CLING_ZONES.duplicate(), "shape": "sphere", "color": "", "life": 0, "mode": 0, "items": []}


static func cling_item_from(src) -> Dictionary:
	var out := CLING_ITEM_STD.duplicate()
	if not (src is Dictionary):
		return out
	out["x"] = _num(src.get("x"), -CLING_X_MAX, CLING_X_MAX, 0.3)
	out["y"] = _num(src.get("y"), CLING_Y_MIN, CLING_Y_MAX, 1.2)
	out["z"] = _num(src.get("z"), -CLING_X_MAX, CLING_X_MAX, 0.2)
	out["r"] = _num(src.get("r"), CLING_R_MIN, CLING_R_MAX, 0.1)
	var sh = src.get("shape")
	out["shape"] = sh if sh is String and CLING_SHAPES.has(sh) else "sphere"
	out["color"] = _color_text(src.get("color"))
	return out


# 脱出後の泡の設定を読む (読み込んだ値・人から受け取った値は範囲に収める)
static func cling_from(src) -> Dictionary:
	var out := cling_std()
	if not (src is Dictionary):
		return out
	out["count"] = int(_num(src.get("count"), 0, CLING_COUNT_MAX, 14))
	out["size"] = _num(src.get("size"), CLING_SIZE_MIN, CLING_SIZE_MAX, 1.0)
	var zs = src.get("zones")
	if zs is Array:
		var zl: Array = []
		for z in CLING_ZONES:
			if zs.has(z):
				zl.append(z)
		out["zones"] = zl
	var sh = src.get("shape")
	out["shape"] = sh if sh is String and CLING_SHAPES.has(sh) else "sphere"
	out["color"] = _color_text(src.get("color"))
	var lf = src.get("life")
	out["life"] = int(lf) if (lf is float or lf is int) and CLING_LIFES.has(int(lf)) else 0
	var md = src.get("mode")
	out["mode"] = 1 if (md is float or md is int) and int(md) == 1 else 0
	var its = src.get("items")
	var list: Array = []
	if its is Array:
		for it in its:
			if list.size() >= CLING_ITEM_MAX:
				break
			list.append(cling_item_from(it))
	out["items"] = list
	return out


static func cling_data(c: Dictionary) -> Dictionary:
	var zl: Array = []
	for z in CLING_ZONES:
		if (c.get("zones", []) as Array).has(z):
			zl.append(z)
	# 数は float で持つ (JSON を通すと float になるので、共有コードの往復で文字が変わらないように)
	var items: Array = []
	for it in (c.get("items", []) as Array):
		var e: Dictionary = cling_item_from(it)
		for f in ["x", "y", "z", "r"]:
			e[f] = snappedf(float(e[f]), 0.0001)
		items.append(e)
	return {"count": float(int(c.get("count", 14))), "size": snappedf(float(c.get("size", 1.0)), 0.0001), "zones": zl,
		"shape": String(c.get("shape", "sphere")), "color": String(c.get("color", "")), "life": float(int(c.get("life", 0))),
		"mode": float(int(c.get("mode", 0))), "items": items}


# 色と足した泡の、いまの状態を表す文字 (変わったら、体の泡の色や足した泡を作り直す)
static func look_sig(fit: Dictionary) -> String:
	var out := ""
	for k in GROUPS:
		var g: Dictionary = fit["groups"][k]
		var parts: Dictionary = g["parts"]
		var ex: Array = g["extras"]
		if String(g["color"]) == "" and parts.is_empty() and ex.is_empty():
			continue
		out += "%s%s;" % [k, g["color"]]
		for pk in parts:
			out += "%s%s%s," % [pk, parts[pk]["color"], "h" if parts[pk]["hide"] else ""]
		for e in ex:
			out += "%s%s|" % [e["at"], e["color"]]
	return out


static func group_std() -> Dictionary:
	return {"size": 1.0, "x": 0.0, "y": 0.0, "z": 0.0, "move": 1.0, "color": "", "parts": {}, "extras": []}


static func part_std() -> Dictionary:
	return {"hide": false, "x": 0.0, "y": 0.0, "z": 0.0, "size": 1.0, "color": ""}


static func extra_std(at: String = "body") -> Dictionary:
	return {"at": at, "x": 0.0, "y": 0.0, "z": 0.0, "r": 0.12, "color": "", "sid": 0}


# 左右対称にあたる部品の番号 (ないとき -1)。右 → 左、左 → 右
static func mirror_of(group: String, i: int) -> int:
	match group:
		"wrist", "ankle":
			return 1 - i if i < 2 else -1
		"sticky":
			if i < 8:
				return (i + 2) % 4 + (i / 4) * 4
			return -1
		"heavy":
			if i < 14:
				return i + 14
			if i < 28:
				return i - 14
			return -1
	return -1


# 足した泡をつける場所の、左右を入れかえたもの
static func mirror_at(at: String) -> String:
	return {"arm_r": "arm_l", "arm_l": "arm_r", "leg_r": "leg_l", "leg_l": "leg_r"}.get(at, at)


# 色の文字 ("#rrggbb") を色にする (空・おかしな文字は、使わない = null)
static func color_of(text: String):
	if text.length() != 7 or not text.begins_with("#") or not text.substr(1).is_valid_hex_number():
		return null
	return Color(text)


static func color_text(c: Color) -> String:
	return "#" + c.to_html(false)


static func defaults() -> Dictionary:
	var g := {}
	for k in GROUPS:
		g[k] = group_std()
	return {"scale": 1.0, "groups": g, "cling": cling_std()}


# 標準の体の保存名と、モデルごとの保存名は、モーション (motion.gd) と同じ
static func key_of(skin_path: String) -> String:
	return "__standard__" if skin_path == "" else skin_path.get_file()


static func set_for(key: String) -> Dictionary:
	return (book[key] as Dictionary).duplicate(true) if book.has(key) else defaults()


static func is_standard(fit: Dictionary) -> bool:
	return to_data(fit) == to_data(defaults())


static func is_group_standard(fit: Dictionary, group: String) -> bool:
	return _group_data(fit["groups"][group]) == _group_data(group_std())


# 変えた組を覚える (標準に戻っていたら消す)。write = ファイルにも書く
static func remember(key: String, fit: Dictionary, write: bool) -> void:
	if is_standard(fit):
		book.erase(key)
	else:
		book[key] = fit.duplicate(true)
	if write:
		save_book()


static func _num(v, lo: float, hi: float, fallback: float) -> float:
	if not (v is float or v is int) or not is_finite(float(v)):
		return fallback
	return clampf(float(v), lo, hi)


static func _group_data(g: Dictionary) -> Dictionary:
	var d := {}
	for f in ["size", "x", "y", "z", "move"]:
		d[f] = snappedf(float(g[f]), 0.0001)
	d["color"] = String(g.get("color", ""))
	var pd := {}
	var parts: Dictionary = g.get("parts", {})
	var keys := parts.keys()
	keys.sort()
	for k in keys:
		var p: Dictionary = parts[k]
		var e := {"hide": bool(p.get("hide", false)), "color": String(p.get("color", ""))}
		for f in ["x", "y", "z", "size"]:
			e[f] = snappedf(float(p.get(f, 1.0 if f == "size" else 0.0)), 0.0001)
		if e != _part_data(part_std()):
			pd[str(k)] = e
	d["parts"] = pd
	var ex: Array = []
	for x in g.get("extras", []):
		var e := {"at": String(x.get("at", "body")), "color": String(x.get("color", "")), "sid": int(x.get("sid", 0))}
		for f in ["x", "y", "z", "r"]:
			e[f] = snappedf(float(x.get(f, 0.0)), 0.0001)
		ex.append(e)
	d["extras"] = ex
	return d


static func _part_data(p: Dictionary) -> Dictionary:
	var e := {"hide": bool(p["hide"]), "color": String(p["color"])}
	for f in ["x", "y", "z", "size"]:
		e[f] = snappedf(float(p[f]), 0.0001)
	return e


static func to_data(fit: Dictionary) -> Dictionary:
	var gd := {}
	for k in GROUPS:
		gd[k] = _group_data(fit["groups"][k])
	return {"scale": snappedf(float(fit["scale"]), 0.0001), "groups": gd, "cling": cling_data(fit.get("cling", cling_std()))}


# 読み込んだ形を組にする (ない項目・おかしな値は標準のまま。人から受け取った値は範囲に収める)
static func from_data(data) -> Dictionary:
	var out := defaults()
	if not (data is Dictionary):
		return out
	out["scale"] = _num(data.get("scale"), SCALE_MIN, SCALE_MAX, 1.0)
	out["cling"] = cling_from(data.get("cling"))
	var gd = data.get("groups", {})
	if not (gd is Dictionary):
		return out
	for k in GROUPS:
		var d = gd.get(k, {})
		if not (d is Dictionary):
			continue
		var g: Dictionary = out["groups"][k]
		g["size"] = _num(d.get("size"), SIZE_MIN, SIZE_MAX, 1.0)
		for f in ["x", "y", "z"]:
			g[f] = _num(d.get(f), -POS_LIM, POS_LIM, 0.0)
		g["move"] = _num(d.get("move"), 0.0, MOVE_MAX, 1.0)
		g["color"] = "" if POS_ONLY.has(k) else _color_text(d.get("color"))
		var pd = d.get("parts", {})
		var n: int = int(PART_COUNT.get(k, 0))
		if pd is Dictionary:
			for pk in pd:
				var idx := String(pk)
				if not idx.is_valid_int() or int(idx) < 0 or int(idx) >= n or not (pd[pk] is Dictionary):
					continue
				var src: Dictionary = pd[pk]
				var p := part_std()
				p["hide"] = src.get("hide") is bool and src.get("hide")
				for f in ["x", "y", "z"]:
					p[f] = _num(src.get(f), -POS_LIM, POS_LIM, 0.0)
				p["size"] = _num(src.get("size"), SIZE_MIN, SIZE_MAX, 1.0)
				p["color"] = _color_text(src.get("color"))
				g["parts"][str(int(idx))] = p
		var ed = d.get("extras", [])
		if ed is Array and not POS_ONLY.has(k):
			for src in ed:
				if not (src is Dictionary) or (g["extras"] as Array).size() >= EXTRA_MAX:
					continue
				var e := extra_std(String(src.get("at", "body")) if EXTRA_AT.has(String(src.get("at", ""))) else "body")
				for f in ["x", "y", "z"]:
					e[f] = _num(src.get(f), -POS_LIM, POS_LIM, 0.0)
				e["r"] = _num(src.get("r"), EXTRA_R_MIN, EXTRA_R_MAX, 0.12)
				e["color"] = _color_text(src.get("color"))
				e["sid"] = clampi(int(_num(src.get("sid"), 0, EXTRA_MAX * 2, 0)), 0, EXTRA_MAX * 2)
				(g["extras"] as Array).append(e)
	return out


static func _color_text(v) -> String:
	if v is String and color_of(v) != null:
		return (v as String).to_lower()
	return ""


static func load_book() -> void:
	book.clear()
	if not FileAccess.file_exists(PATH):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if data is Dictionary:
		for k in data:
			book[String(k)] = from_data(data[k])


static func save_book() -> void:
	var data := {}
	for k in book:
		data[k] = to_data(book[k])
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(data))
		f.close()
