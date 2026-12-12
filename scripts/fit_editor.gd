extends Control
# オプションの「泡のあわせ方」画面。左にいまのキャラクターのプレビュー、右で、モデルの大きさと、
#  体につく泡 (手首・足首・粘着・ガム・鼻ちょうちん・閉じ込めの泡など) の大きさ・位置・動きを、泡の種類ごとに変える。
#  変えた値はすぐゲーム中のキャラクター (player.fit) に反映され、モデルごとに保存される (fit.gd)。
#  泡の種類ごとに、1 つ 1 つの泡の調整 (動かす・隠す・色を変える) と、泡を足す・消すこともできる。
#  左右にある泡は、「左右対称に動かす」のチェックが入っている間は、反対側の泡も一緒に動く (外すと片方ずつ)。
#  画面の枠 (背景) は hud.gd の _screen("fit")。この Control はその上に乗せる。

const FX = preload("res://scripts/fx.gd")
const SharePanel = preload("res://scripts/share_panel.gd")
const Fit = preload("res://scripts/fit.gd")
const PlayerScript = preload("res://scripts/player.gd")
const ClingPanel = preload("res://scripts/cling_panel.gd")

const SAVE_DELAY := 0.6
# プレビューを見る向き [ボタンの名前, 向き]
const VIEWS := [["正面", 0.0], ["ななめ", 0.45], ["横", PI * 0.5], ["後ろ", PI]]

# スライダーの行: [名前, 項目, 最小, 最大, きざみ, 単位, 画面の値 = 保存の値 × この数]
const ROWS := [
	["大きさ", "size", 20, 300, 5, "%", 100.0],
	["左右", "x", -120, 120, 1, "cm", 100.0],
	["上下", "y", -120, 120, 1, "cm", 100.0],
	["前後", "z", -120, 120, 1, "cm", 100.0],
	["動き", "move", 0, 300, 5, "%", 100.0],
	["半径", "r", 2, 80, 1, "cm", 100.0],
]

# 泡の種類ごとの説明 (どんな泡か / 位置の基準)
const HINTS := {
	"cap": "全身を包む大きな泡。大きさと位置を変えて、モデルが泡からはみ出したり、泡の中で浮いたりするのを直せます。(標準は半径 1.3 m)",
	"wrist": "泡の手錠。両手がつかまると、ふくらんで泡のグローブになります。位置は手首が基準です。",
	"wristb": "両足が大泡 (足の泡玉) のとき、腕の構えが変わって手首の泡の位置がずれるモデル向けです。大きさと位置だけを変えられます (色や 1 つずつの調整は「手首」のものを使います)。標準のままなら「手首」と同じです。",
	"ankle": "泡の足かせ。両足がつかまると、足の泡玉 (別の項目) になります。位置は足首が基準です。",
	"legball": "両足の足かせでできる、足全体を包む泡玉。",
	"sticky": "ひじ・ひざ・手首・足首・胴にぺたりと貼りつく、ねばつく泡。位置は体の各部分が基準です。",
	"heavy": "鈍足: 足首のまわりと足もとに、青い細かい泡がびっしりつきます。",
	"ring": "浮遊: 胴を一周する浮き輪のような泡。位置は腰が基準です (モデルによっては体にめり込みます)。",
	"head": "泡視界 (盲目): 頭をすっぽり包む泡。",
	"confuse": "混乱: 頭の上を小さな泡が回り、ときどき「?」が出ます。",
	"hypno": "催眠: 頭のまわりを藤色の泡がゆっくり回ります。",
	"allure": "泡魅了: 頭のまわりを桃色の泡が回ります。",
	"sleep": "昏睡: 頭の上からぷくぷくと泡が浮かびます。",
	"gum": "フーセンガム: 口からふくらんで、最後は全身を包みます。大きさはふくらみきったときの倍率です。",
	"nose": "うとうと催眠の鼻ちょうちん: 最後は全身を包みます。大きさはふくらみきったときの倍率です。",
}

