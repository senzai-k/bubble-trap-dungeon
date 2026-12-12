extends Control
# 「部屋づくり」の画面。部屋の一覧と、上から見たマス目の編集。
#  左クリック (ドラッグ) で置く / 右クリックで床にもどす / Ctrl+Z で元に戻す。
#  編集した内容は、画面を離れるときと遊ぶときに自動で保存する (room_book.gd)。
#  画面の枠 (背景) は hud.gd の _screen("rooms")。この Control はその上に乗せる。

const FX = preload("res://scripts/fx.gd")
const RoomBook = preload("res://scripts/room_book.gd")
const OverRooms = preload("res://scripts/over_rooms.gd")
const SkinLoader = preload("res://scripts/skin_loader.gd")
const Motion = preload("res://scripts/motion.gd")
const RoomPreview = preload("res://scripts/room_preview.gd")

const OVER := -2          # edit_index: ゲームオーバーの部屋を編集中
const UNDO_MAX := 60


# 上から見たマス目
class Canvas extends Control:
	var editor
	var hover := Vector2i(-1, -1)
	var down := 0       # 1 置いている / 2 消している

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_exited.connect(func() -> void:
			hover = Vector2i(-1, -1)
			queue_redraw()
			editor.show_hover(hover))

	# [1 マスの大きさ, 左上 (外の壁も入れた位置)]
	func layout() -> Array:
		var room: Dictionary = editor.room
		var cols: int = int(room["w"]) + 2
		var rows: int = int(room["h"]) + 2
		var s := floorf(minf(size.x / cols, size.y / rows))
		return [s, Vector2((size.x - s * cols) * 0.5, (size.y - s * rows) * 0.5)]

	func cell_at(pos: Vector2) -> Vector2i:
		var l := layout()
		var q: Vector2 = (pos - (l[1] as Vector2)) / float(l[0])
		var c := Vector2i(floori(q.x) - 1, floori(q.y) - 1)
		if c.x < 0 or c.y < 0 or c.x >= int(editor.room["w"]) or c.y >= int(editor.room["h"]):
			return Vector2i(-1, -1)
		return c

	# そのマスのまん中 (テストからも使う)
	func cell_center(c: Vector2i) -> Vector2:
		var l := layout()
		return (l[1] as Vector2) + Vector2(c.x + 1.5, c.y + 1.5) * float(l[0])

	func _draw() -> void:
		if editor == null or editor.room.is_empty():
			return
		var room: Dictionary = editor.room
		var l := layout()
		var s: float = l[0]
		var at: Vector2 = l[1]
		var font: Font = FX.ui_font()
		var wall: Color = RoomBook.info("#")[4]
		var w: int = room["w"]
		var h: int = room["h"]
		draw_rect(Rect2(at, Vector2(w + 2, h + 2) * s), wall.darkened(0.35))
		for z in h:
			for x in w:
				var ch := RoomBook.cell(room, x, z)
				var item := RoomBook.info(ch)
				var r := Rect2(at + Vector2(x + 1, z + 1) * s, Vector2(s, s)).grow(-1.0)
				if RoomBook.is_air(room, x, z):
					# 穴の上に浮かんでいる: まわりに穴の色を残して、内側に置いたものを描く
					draw_rect(r, RoomBook.info("p")[4])
					draw_rect(r.grow(-s * 0.16), item[4])
				else:
					draw_rect(r, item[4])
				var glyph: String = TranslationServer.translate(item[3]) if item[3] != "" else ""
				if ch == RoomBook.CHARA:
					# キャラクター: 向いている方向に、小さな三角を描く (文字の矢印はブラウザ版のフォントにない)
					var a := int(RoomBook.char_at(room, x, z).get("dir", 4)) * PI * 0.25
					var v := Vector2(sin(a), -cos(a))
					var side := Vector2(-v.y, v.x) * s * 0.14
					var mid := r.get_center()
					var tri := PackedVector2Array([mid + v * s * 0.49, mid + v * s * 0.27 + side, mid + v * s * 0.27 - side])
					draw_colored_polygon(tri, Color.WHITE)
					draw_polyline(PackedVector2Array([tri[0], tri[1], tri[2], tri[0]]), Color(0.05, 0.03, 0.1, 0.85), 1.5)
				if ch == RoomBook.SPAWNER:
					# スポナー: 出る敵の文字を並べて出す
					var foe := RoomBook.info(String(RoomBook.spawner_at(room, x, z).get("enemy", "s")))
					glyph += TranslationServer.translate(foe[3])
				if glyph != "":
					var fs := int(s * (0.62 if glyph.length() == 1 and ch != RoomBook.CHARA else 0.42))
					var tw := font.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
					if tw > r.size.x:
						fs = maxi(8, int(fs * r.size.x / tw))
						tw = font.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
					var pos := r.position + Vector2((r.size.x - tw) * 0.5, r.size.y * 0.5 + fs * 0.36)
					draw_string_outline(font, pos, glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0.05, 0.03, 0.1, 0.85))
					draw_string(font, pos, glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
		if hover.x >= 0:
			draw_rect(Rect2(at + Vector2(hover.x + 1, hover.y + 1) * s, Vector2(s, s)), Color(1.0, 0.95, 0.6), false, 3.0)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and (event.button_index == MOUSE_BUTTON_LEFT or event.button_index == MOUSE_BUTTON_RIGHT):
			if event.pressed:
				down = 1 if event.button_index == MOUSE_BUTTON_LEFT else 2
				editor.begin_stroke()
				editor.stroke(cell_at(event.position), down == 2)
			else:
				down = 0
				editor.end_stroke()
			accept_event()
		elif event is InputEventMouseMotion:
			var c := cell_at(event.position)
			if c != hover:
				hover = c
				editor.show_hover(c)
				queue_redraw()
			if down != 0:
				editor.stroke(c, down == 2)


var game
var hud
var room: Dictionary = {}      # 編集中の部屋 (写し)
var edit_index := -1
var selected := -1             # 一覧で選んでいる部屋
var brush := "#"
var category := "地形"
var undo: Array = []
var stroke_before: Dictionary = {}
var delete_armed := false
var spawn_brush: Dictionary = RoomBook.SPAWN_STD.duplicate()   # これから置くスポナーの中身
var spawn_bar: HBoxContainer
var spawn_enemy: OptionButton
var spawn_every: SpinBox
var spawn_max: SpinBox
var spawn_break: CheckBox
var tip_label: Label
var gate_brush: Dictionary = {"to": ""}   # これから置くゲームの中身 (to = 行き先の部屋の名前。空なら一覧の次の部屋)
var gate_bar: HBoxContainer
var gate_pick: OptionButton
var gate_names: Array = []     # gate_pick の項目に対応する行き先の名前 (先頭の "" = 一覧の次の部屋)
var gate_note: Label
var char_brush: Dictionary = RoomBook.CHAR_STD.duplicate()   # これから置くキャラクター
var char_bar: HBoxContainer
var char_who: OptionButton
var char_pose: OptionButton
var char_dir: OptionButton
var char_keys: Array = []     # char_who の項目に対応する who の値
var syncing := false

var list_view: Control
var edit_view: Control
var list_box: VBoxContainer
var info_label: Label
var list_note: Label
var room_buttons: Array = []
var action_buttons: Dictionary = {}
var code_in: LineEdit
var code_out: LineEdit
var over_reset: Button
var over_pick: OptionButton      # どのゲームオーバーの部屋か (0 = ふつう / 1〜 = 敗れた中ボスごと)
var over_edit_key := ""          # 編集中のゲームオーバーの部屋の種類 ("" = ふつう / RoomBook.OVER_KEYS)
var back_button: Button

var canvas: Canvas
var name_edit: LineEdit
var w_spin: SpinBox
var h_spin: SpinBox
var theme_pick: OptionButton
var pose_pick: OptionButton
var pose_label: Label
var edit_title: Label
var cat_buttons: Dictionary = {}
var item_box: GridContainer
var item_buttons: Dictionary = {}
var brush_label: Label
var detail_preview: RoomPreview  # 選んだもの (にマウスを乗せたもの) の 3D の見た目と説明
var detail_name: Label
var detail_text: Label
var detail_note: Label
var status_label: Label
var edit_back: Button
var rules_button: Button
var rules_panel: Control          # 「ルール設定」の画面 (ゴール・次へ進む条件・部屋の異変)
var goal_pick: OptionButton
var cond_pick: OptionButton
var foe_pick: OptionButton
var foe_row: HBoxContainer
var count_row: HBoxContainer
var count_spin: SpinBox
var count_unit: Label
var gimmick_pick: OptionButton
var gimmick_note: Label
var rules_warn: Label
var rules_foes: Array = []         # foe_pick の項目に対応する敵の記号


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	list_view = _view()
	edit_view = _view()
	_build_list()
	_build_edit()
	edit_view.visible = false


func _view() -> Control:
	var v := Control.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(v)
	return v


func _place(parent: Control, c: Control, x: float, y: float, w: float, h: float) -> void:
	if c.get_parent() == null:
		parent.add_child(c)
	hud._anchor(c, 0.5, 0.0, x - 800.0, y, w, h)


func _text(parent: Control, text: String, size: int, color: Color = Color.WHITE) -> Label:
	return hud._lbl(parent, text, size, color)


func _btn(parent: Control, text: String, size: int, cb: Callable, x: float, y: float, w: float, h: float) -> Button:
	var b: Button = hud._button(parent, text, size, cb)
	_place(parent, b, x, y, w, h)
	return b


func _line(placeholder: String) -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = placeholder
	e.add_theme_font_override("font", FX.ui_font())
	e.add_theme_font_size_override("font_size", 19)
	return e


# ブラウザの入力欄 (ブラウザ版だけ)。取り消したら ""
func _web_prompt(title: String, value: String) -> String:
	var got = JavaScriptBridge.eval("window.prompt(%s, %s)" % [JSON.stringify(tr(title)), JSON.stringify(value)], true)
	return String(got) if got is String else ""


# ---- 一覧 ----

func _build_list() -> void:
	var v := list_view
	_place(v, _text(v, "作った部屋", 24, Color(1.0, 0.95, 0.75)), 80, 108, 400, 32)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_place(v, scroll, 80, 148, 600, 560)
	list_box = VBoxContainer.new()
	list_box.add_theme_constant_override("separation", 8)
	list_box.custom_minimum_size = Vector2(580, 0)
	scroll.add_child(list_box)
	_btn(v, "＋ 新しい部屋を作る", 24, new_room, 80, 724, 600, 52)

	info_label = _text(v, "", 22, Color(0.9, 0.95, 1.0))
	_place(v, info_label, 740, 112, 780, 70)
	info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var acts := [["edit", "編集する", edit_selected], ["play", "この部屋で遊ぶ", play_selected], ["copy", "共有コードをコピー", copy_selected],
		["dup", "複製する", duplicate_selected], ["delete", "削除する", delete_selected]]
	for i in acts.size():
		var a: Array = acts[i]
		action_buttons[a[0]] = _btn(v, a[1], 22, a[2], 740 + (i % 3) * 266, 188 + (i / 3) * 60, 252, 48)

	var play_note := _text(v, "※「遊ぶ」は本編と同じ (灯が尽きるとゲームオーバー)。編集画面の「試しに遊ぶ」は力尽きません。", 16, Color(0.75, 1.0, 0.9))
	_place(v, play_note, 740, 286, 784, 40)
	play_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_place(v, _text(v, "ゲームオーバーの部屋", 24, Color(1.0, 0.95, 0.75)), 740, 336, 300, 32)
	over_pick = OptionButton.new()
	over_pick.add_theme_font_size_override("font_size", 19)
	over_pick.add_item("ふつうの部屋 (どの中ボスでもないとき)")
	for k in RoomBook.OVER_KEYS:
		over_pick.add_item(tr("%s に敗れたとき") % tr(OverRooms.NAMES[k]))
	over_pick.item_selected.connect(func(_i: int) -> void: refresh_list())
	_place(v, over_pick, 1050, 332, 474, 38)
	var note := _text(v, "灯がすべて消えたときに行く部屋です。中ボスに敗れたときは、その中ボスの部屋へ行きます。どの部屋も自由に作りかえられます。", 17, Color(0.8, 0.88, 1.0))
	_place(v, note, 740, 372, 784, 28)
	_btn(v, "この部屋を編集する", 22, edit_over, 740, 404, 252, 48)
	_btn(v, "ようすを見る", 22, try_over, 1006, 404, 252, 48)
	over_reset = _btn(v, "はじめの形にもどす", 22, reset_over, 1272, 404, 252, 48)

	_place(v, _text(v, "共有コード", 24, Color(1.0, 0.95, 0.75)), 740, 488, 400, 32)
	code_in = _line("もらった共有コードを、ここに貼りつけてください")
	_place(v, code_in, 740, 526, 620, 42)
	code_in.text_submitted.connect(func(_s: String) -> void: import_code())
	_btn(v, "読み込む", 22, import_code, 1374, 526, 150, 42)
	code_out = _line("「共有コードをコピー」を押すと、ここにも出ます")
	code_out.editable = false
	_place(v, code_out, 740, 580, 784, 42)
	if OS.has_feature("web"):
		# ブラウザ版は欄に貼りつけられないことがあるので、ブラウザの入力欄も使えるようにする
		_place(v, code_in, 740, 526, 460, 42)
		_btn(v, "入力欄を開く", 18, func() -> void:
			var got := _web_prompt("もらった共有コードを、ここに貼りつけてください", "")
			if got != "":
				code_in.text = got
				import_code(), 1210, 526, 154, 42)
		_place(v, code_out, 740, 580, 620, 42)
		_btn(v, "入力欄を開く", 18, func() -> void:
			if code_out.text != "":
				_web_prompt("この文字を、ぜんぶ選んでコピーしてください", code_out.text), 1374, 580, 150, 42)
	list_note = _text(v, "", 19, Color(0.75, 1.0, 0.9))
	_place(v, list_note, 740, 636, 780, 140)
	list_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	back_button = _btn(v, "もどる (ESC)", 26, func() -> void: game.open_rooms(false), 1316, 832, 260, 52)


# ---- 編集 ----

func _build_edit() -> void:
	var v := edit_view
	edit_title = _text(v, "", 20, Color(1.0, 0.85, 0.95))
	_place(v, edit_title, 24, 74, 500, 28)
	name_edit = _line("部屋の名前")
	name_edit.max_length = RoomBook.NAME_MAX
	_place(v, name_edit, 24, 106, 320, 40)
	name_edit.text_changed.connect(func(s: String) -> void:
		if not syncing:
			room["name"] = s)
	if OS.has_feature("web"):
		_place(v, name_edit, 24, 106, 230, 40)
		_btn(v, "入力", 16, func() -> void:
			var got := _web_prompt("部屋の名前を入力してください", name_edit.text)
			if got != "":
				name_edit.text = got.substr(0, RoomBook.NAME_MAX)
				room["name"] = name_edit.text, 260, 106, 84, 40)
	_place(v, _text(v, "幅", 20), 362, 112, 30, 30)
	w_spin = _size_spin(RoomBook.MAX_W)
	_place(v, w_spin, 394, 106, 96, 40)
	_place(v, _text(v, "縦", 20), 508, 112, 30, 30)
	h_spin = _size_spin(RoomBook.MAX_H)
	_place(v, h_spin, 540, 106, 96, 40)
	_place(v, _text(v, "見た目", 20), 662, 112, 80, 30)
	theme_pick = OptionButton.new()
	theme_pick.add_theme_font_size_override("font_size", 19)
	for th in RoomBook.THEMES:
		theme_pick.add_item(th["name"])
	theme_pick.item_selected.connect(func(i: int) -> void: room["theme"] = i)
	_place(v, theme_pick, 744, 106, 220, 40)
	pose_label = _text(v, "主人公のようす", 20)
	_place(v, pose_label, 986, 112, 160, 30)
	pose_pick = OptionButton.new()
	pose_pick.add_theme_font_size_override("font_size", 19)
	for p in RoomBook.POSES:
		pose_pick.add_item(RoomBook.POSE_NAMES[p])
	pose_pick.item_selected.connect(func(i: int) -> void: room["pose"] = RoomBook.POSES[i])
	_place(v, pose_pick, 1146, 106, 430, 40)

	for i in RoomBook.CATEGORIES.size():
		var c: String = RoomBook.CATEGORIES[i]
		var b := _btn(v, c, 19, show_category.bind(c), 24 + (i % 3) * 108, 160 + (i / 3) * 44, 102, 38)
		b.toggle_mode = true
		cat_buttons[c] = b
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_place(v, scroll, 24, 256, 330, 232)
	item_box = GridContainer.new()
	item_box.columns = 1
	item_box.add_theme_constant_override("v_separation", 5)
	scroll.add_child(item_box)

	# 選んだものの見た目と説明
	detail_preview = RoomPreview.new()
	_place(v, detail_preview, 24, 494, 150, 150)
	detail_name = _text(v, "", 21, Color(1.0, 0.95, 0.75))
	_place(v, detail_name, 182, 494, 172, 150)
	detail_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	detail_text = _text(v, "", 17, Color(0.9, 0.95, 1.0))
	_place(v, detail_text, 24, 650, 330, 92)
	detail_text.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	detail_note = _text(v, "", 16, Color(0.75, 1.0, 0.9))
	_place(v, detail_note, 24, 746, 330, 48)
	detail_note.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY

	canvas = Canvas.new()
	canvas.editor = self
	canvas.clip_contents = true
	_place(v, canvas, 372, 160, 1204, 600)
	brush_label = _text(v, "", 21, Color(1.0, 0.95, 0.75))
	_place(v, brush_label, 372, 768, 600, 28)
	status_label = _text(v, "", 19, Color(0.75, 1.0, 0.9))
	_place(v, status_label, 986, 768, 590, 56)
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	tip_label = _text(v, "左クリック (ドラッグ) : 置く    右クリック : 消す    Ctrl+Z : 元に戻す    浮く敵や飾りは、穴の上に置くと穴のまま浮かぶ", 17, Color(0.8, 0.88, 1.0))
	_place(v, tip_label, 24, 798, 1100, 26)
	_build_spawn_bar(v)
	_build_char_bar(v)
	_build_gate_bar(v)

	_btn(v, "元に戻す", 21, undo_step, 24, 836, 170, 48)
	_btn(v, "ぜんぶ床にする", 21, clear_all, 206, 836, 220, 48)
	_btn(v, "試しに遊ぶ (力尽きない)", 20, play_editing, 438, 836, 250, 48)
	_btn(v, "共有コードをコピー", 21, copy_editing, 700, 836, 260, 48)
	rules_button = _btn(v, "ルール設定…", 21, open_rules, 972, 836, 250, 48)
	edit_back = _btn(v, "保存して一覧へ (ESC)", 24, close_edit, 1236, 832, 340, 52)
	_build_rules(v)


# 部屋のルール (ゴール・次へ進む条件・部屋の異変) の画面。編集の画面の上に重ねる
func _build_rules(v: Control) -> void:
	rules_panel = Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.08, 0.2, 0.97)
	sb.border_color = Color(0.7, 0.6, 1.0)
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(16)
	rules_panel.add_theme_stylebox_override("panel", sb)
	rules_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_place(v, rules_panel, 300, 130, 1000, 660)
	_place(rules_panel, _text(rules_panel, "部屋のルール", 28, Color(1.0, 0.95, 0.75)), 340, 16, 600, 40)
	var note := _text(rules_panel, "この部屋を「遊ぶ」「試しに遊ぶ」ときのルールです。ゲームオーバーの部屋には効きません。", 17, Color(0.8, 0.88, 1.0))
	_place(rules_panel, note, 340, 58, 920, 26)
	var y := 102.0
	# ゴール
	_place(rules_panel, _text(rules_panel, "ゴール", 22, Color(1.0, 0.95, 0.75)), 340, y, 180, 36)
	goal_pick = _rule_pick(RoomBook.GOALS.map(func(g: String) -> String: return RoomBook.GOAL_NAMES[g]))
	goal_pick.item_selected.connect(func(_i: int) -> void: _rules_edited())
	_place(rules_panel, goal_pick, 520, y - 2, 740, 40)
	var gn := _text(rules_panel, "「出口」は、置いた出口の魔法陣かゲートに乗ること。「すぐ終わる」は、次の条件を満たした時点で、出口に行かなくてもクリアになります。", 16, Color(0.75, 1.0, 0.9))
	_place(rules_panel, gn, 520, y + 40, 740, 44)
	gn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	y += 100.0
	# 次へ進む条件
	_place(rules_panel, _text(rules_panel, "次へ進む条件", 22, Color(1.0, 0.95, 0.75)), 340, y, 180, 36)
	cond_pick = _rule_pick(RoomBook.CONDS.map(func(c: String) -> String: return RoomBook.COND_NAMES[c]))
	cond_pick.item_selected.connect(func(_i: int) -> void: _rules_edited())
	_place(rules_panel, cond_pick, 520, y - 2, 740, 40)
	y += 52.0
	foe_row = HBoxContainer.new()
	foe_row.add_theme_constant_override("separation", 12)
	_place(rules_panel, foe_row, 520, y, 740, 40)
	_text(foe_row, "倒す敵", 20, Color(1.0, 0.95, 0.75))
	foe_pick = OptionButton.new()
	foe_pick.add_theme_font_size_override("font_size", 19)
	foe_pick.custom_minimum_size = Vector2(400, 38)
	foe_pick.clip_text = true
	rules_foes = []
	for ch in RoomBook.ENEMY_CH:
		rules_foes.append(ch)
		foe_pick.add_item(RoomBook.info(ch)[1])
	foe_pick.item_selected.connect(func(_i: int) -> void: _rules_edited())
	foe_row.add_child(foe_pick)
	count_row = HBoxContainer.new()
	count_row.add_theme_constant_override("separation", 12)
	_place(rules_panel, count_row, 520, y + 46, 740, 40)
	_text(count_row, "数", 20, Color(1.0, 0.95, 0.75))
	count_spin = SpinBox.new()
	count_spin.min_value = 1
	count_spin.max_value = 99
	count_spin.step = 1
	count_spin.rounded = true
	count_spin.custom_minimum_size = Vector2(130, 38)
	count_spin.get_line_edit().add_theme_font_size_override("font_size", 20)
	count_spin.value_changed.connect(func(_v: float) -> void: _rules_edited())
	count_row.add_child(count_spin)
	count_unit = _text(count_row, "", 20, Color(0.75, 1.0, 0.9))
	y += 106.0
	# 部屋の異変
	_place(rules_panel, _text(rules_panel, "部屋の異変", 22, Color(1.0, 0.95, 0.75)), 340, y, 180, 36)
	gimmick_pick = OptionButton.new()
	gimmick_pick.add_theme_font_size_override("font_size", 19)
	gimmick_pick.custom_minimum_size = Vector2(740, 38)
	gimmick_pick.add_item("なし")
	for k in RoomBook.GIMMICK_KEYS:
		gimmick_pick.add_item(game.GIMMICKS[k][0])
	gimmick_pick.item_selected.connect(func(_i: int) -> void: _rules_edited())
	_place(rules_panel, gimmick_pick, 520, y - 2, 740, 40)
	gimmick_note = _text(rules_panel, "", 16, Color(0.75, 1.0, 0.9))
	_place(rules_panel, gimmick_note, 520, y + 42, 740, 44)
	gimmick_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	y += 100.0
	rules_warn = _text(rules_panel, "", 18, Color(1.0, 0.75, 0.6))
	_place(rules_panel, rules_warn, 340, y, 920, 50)
	rules_warn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_btn(rules_panel, "とじる", 24, close_rules, 1040, 596, 220, 48)
	rules_panel.visible = false


