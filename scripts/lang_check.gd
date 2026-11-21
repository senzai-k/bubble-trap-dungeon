extends SceneTree
# 英訳の抜けを調べる (開発用)
#   godot --headless --path . --script res://scripts/lang_check.gd
# scripts/*.gd の中の日本語の文字列 (コメント・シェーダーのコードは除く) が、Lang.EN にあるかを確かめる。
#  ・MISSING  : 英訳がない文 (画面に出ない文なら無視してよい)
#  ・UNUSED   : どこにも使われていない英訳 (文を変えたときの消し忘れ)
#  ・FORMAT   : %d などの数や並びが日本語と英語で合っていない
# main.gd の「開発用テスト」より後ろ (自動テスト) と、モデルのボーン名は調べない。

const Lang = preload("res://scripts/lang.gd")
const SKIP_FILES := ["lang.gd", "lang_check.gd", "skin_test.gd"]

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
	var unused := 0
	var bad := 0
	for k in Lang.EN:
		if not found.has(k):
			unused += 1
			print("UNUSED   %s" % String(k).replace("\n", "\\n"))
		if _fmts(k) != _fmts(Lang.EN[k]):
			bad += 1
			print("FORMAT   %s  →  %s" % [String(k).replace("\n", "\\n"), String(Lang.EN[k]).replace("\n", "\\n")])
	print("lang_check: %d entries, missing %d, unused %d, format mismatch %d" % [Lang.EN.size(), missing, unused, bad])
	quit(1 if missing + bad > 0 else 0)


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