var game
var hud
var group := "cap"
var sel_kind := "all"       # 調整している対象: "all" 種類ぜんぶ / "part" 1 つ 1 つの泡 / "extra" 足した泡
var sel_i := 0
var sym := true             # 左右対称に動かす
var dirty := 0.0           # 0 より大きい間は、まだ保存していない
var t := 0.0
var progress := 0.8        # ガム・鼻ちょうちんのふくらみ具合 (プレビュー)
var cam_yaw := 0.45
var cam_dist := 4.2
var dragging := false

var viewport: SubViewport
var cam: Camera3D
var doll: Node3D = null
var doll_skin := "?"
var shown_group := ""

var model_label: Label
var note_label: Label
var hint_label: Label
var move_note: Label
var group_buttons: Dictionary = {}
var sliders: Array = []       # {spec, slider, value, name}
var scale_slider: HSlider
var scale_value: Label
var progress_row: HBoxContainer
var progress_slider: HSlider
var progress_value: Label
var back_button: Button
var share: Control
var cling_panel: Control
var part_scroll: ScrollContainer
var part_grid: GridContainer
var part_buttons: Array = []
var sym_box: CheckBox
var hide_button: Button
var color_pick: ColorPickerButton
var color_reset: Button
var at_pick: OptionButton
var at_row: HBoxContainer
var add_button: Button
var del_button: Button
var target_label: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_preview()
	_build_controls()


# ---- 組み立て ----

func _place(c: Control, x: float, y: float, w: float, h: float) -> void:
	hud._anchor(c, 0.5, 0.0, x - 800.0, y, w, h)


func _text(parent: Control, text: String, size: int, color: Color = Color.WHITE) -> Label:
	return hud._lbl(parent, text, size, color)


func _build_preview() -> void:
	var holder := SubViewportContainer.new()
	holder.stretch = true
	holder.mouse_filter = Control.MOUSE_FILTER_STOP
	holder.gui_input.connect(_on_preview_input)
	add_child(holder)
	_place(holder, 24, 112, 500, 600)
	viewport = SubViewport.new()
	viewport.own_world_3d = true
	viewport.size = Vector2i(500, 600)
	viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	holder.add_child(viewport)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.2, 0.18, 0.32)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.82, 0.82, 0.95)
	env.ambient_light_energy = 0.75
	var we := WorldEnvironment.new()
	we.environment = env
	viewport.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.8, PI * 0.8, 0)
	sun.light_energy = 0.9
	viewport.add_child(sun)
	var floor_mat := FX.mat(Color(0.34, 0.3, 0.5), 0.9)
	FX.mesh(viewport, FX.cyl(1.1, 1.1, 0.04, 40), floor_mat, Vector3(0, -0.02, 0))
	FX.mesh(viewport, FX.torus(1.02, 1.1), FX.mat(Color(1.0, 0.85, 0.5), 0.4, 0.5, 0.6), Vector3.ZERO, Vector3.ZERO, Vector3(1, 0.2, 1))
	cam = Camera3D.new()
	cam.fov = 40.0
	viewport.add_child(cam)

	var views := HBoxContainer.new()
	views.add_theme_constant_override("separation", 10)
	views.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(views)
	_place(views, 24, 720, 500, 40)
	for v in VIEWS:
		var yaw: float = v[1]
		var b: Button = hud._button(views, v[0], 18, func() -> void: cam_yaw = yaw)
		b.custom_minimum_size = Vector2(108, 36)
	var tip := _text(self, "ドラッグで回転 / ホイールでズーム", 16, Color(0.8, 0.88, 1.0))
	_place(tip, 24, 762, 500, 24)
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	progress_row = HBoxContainer.new()
	progress_row.add_theme_constant_override("separation", 10)
	add_child(progress_row)
	_place(progress_row, 24, 792, 500, 34)
	var pl := _text(progress_row, "プレビューのふくらみ", 19, Color(1.0, 0.95, 0.75))
	pl.custom_minimum_size = Vector2(210, 30)
	progress_slider = HSlider.new()
	progress_slider.min_value = 0.0
	progress_slider.max_value = 1.0
	progress_slider.step = 0.05
	progress_slider.custom_minimum_size = Vector2(210, 30)
	progress_slider.value_changed.connect(_on_progress)
	progress_row.add_child(progress_slider)
	progress_value = _text(progress_row, "", 18, Color(0.75, 1.0, 0.9))
	progress_value.custom_minimum_size = Vector2(60, 28)