func _rule_pick(names: Array) -> OptionButton:
	var o := OptionButton.new()
	o.add_theme_font_size_override("font_size", 19)
	o.custom_minimum_size = Vector2(740, 38)
	for n in names:
		o.add_item(String(n))
	return o


func open_rules() -> void:
	if room.is_empty() or edit_index == OVER:
		return
	_sync_rules()
	rules_panel.visible = true


func close_rules() -> void:
	rules_panel.visible = false
	game.sfx.play("click")


# 画面の値を部屋に書き込む
func _rules_edited() -> void:
	if syncing or room.is_empty():
		return
	var cond: String = RoomBook.CONDS[maxi(0, cond_pick.selected)]
	var span: Array = RoomBook.COUNT_SPAN.get(cond, [1, 99])
	room["rules"] = RoomBook.clean_rules({
		"goal": RoomBook.GOALS[maxi(0, goal_pick.selected)], "cond": cond,
		"enemy": rules_foes[maxi(0, foe_pick.selected)], "count": clampi(int(count_spin.value), span[0], span[1]),
		"gimmick": "" if gimmick_pick.selected <= 0 else RoomBook.GIMMICK_KEYS[gimmick_pick.selected - 1]})
	_sync_rules()


# 部屋の値を画面に出す
func _sync_rules() -> void:
	syncing = true
	var r := RoomBook.rules_of(room)
	var cond := String(r["cond"])
	goal_pick.select(RoomBook.GOALS.find(r["goal"]))
	goal_pick.disabled = cond == "none"
	cond_pick.select(RoomBook.CONDS.find(cond))
	foe_pick.select(maxi(0, rules_foes.find(r["enemy"])))
	foe_row.visible = cond == "type"
	var span: Array = RoomBook.COUNT_SPAN.get(cond, [1, 99])
	count_row.visible = RoomBook.COUNT_SPAN.has(cond)
	count_spin.min_value = span[0]
	count_spin.max_value = span[1]
	count_spin.set_value_no_signal(r["count"])
	count_unit.text = tr(String(RoomBook.COUNT_UNIT.get(cond, "")))
	var gi := RoomBook.GIMMICK_KEYS.find(r["gimmick"])
	gimmick_pick.select(gi + 1)
	gimmick_note.text = tr(String(game.GIMMICKS[r["gimmick"]][1])) if gi >= 0 else tr("異変のない、ふつうの部屋です。")
	var warn := RoomBook.rule_warning(room)
	rules_warn.text = ("⚠ " + tr(warn)) if warn != "" else ""
	syncing = false


