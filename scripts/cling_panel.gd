extends PanelContainer
# 「泡のあわせ方」の中の「脱出後の泡」の画面。泡から抜け出したあと、しばらく体に残る小さな泡を、モデルごとに変える (保存は fit.gd の "cling")。
#  つけかたは 2 つ: ランダム (標準。個数・大きさ・付く場所・形・色から毎回つくる) / 自作 (好きな位置に、好きな形の泡を 1 つずつ付ける)。
#  消える順番はどちらもランダム。編集中は、左の人形が「消える前の完全な形」で止まっていて、「消えるようすを見る」で消えるところを確かめられる。
#  fit_editor.gd の上に重ねて出す。

const Fit = preload("res://scripts/fit.gd")

var game
var hud
var editor

var mode_pick: OptionButton
var random_box: VBoxContainer
var custom_box: HBoxContainer
var count_slider: HSlider
var count_value: Label
var size_slider: HSlider
var size_value: Label
var zone_boxes: Dictionary = {}
var shape_pick: OptionButton
var life_pick: OptionButton
var color_pick: ColorPickerButton
# 自作
var item_list: ItemList
var sx: HSlider
var sy: HSlider
var sz: HSlider
var sr: HSlider
var item_shape_pick: OptionButton
var item_color: ColorPickerButton
var status_label: Label
var sel := -1
var syncing := false
var again := 0.0
var playing := false