func _build_controls() -> void:
	model_label = _text(self, "", 21, Color(1.0, 0.85, 0.95))
	_place(model_label, 24, 78, 1100, 30)
	var skin_btn: Button = hud._button(self, "キャラクター変更", 20, _change_skin)
	_place(skin_btn, 1316, 112, 260, 42)

	# モデルの大きさ
	var srow := HBoxContainer.new()
	srow.add_theme_constant_override("separation", 10)
	add_child(srow)
	_place(srow, 548, 114, 740, 38)
	var sn := _text(srow, "モデルの大きさ", 21, Color(1.0, 0.95, 0.75))
	sn.custom_minimum_size = Vector2(200, 34)
	scale_slider = HSlider.new()
	scale_slider.min_value = Fit.SCALE_MIN * 100.0
	scale_slider.max_value = Fit.SCALE_MAX * 100.0
	scale_slider.step = 1.0
	scale_slider.custom_minimum_size = Vector2(380, 34)
	scale_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	scale_slider.value_changed.connect(_on_scale)
	srow.add_child(scale_slider)
	scale_value = _text(srow, "", 20, Color(0.75, 1.0, 0.9))
	scale_value.custom_minimum_size = Vector2(80, 34)
	scale_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	var head := _text(self, "泡の種類を選ぶ", 20, Color(1.0, 0.95, 0.75))
	_place(head, 548, 166, 400, 28)
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	add_child(grid)
	_place(grid, 548, 198, 1028, 130)
	for g in Fit.GROUPS:
		var b: Button = hud._button(grid, Fit.GROUP_SHORT[g], 19, show_group.bind(g))
		b.custom_minimum_size = Vector2(198, 38)
		b.toggle_mode = true
		group_buttons[g] = b

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	add_child(col)
	_place(col, 548, 360, 520, 300)
	for spec in ROWS:
		_row(col, spec)
	move_note = _text(col, "", 17, Color(0.75, 1.0, 0.9))
	move_note.custom_minimum_size = Vector2(500, 26)
	hint_label = _text(self, "", 16, Color(0.8, 0.88, 1.0))
	_place(hint_label, 1092, 336, 484, 92)
	hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_build_parts()

	var resets := HBoxContainer.new()
	resets.add_theme_constant_override("separation", 12)
	add_child(resets)
	_place(resets, 548, 718, 1028, 40)
	for pair in [["この泡を標準に戻す", reset_group], ["ぜんぶ標準に戻す", reset_all]]:
		var b: Button = hud._button(resets, pair[0], 19, pair[1])
		b.custom_minimum_size = Vector2(300, 38)

	note_label = _text(self, "", 17, Color(0.75, 1.0, 0.9))
	_place(note_label, 548, 770, 760, 100)
	note_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	back_button = hud._button(self, "もどる (ESC)", 26, func() -> void: game.open_fit(false))
	_place(back_button, 1316, 832, 260, 52)
	# 設定の共有 (ほかのモデルからコピー / コード / ファイル)
	var share_btn: Button = hud._button(self, "設定の共有…", 20, func() -> void: share.open_for("fit"))
	_place(share_btn, 1316, 782, 260, 42)
	share = SharePanel.new()
	share.game = game
	share.hud = hud
	share.on_applied = refresh
	add_child(share)
	# 泡から抜け出したあとに体に残る泡 (個数・形・場所・色・残る時間)
	var cling_btn: Button = hud._button(self, "脱出後の泡…", 20, func() -> void: cling_panel.open())
	_place(cling_btn, 1316, 732, 260, 42)
	cling_panel = ClingPanel.new()
	cling_panel.game = game
	cling_panel.hud = hud
	cling_panel.editor = self
	add_child(cling_panel)
	_place(cling_panel, 548, 112, 1028, 620)