# 部屋の一覧に出す、ルールの要約 (なければ "")
func rules_summary(r: Dictionary) -> String:
	var rl := RoomBook.rules_of(r)
	var parts: Array = []
	if String(rl["cond"]) != "none":
		var c := tr(String(RoomBook.COND_NAMES[rl["cond"]]))
		if String(rl["cond"]) == "type":
			c = tr("%s を倒す") % tr(String(RoomBook.info(String(rl["enemy"]))[1]))
		if RoomBook.COUNT_SPAN.has(rl["cond"]):
			c += (" %d %s" % [rl["count"], tr(String(RoomBook.COUNT_UNIT[rl["cond"]]))]).strip_edges(false, true)
		parts.append(tr("条件") + ": " + c)
	if String(rl["gimmick"]) != "":
		parts.append(tr("異変") + ": " + tr(String(game.GIMMICKS[rl["gimmick"]][0])))
	return "      ".join(parts)


# スポナーを選んでいる間だけ出る、中身の設定
func _build_spawn_bar(v: Control) -> void:
	spawn_bar = HBoxContainer.new()
	spawn_bar.add_theme_constant_override("separation", 10)
	_place(v, spawn_bar, 24, 794, 1100, 36)
	var _a := _text(spawn_bar, "出す敵", 18, Color(1.0, 0.95, 0.75))
	spawn_enemy = OptionButton.new()
	spawn_enemy.add_theme_font_size_override("font_size", 17)
	spawn_enemy.custom_minimum_size = Vector2(230, 34)
	for e in RoomBook.SPAWN_ENEMIES:
		spawn_enemy.add_item(RoomBook.info(e)[1])
	spawn_enemy.item_selected.connect(func(i: int) -> void: spawn_brush["enemy"] = RoomBook.SPAWN_ENEMIES[i])
	spawn_bar.add_child(spawn_enemy)
	var _b := _text(spawn_bar, "何秒ごと", 18, Color(1.0, 0.95, 0.75))
	spawn_every = _spawn_spin(RoomBook.SPAWN_EVERY, "every")
	var _c := _text(spawn_bar, "同時に何体まで", 18, Color(1.0, 0.95, 0.75))
	spawn_max = _spawn_spin(RoomBook.SPAWN_MAX, "max")
	spawn_break = CheckBox.new()
	spawn_break.text = "針で壊せる"
	spawn_break.add_theme_font_size_override("font_size", 18)
	spawn_break.toggled.connect(func(on: bool) -> void: spawn_brush["break"] = on)
	spawn_bar.add_child(spawn_break)
	spawn_bar.visible = false