func _ready() -> void:
	visible = false
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.14, 0.1, 0.26, 0.97)
	sb.border_color = Color(1.0, 0.85, 0.95, 0.9)
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(14)
	sb.set_content_margin_all(16)
	add_theme_stylebox_override("panel", sb)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	add_child(col)
	var title: Label = hud._lbl(col, "脱出後の泡", 26, Color(1.0, 0.85, 0.95))
	title.custom_minimum_size = Vector2(0, 32)
	var hint: Label = hud._lbl(col, "泡の中から抜け出したあと、しばらく体に残る小さな泡を変えます (モデルごとに保存)。いまは「消える前の完全な形」で止まっています。消える順番はいつもランダムです。", 17, Color(0.8, 0.88, 1.0))
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size = Vector2(980, 46)

	var mrow := HBoxContainer.new()
	mrow.add_theme_constant_override("separation", 12)
	col.add_child(mrow)
	var ml: Label = hud._lbl(mrow, "つけかた", 20, Color(1.0, 0.95, 0.75))
	ml.custom_minimum_size = Vector2(150, 34)
	mode_pick = OptionButton.new()
	mode_pick.add_theme_font_size_override("font_size", 19)
	mode_pick.custom_minimum_size = Vector2(430, 36)
	mode_pick.add_item(tr("ランダム (標準。毎回ちがう場所に付く)"))
	mode_pick.add_item(tr("自作 (好きな位置に、1 つずつ付ける)"))
	mode_pick.item_selected.connect(_on_mode)
	mrow.add_child(mode_pick)

	# ---- ランダム ----
	random_box = VBoxContainer.new()
	random_box.add_theme_constant_override("separation", 8)
	col.add_child(random_box)
	count_slider = _slider(random_box, "個数", 0, Fit.CLING_COUNT_MAX, 1, _on_count, 150, 420)
	count_value = count_slider.get_meta("value")
	size_slider = _slider(random_box, "大きさ", int(Fit.CLING_SIZE_MIN * 100.0), int(Fit.CLING_SIZE_MAX * 100.0), 5, _on_size, 150, 420)
	size_value = size_slider.get_meta("value")
	var zrow := HBoxContainer.new()
	zrow.add_theme_constant_override("separation", 12)
	random_box.add_child(zrow)
	var zl: Label = hud._lbl(zrow, "付く場所", 20, Color(1.0, 0.95, 0.75))
	zl.custom_minimum_size = Vector2(150, 34)
	for z in Fit.CLING_ZONES:
		var cb := CheckBox.new()
		cb.text = tr(Fit.CLING_ZONE_NAMES[z])
		cb.add_theme_font_size_override("font_size", 19)
		cb.toggled.connect(_on_zone)
		zrow.add_child(cb)
		zone_boxes[z] = cb
	var srow := HBoxContainer.new()
	srow.add_theme_constant_override("separation", 12)
	random_box.add_child(srow)
	var sl: Label = hud._lbl(srow, "形", 20, Color(1.0, 0.95, 0.75))
	sl.custom_minimum_size = Vector2(150, 34)
	shape_pick = _shape_pick(srow, _on_shape)
	var crow := HBoxContainer.new()
	crow.add_theme_constant_override("separation", 12)
	random_box.add_child(crow)
	var cl: Label = hud._lbl(crow, "色", 20, Color(1.0, 0.95, 0.75))
	cl.custom_minimum_size = Vector2(150, 34)
	color_pick = ColorPickerButton.new()
	color_pick.custom_minimum_size = Vector2(110, 36)
	color_pick.edit_alpha = false
	color_pick.color_changed.connect(_on_color)
	crow.add_child(color_pick)
	var cr: Button = hud._button(crow, "標準の色", 18, _reset_color)
	cr.custom_minimum_size = Vector2(140, 36)

	# ---- 自作 ----
	custom_box = HBoxContainer.new()
	custom_box.add_theme_constant_override("separation", 16)
	col.add_child(custom_box)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 6)
	custom_box.add_child(left)
	item_list = ItemList.new()
	item_list.custom_minimum_size = Vector2(300, 250)
	item_list.add_theme_font_size_override("font_size", 17)
	item_list.item_selected.connect(_on_pick_item)
	left.add_child(item_list)
	var lrow := HBoxContainer.new()
	lrow.add_theme_constant_override("separation", 8)
	left.add_child(lrow)
	for pair in [["泡を足す", _add_item], ["この泡を消す", _del_item]]:
		var b: Button = hud._button(lrow, pair[0], 18, pair[1])
		b.custom_minimum_size = Vector2(146, 38)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 6)
	custom_box.add_child(right)
	sx = _slider(right, "左右 (+ で右)", -int(Fit.CLING_X_MAX * 100.0), int(Fit.CLING_X_MAX * 100.0), 1, func(v: float) -> void: _edit("x", v / 100.0), 150, 340)
	sy = _slider(right, "高さ", int(Fit.CLING_Y_MIN * 100.0), int(Fit.CLING_Y_MAX * 100.0), 1, func(v: float) -> void: _edit("y", v / 100.0), 150, 340)
	sz = _slider(right, "前後 (+ で前)", -int(Fit.CLING_X_MAX * 100.0), int(Fit.CLING_X_MAX * 100.0), 1, func(v: float) -> void: _edit("z", v / 100.0), 150, 340)
	sr = _slider(right, "大きさ (半径)", int(Fit.CLING_R_MIN * 100.0), int(Fit.CLING_R_MAX * 100.0), 1, func(v: float) -> void: _edit("r", v / 100.0), 150, 340)
	var irow := HBoxContainer.new()
	irow.add_theme_constant_override("separation", 10)
	right.add_child(irow)
	var il: Label = hud._lbl(irow, "形", 20, Color(1.0, 0.95, 0.75))
	il.custom_minimum_size = Vector2(150, 34)
	item_shape_pick = _shape_pick(irow, func(i: int) -> void: _edit("shape", Fit.CLING_SHAPES[i]))
	item_shape_pick.custom_minimum_size = Vector2(230, 36)
	var icrow := HBoxContainer.new()
	icrow.add_theme_constant_override("separation", 10)
	right.add_child(icrow)
	var icl: Label = hud._lbl(icrow, "色", 20, Color(1.0, 0.95, 0.75))
	icl.custom_minimum_size = Vector2(150, 34)
	item_color = ColorPickerButton.new()
	item_color.custom_minimum_size = Vector2(100, 36)
	item_color.edit_alpha = false
	item_color.color_changed.connect(func(c: Color) -> void: _edit("color", Fit.color_text(c)))
	icrow.add_child(item_color)
	var icr: Button = hud._button(icrow, "標準の色", 18, func() -> void: _edit("color", ""); _sync_item())
	icr.custom_minimum_size = Vector2(130, 36)
	var xrow := HBoxContainer.new()
	xrow.add_theme_constant_override("separation", 8)
	right.add_child(xrow)
	for pair in [["左右にコピー", _mirror_item], ["複製", _dup_item], ["ランダムを取りこむ", _take_random]]:
		var b2: Button = hud._button(xrow, pair[0], 17, pair[1])
		b2.custom_minimum_size = Vector2(150 if pair[0] != "ランダムを取りこむ" else 200, 36)

	var lfrow := HBoxContainer.new()
	lfrow.add_theme_constant_override("separation", 12)
	col.add_child(lfrow)
	var ll: Label = hud._lbl(lfrow, "残る時間", 20, Color(1.0, 0.95, 0.75))
	ll.custom_minimum_size = Vector2(150, 34)
	life_pick = OptionButton.new()
	life_pick.add_theme_font_size_override("font_size", 19)
	life_pick.custom_minimum_size = Vector2(520, 36)
	for s in Fit.CLING_LIFE_NAMES:
		life_pick.add_item(tr(s))
	life_pick.item_selected.connect(_on_life)
	lfrow.add_child(life_pick)

	var brow := HBoxContainer.new()
	brow.add_theme_constant_override("separation", 10)
	col.add_child(brow)
	for pair in [["消えるようすを見る", _play], ["ならべなおす", _retry], ["標準に戻す", _reset], ["とじる", close]]:
		var b3: Button = hud._button(brow, pair[0], 20, pair[1])
		b3.custom_minimum_size = Vector2(230, 42)
	status_label = hud._lbl(col, "", 17, Color(0.75, 1.0, 0.9))