# 1 つ 1 つの泡を選ぶ・足す・消す・色を変える
func _build_parts() -> void:
	target_label = _text(self, "", 19, Color(1.0, 0.95, 0.75))
	_place(target_label, 1092, 430, 484, 26)
	part_scroll = ScrollContainer.new()
	part_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(part_scroll)
	_place(part_scroll, 1092, 458, 484, 124)
	part_grid = GridContainer.new()
	part_grid.columns = 5
	part_grid.add_theme_constant_override("h_separation", 5)
	part_grid.add_theme_constant_override("v_separation", 5)
	part_scroll.add_child(part_grid)

	sym_box = CheckBox.new()
	sym_box.text = "左右対称に動かす"
	sym_box.button_pressed = true
	sym_box.add_theme_font_size_override("font_size", 18)
	sym_box.toggled.connect(func(on: bool) -> void: sym = on)
	add_child(sym_box)
	_place(sym_box, 1092, 588, 260, 32)
	hide_button = hud._button(self, "この泡を隠す", 18, toggle_hide)
	_place(hide_button, 1360, 586, 216, 36)

	var crow := HBoxContainer.new()
	crow.add_theme_constant_override("separation", 8)
	add_child(crow)
	_place(crow, 1092, 628, 484, 38)
	var cl := _text(crow, "色", 19, Color(1.0, 0.95, 0.75))
	cl.custom_minimum_size = Vector2(36, 30)
	color_pick = ColorPickerButton.new()
	color_pick.custom_minimum_size = Vector2(90, 34)
	color_pick.edit_alpha = false
	color_pick.color_changed.connect(_on_color)
	crow.add_child(color_pick)
	color_reset = hud._button(crow, "標準の色", 18, _reset_color)
	color_reset.custom_minimum_size = Vector2(120, 34)
	at_row = HBoxContainer.new()
	at_row.add_theme_constant_override("separation", 6)
	crow.add_child(at_row)
	var al := _text(at_row, "つける場所", 18, Color(1.0, 0.95, 0.75))
	al.custom_minimum_size = Vector2(100, 30)
	at_pick = OptionButton.new()
	at_pick.add_theme_font_size_override("font_size", 17)
	at_pick.custom_minimum_size = Vector2(110, 34)
	for a in Fit.EXTRA_AT:
		at_pick.add_item(Fit.EXTRA_AT_NAMES[a])
	at_pick.item_selected.connect(_on_at)
	at_row.add_child(at_pick)

	add_button = hud._button(self, "泡を足す", 19, add_extra)
	_place(add_button, 1092, 672, 236, 38)
	del_button = hud._button(self, "足した泡を消す", 19, delete_extra)
	_place(del_button, 1340, 672, 236, 38)


func _row(parent: VBoxContainer, spec: Array) -> void:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	parent.add_child(box)
	var nm := _text(box, spec[0], 19)
	nm.custom_minimum_size = Vector2(190, 30)
	var s := HSlider.new()
	s.min_value = spec[2]
	s.max_value = spec[3]
	s.step = spec[4]
	s.custom_minimum_size = Vector2(240, 30)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.add_child(s)
	var val := _text(box, "", 18, Color(0.75, 1.0, 0.9))
	val.custom_minimum_size = Vector2(80, 28)
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var row := {"spec": spec, "slider": s, "value": val, "name": nm, "box": box}
	sliders.append(row)
	s.value_changed.connect(_on_slider.bind(row))


# ---- 開く・閉じる ----

func fit() -> Dictionary:
	return game.player.fit


func open() -> void:
	t = 0.0
	dirty = 0.0
	shown_group = ""
	if cling_panel != null:
		cling_panel.visible = false
	_sync_doll()
	refresh()


func close() -> void:
	flush()
	if cling_panel != null:
		cling_panel.visible = false
	if doll != null:
		doll.preview_group("")
		doll._clear_cling()


func flush() -> void:
	if dirty > 0.0:
		dirty = 0.0
		game.save_fit()


func _changed() -> void:
	dirty = SAVE_DELAY


func _change_skin() -> void:
	flush()
	game.cycle_skin()


func show_group(g: String) -> void:
	group = g
	sel_kind = "all"
	sel_i = 0
	refresh()


# ---- 値の表示と変更 ----

# いま調整している対象の値 (まだなければ標準の値)
func _peek() -> Dictionary:
	var g: Dictionary = fit()["groups"][group]
	if sel_kind == "part":
		return (g["parts"] as Dictionary).get(str(sel_i), Fit.part_std())
	if sel_kind == "extra" and sel_i < (g["extras"] as Array).size():
		return g["extras"][sel_i]
	return g