func _spawn_spin(span: Array, field: String) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = span[0]
	s.max_value = span[1]
	s.step = 1
	s.rounded = true
	s.custom_minimum_size = Vector2(90, 34)
	s.get_line_edit().add_theme_font_size_override("font_size", 18)
	s.value_changed.connect(func(v: float) -> void: spawn_brush[field] = int(v))
	spawn_bar.add_child(s)
	return s


# キャラクターを選んでいる間だけ出る、中身の設定
func _build_char_bar(v: Control) -> void:
	char_bar = HBoxContainer.new()
	char_bar.add_theme_constant_override("separation", 10)
	_place(v, char_bar, 24, 794, 1100, 36)
	_text(char_bar, "見た目", 18, Color(1.0, 0.95, 0.75))
	char_who = _option(Vector2(300, 34))
	char_who.item_selected.connect(func(i: int) -> void: char_brush["who"] = char_keys[i])
	_text(char_bar, "ようす", 18, Color(1.0, 0.95, 0.75))
	char_pose = _option(Vector2(300, 34))
	for p in RoomBook.CHAR_POSES:
		char_pose.add_item(RoomBook.CHAR_POSE_NAMES[p])
	char_pose.item_selected.connect(func(i: int) -> void: char_brush["pose"] = RoomBook.CHAR_POSES[i])
	_text(char_bar, "向き", 18, Color(1.0, 0.95, 0.75))
	char_dir = _option(Vector2(120, 34))
	for d in RoomBook.CHAR_DIR_NAMES:
		char_dir.add_item(d)
	char_dir.item_selected.connect(func(i: int) -> void: char_brush["dir"] = i)
	char_bar.visible = false