func _shape_pick(parent: Node, cb: Callable) -> OptionButton:
	var pk := OptionButton.new()
	pk.add_theme_font_size_override("font_size", 19)
	pk.custom_minimum_size = Vector2(300, 36)
	for s in Fit.CLING_SHAPES:
		pk.add_item(tr(Fit.CLING_SHAPE_NAMES[s]))
	pk.item_selected.connect(cb)
	parent.add_child(pk)
	return pk


func _slider(parent: Node, name_text: String, lo: int, hi: int, step: int, cb: Callable, label_w: int, slider_w: int) -> HSlider:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)
	var nl: Label = hud._lbl(row, name_text, 20, Color(1.0, 0.95, 0.75))
	nl.custom_minimum_size = Vector2(label_w, 34)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.custom_minimum_size = Vector2(slider_w, 34)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.value_changed.connect(cb)
	row.add_child(s)
	var v: Label = hud._lbl(row, "", 19, Color(0.75, 1.0, 0.9))
	v.custom_minimum_size = Vector2(80, 30)
	s.set_meta("value", v)
	return s


func cfg() -> Dictionary:
	var f: Dictionary = game.player.fit
	if not f.has("cling"):
		f["cling"] = Fit.cling_std()
	return f["cling"]


func items() -> Array:
	var c := cfg()
	if not c.has("items"):
		c["items"] = []
	return c["items"]


func custom() -> bool:
	return int(cfg().get("mode", 0)) == 1


func open() -> void:
	visible = true
	playing = false
	again = 0.0
	sel = 0 if not items().is_empty() else -1
	sync()
	_retry()


func close() -> void:
	visible = false
	if editor.doll != null:
		editor.doll.cling_frozen = false
		editor.doll.cling_sel = -1
	editor.shown_group = ""
	editor.refresh()


# 画面の部品を、いまの設定に合わせる
func sync() -> void:
	syncing = true
	var c := cfg()
	mode_pick.select(1 if custom() else 0)
	random_box.visible = not custom()
	custom_box.visible = custom()
	count_slider.value = int(c["count"])
	count_value.text = "%d" % int(c["count"])
	size_slider.value = roundi(float(c["size"]) * 100.0)
	size_value.text = "%d%%" % roundi(float(c["size"]) * 100.0)
	for z in zone_boxes:
		(zone_boxes[z] as CheckBox).set_pressed_no_signal((c["zones"] as Array).has(z))
	shape_pick.select(maxi(0, Fit.CLING_SHAPES.find(String(c["shape"]))))
	life_pick.select(maxi(0, Fit.CLING_LIFES.find(int(c["life"]))))
	var col = Fit.color_of(String(c["color"]))
	color_pick.color = col if col != null else Color(0.8, 0.92, 1.0)
	syncing = false
	_refresh_list()
	_sync_item()
	_status()