func _shown(spec: Array) -> float:
	var v: float = float(_peek().get(spec[1], 0.0)) * float(spec[6])
	return v


# 部品 (1 つ 1 つの泡) の調整の辞書。なければ標準で作る
func _part(i: int) -> Dictionary:
	var g: Dictionary = fit()["groups"][group]
	var k := str(i)
	if not (g["parts"] as Dictionary).has(k):
		g["parts"][k] = Fit.part_std()
	return g["parts"][k]


# 左右対称に動かすときの、いっしょに変わる相手 (なければ空)
func _partner() -> Dictionary:
	if not sym:
		return {}
	var g: Dictionary = fit()["groups"][group]
	if sel_kind == "part":
		var m := Fit.mirror_of(group, sel_i)
		return _part(m) if m >= 0 else {}
	if sel_kind == "extra" and sel_i < (g["extras"] as Array).size():
		var sid := int(g["extras"][sel_i].get("sid", 0))
		if sid > 0:
			for j in (g["extras"] as Array).size():
				if j != sel_i and int(g["extras"][j].get("sid", 0)) == sid:
					return g["extras"][j]
	return {}


func _set_field(f: String, v) -> void:
	var g: Dictionary = fit()["groups"][group]
	if sel_kind == "all":
		g[f] = v
		return
	var d: Dictionary = _part(sel_i) if sel_kind == "part" else g["extras"][sel_i]
	d[f] = v
	var other := _partner()
	if not other.is_empty():
		other[f] = -v if f == "x" else v


# 標準にもどった部品は、覚えておく必要がないので消す
func _tidy_parts() -> void:
	var g: Dictionary = fit()["groups"][group]
	var parts: Dictionary = g["parts"]
	for k in parts.keys():
		if Fit._part_data(parts[k]) == Fit._part_data(Fit.part_std()):
			parts.erase(k)


func _text_of(spec: Array, v: float) -> String:
	return "%d%s" % [roundi(v), spec[5]]


func refresh() -> void:
	if game == null or sliders.is_empty():
		return
	var gd: Dictionary = fit()["groups"][group]
	# 対象が、なくなった部品や足した泡のときは、種類ぜんぶにもどす
	if sel_kind == "part" and sel_i >= int(Fit.PART_COUNT.get(group, 0)):
		sel_kind = "all"
	if sel_kind == "extra" and sel_i >= (gd["extras"] as Array).size():
		sel_kind = "all"
	for k in group_buttons:
		var b: Button = group_buttons[k]
		b.set_pressed_no_signal(k == group)
		b.modulate = Color(1, 1, 1) if Fit.is_group_standard(fit(), k) else Color(1.0, 0.95, 0.6)
	var has_move: bool = group in Fit.MOVE_GROUPS and sel_kind == "all"
	for row in sliders:
		var spec: Array = row["spec"]
		var s: HSlider = row["slider"]
		var f: String = spec[1]
		(row["box"] as Control).visible = (f == "move" and has_move) or (f == "r" and sel_kind == "extra") or (f == "size" and sel_kind != "extra") or f in ["x", "y", "z"]
		if f == "x":
			(row["name"] as Label).text = tr("左右 (+で外側)") if (group in Fit.SIDE_GROUPS and sel_kind == "all") else tr("左右 (+で右)")
		elif f == "z":
			(row["name"] as Label).text = tr("前後 (+で前)")
		var v := _shown(spec)
		s.set_value_no_signal(v)
		(row["value"] as Label).text = _text_of(spec, v)
	move_note.visible = has_move
	move_note.text = tr("動き = %s") % tr(Fit.MOVE_NOTES.get(group, "")) if has_move else ""
	_refresh_parts()
	hint_label.text = tr(Fit.GROUP_NAMES[group]) + "\n" + tr(HINTS[group])
	progress_row.visible = group == "gum" or group == "nose"
	progress_slider.set_value_no_signal(progress)
	progress_value.text = "%d%%" % roundi(progress * 100.0)
	var sc: float = float(fit()["scale"]) * 100.0
	scale_slider.set_value_no_signal(sc)
	scale_value.text = "%d%%" % roundi(sc)
	_update_labels()


