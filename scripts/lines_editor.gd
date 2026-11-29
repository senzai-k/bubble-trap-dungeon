extends Control
# オプションの「セリフの変更」画面。ゲームの文を書き換える / 主人公のひとりごとを足す。
#  左で分類、まん中で文を選び、右で書き換える。内容は line_book.gd が持ち、lang.gd が画面の文を差し替える。
#  画面の枠 (背景) は hud.gd の _screen("lines")。この Control はその上に乗せる。
#  ※ この画面の「もとの文」と入力欄は、翻訳させない (自分で書いた文がそのまま見えるように)。

const Lang = preload("res://scripts/lang.gd")
const Book = preload("res://scripts/line_book.gd")
const Catalog = preload("res://scripts/line_catalog.gd")

const SAVE_DELAY := 0.6

var game
var hud
var category := "own"
var current := ""           # 選んでいる文 (ゲームの文なら もとの日本語、ひとりごとなら場面の名前)
var current_own := true
var dirty := 0.0            # 0 より大きい間は、まだ反映していない
var confirm_t := 0.0        # 「ぜんぶ元に戻す」をもう一度押すまでの残り
var entries: Array = []     # 一覧に出している [ひとりごとか, 名前]
var boxes: Array = []       # 候補の入力欄 (TextEdit)

var info_label: Label
var cat_buttons: Dictionary = {}
var search: LineEdit
var list: ItemList
var title_label: Label
var original: Label
var hint: Label
var rows: VBoxContainer
var add_button: Button
var revert_button: Button
var status: Label
var reset_button: Button
var back_button: Button
var dialog: FileDialog = null
var dialog_saving := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()


func _place(c: Control, x: float, y: float, w: float, h: float) -> void:
	hud._anchor(c, 0.5, 0.0, x - 800.0, y, w, h)


static func _no_translate(c: Node) -> void:
	c.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED


func _build() -> void:
	info_label = hud._lbl(self, "", 19, Color(1.0, 0.85, 0.95))
	_place(info_label, 24, 78, 1552, 28)

	var cats := VBoxContainer.new()
	cats.add_theme_constant_override("separation", 8)
	add_child(cats)
	_place(cats, 24, 116, 260, 600)
	var names: Array = [["own", "主人公のひとりごと"]]
	for c in Catalog.CATEGORIES:
		names.append([c[0], c[1]])
	names.append(["other", "そのほかの文"])
	names.append(["changed", "変えた文"])
	for n in names:
		var b: Button = hud._button(cats, n[1], 19, show_category.bind(n[0]))
		b.custom_minimum_size = Vector2(260, 40)
		b.toggle_mode = true
		cat_buttons[n[0]] = b

	search = LineEdit.new()
	search.placeholder_text = "文をさがす (すべての分類から)"
	search.add_theme_font_size_override("font_size", 20)
	search.text_changed.connect(func(_s: String) -> void: _fill_list())
	add_child(search)
	_place(search, 300, 116, 500, 42)
	list = ItemList.new()
	_no_translate(list)
	list.add_theme_font_size_override("font_size", 18)
	list.item_selected.connect(_on_pick)
	add_child(list)
	_place(list, 300, 168, 500, 632)

	title_label = hud._lbl(self, "", 22, Color(1.0, 0.95, 0.75))
	_place(title_label, 820, 112, 756, 30)
	var osc := ScrollContainer.new()
	osc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(osc)
	_place(osc, 820, 146, 756, 118)
	original = hud._lbl(osc, "", 19, Color(0.9, 0.95, 1.0))
	_no_translate(original)
	original.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	original.custom_minimum_size = Vector2(736, 0)

	hint = hud._lbl(self, "", 17, Color(0.75, 1.0, 0.9))
	_place(hint, 820, 270, 756, 72)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(sc)
	_place(sc, 820, 346, 756, 340)
	rows = VBoxContainer.new()
	rows.add_theme_constant_override("separation", 8)
	rows.custom_minimum_size = Vector2(736, 0)
	sc.add_child(rows)

	var edit_row := HBoxContainer.new()
	edit_row.add_theme_constant_override("separation", 14)
	add_child(edit_row)
	_place(edit_row, 820, 696, 756, 42)
	add_button = hud._button(edit_row, "候補を足す", 20, add_candidate)
	add_button.custom_minimum_size = Vector2(240, 40)
	revert_button = hud._button(edit_row, "この文を元に戻す", 20, revert)
	revert_button.custom_minimum_size = Vector2(260, 40)

	status = hud._lbl(self, "", 18, Color(1.0, 0.85, 0.6))
	_place(status, 820, 744, 756, 60)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 14)
	add_child(bottom)
	_place(bottom, 24, 826, 1270, 52)
	var ex: Button = hud._button(bottom, "ファイルに書き出す", 20, export_dialog)
	ex.custom_minimum_size = Vector2(280, 46)
	var im: Button = hud._button(bottom, "ファイルから読み込む", 20, import_dialog)
	im.custom_minimum_size = Vector2(280, 46)
	reset_button = hud._button(bottom, "ぜんぶ元に戻す", 20, reset_all)
	reset_button.custom_minimum_size = Vector2(340, 46)
	back_button = hud._button(self, "もどる (ESC)", 26, func() -> void: game.open_lines(false))
	_place(back_button, 1316, 826, 260, 50)