# ゲートを選んでいる間だけ出る、行き先の設定
func _build_gate_bar(v: Control) -> void:
	gate_bar = HBoxContainer.new()
	gate_bar.add_theme_constant_override("separation", 10)
	_place(v, gate_bar, 24, 794, 1150, 36)
	_text(gate_bar, "行き先", 18, Color(1.0, 0.95, 0.75))
	gate_pick = OptionButton.new()
	gate_pick.add_theme_font_size_override("font_size", 17)
	gate_pick.custom_minimum_size = Vector2(420, 34)
	gate_pick.clip_text = true
	# 部屋の名前は、翻訳しないでそのまま出す (「一覧の次の部屋」だけ、自分で訳して入れる)
	gate_pick.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	gate_pick.item_selected.connect(func(i: int) -> void:
		if i >= 0 and i < gate_names.size():
			gate_brush["to"] = gate_names[i]
			_sync_gate_note())
	gate_bar.add_child(gate_pick)
	gate_note = _text(gate_bar, "", 17, Color(0.75, 1.0, 0.9))
	gate_bar.visible = false


func _fill_gates() -> void:
	gate_pick.clear()
	gate_names = [""]
	gate_pick.add_item(tr("一覧の次の部屋"))
	for r in RoomBook.rooms:
		var nm := String(r["name"])
		if nm != "" and not gate_names.has(nm):
			gate_names.append(nm)
			gate_pick.add_item(nm)
	if not gate_names.has(String(gate_brush["to"])):
		gate_brush["to"] = ""
	gate_pick.select(gate_names.find(String(gate_brush["to"])))
	_sync_gate_note()