# 泡の 1 つ 1 つを選ぶボタンの並びと、その下の操作
func _part_short(i: int) -> String:
	match group:
		"wrist", "wristb", "ankle":
			return tr("右") if i == 0 else tr("左")
		"sticky":
			if i < 8:
				return tr(["右腕", "左腕", "右足", "左足"][i / 2]) + str(i % 2 + 1)
			return tr("胴") + str(i - 7)
		"heavy":
			if i < 14:
				return tr("右") + str(i + 1)
			if i < 28:
				return tr("左") + str(i - 13)
			return tr("床") + str(i - 27)
	return str(i + 1)


func _refresh_parts() -> void:
	var gd: Dictionary = fit()["groups"][group]
	for b in part_buttons:
		part_grid.remove_child(b)
		(b as Node).queue_free()
	part_buttons.clear()
	var n: int = int(Fit.PART_COUNT.get(group, 0))
	var extras: Array = gd["extras"]
	# 先頭: 種類ぜんぶ
	_part_button(tr("ぜんぶ"), "all", 0, false)
	for i in n:
		var pd: Dictionary = (gd["parts"] as Dictionary).get(str(i), Fit.part_std())
		_part_button(_part_short(i), "part", i, bool(pd["hide"]), Fit._part_data(pd) != Fit._part_data(Fit.part_std()))
	for i in extras.size():
		_part_button("+%d" % (i + 1), "extra", i, false, true)
	var target := tr("種類ぜんぶ")
	if sel_kind == "part":
		target = _part_short(sel_i)
	elif sel_kind == "extra":
		target = "+%d" % (sel_i + 1)
	target_label.text = tr("調整する泡: %s") % target
	var mirror := false
	if sel_kind == "part":
		mirror = Fit.mirror_of(group, sel_i) >= 0
	elif sel_kind == "extra":
		mirror = int(extras[sel_i].get("sid", 0)) > 0
	sym_box.visible = mirror
	sym_box.button_pressed = sym
	hide_button.visible = sel_kind == "part"
	hide_button.text = tr("この泡を出す") if sel_kind == "part" and bool(_peek().get("hide", false)) else tr("この泡を隠す")
	del_button.visible = sel_kind == "extra"
	at_row.visible = sel_kind == "extra"
	if sel_kind == "extra":
		at_pick.select(maxi(0, Fit.EXTRA_AT.find(String(extras[sel_i]["at"]))))
	var pos_only := Fit.POS_ONLY.has(group)
	color_pick.get_parent().visible = not pos_only
	add_button.visible = not pos_only
	add_button.disabled = extras.size() >= Fit.EXTRA_MAX
	add_button.text = tr("泡を足す (%d / %d)") % [extras.size(), Fit.EXTRA_MAX]
	_sync_color()


func _part_button(text: String, kind: String, i: int, hidden: bool, changed: bool = false) -> void:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.custom_minimum_size = Vector2(74, 34)
	b.add_theme_font_size_override("font_size", 17)
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	b.set_pressed_no_signal(sel_kind == kind and sel_i == i)
	b.modulate = Color(0.55, 0.55, 0.6) if hidden else (Color(1.0, 0.95, 0.6) if changed else Color.WHITE)
	b.pressed.connect(func() -> void:
		sel_kind = kind
		sel_i = i
		refresh())
	part_grid.add_child(b)
	part_buttons.append(b)


# 色の欄 (色がなければ、その泡の標準の色を見せる)
func _sync_color() -> void:
	var cur := String(_peek().get("color", ""))
	var shown = Fit.color_of(cur)
	if shown == null:
		shown = FX.kind_color(String(game.player.FIT_EXTRA_KIND.get(group, "capture")))
	color_pick.color = shown
	color_reset.disabled = cur == ""


func _on_color(c: Color) -> void:
	var text := Fit.color_text(c)
	_apply_color(text)


func _reset_color() -> void:
	_apply_color("")


