extends RefCounted
# スマホ (タッチ操作) のときの、メニュー画面の直し (hud.gd が作った画面を、指で押せる大きさにする)。
#  部屋づくり・キャラクター・撮影のキーの案内は出さない。オプションは、難しさと音などの少ない項目の画面に差しかえる。

const Hud = preload("res://scripts/hud.gd")

# オプションの 1 行の大きさ (基準の画面は 1600x900。指で読めて押せる大きさ)
const ROW_H := 124
const ROW_GAP := 14
const NAME_FONT := 36
const VALUE_FONT := 40
const ARROW_FONT := 48

# ページごとの [オプションの名前, 見出し, 値の並び, 値ごとの文]。文が空のものは「%d%%」。
#  値の並びのかわりに {"lo", "hi"} を書くと、つまみになる
const PAGES := [
	["難しさ", [
		["boss", "ラスボス (泡の魔女) の強さ", [0, 1, 2], ["やさしい", "ふつう", "むずかしい"]],
		["film", "シャボン玉の膜のかたさ", [0, 1, 2, 3], ["やわらかい", "ふつう", "かたい", "とてもかたい"]],
		["enemies", "敵の数", [0, 1, 2, 3], ["少ない", "ふつう", "多い", "とても多い"]],
		["traps", "罠の数", [0, 1, 2], ["少ない", "ふつう", "多い"]],
		["drain_pct", "閉じ込め中の気力の減り (%)", [0, 50, 100, 150, 200, 300], []],
		["stick_time", "泡がくっついている時間 (秒)", [0, 5, 15, 30, 60, 999], ["標準", "5 秒", "15 秒", "30 秒", "60 秒", "消えない"]],
		["onslaught", "つかまっている間の敵の攻撃", [0, 1, 2], ["ひかえる", "受けていない\n効果で", "おかまいなし"]],
		["slime_hold", "スライムの自動解放", [0, 1], ["オン", "オフ"]],
	]],
	["見た目・操作・音", [
		["hints", "ダンジョンの説明の文", [0, 1], ["出さない", "出す"]],
		["handed", "利き手", [0, 1, 2], ["両利き", "右利き", "左利き"]],
		["look_speed", "視点を回す速さ", [50, 75, 100, 150, 200], []],
		["fp_thick", "泡の中の濃さ (一人称)", {"lo": 0, "hi": Hud.FP_THICK_MAX}, []],
		["fp_hole", "泡の中の見える範囲 (一人称)", {"lo": Hud.FP_HOLE_MIN, "hi": Hud.FP_HOLE_MAX}, []],
		["bgm_vol", "BGM の音量", [0, 50, 100, 150, 200], []],
		["se_vol", "効果音の音量", [0, 50, 100, 150, 200], []],
	]],
]


static func apply(hud) -> void:
	for n in hud.pc_only:
		(n as Control).visible = false
	# 長いメッセージが、右のボタンに重ならない幅にする
	hud.msg_label.offset_left = -500.0
	hud.msg_label.offset_right = 500.0
	_title(hud)
	_pause(hud)
	_options(hud)
	for b in hud.witch_buttons:
		(b as Button).custom_minimum_size = Vector2(720, 110)


static func _big(b: Button, size: Vector2, font: int) -> void:
	b.custom_minimum_size = size
	b.add_theme_font_size_override("font_size", font)


static func _title(hud) -> void:
	var t: Control = hud.screens["title"]
	for i in [0, 1, 2]:
		_big(hud.menu_buttons[i], Vector2(400, 100), 40)
	(hud.start_button.get_parent() as VBoxContainer).add_theme_constant_override("separation", 16)
	for b in hud.course_buttons:
		_big(b, Vector2(360, 84), 32)
	hud._center_label(t, "左側をなぞって移動、右側をなぞって見回す", 24, Color(0.85, 0.9, 1.0), 0.92, 0.0)
	var lang: Button = hud._button(t, "L : English", 30, func() -> void: hud.game.toggle_language())
	hud._anchor(lang, 1, 0, -264, 20, 240, 84)


static func _pause(hud) -> void:
	var p: Control = hud.screens["pause"]
	for c in hud.pause_row.get_children():
		_big(c, Vector2(320, 100), 30)
	var lang: Button = hud._button(p, "L : English", 26, func() -> void: hud.game.toggle_language())
	hud._anchor(lang, 0.5, 0.835, -130, 0, 260, 72)