func _sync_gate_note() -> void:
	var to := String(gate_brush["to"])
	if to == "":
		var at := RoomBook.index_of(String(room.get("name", "")))
		gate_note.text = tr("(一覧で、この部屋のすぐ下の部屋へ進みます)") if at >= 0 and at + 1 < RoomBook.rooms.size() else tr("(次の部屋がないので、出口と同じ: クリア)")
	else:
		gate_note.text = ""


func _option(min_size: Vector2) -> OptionButton:
	var o := OptionButton.new()
	o.add_theme_font_size_override("font_size", 17)
	o.custom_minimum_size = min_size
	o.clip_text = true
	char_bar.add_child(o)
	return o


# 見た目の一覧: いま使っているキャラクター / 標準の体 / skins のモデル
func _fill_who() -> void:
	char_who.clear()
	char_keys = ["@", ""]
	char_who.add_item("いま使っているキャラクター")
	char_who.add_item("標準の体")
	for path in SkinLoader.list_skins():
		var k := Motion.key_of(path)
		if not char_keys.has(k) and k.length() <= RoomBook.WHO_MAX:
			char_keys.append(k)
			# モデルの名前は、翻訳しないでそのまま出す
			char_who.add_item(SkinLoader.display_name(path))
	if not char_keys.has(char_brush["who"]):
		char_brush["who"] = "@"
	char_who.select(char_keys.find(char_brush["who"]))


# そのキャラクターの見た目の名前
func who_name(who: String) -> String:
	if who == "@":
		return tr("いま使っているキャラクター")
	if who == "":
		return tr("標準の体")
	return who.get_file().get_basename()


func _sync_char_bar() -> void:
	char_bar.visible = brush == RoomBook.CHARA
	if char_bar.visible:
		_fill_who()
		char_pose.select(maxi(0, RoomBook.CHAR_POSES.find(char_brush["pose"])))
		char_dir.select(int(char_brush["dir"]))


func _sync_spawn_bar() -> void:
	spawn_enemy.select(maxi(0, RoomBook.SPAWN_ENEMIES.find(spawn_brush["enemy"])))
	spawn_every.set_value_no_signal(spawn_brush["every"])
	spawn_max.set_value_no_signal(spawn_brush["max"])
	spawn_break.set_pressed_no_signal(spawn_brush["break"])
	spawn_bar.visible = brush == RoomBook.SPAWNER
	_sync_char_bar()
	gate_bar.visible = brush == RoomBook.GATE
	if gate_bar.visible:
		_fill_gates()
	tip_label.visible = not spawn_bar.visible and not char_bar.visible and not gate_bar.visible


func _size_spin(max_value: int) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = RoomBook.MIN_SIZE
	s.max_value = max_value
	s.step = 1
	s.get_line_edit().add_theme_font_size_override("font_size", 19)
	s.value_changed.connect(_on_size)
	return s


func _swatch(c: Color) -> ImageTexture:
	var img := Image.create(22, 22, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.05, 0.03, 0.1))
	img.fill_rect(Rect2i(2, 2, 18, 18), c)
	return ImageTexture.create_from_image(img)


func show_category(c: String) -> void:
	category = c
	for k in cat_buttons:
		(cat_buttons[k] as Button).set_pressed_no_signal(k == c)
	for n in item_box.get_children():
		item_box.remove_child(n)
		n.queue_free()
	item_buttons.clear()
	for item in RoomBook.PALETTE:
		if item[2] != c:
			continue
		var ch: String = item[0]
		var b: Button = hud._button(item_box, item[1], 18, select_brush.bind(ch))
		b.icon = _swatch(item[4])
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(312, 36)
		b.set_pressed_no_signal(ch == brush)
		b.mouse_entered.connect(show_detail.bind(ch))
		b.mouse_exited.connect(func() -> void: show_detail(brush))
		item_buttons[ch] = b


func select_brush(ch: String) -> void:
	brush = ch
	for k in item_buttons:
		(item_buttons[k] as Button).set_pressed_no_signal(k == ch)
	_update_brush()


# 置けるものの見た目と説明 (選んだとき・マウスを乗せたとき)
func show_detail(ch: String) -> void:
	var item := RoomBook.info(ch)
	if item.is_empty() or detail_text == null:
		return
	detail_preview.show_item(ch, game.player.skin_path if game != null and game.player != null else "")
	detail_name.text = "%s\n(%s)" % [tr(item[1]), tr(item[2])]
	detail_text.text = String(RoomBook.DESC.get(ch, ""))
	var notes: Array = []
	if RoomBook.AIR_CH.contains(ch):
		notes.append(tr(RoomBook.NOTE_AIR))
	if RoomBook.ENEMY_CH.contains(ch):
		notes.append(tr(RoomBook.NOTE_ENEMY))
	detail_note.text = "\n".join(notes)