func _apply_color(text: String) -> void:
	if sel_kind == "all":
		fit()["groups"][group]["color"] = text
	else:
		_set_field("color", text)
	_changed()
	_tidy_parts()
	_mark_buttons()
	color_reset.disabled = text == ""
	_update_labels()


func toggle_hide() -> void:
	if sel_kind != "part":
		return
	_set_field("hide", not bool(_peek().get("hide", false)))
	_changed()
	_tidy_parts()
	refresh()


func _on_at(i: int) -> void:
	if sel_kind != "extra" or i < 0 or i >= Fit.EXTRA_AT.size():
		return
	var g: Dictionary = fit()["groups"][group]
	var e: Dictionary = g["extras"][sel_i]
	var other := _partner()
	e["at"] = Fit.EXTRA_AT[i]
	if not other.is_empty():
		other["at"] = Fit.mirror_at(e["at"])
	_changed()


# 足した泡の、はじめの場所と大きさ (泡の種類ごとに、見える場所へ)
const EXTRA_START := {
	"wrist": ["arm_r", Vector3(0, -0.4, 0), 0.12], "wristb": ["arm_r", Vector3(0, -0.4, 0), 0.12], "ankle": ["leg_r", Vector3(0, -0.5, 0), 0.12], "legball": ["body", Vector3(0.2, 0.3, 0), 0.14],
	"sticky": ["body", Vector3(0.2, 1.0, -0.2), 0.12], "heavy": ["leg_r", Vector3(0.05, -0.5, 0), 0.06], "ring": ["body", Vector3(0.5, 0.8, 0), 0.12],
	"head": ["body", Vector3(0.25, 1.7, 0), 0.12], "confuse": ["body", Vector3(0.2, 1.9, 0), 0.08], "hypno": ["body", Vector3(0.2, 1.75, 0), 0.08],
	"allure": ["body", Vector3(0.25, 1.9, 0), 0.1], "sleep": ["body", Vector3(0.25, 1.8, 0), 0.08], "gum": ["body", Vector3(0.2, 0.6, -0.4), 0.15],
	"nose": ["body", Vector3(0.2, 0.6, -0.4), 0.15], "cap": ["body", Vector3(0.7, 1.2, 0), 0.2],
}


func add_extra() -> void:
	var g: Dictionary = fit()["groups"][group]
	var extras: Array = g["extras"]
	if extras.size() >= Fit.EXTRA_MAX:
		return
	var st: Array = EXTRA_START[group]
	var e := Fit.extra_std(String(st[0]))
	var pos: Vector3 = st[1]
	e["x"] = pos.x
	e["y"] = pos.y
	e["z"] = pos.z
	e["r"] = float(st[2])
	extras.append(e)
	# 手足につく泡は、左右対称がオンなら、反対の手足にも同じものを足す (対にして、一緒に動かす)
	if sym and Fit.mirror_at(e["at"]) != e["at"] and extras.size() < Fit.EXTRA_MAX:
		var sid := 1
		for x in extras:
			sid = maxi(sid, int(x.get("sid", 0)) + 1)
		var twin: Dictionary = e.duplicate(true)
		twin["at"] = Fit.mirror_at(e["at"])
		twin["x"] = -float(e["x"])
		e["sid"] = sid
		twin["sid"] = sid
		extras.append(twin)
	sel_kind = "extra"
	sel_i = extras.size() - (2 if int(e["sid"]) > 0 else 1)
	_changed()
	refresh()


func delete_extra() -> void:
	if sel_kind != "extra":
		return
	var g: Dictionary = fit()["groups"][group]
	var extras: Array = g["extras"]
	var sid := int(extras[sel_i].get("sid", 0))
	var drop: Array = [sel_i]
	if sym and sid > 0:
		for j in extras.size():
			if j != sel_i and int(extras[j].get("sid", 0)) == sid:
				drop.append(j)
	drop.sort()
	drop.reverse()
	for j in drop:
		extras.remove_at(j)
	# 相手が残った泡は、対ではなくなる
	if not (sym and sid > 0):
		for x in extras:
			if int(x.get("sid", 0)) == sid and sid > 0:
				var cnt := 0
				for y in extras:
					if int(y.get("sid", 0)) == sid:
						cnt += 1
				if cnt < 2:
					x["sid"] = 0
	sel_kind = "all"
	_changed()
	refresh()


