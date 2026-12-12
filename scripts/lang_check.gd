extends SceneTree
# 英訳の抜けを調べる (開発用)
#   godot --headless --path . --script res://scripts/lang_check.gd
# scripts/*.gd の中の日本語の文字列 (コメント・シェーダーのコードは除く) が、Lang.EN にあるかを確かめる。
#  ・MISSING  : 英訳がない文 (画面に出ない文なら無視してよい)
#  ・UNUSED   : どこにも使われていない英訳 (文を変えたときの消し忘れ)
#  ・FORMAT   : %d などの数や並びが日本語と英語で合っていない
#  ・OXYGEN   : 酸素の言い方 (wording.gd) の抜け・消し忘れ・数の並びの違い
#  ・TOUCH    : スマホの言い方 (touch_wording.gd) の消し忘れ・数の並びの違い
#  ・CATALOG  : 「セリフの変更」の分類 (line_catalog.gd) に、もう無い文が残っている / 同じ文が2回ある
# main.gd の「開発用テスト」より後ろ (自動テスト) と、モデルのボーン名は調べない。

const Lang = preload("res://scripts/lang.gd")
const Wording = preload("res://scripts/wording.gd")
const TouchWording = preload("res://scripts/touch_wording.gd")
const Catalog = preload("res://scripts/line_catalog.gd")
const SKIP_FILES := ["lang.gd", "lang_check.gd", "skin_test.gd", "wording.gd", "line_catalog.gd", "touch_wording.gd",
	"face_rig.gd"]     # face_rig.gd の日本語は、モデルの中の表情の名前 (画面の文ではない)

var jp := RegEx.new()
var bone := RegEx.new()
var fmt := RegEx.new()


func _init() -> void:
	jp.compile("[\\x{3040}-\\x{30ff}\\x{4e00}-\\x{9fff}]")
	bone.compile("^(右|左)?(腕|足|ひじ|ひざ|上半身|頭|センター)D?([._][RL])?$")
	fmt.compile("%[-0-9.]*[a-zA-Z%]")
	var found := {}
	var missing := 0
	var dir := DirAccess.open("res://scripts")
	for f in dir.get_files():
		if not f.ends_with(".gd") or f in SKIP_FILES:
			continue
		var src := FileAccess.get_file_as_string("res://scripts/" + f)
		if f == "main.gd":
			var cut := src.find("\n# 開発用テスト")
			if cut > 0:
				src = src.substr(0, cut)
		for lit in _literals(src):
			var s: String = lit[0]
			found[s] = true
			if jp.search(s) == null or bone.search(s) != null:
				continue
			if not Lang.EN.has(s):
				missing += 1
				print("MISSING  %s:%d  %s" % [f, lit[1], s.replace("\n", "\\n")])
	# 分類の見出しは画面に出るので、英訳が要る
	for c in Catalog.CATEGORIES:
		var title: String = c[1]
		found[title] = true
		if not Lang.EN.has(title):
			missing += 1
			print("MISSING  line_catalog.gd  %s" % title)
	var unused := 0
	var bad := 0
	for k in Lang.EN:
		if not found.has(k):
			unused += 1
			print("UNUSED   %s" % String(k).replace("\n", "\\n"))
		if _fmts(k) != _fmts(Lang.EN[k]):
			bad += 1
			print("FORMAT   %s  →  %s" % [String(k).replace("\n", "\\n"), String(Lang.EN[k]).replace("\n", "\\n")])
	var oxy := 0
	for k in Lang.EN:
		if String(k).contains("気力") and not Wording.OXY.has(k) and not Wording.KEEP.has(k):
			oxy += 1
			print("OXYGEN   no oxygen wording: %s" % String(k).replace("
", "\n"))
	for k in Wording.OXY:
		if not Lang.EN.has(k):
			oxy += 1
			print("OXYGEN   not used any more: %s" % String(k).replace("
", "\n"))
		elif _fmts(k) != _fmts(Wording.OXY[k][0]) or _fmts(k) != _fmts(Wording.OXY[k][1]):
			oxy += 1
			print("OXYGEN   format mismatch: %s" % String(k).replace("
", "\n"))
	var tw := 0
	for k in TouchWording.TEXT:
		if not Lang.EN.has(k):
			tw += 1
			print("TOUCH    not used any more: %s" % String(k).replace("\n", "\\n"))
		elif _fmts(k) != _fmts(TouchWording.TEXT[k][0]) or _fmts(k) != _fmts(TouchWording.TEXT[k][1]):
			tw += 1
			print("TOUCH    format mismatch: %s" % String(k).replace("\n", "\\n"))
	var cat := 0
	var listed := {}
	for c in Catalog.CATEGORIES:
		for k in c[2]:
			if not Lang.EN.has(k) or listed.has(k):
				cat += 1
				print("CATALOG  %s" % String(k).replace("\n", "\\n"))
			listed[k] = true
	print("lang_check: %d entries, missing %d, unused %d, format mismatch %d, oxygen wording %d, catalog %d, touch wording %d" % [Lang.EN.size(), missing, unused, bad, oxy, cat, tw])
	quit(1 if missing + bad + oxy + cat + tw > 0 else 0)


func _fmts(s: String) -> Array:
	var out: Array = []
	for m in fmt.search_all(s):
		out.append(m.get_string().right(1))
	return out


# [文字列, 行番号] の一覧。コメントと三重引用符 (シェーダーのコード) は飛ばす
func _literals(src: String) -> Array:
	var out: Array = []
	var i := 0
	var line := 1
	var n := src.length()
	while i < n:
		var c := src[i]
		if c == "\n":
			line += 1
			i += 1
		elif c == "#":
			while i < n and src[i] != "\n":
				i += 1
		elif src.substr(i, 3) == "\"\"\"" or src.substr(i, 3) == "'''":
			var q := src.substr(i, 3)
			var e := src.find(q, i + 3)
			if e < 0:
				e = n
			line += src.substr(i, e - i).count("\n")
			i = e + 3
		elif c == "\"" or c == "'":
			var start_line := line
			var s := ""
			i += 1
			while i < n and src[i] != c:
				if src[i] == "\\" and i + 1 < n:
					var nx := src[i + 1]
					s += {"n": "\n", "t": "\t"}.get(nx, nx)
					i += 2
					continue
				if src[i] == "\n":
					line += 1
				s += src[i]
				i += 1
			i += 1
			out.append([s, start_line])
		else:
			i += 1
	return out
