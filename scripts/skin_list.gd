extends Control
# キャラクターを一覧から選ぶ画面。左に一覧 (名前で絞り込み・お気に入りは上)、右に選んでいるモデルのプレビュー。
#  画面の枠 (背景) は hud.gd の _screen("skins")。この Control はその上に乗せる。
#  選んだだけでは変わらない。「このキャラクターにする」(またはダブルクリック / Enter) で切り替わる。

const SkinLoader = preload("res://scripts/skin_loader.gd")
const Preview = preload("res://scripts/skin_preview.gd")

const LOAD_DELAY := 0.25    # 選んでからプレビューを読み込むまで (矢印キーで送っている間は読まない)

var game
var hud
var search: LineEdit
var fav_only: CheckBox
var list: ItemList
var count_label: Label
var name_label: Label
var path_label: Label
var status_label: Label
var fav_button: Button
var witch_button: Button
var plant_button: Button
var use_button: Button
var back_button: Button
var preview: SubViewportContainer = null
var shown: Array = []        # 一覧に出ているモデル (絶対パス。"" は標準の体)
var selected := ""
var wait := 0.0              # 0 より大きい間は、プレビューの読み込みを待っている


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()


# 1600x900 の画面の中央を基準に置く
func _place(c: Control, x: float, y: float, w: float, h: float) -> void:
	hud._anchor(c, 0.5, 0.0, x - 800.0, y, w, h)


func _text(text: String, size: int, color: Color, x: float, y: float, w: float, h: float) -> Label:
	var l: Label = hud._lbl(self, text, size, color)
	_place(l, x, y, w, h)
	return l


func _build() -> void:
	search = LineEdit.new()
	search.placeholder_text = "名前で絞り込み"
	search.clear_button_enabled = true
	search.add_theme_font_size_override("font_size", 22)
	search.text_changed.connect(func(_t: String) -> void: refresh())
	search.text_submitted.connect(func(_t: String) -> void: list.grab_focus())
	add_child(search)
	_place(search, 90, 112, 560, 44)
	fav_only = CheckBox.new()
	fav_only.text = "★ だけ表示"
	fav_only.add_theme_font_size_override("font_size", 21)
	fav_only.toggled.connect(func(_on: bool) -> void: refresh())
	add_child(fav_only)
	_place(fav_only, 668, 114, 200, 40)

	list = ItemList.new()
	list.add_theme_font_size_override("font_size", 23)
	list.add_theme_constant_override("v_separation", 8)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.1, 0.07, 0.2, 0.92)
	sb.border_color = Color(0.75, 0.65, 1.0, 0.6)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(12)
	sb.set_content_margin_all(10.0)
	list.add_theme_stylebox_override("panel", sb)
	list.item_selected.connect(_on_selected)
	list.item_activated.connect(func(i: int) -> void:
		_on_selected(i)
		use_selected())
	add_child(list)
	_place(list, 90, 168, 780, 580)
	count_label = _text("", 19, Color(0.8, 0.88, 1.0), 90, 756, 780, 28)

	preview = Preview.new(Vector2i(460, 520))
	add_child(preview)
	_place(preview, 920, 168, 460, 520)
	name_label = _text("", 26, Color(1.0, 0.9, 0.97), 890, 112, 620, 34)
	path_label = _text("", 17, Color(0.75, 0.8, 0.95), 890, 142, 620, 24)
	path_label.clip_text = true
	status_label = _text("", 19, Color(1.0, 0.85, 0.6), 920, 694, 460, 60)
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text("ドラッグで回転 / ホイールでズーム", 16, Color(0.8, 0.88, 1.0), 920, 756, 460, 24)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(row)
	_place(row, 90, 800, 1420, 54)
	use_button = hud._button(row, "このキャラクターにする", 26, use_selected)
	fav_button = hud._button(row, "", 24, toggle_favorite)
	witch_button = hud._button(row, "", 20, toggle_witch)
	plant_button = hud._button(row, "", 20, toggle_plant)
	back_button = hud._button(row, "もどる (ESC)", 24, func() -> void: game.open_skin_list(false))


# ---- 開く・閉じる ----

func open() -> void:
	game.skins = SkinLoader.list_skins()
	search.text = ""
	fav_only.set_pressed_no_signal(false)
	selected = game.current_skin()
	status_label.text = ""
	refresh()
	wait = 0.05
	list.grab_focus.call_deferred()


# お気に入りの目印にする名前 (同じファイル名でも、フォルダがちがえば別に覚える)
static func fav_key(path: String) -> String:
	return path.get_base_dir().get_file() + "/" + path.get_file()


static func _folder_note(path: String) -> String:
	var folder := path.get_base_dir().get_file()
	var nm := path.get_file().get_basename()
	return "" if folder == "skins" or folder == nm else folder


func is_favorite(path: String) -> bool:
	return path != "" and game.fav_skins.has(fav_key(path))