func _status() -> void:
	if status_label == null:
		return
	if playing:
		status_label.text = tr("消えるようすを見ています… (終わると、また完全な形で止まります)")
	elif custom():
		status_label.text = tr("泡 %d / %d 個。選んだ泡は黄色く見えます。") % [items().size(), Fit.CLING_ITEM_MAX]
	else:
		status_label.text = tr("「ならべなおす」で、ランダムな並びをやりなおせます。気に入った並びは「自作」に取りこめます。")


func _item_text(i: int) -> String:
	var it: Dictionary = items()[i]
	return "%d  %s  (%d, %d, %d)" % [i + 1, tr(Fit.CLING_SHAPE_NAMES[String(it["shape"])]), roundi(float(it["x"]) * 100.0), roundi(float(it["y"]) * 100.0), roundi(float(it["z"]) * 100.0)]


func _refresh_list() -> void:
	if item_list == null:
		return
	item_list.clear()
	for i in items().size():
		item_list.add_item(_item_text(i))
	if sel >= items().size():
		sel = items().size() - 1
	if sel >= 0:
		item_list.select(sel)


# 選んでいる泡の値を、スライダーなどに写す
func _sync_item() -> void:
	if sx == null:
		return
	syncing = true
	var has := sel >= 0 and sel < items().size()
	for s in [sx, sy, sz, sr]:
		(s as HSlider).editable = has
	item_shape_pick.disabled = not has
	item_color.disabled = not has
	var it: Dictionary = items()[sel] if has else Fit.CLING_ITEM_STD
	sx.value = roundi(float(it["x"]) * 100.0)
	sy.value = roundi(float(it["y"]) * 100.0)
	sz.value = roundi(float(it["z"]) * 100.0)
	sr.value = roundi(float(it["r"]) * 100.0)
	for pair in [[sx, "%d cm"], [sy, "%d cm"], [sz, "%d cm"], [sr, "%d cm"]]:
		((pair[0] as HSlider).get_meta("value") as Label).text = String(pair[1]) % int((pair[0] as HSlider).value)
	item_shape_pick.select(maxi(0, Fit.CLING_SHAPES.find(String(it["shape"]))))
	var col = Fit.color_of(String(it["color"]))
	item_color.color = col if col != null else Color(0.8, 0.92, 1.0)
	syncing = false


func _changed() -> void:
	if syncing:
		return
	editor._changed()
	editor._update_labels()
	playing = false
	_retry()
	_status()


func _on_mode(i: int) -> void:
	cfg()["mode"] = i
	if i == 1 and sel < 0 and not items().is_empty():
		sel = 0
	sync()
	_changed()


func _on_count(v: float) -> void:
	count_value.text = "%d" % int(v)
	cfg()["count"] = int(v)
	_changed()


func _on_size(v: float) -> void:
	size_value.text = "%d%%" % roundi(v)
	cfg()["size"] = v / 100.0
	_changed()


func _on_zone(_on: bool) -> void:
	var zs: Array = []
	for z in Fit.CLING_ZONES:
		if (zone_boxes[z] as CheckBox).button_pressed:
			zs.append(z)
	cfg()["zones"] = zs
	_changed()


func _on_shape(i: int) -> void:
	cfg()["shape"] = Fit.CLING_SHAPES[i]
	_changed()


func _on_life(i: int) -> void:
	cfg()["life"] = Fit.CLING_LIFES[i]
	_changed()


func _on_color(c: Color) -> void:
	cfg()["color"] = Fit.color_text(c)
	_changed()


func _reset_color() -> void:
	cfg()["color"] = ""
	sync()
	_changed()


func _reset() -> void:
	game.player.fit["cling"] = Fit.cling_std()
	sel = -1
	sync()
	_changed()


# ---- 自作の泡 ----

func _on_pick_item(i: int) -> void:
	sel = i
	_sync_item()
	_retry()