# ---- 開く・閉じる ----

func open() -> void:
	status.text = ""
	confirm_t = 0.0
	reset_button.text = "ぜんぶ元に戻す"
	info_label.text = tr("いまの言語: 日本語。ここで変えた文は、日本語で遊ぶときに使われます (英語は、英語に切り替えてから変えます)")
	show_category(category)


func close() -> void:
	flush()


func flush() -> void:
	if dirty > 0.0:
		dirty = 0.0
		commit()


func show_category(id: String) -> void:
	flush()
	category = id
	if search.text != "":
		search.text = ""
	for k in cat_buttons:
		(cat_buttons[k] as Button).set_pressed_no_signal(k == id)
	current = ""
	_fill_list()
	if not entries.is_empty():
		select_entry(0)
	else:
		_show_entry()


# ---- 一覧 ----

func _categorized() -> Dictionary:
	var out := {}
	for c in Catalog.CATEGORIES:
		for k in c[2]:
			out[k] = true
	return out


# いまの分類 (または検索) に出す [ひとりごとか, 名前]
func _collect() -> Array:
	var lang := Lang.lang
	var out: Array = []
	var q := search.text.strip_edges().to_lower()
	if q != "":
		for ev in Book.EVENTS:
			if (tr(Book.EVENT_NAMES[ev]) + " " + " ".join(PackedStringArray(Book.get_own(lang, ev)))).to_lower().contains(q):
				out.append([true, ev])
		for k in Lang.EN:
			var hay: String = Lang.base_text(k) + " " + " ".join(PackedStringArray(Book.get_over(lang, k)))
			if hay.to_lower().contains(q):
				out.append([false, k])
		return out
	if category == "own":
		for ev in Book.EVENTS:
			out.append([true, ev])
	elif category == "changed":
		for ev in Book.EVENTS:
			if not Book.get_own(lang, ev).is_empty():
				out.append([true, ev])
		for k in Book.over[lang]:
			out.append([false, k])
	elif category == "other":
		var used := _categorized()
		for k in Lang.EN:
			if not used.has(k):
				out.append([false, k])
	else:
		for c in Catalog.CATEGORIES:
			if c[0] == category:
				for k in c[2]:
					if Lang.EN.has(k):
						out.append([false, k])
	return out


func _item_text(own: bool, key: String) -> String:
	var mine: Array = Book.get_own(Lang.lang, key) if own else Book.get_over(Lang.lang, key)
	var s := tr(Book.EVENT_NAMES[key]) if own else (String(mine[0]) if not mine.is_empty() else Lang.base_text(key))
	s = s.replace("\n", " ")
	if s.length() > 34:
		s = s.left(33) + "…"
	var mark := "● " if not mine.is_empty() else "   "
	if own and not mine.is_empty():
		s += "  (%d)" % mine.size()
	return mark + s


func _fill_list() -> void:
	flush()
	entries = _collect()
	list.clear()
	for e in entries:
		list.add_item(_item_text(e[0], e[1]))
	for i in entries.size():
		if entries[i][1] == current and entries[i][0] == current_own:
			list.select(i)


func select_entry(i: int) -> void:
	if i < 0 or i >= entries.size():
		return
	list.select(i)
	_on_pick(i)


# 自動テスト用: 名前で選ぶ
func select_key(key: String, own: bool = false) -> bool:
	for i in entries.size():
		if entries[i][1] == key and entries[i][0] == own:
			select_entry(i)
			return true
	return false