# 一覧を作り直す: 標準の体 → お気に入り → そのほか
func refresh() -> void:
	var word := search.text.strip_edges().to_lower()
	var only := fav_only.button_pressed
	var favs: Array = []
	var others: Array = []
	for p in game.skins:
		var path := String(p)
		var hay := (path.get_file().get_basename() + " " + _folder_note(path)).to_lower()
		if word != "" and not hay.contains(word):
			continue
		if is_favorite(path):
			favs.append(path)
		elif not only:
			others.append(path)
	shown = []
	if word == "" and not only:
		shown.append("")
	shown.append_array(favs)
	shown.append_array(others)
	list.clear()
	var now: String = game.current_skin()
	for i in shown.size():
		var path: String = shown[i]
		var text := tr("標準の体")
		if path != "":
			text = path.get_file().get_basename()
			var note := _folder_note(path)
			if note != "":
				text += "    〔" + note + "〕"
		if is_favorite(path):
			text = "★ " + text
		if path == now:
			text += "    " + tr("← いま使っている")
		if path != "" and path == game.witch_skin_path():
			text += "    " + tr("← 魔女のモデル")
		if path != "" and path == game.plant_skin_path():
			text += "    " + tr("← アルラウネのモデル")
		list.add_item(text)
		if is_favorite(path):
			list.set_item_custom_fg_color(i, Color(1.0, 0.92, 0.55))
	count_label.text = tr("%d 件 (モデルは全部で %d 件)") % [shown.size(), game.skins.size() + 1]
	if game.skins.is_empty():
		count_label.text = tr("モデルがまだありません。skins フォルダに入れると、ここに並びます")
	var at := shown.find(selected)
	if at >= 0:
		list.select(at)
		list.ensure_current_is_visible.call_deferred()
	_update_info()


func _on_selected(i: int) -> void:
	if i < 0 or i >= shown.size():
		return
	var path: String = shown[i]
	if path == selected and wait <= 0.0:
		return
	selected = path
	status_label.text = ""
	wait = LOAD_DELAY
	_update_info()


func _update_info() -> void:
	name_label.text = tr("標準の体") if selected == "" else selected.get_file().get_basename()
	path_label.text = "" if selected == "" else selected.get_base_dir().get_file() + "/" + selected.get_file()
	fav_button.disabled = selected == ""
	fav_button.text = "★ お気に入りからはずす" if is_favorite(selected) else "☆ お気に入りに入れる"
	var witch_now: String = game.witch_skin_path()
	if selected == "":
		witch_button.text = "魔女を元の姿に戻す"
		witch_button.disabled = witch_now == ""
	else:
		witch_button.text = "魔女のモデルをやめる" if selected == witch_now else "魔女のモデルにする"
		witch_button.disabled = false
	var plant_now: String = game.plant_skin_path()
	if selected == "":
		plant_button.text = "アルラウネを元の姿に戻す"
		plant_button.disabled = plant_now == ""
	else:
		plant_button.text = "アルラウネのモデルをやめる" if selected == plant_now else "アルラウネのモデルにする"
		plant_button.disabled = false


func toggle_favorite() -> void:
	if selected == "":
		return
	game.set_favorite(fav_key(selected), not is_favorite(selected))
	refresh()


# 選んでいるモデルを、泡の魔女の姿にする (もう魔女のモデルなら、ふだんの魔女に戻す。標準の体を選んでいるときも戻す)
func toggle_witch() -> void:
	if selected == "" or selected == game.witch_skin_path():
		game.set_witch_skin("")
		status_label.text = tr("泡の魔女は、元の姿に戻った")
	else:
		game.set_witch_skin(selected)
		status_label.text = tr("このモデルを、泡の魔女の姿にした")
	refresh()


# 選んでいるモデルを、アルラウネの上半身にする (もうアルラウネのモデルなら、ふだんのアルラウネに戻す。標準の体を選んでいるときも戻す)
func toggle_plant() -> void:
	if selected == "" or selected == game.plant_skin_path():
		game.set_plant_skin("")
		status_label.text = tr("アルラウネは、元の姿に戻った")
	else:
		game.set_plant_skin(selected)
		status_label.text = tr("このモデルを、アルラウネの上半身にした (下半身は花)")
	refresh()


func use_selected() -> void:
	if game.skin_busy:
		return
	status_label.text = tr("読み込み中… ") + (tr("標準の体") if selected == "" else selected.get_file().get_basename())
	var err: String = await game.choose_skin(selected)
	if err != "":
		status_label.text = tr("読み込めませんでした: ") + tr(err)
		return
	status_label.text = "このキャラクターに切り替えた"
	refresh()


func _process(delta: float) -> void:
	if game == null or not is_visible_in_tree() or wait <= 0.0:
		return
	wait -= delta
	if wait <= 0.0:
		var err: String = preview.show_skin(selected)
		if err != "":
			status_label.text = tr("読み込めませんでした: ") + tr(err)
