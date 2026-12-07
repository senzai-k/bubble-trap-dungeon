extends Control
# 設定の共有: モーション・泡のあわせ方・タイムラインの動き・表情の設定を、モデルのあいだでコピーしたり、
#  コード (クリップボード) やファイルで書き出して、ほかのパソコン・人と受け渡したりする画面。
#  それぞれの設定画面にある「設定の共有…」ボタンで開く。受け取った値は、必ず各設定の from_data (範囲に収める) を通す。
#  コードは「先頭の印 + JSON を deflate で縮めて base64」。印が設定の種類ごとに違うので、ちがう設定のコードは読み込まない。

const FX = preload("res://scripts/fx.gd")
const Motion = preload("res://scripts/motion.gd")
const Fit = preload("res://scripts/fit.gd")
const Clips = preload("res://scripts/clips.gd")
const FaceBook = preload("res://scripts/face_book.gd")

# 設定の種類: 先頭の印・画面の名前
const KINDS := {
	"motion": {"prefix": "BMOT1:", "name": "モーションの設定"},
	"fit": {"prefix": "BFIT1:", "name": "泡のあわせ方"},
	"clips": {"prefix": "BCLP1:", "name": "タイムラインの動き"},
	"face": {"prefix": "BFAC1:", "name": "表情の設定"},
}
const MAX_CODE := 3000000          # 受け取るコードの長さの上限 (文字)
const MAX_RAW := 6 * 1024 * 1024   # 縮める前の大きさの上限 (バイト)
const STANDARD_KEY := "__standard__"

var game
var hud
var kind := "motion"
var on_applied := Callable()       # 設定を入れかえたあとに、設定画面の表示を作り直す

var panel: PanelContainer
var title_label: Label
var model_label: Label
var pick: OptionButton
var copy_button: Button
var code_out: LineEdit
var code_in: LineEdit
var status_label: Label
var undo_button: Button
var undo_data = null               # 入れかえる前の設定 (ひとつ前に戻す用)
var files_row: HBoxContainer
var pick_keys: Array = []


# ---- 設定の取り出しと入れかえ (画面なしでも使える) ----

static func key_for(k: String, skin_path: String) -> String:
	match k:
		"motion", "face":
			return Motion.key_of(skin_path)
		"fit":
			return Fit.key_of(skin_path)
	return Clips.key_of(skin_path)


static func book_of(k: String) -> Dictionary:
	match k:
		"motion":
			return Motion.book
		"fit":
			return Fit.book
		"clips":
			return Clips.book
	return FaceBook.book


# いま使っているモデルの設定 (ファイルに書く形)
static func current_data(k: String, player) -> Dictionary:
	match k:
		"motion":
			return Motion.to_data(player.motion)
		"fit":
			return Fit.to_data(player.fit)
		"clips":
			return Clips.to_data(player.clips)
	return FaceBook._clean(FaceBook.entry(key_for(k, player.skin_path)))


# ほかのモデル (保存してあるもの) の設定
static func saved_data(k: String, key: String) -> Dictionary:
	var b: Dictionary = book_of(k)
	if not b.has(key):
		return {}
	match k:
		"motion":
			return Motion.to_data(b[key])
		"fit":
			return Fit.to_data(b[key])
		"clips":
			return Clips.to_data(b[key])
	return FaceBook._clean(b[key])


# コピーもとに選べるモデルの保存名 (いまのモデルは除く)
static func other_keys(k: String, player) -> Array:
	var me := key_for(k, player.skin_path)
	var out: Array = []
	for key in book_of(k):
		if String(key) != me:
			out.append(String(key))
	out.sort()
	return out


# 受け取った設定を、いまのモデルに入れる。範囲に収めてから使う
static func apply_data(k: String, game_node, data) -> void:
	var p = game_node.player
	var key := key_for(k, p.skin_path)
	match k:
		"motion":
			p.motion = Motion.from_data(data)
			game_node.save_motion()
		"fit":
			p.fit = Fit.from_data(data)
			game_node.save_fit()
		"clips":
			p.clips = Clips.from_data(data)
			game_node.save_clips()
		_:
			FaceBook.book[key] = FaceBook._clean(data if data is Dictionary else {})
			p.face_set = FaceBook.entry(key)
			p.face_ready()
			FaceBook.save_book()


static func pack(k: String, data: Dictionary) -> String:
	var bytes := JSON.stringify({"v": 1, "d": data}).to_utf8_buffer()
	return String(KINDS[k]["prefix"]) + Marshalls.raw_to_base64(bytes.compress(FileAccess.COMPRESSION_DEFLATE))