func _on_pick(i: int) -> void:
	flush()
	current_own = entries[i][0]
	current = entries[i][1]
	status.text = ""
	_show_entry()


# ---- 右側 (書き換え) ----

func _default() -> String:
	return "" if current_own or current == "" else Lang.base_text(current)


func _stored() -> Array:
	return Book.get_own(Lang.lang, current) if current_own else Book.get_over(Lang.lang, current)


func _show_entry() -> void:
	for c in rows.get_children():
		rows.remove_child(c)
		c.queue_free()
	boxes.clear()
	add_button.disabled = current == ""
	revert_button.disabled = current == ""
	if current == "":
		title_label.text = "左の一覧から文を選んでください"
		original.text = ""
		hint.text = ""
		return
	var mine := _stored()
	if current_own:
		title_label.text = "主人公のひとりごと"
		original.text = tr("場面: %s") % tr(Book.EVENT_NAMES[current])
		hint.text = "この場面で主人公が言う言葉を書くと、ふきだしで出ます。空欄なら何も言いません。\n候補をいくつか足すと、毎回どれかになります。"
	else:
		title_label.text = "もとの文"
		original.text = _default()
		var sp := Book.specs(current)
		var text := tr("下の欄を書き換えます。候補をいくつか足すと、出るたびにどれかになります。")
		if not sp.is_empty():
			text += "\n" + tr("この文の %s は数字などが入る場所です。同じものを、同じ順番で残してください。") % " ".join(PackedStringArray(sp))
		hint.text = text
	if mine.is_empty():
		_add_box(_default())
	else:
		for s in mine:
			_add_box(s)


func _add_box(text: String) -> TextEdit:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	rows.add_child(row)
	var te := TextEdit.new()
	_no_translate(te)
	te.text = text
	te.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	te.custom_minimum_size = Vector2(616, 76)
	te.add_theme_font_size_override("font_size", 19)
	te.text_changed.connect(func() -> void: dirty = SAVE_DELAY)
	row.add_child(te)
	var side := VBoxContainer.new()
	row.add_child(side)
	var del: Button = hud._button(side, "消す", 16, remove_candidate.bind(te))
	del.custom_minimum_size = Vector2(110, 34)
	if OS.has_feature("web"):
		# ブラウザ版は、ゲーム画面で日本語を打てないことがあるので、ブラウザの入力欄も使えるようにする
		var pr: Button = hud._button(side, "入力欄を開く", 16, _web_prompt.bind(te))
		pr.custom_minimum_size = Vector2(110, 34)
	boxes.append(te)
	return te


func add_candidate() -> void:
	if current == "":
		return
	if boxes.size() >= Book.MAX_CANDS:
		status.text = tr("候補は %d 個までです") % Book.MAX_CANDS
		return
	var te := _add_box("")
	te.grab_focus.call_deferred()


func remove_candidate(te: TextEdit) -> void:
	var i := boxes.find(te)
	if i < 0:
		return
	boxes.remove_at(i)
	var row: Node = te.get_parent()
	rows.remove_child(row)
	row.queue_free()
	commit()
	if boxes.is_empty():
		_add_box("")


func revert() -> void:
	if current == "":
		return
	dirty = 0.0
	if current_own:
		Book.set_own(Lang.lang, current, [])
	else:
		Book.set_over(Lang.lang, current, [])
	_applied()
	_show_entry()
	status.text = "元に戻した"


# 入力欄の内容を反映して保存する
func commit() -> void:
	if current == "":
		return
	var typed: Array = []
	for te in boxes:
		var s: String = (te as TextEdit).text
		if s.strip_edges() != "":
			typed.append(s)
	var key := "" if current_own else current
	var good := Book.clean_list(key, typed)
	var msg := ""
	if good.size() < typed.size():
		msg = _why_bad(key, typed)
	# 1つだけで、もとの文のままなら、書き換えていないのと同じ
	if not current_own and good.size() == 1 and good[0] == _default():
		good = []
	if current_own:
		Book.set_own(Lang.lang, current, good)
	else:
		Book.set_over(Lang.lang, current, good)
	_applied()
	if msg != "":
		status.text = msg
	else:
		status.text = "保存した" if not good.is_empty() else "もとのまま"