static func _options(hud) -> void:
	var old: Control = hud.screens["options"]
	var o: Control = hud._screen("options", Color(0.03, 0.02, 0.1, 0.9))
	hud.root.move_child(o, old.get_index())
	hud._center_label(o, "オプション", 52, Color(1.0, 0.9, 1.0), 0.015, 0.0)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 24)
	tabs.alignment = BoxContainer.ALIGNMENT_CENTER
	hud._anchor(tabs, 0.5, 0.11, -420, 0, 840, 84)
	o.add_child(tabs)
	var values: Array = []
	var grids: Array = []      # ページごとの、スクロールの枠
	var tab_buttons: Array = []
	var note: Label = hud._center_label(o, "敵の数と罠の数は、次に作られる層から反映される", 26, Color(0.8, 0.88, 1.0), 0.8, 0.0)
	var show_page := func(n: int) -> void:
		for i in grids.size():
			(grids[i] as Control).visible = i == n
			(tab_buttons[i] as Button).set_pressed_no_signal(i == n)
		(grids[n] as ScrollContainer).scroll_vertical = 0
		note.visible = n == 0
	for n in PAGES.size():
		var tab: Button = hud._button(tabs, PAGES[n][0], 30, show_page.bind(n))
		_big(tab, Vector2(400, 84), 30)
		tab.toggle_mode = true
		tab.set_meta("page", n)
		tab_buttons.append(tab)
		# 項目は 1 列に大きく並べ、入りきらない分は指で上下になぞって見る (右に、つかめる太いバーも出す)
		var sc := _scroll_box(hud)
		hud._anchor(sc, 0.5, 0.215, -760, 0, 1520, 505)
		o.add_child(sc)
		grids.append(sc)
		var grid := GridContainer.new()
		grid.columns = 1
		grid.add_theme_constant_override("v_separation", ROW_GAP)
		grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sc.add_child(grid)
		for row in PAGES[n][1]:
			_row(hud, grid, row, values)
	var back: Button = hud._button(o, "もどる (ESC)", 34, func() -> void: hud.game.open_options(false))
	hud._anchor(back, 0.5, 0.86, -180, 0, 360, 100)
	hud.options_focus = back
	o.set_meta("values", values)
	show_page.call(0)
	o.visibility_changed.connect(func() -> void:
		if o.visible:
			show_page.call(0)
			_refresh(hud, values))


# 指でなぞって上下に動かす。Godot 標準のスクロールは、ボタンの上から始めた指では動かないので自分で作る。
#  指の移動量は、自分で覚えた前の位置との差で測る (InputEventScreenDrag.relative は使わない。touch.gd と同じ)。
#  つまみ (HSlider) とバーの上から始めた指は、そちらに任せる。なぞっている間は、ボタンを押したことにならないようにする。
class DragScroll extends Node:
	const DEADZONE := 14.0
	var sc: ScrollContainer
	var finger := -1
	var from_y := 0.0
	var start := 0
	var dragging := false
	var frozen: Array = []

	func _input(event: InputEvent) -> void:
		if sc == null or not sc.is_visible_in_tree():
			return
		if event is InputEventScreenTouch:
			if event.pressed:
				if finger < 0 and _mine(event.position):
					finger = event.index
					from_y = event.position.y
					start = sc.scroll_vertical
					dragging = false
			elif event.index == finger:
				_end()
		elif event is InputEventScreenDrag and event.index == finger:
			var moved: float = event.position.y - from_y
			if not dragging and absf(moved) >= DEADZONE:
				dragging = true
				_freeze()
			if dragging:
				sc.scroll_vertical = start - int(moved)

	func _mine(at: Vector2) -> bool:
		if not sc.get_global_rect().has_point(at) or sc.get_v_scroll_bar().get_global_rect().has_point(at):
			return false
		for s in sc.find_children("*", "HSlider", true, false):
			if (s as Control).get_global_rect().grow(8.0).has_point(at):
				return false
		return true

	# なぞっている間は、ボタンを押せなくする (見た目はそのまま)
	func _freeze() -> void:
		for b in sc.find_children("*", "Button", true, false):
			var bt := b as Button
			if bt.disabled:
				continue
			bt.add_theme_stylebox_override("disabled", bt.get_theme_stylebox("normal"))
			bt.add_theme_color_override("font_disabled_color", bt.get_theme_color("font_color"))
			bt.disabled = true
			frozen.append(bt)

	func _end() -> void:
		finger = -1
		dragging = false
		var list := frozen
		frozen = []
		# 指を離したときの押し (mouse の離し) が済んでから、押せるようにもどす
		await get_tree().process_frame
		await get_tree().process_frame
		for b in list:
			if is_instance_valid(b):
				(b as Button).disabled = false
				(b as Button).remove_theme_stylebox_override("disabled")
				(b as Button).remove_theme_color_override("font_disabled_color")