# コードを読む。{"error": "" または理由, "data": 設定}
static func unpack(k: String, text: String) -> Dictionary:
	var code := text.strip_edges().replace("\n", "").replace("\r", "").replace(" ", "")
	if code == "":
		return {"error": "コードを入れてください。", "data": {}}
	if code.length() > MAX_CODE:
		return {"error": "コードが長すぎます。", "data": {}}
	var prefix: String = KINDS[k]["prefix"]
	if not code.begins_with(prefix):
		for other in KINDS:
			if other != k and code.begins_with(String(KINDS[other]["prefix"])):
				return {"error": "これは「%s」のコードです。その設定の画面で読み込んでください。" % KINDS[other]["name"], "data": {}}
		return {"error": "この設定のコードではありません。", "data": {}}
	var packed := Marshalls.base64_to_raw(code.substr(prefix.length()))
	if packed.is_empty():
		return {"error": "コードを読み取れませんでした。", "data": {}}
	var raw := packed.decompress_dynamic(MAX_RAW, FileAccess.COMPRESSION_DEFLATE)
	if raw.is_empty():
		return {"error": "コードを読み取れませんでした。", "data": {}}
	var parsed = JSON.parse_string(raw.get_string_from_utf8())
	if not (parsed is Dictionary) or not (parsed.get("d") is Dictionary):
		return {"error": "コードを読み取れませんでした。", "data": {}}
	return {"error": "", "data": parsed["d"]}


# ---- 画面 ----

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	z_index = 50
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.01, 0.08, 0.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.12, 0.08, 0.22, 0.98)
	sb.border_color = Color(0.75, 0.65, 1.0, 0.8)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(18)
	sb.content_margin_left = 28.0
	sb.content_margin_right = 28.0
	sb.content_margin_top = 20.0
	sb.content_margin_bottom = 20.0
	panel.add_theme_stylebox_override("panel", sb)
	panel.custom_minimum_size = Vector2(920, 0)
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)

	title_label = hud._lbl(box, "", 28, Color(1.0, 0.95, 0.75))
	model_label = hud._lbl(box, "", 19, Color(1.0, 0.85, 0.95))
	model_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED

	# 1. ほかのモデルからコピー
	hud._lbl(box, "ほかのモデルの設定を、いまのモデルにコピー", 20, Color(0.85, 0.95, 1.0))
	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 10)
	box.add_child(row1)
	pick = OptionButton.new()
	pick.add_theme_font_override("font", FX.ui_font())
	pick.add_theme_font_size_override("font_size", 19)
	pick.custom_minimum_size = Vector2(520, 38)
	pick.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	row1.add_child(pick)
	copy_button = hud._button(row1, "このモデルにコピー", 19, copy_from_model)
	copy_button.custom_minimum_size = Vector2(250, 38)

	# 2. コード
	hud._lbl(box, "コードで受け渡し (メモ帳・チャットなどに貼れます)", 20, Color(0.85, 0.95, 1.0))
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 10)
	box.add_child(row2)
	code_out = _line("いまのモデルの設定のコード")
	code_out.editable = false
	code_out.custom_minimum_size = Vector2(520, 38)
	row2.add_child(code_out)
	var b_copy: Button = hud._button(row2, "コードをコピー", 19, copy_code)
	b_copy.custom_minimum_size = Vector2(250, 38)
	var row3 := HBoxContainer.new()
	row3.add_theme_constant_override("separation", 10)
	box.add_child(row3)
	code_in = _line("ここにコードを貼りつけて「読み込む」")
	code_in.custom_minimum_size = Vector2(380, 38)
	row3.add_child(code_in)
	var b_paste: Button = hud._button(row3, "貼りつけ", 19, paste_code)
	b_paste.custom_minimum_size = Vector2(130, 38)
	var b_load: Button = hud._button(row3, "コードを読み込む", 19, import_code)
	b_load.custom_minimum_size = Vector2(250, 38)

	# 3. ファイル (パソコン版だけ)
	files_row = HBoxContainer.new()
	files_row.add_theme_constant_override("separation", 10)
	box.add_child(files_row)
	var b_save: Button = hud._button(files_row, "ファイルに書き出す…", 19, save_file)
	b_save.custom_minimum_size = Vector2(300, 38)
	var b_open: Button = hud._button(files_row, "ファイルから読み込む…", 19, open_file)
	b_open.custom_minimum_size = Vector2(300, 38)
	files_row.visible = files_ok()

	hud._lbl(box, "入れかえると、いまのモデルの設定はおきかわります (「ひとつ前に戻す」で 1 回だけ戻せます)。", 16, Color(1.0, 0.9, 0.7))
	status_label = hud._lbl(box, "", 18, Color(0.75, 1.0, 0.9))
	status_label.custom_minimum_size = Vector2(860, 50)
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var row4 := HBoxContainer.new()
	row4.add_theme_constant_override("separation", 10)
	box.add_child(row4)
	undo_button = hud._button(row4, "ひとつ前に戻す", 19, undo)
	undo_button.custom_minimum_size = Vector2(250, 40)
	var b_close: Button = hud._button(row4, "とじる (ESC)", 20, close)
	b_close.custom_minimum_size = Vector2(250, 40)