func _update_brush() -> void:
	brush_label.text = tr("置くもの: %s") % tr(RoomBook.info(brush)[1])
	show_detail(brush)
	_sync_spawn_bar()


func show_hover(c: Vector2i) -> void:
	if c.x < 0 or room.is_empty():
		status_label.text = _count_text()
		return
	var ch := RoomBook.cell(room, c.x, c.y)
	var what: String = tr(RoomBook.info(ch)[1])
	if ch == RoomBook.SPAWNER:
		var sp := RoomBook.spawner_at(room, c.x, c.y)
		what = tr("スポナー: %s を %d 秒ごと (同時に %d 体まで)") % [tr(RoomBook.info(sp.get("enemy", "s"))[1]), sp.get("every", 6), sp.get("max", 2)]
	if ch == RoomBook.GATE:
		var to := String(RoomBook.gate_at(room, c.x, c.y).get("to", ""))
		what = tr("ゲート: → %s") % (to if to != "" else tr("一覧の次の部屋"))
	if ch == RoomBook.CHARA:
		var who := RoomBook.char_at(room, c.x, c.y)
		what = tr("キャラクター: %s / %s / %s向き") % [who_name(who.get("who", "@")), tr(RoomBook.CHAR_POSE_NAMES[who.get("pose", "stand")]), tr(RoomBook.CHAR_DIR_NAMES[int(who.get("dir", 4))])]
	if RoomBook.is_air(room, c.x, c.y):
		what = tr("%s (穴の上に浮かぶ)") % what
	status_label.text = "%d, %d : %s" % [c.x + 1, c.y + 1, what]


func _count_text() -> String:
	if room.is_empty():
		return ""
	return tr("敵 %d / %d      置きもの %d / %d") % [RoomBook.count_of(room, RoomBook.ENEMY_CH), RoomBook.MAX_ENEMIES, RoomBook.things(room), RoomBook.MAX_THINGS]


# ---- 塗る ----

# 元に戻すために覚えておく、いまの部屋の中身
func _snapshot() -> Dictionary:
	return {"rows": (room["rows"] as Array).duplicate(), "w": room["w"], "h": room["h"],
		"air": (room.get("air", []) as Array).duplicate(), "spawners": (room.get("spawners", {}) as Dictionary).duplicate(true),
		"chars": (room.get("chars", {}) as Dictionary).duplicate(true), "gates": (room.get("gates", {}) as Dictionary).duplicate(true)}


func begin_stroke() -> void:
	stroke_before = _snapshot()


func stroke(c: Vector2i, erase: bool) -> void:
	if c.x < 0:
		return
	var ch := "." if erase else brush
	var why := RoomBook.why_not(room, c.x, c.y, ch)
	if why != "":
		status_label.text = tr(why)
		return
	var extra: Dictionary = spawn_brush
	if ch == RoomBook.CHARA:
		extra = char_brush
	elif ch == RoomBook.GATE:
		extra = gate_brush
	if RoomBook.paint(room, c.x, c.y, ch, extra, erase):
		canvas.queue_redraw()
		show_hover(c)


func end_stroke() -> void:
	if not stroke_before.is_empty() and stroke_before != _snapshot():
		_push_undo(stroke_before)
	stroke_before = {}


func _push_undo(snap: Dictionary) -> void:
	undo.append(snap)
	if undo.size() > UNDO_MAX:
		undo.pop_front()


func undo_step() -> void:
	if undo.is_empty():
		status_label.text = "これより前には戻せない"
		return
	var u: Dictionary = undo.pop_back()
	for k in u:
		room[k] = u[k]
	_sync_fields()
	canvas.queue_redraw()


func clear_all() -> void:
	_push_undo(_snapshot())
	for z in int(room["h"]):
		for x in int(room["w"]):
			if RoomBook.cell(room, x, z) != "S":
				RoomBook.set_cell(room, x, z, ".")
	room["air"] = []
	room["spawners"] = {}
	room["chars"] = {}
	room["gates"] = {}
	canvas.queue_redraw()
	show_hover(Vector2i(-1, -1))


func _on_size(_v: float) -> void:
	if syncing or room.is_empty():
		return
	var before := _snapshot()
	RoomBook.resize(room, int(w_spin.value), int(h_spin.value))
	if before != _snapshot():
		_push_undo(before)
	canvas.queue_redraw()
	show_hover(Vector2i(-1, -1))


func _unhandled_key_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not edit_view.visible or not (event is InputEventKey) or not event.pressed:
		return
	if event.physical_keycode == KEY_Z and event.ctrl_pressed:
		undo_step()
		get_viewport().set_input_as_handled()


# ---- 開く・閉じる ----

func open() -> void:
	delete_armed = false
	list_note.text = ""
	if edit_view.visible and not room.is_empty():
		_sync_fields()
		canvas.queue_redraw()
	else:
		refresh_list()


# ESC: 編集中なら一覧へ、一覧ならタイトルへ
func back() -> bool:
	if edit_view.visible:
		close_edit()
		return true
	return false


func refresh_list() -> void:
	edit_view.visible = false
	list_view.visible = true
	for n in list_box.get_children():
		list_box.remove_child(n)
		n.queue_free()
	room_buttons.clear()
	selected = clampi(selected, -1, RoomBook.rooms.size() - 1)
	if selected < 0 and not RoomBook.rooms.is_empty():
		selected = 0
	for i in RoomBook.rooms.size():
		var r: Dictionary = RoomBook.rooms[i]
		var b: Button = hud._button(list_box, "", 21, select_room.bind(i))
		# 部屋の名前は、翻訳しないでそのまま出す
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.text = "%s    (%d × %d)" % [r["name"] if r["name"] != "" else tr("名前のない部屋"), r["w"], r["h"]]
		b.toggle_mode = true
		b.clip_text = true
		b.custom_minimum_size = Vector2(580, 42)
		b.set_pressed_no_signal(i == selected)
		room_buttons.append(b)
	for k in action_buttons:
		(action_buttons[k] as Button).disabled = selected < 0
	action_buttons["delete"].text = "削除する"
	delete_armed = false
	over_reset.disabled = not RoomBook.over_changed(over_key_selected())
	if selected < 0:
		info_label.text = "まだ部屋がありません。「＋ 新しい部屋を作る」か、もらった共有コードを読み込んでください。"
	else:
		var r: Dictionary = RoomBook.rooms[selected]
		info_label.text = tr("広さ %d × %d      敵 %d      置きもの %d") % [r["w"], r["h"], RoomBook.count_of(r, RoomBook.ENEMY_CH), RoomBook.things(r)]
		var rs := rules_summary(r)
		if rs != "":
			info_label.text += "\n" + rs