# スクロールの枠 (横には動かさない)。バーは指でつかめる太さ
static func _scroll_box(hud) -> ScrollContainer:
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var drag := DragScroll.new()
	drag.sc = sc
	drag.process_mode = Node.PROCESS_MODE_ALWAYS
	sc.add_child(drag)
	var bar: VScrollBar = sc.get_v_scroll_bar()
	bar.custom_minimum_size = Vector2(44, 0)
	for part in [["scroll", Color(0.55, 0.5, 0.75, 0.35)], ["grabber", Color(0.85, 0.55, 0.95, 0.9)],
			["grabber_highlight", Color(1.0, 0.7, 1.0)], ["grabber_pressed", Color(1.0, 0.8, 1.0)]]:
		var st := StyleBoxFlat.new()
		st.bg_color = part[1]
		st.set_corner_radius_all(14)
		bar.add_theme_stylebox_override(part[0], st)
	return sc


static func _row(hud, grid: GridContainer, row: Array, values: Array) -> void:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(box)
	var name_label: Label = hud._lbl(box, row[1], NAME_FONT, Color(1.0, 0.95, 0.75))
	name_label.custom_minimum_size = Vector2(620, ROW_H)
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if row[2] is Dictionary:
		_slider_row(hud, box, row, values)
		return
	var prev: Button = hud._button(box, "＜", ARROW_FONT, func() -> void: _step(hud, row, -1, values))
	_big(prev, Vector2(130, ROW_H), ARROW_FONT)
	var value: Label = hud._lbl(box, "", VALUE_FONT)
	value.custom_minimum_size = Vector2(380, ROW_H)
	value.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var next: Button = hud._button(box, "＞", ARROW_FONT, func() -> void: _step(hud, row, 1, values))
	_big(next, Vector2(130, ROW_H), ARROW_FONT)
	next.set_meta("opt", row[0])
	values.append([row, value, null])


# つまみの行。指で押しやすいように、高さいっぱいで受けて、つまみも大きくする
static func _slider_row(hud, box: HBoxContainer, row: Array, values: Array) -> void:
	var sl := HSlider.new()
	sl.min_value = row[2]["lo"]
	sl.max_value = row[2]["hi"]
	sl.step = 5
	sl.custom_minimum_size = Vector2(560, ROW_H)
	sl.focus_mode = Control.FOCUS_NONE
	var knob := GradientTexture2D.new()
	knob.width = 56
	knob.height = 56
	knob.fill = GradientTexture2D.FILL_RADIAL
	knob.fill_from = Vector2(0.5, 0.5)
	knob.fill_to = Vector2(1.0, 0.5)
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.88, 0.96])
	g.colors = PackedColorArray([Color(1.0, 0.92, 1.0), Color(0.9, 0.75, 1.0), Color(0.9, 0.75, 1.0, 0.0)])
	knob.gradient = g
	for part in ["grabber", "grabber_highlight"]:
		sl.add_theme_icon_override(part, knob)
	for part in [["slider", Color(0.55, 0.5, 0.75, 0.55)], ["grabber_area", Color(0.85, 0.55, 0.95)], ["grabber_area_highlight", Color(1.0, 0.7, 1.0)]]:
		var bar := StyleBoxFlat.new()
		bar.bg_color = part[1]
		bar.set_corner_radius_all(9)
		bar.content_margin_top = 9.0
		bar.content_margin_bottom = 9.0
		sl.add_theme_stylebox_override(part[0], bar)
	box.add_child(sl)
	var value: Label = hud._lbl(box, "", VALUE_FONT)
	value.custom_minimum_size = Vector2(150, ROW_H)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	sl.set_meta("opt", row[0])
	sl.value_changed.connect(func(v: float) -> void:
		hud.game.set_opt(row[0], int(v))
		value.text = "%d%%" % int(v))
	values.append([row, value, sl])


# いまの値に一番近い並びの番号 (PC で保存した、並びにない値も扱えるように)
static func _at(list: Array, v: int) -> int:
	var best := 0
	for i in list.size():
		if absi(int(list[i]) - v) < absi(int(list[best]) - v):
			best = i
	return best


static func _step(hud, row: Array, d: int, values: Array) -> void:
	var list: Array = row[2]
	var i := clampi(_at(list, hud.game.opt(row[0])) + d, 0, list.size() - 1)
	hud.game.set_opt(row[0], int(list[i]))
	if row[0] == "se_vol":
		hud.game.sfx.play("pop")
	_refresh(hud, values)


static func _refresh(hud, values: Array) -> void:
	for pair in values:
		var row: Array = pair[0]
		var label: Label = pair[1]
		var texts: Array = row[3]
		var v: int = hud.game.opt(row[0])
		if pair[2] != null:
			(pair[2] as HSlider).set_value_no_signal(v)
			label.text = "%d%%" % v
		else:
			label.text = texts[_at(row[2], v)] if not texts.is_empty() else "%d%%" % v