func _line(placeholder: String) -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = placeholder
	e.add_theme_font_override("font", FX.ui_font())
	e.add_theme_font_size_override("font_size", 18)
	return e


static func files_ok() -> bool:
	return not OS.has_feature("web") and DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE)


func open_for(k: String) -> void:
	kind = k
	title_label.text = tr("設定の共有: %s") % tr(KINDS[k]["name"])
	_refresh()
	status_label.text = ""
	visible = true


func close() -> void:
	visible = false


func _input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		close()


func _name_of(key: String) -> String:
	return tr("標準の体") if key == STANDARD_KEY else key


func _refresh() -> void:
	var me := key_for(kind, game.player.skin_path)
	model_label.text = tr("いまのモデル: %s") % _name_of(me)
	pick.clear()
	pick_keys = other_keys(kind, game.player)
	for key in pick_keys:
		pick.add_item(_name_of(key))
	copy_button.disabled = pick_keys.is_empty()
	if pick_keys.is_empty():
		pick.add_item(tr("(コピーできるモデルがありません)"))
		pick.disabled = true
	else:
		pick.disabled = false
	code_out.text = pack(kind, current_data(kind, game.player))
	undo_button.disabled = undo_data == null


func _say(text: String) -> void:
	status_label.text = tr(text)


func _install(data: Dictionary, done_text: String) -> void:
	undo_data = current_data(kind, game.player)
	apply_data(kind, game, data)
	if on_applied.is_valid():
		on_applied.call()
	_refresh()
	_say(done_text)


func copy_from_model() -> void:
	var i := pick.selected
	if i < 0 or i >= pick_keys.size():
		return
	var key: String = pick_keys[i]
	_install(saved_data(kind, key), tr("「%s」の設定をコピーしました。") % _name_of(key))


func copy_code() -> void:
	code_out.text = pack(kind, current_data(kind, game.player))
	DisplayServer.clipboard_set(code_out.text)
	code_out.select_all()
	_say(tr("コードをコピーしました (%d 文字)。コピーできないときは、上の欄の文字を選んでコピーしてください。") % code_out.text.length())


func paste_code() -> void:
	code_in.text = DisplayServer.clipboard_get()
	_say("貼りつけました。「コードを読み込む」で入れかえます。")


func import_code() -> void:
	var res := unpack(kind, code_in.text)
	if res["error"] != "":
		_say(String(res["error"]))
		return
	_install(res["data"], "コードの設定を読み込みました。")


func undo() -> void:
	if undo_data == null:
		return
	var back = undo_data
	undo_data = null
	apply_data(kind, game, back)
	if on_applied.is_valid():
		on_applied.call()
	_refresh()
	_say("ひとつ前の設定に戻しました。")


# ファイル: 中身はコードの文字 (テキストファイル)
func save_file() -> void:
	var name_now := "%s_%s.txt" % [kind, _name_of(key_for(kind, game.player.skin_path)).get_basename().replace(" ", "_")]
	DisplayServer.file_dialog_show(tr("設定を書き出す"), "", name_now, false, DisplayServer.FILE_DIALOG_MODE_SAVE_FILE,
		PackedStringArray(["*.txt ; Text file"]), _on_save_picked)


func _on_save_picked(ok: bool, paths: PackedStringArray, _filter: int) -> void:
	if not ok or paths.is_empty():
		return
	var f := FileAccess.open(paths[0], FileAccess.WRITE)
	if f == null:
		_say("ファイルに書けませんでした。")
		return
	f.store_string(pack(kind, current_data(kind, game.player)))
	f.close()
	_say(tr("書き出しました: %s") % paths[0].get_file())


func open_file() -> void:
	DisplayServer.file_dialog_show(tr("設定を読み込む"), "", "", false, DisplayServer.FILE_DIALOG_MODE_OPEN_FILE,
		PackedStringArray(["*.txt ; Text file"]), _on_open_picked)


func _on_open_picked(ok: bool, paths: PackedStringArray, _filter: int) -> void:
	if not ok or paths.is_empty():
		return
	if FileAccess.get_file_as_string(paths[0]).length() > MAX_CODE:
		_say("ファイルが大きすぎます。")
		return
	code_in.text = FileAccess.get_file_as_string(paths[0])
	import_code()