func _update_labels() -> void:
	var p = game.player
	var nm: String = tr(p.SkinLoader.display_name(p.skin_path))
	var changed := "" if Fit.is_standard(fit()) else "  " + tr("(変更あり)")
	model_label.text = tr("モデル: %s  (泡のあわせ方はモデルごとに保存されます)") % nm + changed
	note_label.text = tr("モデルの大きさを変えると、体についた泡 (手首・足首・粘着など) の大きさと位置も一緒に変わります。閉じ込めの泡・ガム・鼻ちょうちんは変わりません。「ぜんぶ」の位置は左右対称にずれます。片方ずつ動かすときは、泡の番号を選んで「左右対称に動かす」を外します。足した泡は、種類ぜんぶの位置のずれには付き合いません。")


func _on_slider(value: float, row: Dictionary) -> void:
	var spec: Array = row["spec"]
	(row["value"] as Label).text = _text_of(spec, value)
	_set_field(spec[1], value / float(spec[6]))
	_changed()
	_mark_buttons()
	_update_labels()


func _on_scale(value: float) -> void:
	scale_value.text = "%d%%" % roundi(value)
	fit()["scale"] = value / 100.0
	_changed()
	_update_labels()


func _on_progress(value: float) -> void:
	progress = value
	progress_value.text = "%d%%" % roundi(value * 100.0)
	shown_group = ""


# 変えた項目のボタンを色で見分けられるようにする
func _mark_buttons() -> void:
	for k in group_buttons:
		(group_buttons[k] as Button).modulate = Color(1, 1, 1) if Fit.is_group_standard(fit(), k) else Color(1.0, 0.95, 0.6)


func reset_group() -> void:
	fit()["groups"][group] = Fit.group_std()
	sel_kind = "all"
	_changed()
	refresh()


func reset_all() -> void:
	var std := Fit.defaults()
	var f := fit()
	for k in std:
		f[k] = std[k]
	_changed()
	refresh()


# ---- プレビュー ----

func _on_preview_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			dragging = event.pressed
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			cam_dist = maxf(0.45, cam_dist * 0.88)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			cam_dist = minf(9.0, cam_dist / 0.88)
	elif event is InputEventMouseMotion and dragging:
		cam_yaw -= event.relative.x * 0.012


# プレビュー用の人形 (ゲーム中のプレイヤーと同じ作りで、動かすだけ)。fit は本物のプレイヤーと同じものを使う (すぐ反映される)
func _sync_doll() -> void:
	if doll == null:
		doll = PlayerScript.new()
		viewport.add_child(doll)
		doll.setup_as_doll()
		doll.lantern.visible = false
		cam.make_current()
		doll_skin = ""
	var want: String = game.player.skin_path
	if want != doll_skin:
		doll_skin = want
		doll.apply_skin(want)
		shown_group = ""
	doll.fit = game.player.fit


func _process(delta: float) -> void:
	if game == null or not is_visible_in_tree():
		dragging = false
		return
	if dirty > 0.0:
		dirty -= delta
		if dirty <= 0.0:
			dirty = 0.0
			game.save_fit()
	var skin_changed: bool = doll_skin != game.player.skin_path
	_sync_doll()
	if skin_changed:
		refresh()
	t += delta
	var cling_on: bool = cling_panel != null and cling_panel.visible
	var shown: String = "" if cling_on else group
	if cling_on:
		if shown_group != "__cling__":
			shown_group = "__cling__"
			doll.preview_group("")
		cling_panel.tick(delta)
	elif shown_group != group:
		shown_group = group
		doll.preview_group(group, progress)
	elif group == "gum" or group == "nose":
		doll.preview_group(group, progress)
	doll.preview_pose("struggle" if shown == "cap" else "idle", t, 0.6 if shown == "cap" else 1.0, shown == "cap")
	doll.preview_stance(shown, t)
	doll._animate_bubbles(delta)
	var center := Vector3(0, 0.92, 0)
	cam.position = center + Vector3(sin(cam_yaw) * cam_dist, 0.25, -cos(cam_yaw) * cam_dist)
	cam.look_at(center)
