extends RefCounted
# 自分で書き換えたセリフの保存場所 (オプションの「セリフの変更」)。画面は lines_editor.gd、差し替えは lang.gd。
#  over : ゲームの文の書き換え  {言語: {もとの日本語の文: [候補, …]}}。候補が 2 つ以上なら、出るたびにどれかになる。
#  own  : 主人公のひとりごと    {言語: {場面: [候補, …]}}。はじめは空 (何も言わない)。
#  日本語と英語は別々に持つ。user://lines.json に保存し、同じ形で書き出し・読み込みができる。
#  %s や %d が入る文は、同じものを同じ順番で残さないと使えない (数字などを入れる場所なので)。
#  読み込むファイルは人が作ったものなので、形・長さ・%の並びを確かめてから使う。

const PATH := "user://lines.json"
const FORMAT := "bubble-lines"
const LANGS := ["ja", "en"]
const MAX_CANDS := 8
const MAX_LEN := 300
const MAX_FILE := 2000000

const EVENTS := ["capture", "struggle", "escape", "bind", "status", "swallow", "spit", "squeeze", "spring", "retry", "gameover"]
const EVENT_NAMES := {"capture": "シャボン玉に閉じ込められた", "struggle": "もがいている", "escape": "抜け出した",
	"bind": "手足に泡がくっついた", "status": "状態異常がついた", "swallow": "スライムに丸呑みされた",
	"spit": "スライムから吐き出された", "squeeze": "膜に挟まれた", "spring": "清めの泉を使った", "retry": "灯火で目を覚ました", "gameover": "ゲームオーバーの部屋で"}

static var over: Dictionary = {"ja": {}, "en": {}}
static var own: Dictionary = {"ja": {}, "en": {}}
static var _re: RegEx = null
static var _last: Dictionary = {}     # 場面ごとの、前に言った候補 (続けて同じにならないように)


# 文の中の %s %d などを、順番どおりに取り出す
static func specs(s: String) -> Array:
	if _re == null:
		_re = RegEx.new()
		_re.compile("%[-0-9.]*[a-zA-Z%]")
	var out: Array = []
	for m in _re.search_all(s):
		out.append(m.get_string())
	return out


# もとの文の代わりに使っても大丈夫か
static func format_ok(original: String, text: String) -> bool:
	var want := specs(original)
	if want.is_empty():
		return true      # 数字などを入れない文は、何を書いてもよい
	if specs(text) != want:
		return false
	return not _re.sub(text, "", true).contains("%")     # 余った % があると、文を組み立てられない


# 使える候補だけにする (original が "" ならひとりごと)
static func clean_list(original: String, list) -> Array:
	var out: Array = []
	if not (list is Array):
		return out
	for v in list:
		if not (v is String):
			continue
		var s := String(v).replace("\r", "")
		if s.strip_edges() == "" or s.length() > MAX_LEN or not format_ok(original, s):
			continue
		out.append(s)
		if out.size() >= MAX_CANDS:
			break
	return out


static func get_over(lang: String, key: String) -> Array:
	return (over[lang] as Dictionary).get(key, [])


static func get_own(lang: String, event: String) -> Array:
	return (own[lang] as Dictionary).get(event, [])


static func set_over(lang: String, key: String, list: Array) -> void:
	var c := clean_list(key, list)
	if c.is_empty():
		(over[lang] as Dictionary).erase(key)
	else:
		over[lang][key] = c


static func set_own(lang: String, event: String, list: Array) -> void:
	var c := clean_list("", list)
	if c.is_empty():
		(own[lang] as Dictionary).erase(event)
	else:
		own[lang][event] = c


# ひとりごとを 1 つ選ぶ ("" = 何も言わない)
static func pick_own(lang: String, event: String) -> String:
	var list := get_own(lang, event)
	if list.is_empty():
		return ""
	var i := randi() % list.size()
	if list.size() > 1 and i == int(_last.get(event, -1)):
		i = (i + 1) % list.size()
	_last[event] = i
	return list[i]


static func count() -> int:
	var n := 0
	for l in LANGS:
		n += (over[l] as Dictionary).size() + (own[l] as Dictionary).size()
	return n


static func clear_all() -> void:
	over = {"ja": {}, "en": {}}
	own = {"ja": {}, "en": {}}


static func to_text() -> String:
	return JSON.stringify({"format": FORMAT, "version": 1, "lines": over, "self": own}, "\t", false)


# 書き出した形の文字列を読み込んで、いまの内容に重ねる。known = ゲームの文の一覧 (これに無い文は使わない)
#  戻り値: {"added": 読み込んだ数, "skipped": 使えなかった数, "error": 読めなかった理由 ("" = 読めた)}
static func from_text(text: String, known: Dictionary) -> Dictionary:
	var res := {"added": 0, "skipped": 0, "error": ""}
	if text.length() > MAX_FILE:
		res["error"] = "ファイルが大きすぎます"
		return res
	var json := JSON.new()
	if json.parse(text.trim_prefix("\uFEFF")) != OK or not (json.data is Dictionary) or String(json.data.get("format", "")) != FORMAT:
		res["error"] = "セリフのファイルではないか、形がくずれています"
		return res
	var data: Dictionary = json.data
	for l in LANGS:
		var lines = data.get("lines", {})
		var ld = lines.get(l, {}) if lines is Dictionary else {}
		if ld is Dictionary:
			for k in ld:
				var key := String(k)
				var c := clean_list(key, ld[k]) if known.has(key) else []
				if c.is_empty():
					res["skipped"] += 1
				else:
					over[l][key] = c
					res["added"] += 1
		var selfs = data.get("self", {})
		var sd = selfs.get(l, {}) if selfs is Dictionary else {}
		if sd is Dictionary:
			for k in sd:
				var c := clean_list("", sd[k]) if EVENTS.has(k) else []
				if c.is_empty():
					res["skipped"] += 1
				else:
					own[l][k] = c
					res["added"] += 1
	return res


static func load_file(known: Dictionary) -> void:
	clear_all()
	if FileAccess.file_exists(PATH):
		from_text(FileAccess.get_file_as_string(PATH), known)


static func save_file() -> void:
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(to_text())
		f.close()