func select_room(i: int) -> void:
	selected = i
	list_note.text = ""
	code_out.text = ""
	refresh_list()


func _edit(r: Dictionary, index: int) -> void:
	room = r.duplicate(true)
	edit_index = index
	undo.clear()
	list_view.visible = false
	edit_view.visible = true
	if brush == "":
		brush = "#"
	show_category(category)
	_update_brush()
	_sync_fields()
	canvas.queue_redraw()
	show_hover(Vector2i(-1, -1))


func _sync_fields() -> void:
	syncing = true
	edit_title.text = (tr("ゲームオーバーの部屋を編集中") + ("" if over_edit_key == "" else " (%s)" % tr(OverRooms.NAMES[over_edit_key]))) if edit_index == OVER else tr("部屋を編集中")
	if name_edit.text != String(room["name"]):
		name_edit.text = room["name"]
	w_spin.set_value_no_signal(room["w"])
	h_spin.set_value_no_signal(room["h"])
	theme_pick.select(int(room["theme"]))
	pose_pick.select(maxi(0, RoomBook.POSES.find(room["pose"])))
	pose_pick.visible = edit_index == OVER
	pose_label.visible = edit_index == OVER
	rules_button.visible = edit_index != OVER
	rules_panel.visible = false
	syncing = false


# 編集中の内容を書き戻して保存する
func commit() -> void:
	if room.is_empty() or not edit_view.visible:
		return
	if edit_index == OVER:
		RoomBook.over_store(over_edit_key, room)
	elif edit_index >= 0 and edit_index < RoomBook.rooms.size():
		RoomBook.rooms[edit_index] = room.duplicate(true)
	RoomBook.save_book()


func close_edit() -> void:
	commit()
	if edit_index >= 0:
		selected = edit_index
	game.sfx.play("click")
	refresh_list()
	list_note.text = "保存しました。"


func new_room() -> void:
	if RoomBook.rooms.size() >= RoomBook.MAX_ROOMS:
		list_note.text = "部屋はこれ以上作れません。使わない部屋を削除してください。"
		return
	var r := RoomBook.new_room(tr("部屋 %d") % (RoomBook.rooms.size() + 1))
	RoomBook.rooms.append(r)
	RoomBook.save_book()
	selected = RoomBook.rooms.size() - 1
	_edit(r, selected)


func edit_selected() -> void:
	if selected >= 0:
		_edit(RoomBook.rooms[selected], selected)


# 一覧で選んでいるゲームオーバーの部屋の種類 ("" = ふつう)
func over_key_selected() -> String:
	var i := over_pick.selected - 1
	return RoomBook.OVER_KEYS[i] if i >= 0 and i < RoomBook.OVER_KEYS.size() else ""


# key の部屋を選んでおく (ギャラリーから来たとき・テスト用)
func select_over(key: String) -> void:
	over_pick.select(maxi(0, RoomBook.OVER_KEYS.find(key) + 1))
	refresh_list()


func edit_over() -> void:
	over_edit_key = over_key_selected()
	_edit(RoomBook.over_room(over_edit_key), OVER)


func reset_over() -> void:
	RoomBook.over_reset(over_key_selected())
	RoomBook.save_book()
	refresh_list()
	list_note.text = "ゲームオーバーの部屋を、はじめの形にもどしました。"


func try_over() -> void:
	game.play_room(RoomBook.over_room(over_key_selected()), "over_test")


func play_selected() -> void:
	if selected >= 0:
		game.play_room(RoomBook.rooms[selected], "play")


func play_editing() -> void:
	commit()
	game.play_room(room, "over_test" if edit_index == OVER else "test")


func _copy(r: Dictionary) -> String:
	var code := RoomBook.share_code(r)
	DisplayServer.clipboard_set(code)
	return code


func copy_selected() -> void:
	if selected >= 0:
		code_out.text = _copy(RoomBook.rooms[selected])
		code_out.select_all()
		list_note.text = tr("共有コードをコピーしました (%d 文字)。コピーできないときは、上の欄の文字を選んでコピーしてください。") % code_out.text.length()


func copy_editing() -> void:
	var code := _copy(room)
	status_label.text = tr("共有コードをコピーしました (%d 文字)") % code.length()


func import_code() -> void:
	var res := RoomBook.from_code(code_in.text)
	if res["error"] != "":
		list_note.text = tr(res["error"])
		return
	if RoomBook.rooms.size() >= RoomBook.MAX_ROOMS:
		list_note.text = "部屋はこれ以上作れません。使わない部屋を削除してください。"
		return
	var list: Array = res["rooms"]
	if RoomBook.rooms.size() + list.size() > RoomBook.MAX_ROOMS:
		list_note.text = "部屋はこれ以上作れません。使わない部屋を削除してください。"
		return
	selected = RoomBook.add_imported(list)
	RoomBook.save_book()
	code_in.text = ""
	refresh_list()
	list_note.text = tr("共有コードから部屋を %d 個読み込みました (ゲートでつながっています)。") % list.size() if list.size() > 1 else "共有コードから部屋を読み込みました。"


func duplicate_selected() -> void:
	if selected < 0 or RoomBook.rooms.size() >= RoomBook.MAX_ROOMS:
		return
	var r: Dictionary = RoomBook.rooms[selected].duplicate(true)
	r["name"] = (tr("%s の写し") % r["name"]).substr(0, RoomBook.NAME_MAX)
	RoomBook.rooms.append(r)
	RoomBook.save_book()
	selected = RoomBook.rooms.size() - 1
	refresh_list()


func delete_selected() -> void:
	if selected < 0:
		return
	if not delete_armed:
		delete_armed = true
		action_buttons["delete"].text = "もう一度押すと削除"
		return
	RoomBook.rooms.remove_at(selected)
	RoomBook.save_book()
	selected = mini(selected, RoomBook.rooms.size() - 1)
	refresh_list()
	list_note.text = "削除しました。"
