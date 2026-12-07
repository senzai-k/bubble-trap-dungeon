extends RefCounted
# 表情の設定: キャラクターごと・場面ごとに「どの表情をどれだけ」を覚える (user://faces.json)。
#  場面の表がないときは、ほかの場面の表を使う (FALLBACK)。「ふだん」は表がなければ何もしない。
#  1 人ぶん: {"sets": {場面: {表情の名前: 0〜1}}, "blink": まばたきするか}

const PATH := "user://faces.json"

const SITUATIONS := ["normal", "status", "bubble", "squeeze", "swallow", "sleep", "over", "hypno", "allure", "sleepy", "doze"]
const NAMES := {"normal": "ふだん", "status": "泡がついた", "bubble": "泡の中", "squeeze": "挟まれ",
	"swallow": "丸呑み", "sleep": "ねむり", "over": "ゲームオーバー",
	"hypno": "催眠", "allure": "魅了", "sleepy": "眠気", "doze": "うとうと催眠"}
# その場面の表がないときに使う場面
const FALLBACK := {"status": "normal", "bubble": "status", "squeeze": "bubble", "swallow": "bubble", "sleep": "status", "over": "bubble", "normal": "",
	"hypno": "status", "allure": "status", "sleepy": "status", "doze": "sleep"}
# 状態異常の場面: 専用の表があるときだけ、そのときの場面 (ふだん・泡がついた・泡の中) より先に使う。
# なければ何も変わらない (「泡の中」の催眠や魅了も、専用の表があればその表情になる)
const OVERLAYS := ["hypno", "allure", "sleepy", "doze"]

static var book: Dictionary = {}      # キャラクターのキー -> 1 人ぶん
static var persist := false           # 自動テスト中は読み書きしない


static func load_book() -> void:
	persist = true
	book.clear()
	if not FileAccess.file_exists(PATH):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if not (data is Dictionary):
		return
	for key in data:
		if data[key] is Dictionary:
			book[key] = _clean(data[key])


# 読み込んだ中身を確かめる (手で書き換えられていても、おかしな値は捨てる)
static func _clean(d: Dictionary) -> Dictionary:
	var sets: Dictionary = {}
	var src = d.get("sets", {})
	if src is Dictionary:
		for sit in src:
			if not SITUATIONS.has(sit) or not (src[sit] is Dictionary):
				continue
			var one: Dictionary = {}
			for nm in src[sit]:
				var v = src[sit][nm]
				if (v is float or v is int) and float(v) > 0.001:
					one[String(nm)] = clampf(float(v), 0.0, 1.0)
			sets[sit] = one
	return {"sets": sets, "blink": bool(d.get("blink", true))}


static func save_book() -> void:
	if not persist:
		return
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(book, "\t"))


# そのキャラクターの設定 (なければ作る)
static func entry(key: String) -> Dictionary:
	if not book.has(key):
		book[key] = {"sets": {}, "blink": true}
	return book[key]


# その場面で実際に使う表
static func weights_for(e: Dictionary, situation: String) -> Dictionary:
	var sets: Dictionary = e.get("sets", {})
	var s := situation
	while s != "":
		if sets.has(s):
			return sets[s]
		s = FALLBACK.get(s, "")
	return {}


# その場面に、専用の表があるか
static func has_set(e: Dictionary, situation: String) -> bool:
	var sets = e.get("sets", {})
	return sets is Dictionary and sets.has(situation)


# どの場面かで使っている表情の名前 (先にメッシュを用意しておくため)
static func used_names(e: Dictionary) -> Array:
	var out: Array = []
	for sit in e.get("sets", {}):
		for nm in e["sets"][sit]:
			if not out.has(nm):
				out.append(nm)
	return out