func _edit(field: String, value) -> void:
	if syncing or sel < 0 or sel >= items().size():
		return
	(items()[sel] as Dictionary)[field] = value
	if item_list != null and sel < item_list.item_count:
		item_list.set_item_text(sel, _item_text(sel))
	if field in ["x", "y", "z", "r"]:
		var sl: HSlider = {"x": sx, "y": sy, "z": sz, "r": sr}[field]
		(sl.get_meta("value") as Label).text = "%d cm" % int(sl.value)
	_changed()


func _add_item() -> void:
	if items().size() >= Fit.CLING_ITEM_MAX:
		return
	var it: Dictionary = Fit.CLING_ITEM_STD.duplicate()
	if sel >= 0 and sel < items().size():
		it = (items()[sel] as Dictionary).duplicate()
		it["y"] = clampf(float(it["y"]) + 0.12, Fit.CLING_Y_MIN, Fit.CLING_Y_MAX)
	items().append(it)
	sel = items().size() - 1
	cfg()["mode"] = 1
	sync()
	_changed()


func _del_item() -> void:
	if sel < 0 or sel >= items().size():
		return
	items().remove_at(sel)
	sel = mini(sel, items().size() - 1)
	sync()
	_changed()


func _dup_item() -> void:
	if sel < 0 or sel >= items().size() or items().size() >= Fit.CLING_ITEM_MAX:
		return
	var it: Dictionary = (items()[sel] as Dictionary).duplicate()
	it["x"] = clampf(float(it["x"]) + 0.06, -Fit.CLING_X_MAX, Fit.CLING_X_MAX)
	it["y"] = clampf(float(it["y"]) + 0.06, Fit.CLING_Y_MIN, Fit.CLING_Y_MAX)
	items().append(it)
	sel = items().size() - 1
	sync()
	_changed()


# 選んでいる泡を、左右反対の位置にもう 1 つ付ける (真ん中の泡は、少しずらす)
func _mirror_item() -> void:
	if sel < 0 or sel >= items().size() or items().size() >= Fit.CLING_ITEM_MAX:
		return
	var it: Dictionary = (items()[sel] as Dictionary).duplicate()
	it["x"] = -float(it["x"]) if absf(float(it["x"])) > 0.02 else 0.08
	items().append(it)
	sel = items().size() - 1
	sync()
	_changed()


# いまのランダムな並びを、そのまま自作の泡にする (そこから好きなように直せる)
func _take_random() -> void:
	var d = editor.doll
	if d == null:
		return
	var list: Array = []
	var c := cfg()
	# ランダムな並びを 1 回つくって、それを写す (自作のときは、まず元のモードでつくり直す)
	c["mode"] = 0
	d.fit = game.player.fit
	d.cling_frozen = true
	d.cling_sel = -1
	d._start_cling()
	for e in d.cling:
		if list.size() >= Fit.CLING_ITEM_MAX:
			break
		var n: Node3D = e["node"]
		list.append(Fit.cling_item_from({"x": n.position.x, "y": n.position.y, "z": n.position.z, "r": float(e["size"]), "shape": c["shape"], "color": c["color"]}))
	if list.is_empty():
		c["mode"] = 1 if int(mode_pick.selected) == 1 else 0
		return
	c["items"] = list
	c["mode"] = 1
	sel = 0
	sync()
	_changed()


# 人形に、いまの設定で泡をつけなおす (消える前の完全な形で止める)
func _retry() -> void:
	again = 0.0
	playing = false
	if editor.doll != null:
		editor.doll.fit = game.player.fit
		editor.doll.cling_frozen = true
		editor.doll.cling_sel = sel if custom() else -1
		editor.doll._start_cling()
	_status()


# 消えるようすを 1 回見る (終わると、また完全な形で止まる)
func _play() -> void:
	if editor.doll == null:
		return
	again = 0.0
	playing = true
	editor.doll.fit = game.player.fit
	editor.doll.cling_frozen = false
	editor.doll.cling_sel = -1
	editor.doll._start_cling()
	_status()


# 毎フレーム (fit_editor の _process から): 人形の泡を動かし、見終わったら完全な形に戻す
func tick(delta: float) -> void:
	var d = editor.doll
	if d == null:
		return
	d._update_cling(delta)
	if playing and d.cling.is_empty():
		again += delta
		if again > 0.9:
			_retry()