func _why_bad(key: String, typed: Array) -> String:
	for s in typed:
		if String(s).length() > Book.MAX_LEN:
			return tr("長すぎる候補は使えません (%d 文字まで)") % Book.MAX_LEN
		if not Book.format_ok(key, s):
			return tr("%s の数や順番がもとの文と合わない候補は、使いません (直すと保存されます)") % " ".join(PackedStringArray(Book.specs(key)))
	return tr("候補は %d 個までです") % Book.MAX_CANDS


# 反映して、一覧の表示を合わせる
func _applied() -> void:
	game.apply_lines()
	for i in entries.size():
		if entries[i][1] == current and entries[i][0] == current_own:
			list.set_item_text(i, _item_text(current_own, current))


func reset_all() -> void:
	if confirm_t <= 0.0:
		confirm_t = 4.0
		reset_button.text = "もう一度押すと、ぜんぶ消えます"
		return
	confirm_t = 0.0
	reset_button.text = "ぜんぶ元に戻す"
	dirty = 0.0
	Book.clear_all()
	game.apply_lines()
	current = ""
	_fill_list()
	_show_entry()
	status.text = "ぜんぶ元に戻した (ひとりごとも消した)"


# ---- ブラウザの入力欄 ----

func _web_prompt(te: TextEdit) -> void:
	var js := "window.prompt(%s, %s)" % [JSON.stringify(tr("セリフを入力してください (改行は \\n と書きます)")),
		JSON.stringify(te.text.replace("\n", "\\n"))]
	var got = JavaScriptBridge.eval(js, true)
	if got is String:
		te.text = String(got).replace("\\n", "\n")
		dirty = 0.0
		commit()


# ---- ファイル ----

func export_dialog() -> void:
	flush()
	if Book.count() == 0:
		status.text = "まだ何も変えていないので、書き出す内容がありません"
		return
	if OS.has_feature("web"):
		JavaScriptBridge.download_buffer(Book.to_text().to_utf8_buffer(), "bubble_lines.json", "application/json")
		status.text = "ダウンロードしました (bubble_lines.json)"
		return
	_open_dialog(true)


func import_dialog() -> void:
	flush()
	if OS.has_feature("web"):
		status.text = "書き出した .json ファイルを、このゲーム画面にドラッグ&ドロップすると読み込みます"
		return
	_open_dialog(false)


func _open_dialog(saving: bool) -> void:
	if dialog == null:
		dialog = FileDialog.new()
		dialog.access = FileDialog.ACCESS_FILESYSTEM
		dialog.use_native_dialog = true
		dialog.filters = PackedStringArray(["*.json"])
		dialog.min_size = Vector2i(900, 600)
		dialog.file_selected.connect(_on_file)
		add_child(dialog)
	dialog_saving = saving
	dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE if saving else FileDialog.FILE_MODE_OPEN_FILE
	if saving:
		dialog.current_file = "bubble_lines.json"
	dialog.popup_centered()


func _on_file(path: String) -> void:
	if dialog_saving:
		export_to(path)
	else:
		import_from(path)


func export_to(path: String) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		status.text = "書き出せませんでした"
		return false
	f.store_string(Book.to_text())
	f.close()
	status.text = "書き出しました"
	return true


func import_from(path: String) -> Dictionary:
	flush()
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() > Book.MAX_FILE:
		status.text = "ファイルを読めませんでした"
		return {"added": 0, "skipped": 0, "error": "ファイルを読めませんでした"}
	var res: Dictionary = Book.from_text(f.get_buffer(f.get_length()).get_string_from_utf8(), Lang.EN)
	if res["error"] != "":
		status.text = res["error"]
		return res
	game.apply_lines()
	_fill_list()
	if current != "":
		_show_entry()
	status.text = report(res)
	return res


static func report(res: Dictionary) -> String:
	var s: String = Lang.t("%d 件読み込みました") % res["added"]
	if res["skipped"] > 0:
		s += "  " + Lang.t("(%d 件は使えないので読み飛ばしました)") % res["skipped"]
	return s


func _process(delta: float) -> void:
	if game == null or not is_visible_in_tree():
		return
	if dirty > 0.0:
		dirty -= delta
		if dirty <= 0.0:
			dirty = 0.0
			commit()
	if confirm_t > 0.0:
		confirm_t -= delta
		if confirm_t <= 0.0:
			reset_button.text = "ぜんぶ元に戻す"
