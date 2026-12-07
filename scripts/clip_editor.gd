extends Control
# オプションの「タイムラインの動き」画面。時間に沿って関節を動かす「クリップ」を作り、待機・攻撃・睡眠などの場面に当てはめる (clips.gd)。
#  左にプレビュー、右に クリップの一覧・タイムライン・関節ごとの値・場面への当てはめ。
#  「魔女」を選ぶと、魔女のモデルにしたキャラクター (witch_skin.gd) の、大きさ・高さ・まわりの泡の大きさと、魔女の場面の動きを決められる。
#  変えた値はすぐゲーム中のキャラクターに反映され、モデルごとに保存される。
#  画面の枠 (背景) は hud.gd の _screen("clips")。この Control はその上に乗せる。

const FX = preload("res://scripts/fx.gd")
const SharePanel = preload("res://scripts/share_panel.gd")
const Clips = preload("res://scripts/clips.gd")
const Motion = preload("res://scripts/motion.gd")
const WitchSkin = preload("res://scripts/witch_skin.gd")
const PlantSkin = preload("res://scripts/plant_skin.gd")
const PlantFigure = preload("res://scripts/plant_figure.gd")
const PlayerScript = preload("res://scripts/player.gd")

const SAVE_DELAY := 0.6
const VIEWS := [["正面", 0.0], ["ななめ", 0.45], ["横", PI * 0.5], ["後ろ", PI]]
const KEY_NEAR := 0.03          # この秒数より近いキーは、同じ時間のキーとみなす
const BAKE_LEN := {"idle": 3.0, "walk": 1.0, "side": 1.0, "struggle": 2.0, "squeeze": 2.0}

# 値のスライダー: [名前, 範囲 (度), きざみ]
const AXES := [["前後", -180, 180, 1], ["ひねり", -180, 180, 1], ["開き", -180, 180, 1]]


# ---- タイムライン (時間の目盛り・キー・再生位置) ----
class Timeline extends Control:
	var editor
	var drag_key: Array = []      # ドラッグしているキー (配列そのもの)
	var scrub := false

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		custom_minimum_size = Vector2(1028, 70)

	func x_of(time: float, len: float) -> float:
		return 14.0 + (size.x - 28.0) * clampf(time / len, 0.0, 1.0)

	func time_at(x: float, len: float) -> float:
		return clampf((x - 14.0) / maxf(1.0, size.x - 28.0), 0.0, 1.0) * len

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.1, 0.09, 0.2, 0.9))
		var clip: Dictionary = editor.clip()
		if clip.is_empty():
			return
		var len: float = clip["len"]
		var font: Font = FX.ui_font()
		# 目盛り
		var step := 0.5 if len <= 6.0 else (1.0 if len <= 12.0 else 2.0)
		var tt := 0.0
		while tt <= len + 0.001:
			var x := x_of(tt, len)
			draw_line(Vector2(x, 20), Vector2(x, size.y), Color(0.4, 0.4, 0.6, 0.6), 1.0)
			draw_string(font, Vector2(x + 3, 15), "%.1f" % tt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.75, 0.8, 1.0))
			tt += step
		# ほかのトラックのキーは、うすく
		var tracks: Dictionary = clip["tracks"]
		for k in tracks:
			if k == editor.track:
				continue
			for e in tracks[k]:
				draw_circle(Vector2(x_of(float(e[0]), len), 30), 3.0, Color(0.6, 0.65, 0.9, 0.5))
		# いま選んでいるトラックのキー
		for e in tracks.get(editor.track, []):
			var p := Vector2(x_of(float(e[0]), len), 56)
			var on: bool = absf(float(e[0]) - editor.t) < editor.KEY_NEAR
			var pts := PackedVector2Array([p + Vector2(0, -9), p + Vector2(9, 0), p + Vector2(0, 9), p + Vector2(-9, 0)])
			draw_colored_polygon(pts, Color(1.0, 0.85, 0.3) if on else Color(0.55, 0.85, 1.0))
			draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), Color(0.05, 0.03, 0.1), 1.5)
		# 再生位置
		var px := x_of(editor.t, len)
		draw_line(Vector2(px, 18), Vector2(px, size.y), Color(1.0, 0.4, 0.5), 2.5)

	func _gui_input(event: InputEvent) -> void:
		var clip: Dictionary = editor.clip()
		if clip.is_empty():
			return
		var len: float = clip["len"]
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				editor.playing = false
				drag_key = []
				# キーの近くを押したら、そのキーを動かす。そうでなければ再生位置を動かす
				for e in clip["tracks"].get(editor.track, []):
					if absf(x_of(float(e[0]), len) - event.position.x) < 10.0 and absf(event.position.y - 56.0) < 14.0:
						drag_key = e
						break
				if drag_key.is_empty():
					scrub = true
					editor.set_time(time_at(event.position.x, len))
				else:
					editor.set_time(float(drag_key[0]))
			else:
				if not drag_key.is_empty():
					editor.finish_drag()
				drag_key = []
				scrub = false
			accept_event()
		elif event is InputEventMouseMotion and (scrub or not drag_key.is_empty()):
			var tm := time_at(event.position.x, len)
			if scrub:
				editor.set_time(tm)
			else:
				editor.move_key(drag_key, tm)
			accept_event()


var game
var hud
var mode := "player"        # "player" = いまのキャラクター / "witch" = 魔女のモデル / "plant" = アルラウネのモデル
var clip_name := ""
var track := "arm_r"
var t := 0.0
var playing := true
var speed := 1.0
var mirror := true
var dirty := 0.0
var cam_yaw := 0.45
var cam_dist := 4.2
var dragging := false

var viewport: SubViewport
var cam: Camera3D
var stage: Node3D            # 魔女のとき、魔女の姿 (fig) と同じ大きさにそろえる入れ物
var doll: Node3D = null
var doll_skin := "?"
var aura: MeshInstance3D
var witch_set: Dictionary = {}
var witch_key := ""
var plant_set: Dictionary = {}
var plant_key := ""
var plant_rig: Dictionary = {}     # アルラウネの下半身の花 (プレビュー)
var plant_row: HBoxContainer
var plant_row2: HBoxContainer
var plant_sliders: Dictionary = {}
var plant_open := false              # 花を開いた形で見る
var plant_open_box: CheckBox

var model_label: Label
var note_label: Label
var mode_buttons: Dictionary = {}
var skin_btn: Button
var clip_pick: OptionButton
var name_edit: LineEdit
var len_slider: HSlider
var len_value: Label
var loop_box: CheckBox
var play_button: Button
var speed_slider: HSlider
var timeline: Timeline
var track_buttons: Dictionary = {}
var axis_rows: Array = []     # {slider, value, name, box}
var mirror_box: CheckBox
var time_label: Label
var key_buttons: Array = []
var copy_button: Button
var paste_button: Button
var all_box: CheckBox
var key_buf: Dictionary = {}   # コピーしたキー {"all": bool, "vals": {関節: Vector3}}
var bake_row: HBoxContainer
var slot_label: Label
var slot_grid: GridContainer
var slot_picks: Dictionary = {}
var witch_row: HBoxContainer
var witch_sliders: Dictionary = {}
var back_button: Button
var share: Control
var syncing := false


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
	FX.mesh(viewport, FX.cyl(1.1, 1.1, 0.04, 40), FX.mat(Color(0.34, 0.3, 0.5), 0.9), Vector3(0, -0.02, 0))
	FX.mesh(viewport, FX.torus(1.02, 1.1), FX.mat(Color(1.0, 0.85, 0.5), 0.4, 0.5, 0.6), Vector3.ZERO, Vector3.ZERO, Vector3(1, 0.2, 1))
	stage = Node3D.new()
	viewport.add_child(stage)
	# 魔女のときの、まわりの泡 (ゲームの魔女のオーラと同じ大きさ・高さ)
	aura = FX.bubble(1.6, Color(1.0, 0.6, 0.9), 0.3, 0.05)
	aura.position = Vector3(0, 1.9, 0)
	aura.visible = false
	viewport.add_child(aura)
	# アルラウネのときの、下半身の花 (上半身はモデル)
	plant_rig = PlantFigure.build(stage)
	(plant_rig["upper"] as Node3D).visible = false
	(plant_rig["root"] as Node3D).visible = false
	PlantFigure.set_open(plant_rig, 0.45)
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


func _build_controls() -> void:
	model_label = _text(self, "", 21, Color(1.0, 0.85, 0.95))
	_place(model_label, 24, 78, 1100, 30)

	# 作る相手: いまのキャラクター / 魔女のモデル
	var modes := HBoxContainer.new()
	modes.add_theme_constant_override("separation", 10)
	add_child(modes)
	_place(modes, 548, 108, 760, 42)
	for pair in [["player", "いまのキャラクター"], ["witch", "魔女のモデル"], ["plant", "アルラウネのモデル"]]:
		var m: String = pair[0]
		var b: Button = hud._button(modes, pair[1], 20, set_mode.bind(m))
		b.custom_minimum_size = Vector2(246, 42)
		b.toggle_mode = true
		mode_buttons[m] = b
	skin_btn = hud._button(self, "キャラクター変更", 20, _change_skin)
	_place(skin_btn, 1316, 108, 260, 42)

	# クリップの一覧
	var crow := HBoxContainer.new()
	crow.add_theme_constant_override("separation", 8)
	add_child(crow)
	_place(crow, 548, 154, 1028, 40)
	var cl := _text(crow, "クリップ", 20, Color(1.0, 0.95, 0.75))
	cl.custom_minimum_size = Vector2(86, 32)
	clip_pick = OptionButton.new()
	clip_pick.add_theme_font_size_override("font_size", 18)
	clip_pick.custom_minimum_size = Vector2(230, 36)
	clip_pick.clip_text = true
	clip_pick.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	clip_pick.item_selected.connect(func(i: int) -> void:
		var names := _clip_names()
		if i >= 0 and i < names.size():
			select_clip(names[i]))
	crow.add_child(clip_pick)
	name_edit = LineEdit.new()
	name_edit.placeholder_text = tr("クリップの名前")
	name_edit.max_length = Clips.NAME_MAX
	name_edit.custom_minimum_size = Vector2(200, 36)
	name_edit.add_theme_font_size_override("font_size", 18)
	name_edit.text_submitted.connect(func(s: String) -> void: rename_clip(s))
	name_edit.focus_exited.connect(func() -> void: rename_clip(name_edit.text))
	crow.add_child(name_edit)
	for pair in [["新規", new_clip], ["複製", duplicate_clip], ["削除", delete_clip]]:
		var b: Button = hud._button(crow, pair[0], 18, pair[1])
		b.custom_minimum_size = Vector2(84, 36)

	# 長さ・くり返し・再生
	var prow := HBoxContainer.new()
	prow.add_theme_constant_override("separation", 10)
	add_child(prow)
	_place(prow, 548, 200, 1028, 38)
	var ll := _text(prow, "長さ", 19, Color(1.0, 0.95, 0.75))
	ll.custom_minimum_size = Vector2(50, 30)
	len_slider = HSlider.new()
	len_slider.min_value = Clips.LEN_MIN
	len_slider.max_value = Clips.LEN_MAX
	len_slider.step = 0.1
	len_slider.custom_minimum_size = Vector2(240, 30)
	len_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	len_slider.value_changed.connect(_on_len)
	prow.add_child(len_slider)
	len_value = _text(prow, "", 18, Color(0.75, 1.0, 0.9))
	len_value.custom_minimum_size = Vector2(70, 28)
	loop_box = CheckBox.new()
	loop_box.text = "くり返す"
	loop_box.add_theme_font_size_override("font_size", 19)
	loop_box.toggled.connect(func(on: bool) -> void:
		if not clip().is_empty() and not syncing:
			clip()["loop"] = on
			_changed())
	prow.add_child(loop_box)
	play_button = hud._button(prow, "止める", 19, func() -> void:
		playing = not playing
		_sync_play())
	play_button.custom_minimum_size = Vector2(96, 34)
	var sl := _text(prow, "速さ", 19, Color(1.0, 0.95, 0.75))
	sl.custom_minimum_size = Vector2(50, 30)
	speed_slider = HSlider.new()
	speed_slider.min_value = 0.1
	speed_slider.max_value = 2.0
	speed_slider.step = 0.1
	speed_slider.value = 1.0
	speed_slider.custom_minimum_size = Vector2(150, 30)
	speed_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	speed_slider.value_changed.connect(func(v: float) -> void: speed = v)
	prow.add_child(speed_slider)

	# タイムライン
	timeline = Timeline.new()
	timeline.editor = self
	add_child(timeline)
	_place(timeline, 548, 244, 1028, 70)

	# トラック (関節)
	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 6)
	add_child(grid)
	_place(grid, 548, 320, 1028, 86)
	for tk in Clips.TRACKS:
		var b: Button = hud._button(grid, Clips.TRACK_NAMES[tk], 19, show_track.bind(tk))
		b.custom_minimum_size = Vector2(162, 38)
		b.toggle_mode = true
		track_buttons[tk] = b

	# いまの時間での値
	var vcol := VBoxContainer.new()
	vcol.add_theme_constant_override("separation", 4)
	add_child(vcol)
	_place(vcol, 548, 412, 640, 110)
	for i in AXES.size():
		var spec: Array = AXES[i]
		var box := HBoxContainer.new()
		box.add_theme_constant_override("separation", 10)
		vcol.add_child(box)
		var nm := _text(box, spec[0], 19)
		nm.custom_minimum_size = Vector2(170, 30)
		var s := HSlider.new()
		s.min_value = spec[1]
		s.max_value = spec[2]
		s.step = spec[3]
		s.custom_minimum_size = Vector2(300, 30)
		s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		box.add_child(s)
		# 数を直接打ち込める欄 (スライダーと同じ範囲。打ち込むとスライダーも動く)
		var val := SpinBox.new()
		val.min_value = spec[1]
		val.max_value = spec[2]
		val.step = spec[3]
		val.suffix = "°"
		val.custom_minimum_size = Vector2(120, 30)
		val.get_line_edit().add_theme_font_size_override("font_size", 18)
		val.value_changed.connect(func(v: float) -> void:
			if not is_equal_approx(s.value, v):
				s.value = v)
		box.add_child(val)
		var row := {"slider": s, "value": val, "name": nm, "box": box}
		axis_rows.append(row)
		s.value_changed.connect(_on_axis.bind(i))
	time_label = _text(self, "", 19, Color(1.0, 0.95, 0.75))
	_place(time_label, 1210, 414, 366, 30)
	mirror_box = CheckBox.new()
	mirror_box.text = "左右を一緒に変える"
	mirror_box.button_pressed = true
	mirror_box.add_theme_font_size_override("font_size", 19)
	mirror_box.toggled.connect(func(on: bool) -> void: mirror = on)
	add_child(mirror_box)
	_place(mirror_box, 1210, 454, 366, 32)
	# キーのコピー・貼りつけ (いまの時間の値を、別の時間や別の関節に写す)
	var cp := HBoxContainer.new()
	cp.add_theme_constant_override("separation", 6)
	add_child(cp)
	_place(cp, 1210, 488, 366, 34)
	copy_button = hud._button(cp, "コピー", 18, copy_key)
	copy_button.custom_minimum_size = Vector2(96, 34)
	paste_button = hud._button(cp, "貼りつけ", 18, paste_key)
	paste_button.custom_minimum_size = Vector2(106, 34)
	all_box = CheckBox.new()
	all_box.text = "全関節"
	all_box.add_theme_font_size_override("font_size", 18)
	cp.add_child(all_box)

	var keys := HBoxContainer.new()
	keys.add_theme_constant_override("separation", 8)
	add_child(keys)
	_place(keys, 548, 524, 1028, 38)
	for pair in [["いまの時間にキーを打つ", add_key], ["このキーを消す", del_key], ["前のキー", prev_key], ["次のキー", next_key], ["トラックを空にする", clear_track]]:
		var b: Button = hud._button(keys, pair[0], 18, pair[1])
		b.custom_minimum_size = Vector2(190, 36)
		key_buttons.append(b)

	# 標準の動きから作る
	bake_row = HBoxContainer.new()
	bake_row.add_theme_constant_override("separation", 8)
	add_child(bake_row)
	_place(bake_row, 548, 566, 1028, 38)
	var bl := _text(bake_row, "標準の動きから作る:", 19, Color(1.0, 0.95, 0.75))
	bl.custom_minimum_size = Vector2(230, 32)
	for k in Motion.KINDS:
		var b: Button = hud._button(bake_row, Motion.KIND_NAMES[k], 18, bake_from.bind(k))
		b.custom_minimum_size = Vector2(110, 34)

	# 場面に当てはめる
	slot_label = _text(self, "場面に当てはめる (「なし」はふだんの動き)", 20, Color(1.0, 0.95, 0.75))
	_place(slot_label, 548, 608, 700, 26)
	slot_grid = GridContainer.new()
	slot_grid.columns = 3
	slot_grid.add_theme_constant_override("h_separation", 12)
	slot_grid.add_theme_constant_override("v_separation", 4)
	add_child(slot_grid)
	_place(slot_grid, 548, 634, 1028, 160)
	for slot in Clips.PLAYER_SLOTS + Clips.WITCH_SLOTS + Clips.PLANT_SLOTS:
		var box := VBoxContainer.new()
		slot_grid.add_child(box)
		var lb := _text(box, Clips.SLOT_NAMES[slot], 16, Color(0.85, 0.9, 1.0))
		lb.custom_minimum_size = Vector2(0, 20)
		var pick := OptionButton.new()
		pick.add_theme_font_size_override("font_size", 16)
		pick.custom_minimum_size = Vector2(330, 30)
		pick.clip_text = true
		pick.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		pick.item_selected.connect(_on_slot.bind(slot))
		box.add_child(pick)
		slot_picks[slot] = {"box": box, "pick": pick}

	# 魔女のモデルの大きさ・高さ・まわりの泡
	witch_row = HBoxContainer.new()
	witch_row.add_theme_constant_override("separation", 12)
	add_child(witch_row)
	_place(witch_row, 548, 790, 1028, 34)
	for spec in [["大きさ", "scale", 30, 300, 5, 100.0, "%"], ["高さ", "y", -300, 300, 5, 100.0, "cm"], ["まわりの泡", "aura", 30, 300, 5, 100.0, "%"]]:
		var nm := _text(witch_row, spec[0], 18, Color(1.0, 0.95, 0.75))
		nm.custom_minimum_size = Vector2(90, 30)
		var s := HSlider.new()
		s.min_value = spec[2]
		s.max_value = spec[3]
		s.step = spec[4]
		s.custom_minimum_size = Vector2(150, 30)
		s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		witch_row.add_child(s)
		var val := _text(witch_row, "", 17, Color(0.75, 1.0, 0.9))
		val.custom_minimum_size = Vector2(66, 28)
		witch_sliders[spec[1]] = {"slider": s, "value": val, "spec": spec}
		s.value_changed.connect(_on_witch.bind(spec[1]))

	# アルラウネのモデルの大きさ・高さと、下半身の花の大きさ・高さ・前後
	plant_row = HBoxContainer.new()
	plant_row.add_theme_constant_override("separation", 12)
	add_child(plant_row)
	_place(plant_row, 548, 700, 1028, 34)
	plant_row2 = HBoxContainer.new()
	plant_row2.add_theme_constant_override("separation", 12)
	add_child(plant_row2)
	_place(plant_row2, 548, 744, 1028, 34)
	var pspecs: Array = [["大きさ", "scale", 30, 300, 5, 100.0, "%"], ["高さ", "y", -300, 300, 5, 100.0, "cm"], ["花の大きさ", "flower", 30, 300, 5, 100.0, "%"],
		["花の高さ", "fy", -300, 300, 5, 100.0, "cm"], ["花の前後", "fz", -300, 300, 5, 100.0, "cm"]]
	for i in pspecs.size():
		var spec: Array = pspecs[i]
		var row: HBoxContainer = plant_row if i < 3 else plant_row2
		var nm := _text(row, spec[0], 18, Color(1.0, 0.95, 0.75))
		nm.custom_minimum_size = Vector2(104, 30)
		var s := HSlider.new()
		s.min_value = spec[2]
		s.max_value = spec[3]
		s.step = spec[4]
		s.custom_minimum_size = Vector2(120, 30)
		s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(s)
		var val := _text(row, "", 17, Color(0.75, 1.0, 0.9))
		val.custom_minimum_size = Vector2(66, 28)
		plant_sliders[spec[1]] = {"slider": s, "value": val, "spec": spec}
		s.value_changed.connect(_on_plant.bind(spec[1]))
	plant_open_box = CheckBox.new()
	plant_open_box.text = "花を開く"
	plant_open_box.add_theme_font_size_override("font_size", 18)
	plant_open_box.toggled.connect(func(on: bool) -> void: plant_open = on)
	plant_row2.add_child(plant_open_box)

	note_label = _text(self, "", 17, Color(0.75, 1.0, 0.9))
	_place(note_label, 24, 828, 1180, 56)
	note_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	back_button = hud._button(self, "もどる (ESC)", 26, func() -> void: game.open_clips(false))
	_place(back_button, 1316, 832, 260, 52)
	# 設定の共有 (ほかのモデルからコピー / コード / ファイル)
	var share_btn: Button = hud._button(self, "共有…", 17, func() -> void: share.open_for("clips"))
	_place(share_btn, 1208, 838, 100, 44)
	share = SharePanel.new()
	share.game = game
	share.hud = hud
	share.on_applied = refresh
	add_child(share)


# ---- いま編集している組・クリップ ----

# 魔女のモデルの保存名 ("" = ふだんの魔女でモデルがない)
func _witch_key() -> String:
	return String(game.witch_skin)


# アルラウネのモデルの保存名 ("" = ふだんのアルラウネでモデルがない)
func _plant_key() -> String:
	return String(game.plant_skin)


# 編集する相手のモデルの保存名
func edit_key() -> String:
	if mode == "witch":
		return _witch_key()
	if mode == "plant":
		return _plant_key()
	return Clips.key_of(game.player.skin_path)


# 編集中の組 (魔女のモデルがいまのキャラクターと同じなら、同じものを使う)
func cset() -> Dictionary:
	if mode == "witch":
		var k := _witch_key()
		if k == "":
			return {}
		if k == Clips.key_of(game.player.skin_path):
			return game.player.clips
		if witch_key != k or witch_set.is_empty():
			witch_key = k
			witch_set = Clips.set_for(k)
		return witch_set
	if mode == "plant":
		var pk := _plant_key()
		if pk == "":
			return {}
		if pk == Clips.key_of(game.player.skin_path):
			return game.player.clips
		if plant_key != pk or plant_set.is_empty():
			plant_key = pk
			plant_set = Clips.set_for(pk)
		return plant_set
	return game.player.clips


func clip() -> Dictionary:
	var cs := cset()
	if cs.is_empty() or clip_name == "" or not (cs["clips"] as Dictionary).has(clip_name):
		return {}
	return cs["clips"][clip_name]


func _clip_names() -> Array:
	var cs := cset()
	return [] if cs.is_empty() else (cs["clips"] as Dictionary).keys()


# 魔女のモデルを使っているか (使っていないと、魔女のほうは編集できない)
func _witch_ready() -> bool:
	if mode == "plant":
		return _plant_key() != ""
	return mode != "witch" or _witch_key() != ""


# ---- 開く・閉じる ----

func open() -> void:
	t = 0.0
	dirty = 0.0
	playing = true
	_sync_doll()
	refresh()


func close() -> void:
	flush()


func flush() -> void:
	if dirty > 0.0:
		dirty = 0.0
		var cs := cset()
		if not cs.is_empty():
			game.save_clips(edit_key(), cs)


func _changed() -> void:
	dirty = SAVE_DELAY
	if timeline != null:
		timeline.queue_redraw()


func _change_skin() -> void:
	flush()
	game.cycle_skin()


func set_mode(m: String) -> void:
	flush()
	mode = m
	clip_name = ""
	doll_skin = "?"
	t = 0.0
	_sync_doll()
	refresh()


# ---- 値の表示と変更 ----

func refresh() -> void:
	if game == null or axis_rows.is_empty():
		return
	syncing = true
	var ready := _witch_ready()
	for k in mode_buttons:
		(mode_buttons[k] as Button).set_pressed_no_signal(k == mode)
	skin_btn.visible = mode == "player"
	var cs := cset()
	var names := _clip_names()
	if clip_name == "" or not names.has(clip_name):
		clip_name = names[0] if not names.is_empty() else ""
	clip_pick.clear()
	for nm in names:
		clip_pick.add_item(nm)
	if clip_name != "":
		clip_pick.select(names.find(clip_name))
	name_edit.text = clip_name
	var c := clip()
	var has := not c.is_empty()
	len_slider.editable = has
	loop_box.disabled = not has
	for b in key_buttons:
		(b as Button).disabled = not has
	name_edit.editable = has
	if has:
		len_slider.set_value_no_signal(float(c["len"]))
		len_value.text = "%.1f %s" % [float(c["len"]), tr("秒")]
		loop_box.set_pressed_no_signal(bool(c["loop"]))
	else:
		len_value.text = ""
	for k in track_buttons:
		var b: Button = track_buttons[k]
		b.set_pressed_no_signal(k == track)
		var n: int = (c["tracks"] as Dictionary).get(k, []).size() if has else 0
		b.modulate = Color(1.0, 0.95, 0.6) if n > 0 else Color.WHITE
	# 場面の一覧 (魔女のときは魔女の場面だけ、そうでなければ主人公の場面だけ)
	var slots: Array = Clips.WITCH_SLOTS if mode == "witch" else (Clips.PLANT_SLOTS if mode == "plant" else Clips.PLAYER_SLOTS)
	for slot in slot_picks:
		var info: Dictionary = slot_picks[slot]
		(info["box"] as Control).visible = slots.has(slot) and ready
		var pick: OptionButton = info["pick"]
		pick.clear()
		pick.add_item(tr("なし (ふだんの動き)"))
		for nm in names:
			pick.add_item(nm)
		var cur := String((cs["slots"] as Dictionary).get(slot, "")) if not cs.is_empty() else ""
		pick.select(names.find(cur) + 1 if cur != "" and names.has(cur) else 0)
	slot_label.visible = ready
	slot_grid.visible = ready
	witch_row.visible = mode == "witch" and ready
	plant_row.visible = mode == "plant" and ready
	plant_row2.visible = mode == "plant" and ready
	bake_row.visible = has
	if mode == "witch" and ready:
		var w: Dictionary = cs["witch"]
		for k in witch_sliders:
			var info: Dictionary = witch_sliders[k]
			var spec: Array = info["spec"]
			var v: float = float(w[k]) * float(spec[5])
			(info["slider"] as HSlider).set_value_no_signal(v)
			(info["value"] as Label).text = "%d%s" % [roundi(v), spec[6]]
	if mode == "plant" and ready:
		var pl: Dictionary = cs["plant"]
		for k in plant_sliders:
			var info2: Dictionary = plant_sliders[k]
			var spec2: Array = info2["spec"]
			var v2: float = float(pl[k]) * float(spec2[5])
			(info2["slider"] as HSlider).set_value_no_signal(v2)
			(info2["value"] as Label).text = "%d%s" % [roundi(v2), spec2[6]]
	syncing = false
	_sync_values()
	_sync_play()
	_sync_copy_buttons()
	_update_labels()


func _sync_play() -> void:
	play_button.text = tr("止める") if playing else tr("再生")


# 選んでいるトラックの、いまの時間の値をスライダーに出す
func _sync_values() -> void:
	var c := clip()
	var lift: bool = track == "lift"
	for i in axis_rows.size():
		var row: Dictionary = axis_rows[i]
		var box: Control = row["box"]
		box.visible = not c.is_empty() and (not lift or i == 0)
		var s: HSlider = row["slider"]
		var nm: Label = row["name"]
		if lift:
			nm.text = tr("高さ (+で上)")
			s.min_value = -100
			s.max_value = 100
			s.step = 1
		else:
			nm.text = tr(AXES[i][0])
			s.min_value = AXES[i][1]
			s.max_value = AXES[i][2]
			s.step = AXES[i][3]
		if c.is_empty():
			continue
		var v: Vector3 = Clips.track_value((c["tracks"] as Dictionary).get(track, []), t, float(c["len"]), bool(c["loop"]))
		var shown := v.x * 100.0 if lift else rad_to_deg([v.x, v.y, v.z][i])
		s.set_value_no_signal(shown)
		_show_axis(row, shown, lift)
	if not c.is_empty():
		var idx := _key_index(track, t)
		time_label.text = tr("時間 %.2f 秒") % t + ("  ◆" if idx >= 0 else "")
	else:
		time_label.text = ""
	mirror_box.visible = Clips.MIRROR.has(track)


# スライダーの値を、数の欄にも出す
func _show_axis(row: Dictionary, shown: float, lift: bool) -> void:
	var box: SpinBox = row["value"]
	var s: HSlider = row["slider"]
	box.min_value = s.min_value
	box.max_value = s.max_value
	box.step = s.step
	box.suffix = "cm" if lift else "°"
	box.set_value_no_signal(roundf(shown))


func _update_labels() -> void:
	var nm := ""
	if mode == "witch":
		nm = tr("魔女のモデル: %s") % (_witch_key() if _witch_key() != "" else tr("(なし)"))
	elif mode == "plant":
		nm = tr("アルラウネのモデル: %s") % (_plant_key() if _plant_key() != "" else tr("(なし)"))
	else:
		nm = tr("モデル: %s") % tr(game.player.SkinLoader.display_name(game.player.skin_path))
	model_label.text = nm + "  " + tr("(動きはモデルごとに保存されます)")
	var msg := ""
	if not _witch_ready():
		if mode == "plant":
			msg = tr("アルラウネのモデルがありません。ホーム画面の「キャラクターの一覧」でモデルを選び、「アルラウネのモデルにする」を押してください。")
		else:
			msg = tr("魔女のモデルがありません。ホーム画面の「キャラクターの一覧」でモデルを選び、「魔女のモデルにする」を押してください。")
	elif clip().is_empty():
		msg = tr("クリップがありません。「新規」で作るか、「標準の動きから作る」を押してください。")
	else:
		msg = tr("タイムラインをクリックで時間を動かし、スライダーでその時間の関節の向きを決めます。キーとキーの間は、なめらかにつながります。◆をドラッグするとキーの時間が動きます。")
	note_label.text = msg


func _key_index(tk: String, tm: float) -> int:
	var c := clip()
	if c.is_empty():
		return -1
	var list: Array = (c["tracks"] as Dictionary).get(tk, [])
	for i in list.size():
		if absf(float(list[i][0]) - tm) < KEY_NEAR:
			return i
	return -1


func _sort_track(tk: String) -> void:
	var c := clip()
	(c["tracks"][tk] as Array).sort_custom(func(a, b) -> bool: return float(a[0]) < float(b[0]))


# そのトラックの、時間 tm にキーを置く (なければ、そのときの値で作る)。キーの配列を返す
func _ensure_key(tk: String, tm: float) -> Array:
	var c := clip()
	var idx := _key_index(tk, tm)
	if idx >= 0:
		return c["tracks"][tk][idx]
	var list: Array = (c["tracks"] as Dictionary).get(tk, [])
	if list.size() >= Clips.KEYS_MAX:
		return []
	var v := Clips.track_value(list, tm, float(c["len"]), bool(c["loop"]))
	var key := [snappedf(tm, 0.001), v.x, v.y, v.z]
	if not (c["tracks"] as Dictionary).has(tk):
		c["tracks"][tk] = []
	(c["tracks"][tk] as Array).append(key)
	_sort_track(tk)
	return key


func _on_axis(value: float, axis: int) -> void:
	if syncing or clip().is_empty():
		return
	var lift: bool = track == "lift"
	var v := value / 100.0 if lift else deg_to_rad(value)
	_set_axis(track, axis, v)
	if mirror and Clips.MIRROR.has(track):
		var other: String = Clips.MIRROR[track]
		# 前後は同じ向き、ひねり・開きは左右反対
		_set_axis(other, axis, v if axis == 0 else -v)
	_show_axis(axis_rows[axis], value, lift)
	_changed()
	_sync_track_marks()
	time_label.text = tr("時間 %.2f 秒") % t + "  ◆"


func _set_axis(tk: String, axis: int, v: float) -> void:
	var key := _ensure_key(tk, t)
	if key.is_empty():
		note_label.text = tr("このトラックのキーはこれ以上打てません")
		return
	key[1 + axis] = v


func _sync_track_marks() -> void:
	var c := clip()
	for k in track_buttons:
		var n: int = (c["tracks"] as Dictionary).get(k, []).size() if not c.is_empty() else 0
		(track_buttons[k] as Button).modulate = Color(1.0, 0.95, 0.6) if n > 0 else Color.WHITE


func show_track(tk: String) -> void:
	track = tk
	refresh()


func set_time(tm: float) -> void:
	var c := clip()
	if c.is_empty():
		return
	t = clampf(tm, 0.0, float(c["len"]))
	_sync_values()
	timeline.queue_redraw()


func move_key(key: Array, tm: float) -> void:
	var c := clip()
	key[0] = snappedf(clampf(tm, 0.0, float(c["len"])), 0.01)
	t = float(key[0])
	_sort_track(track)
	_changed()
	_sync_values()


func finish_drag() -> void:
	# 同じ時間に重なったキーは、1 つにまとめる
	var c := clip()
	var list: Array = c["tracks"].get(track, [])
	var i := 1
	while i < list.size():
		if absf(float(list[i][0]) - float(list[i - 1][0])) < 0.005:
			list.remove_at(i - 1)
		else:
			i += 1
	_changed()
	refresh()


func add_key() -> void:
	if clip().is_empty():
		return
	_ensure_key(track, t)
	if mirror and Clips.MIRROR.has(track):
		_ensure_key(Clips.MIRROR[track], t)
	_changed()
	refresh()


func del_key() -> void:
	var c := clip()
	if c.is_empty():
		return
	for tk in [track] + ([Clips.MIRROR[track]] if mirror and Clips.MIRROR.has(track) else []):
		var idx := _key_index(tk, t)
		if idx >= 0:
			(c["tracks"][tk] as Array).remove_at(idx)
			if (c["tracks"][tk] as Array).is_empty():
				(c["tracks"] as Dictionary).erase(tk)
	_changed()
	refresh()


func clear_track() -> void:
	var c := clip()
	if c.is_empty():
		return
	(c["tracks"] as Dictionary).erase(track)
	if mirror and Clips.MIRROR.has(track):
		(c["tracks"] as Dictionary).erase(Clips.MIRROR[track])
	_changed()
	refresh()


# いまの時間の値 (キーの間なら、つながった途中の値) をコピーする。「全関節」ならキーのある関節ぜんぶ
func copy_key() -> void:
	var c := clip()
	if c.is_empty():
		return
	var every := all_box.button_pressed
	var vals := {}
	var tracks: Dictionary = c["tracks"]
	for tk in (tracks.keys() if every else [track]):
		var list: Array = tracks.get(tk, [])
		if every and list.is_empty():
			continue
		vals[tk] = Clips.track_value(list, t, float(c["len"]), bool(c["loop"]))
	key_buf = {"all": every, "vals": vals}
	note_label.text = tr("コピーしました (%d か所)。時間や関節を変えて「貼りつけ」を押すと、いまの時間にキーを打ちます。") % vals.size()
	_sync_copy_buttons()


# コピーした値を、いまの時間のキーにする (1 つだけコピーしたものは、いま選んでいる関節へ)
func paste_key() -> void:
	var c := clip()
	if c.is_empty() or key_buf.is_empty():
		return
	var vals: Dictionary = key_buf["vals"]
	var done := 0
	for tk in vals:
		var dst: String = tk if bool(key_buf["all"]) else track
		var v: Vector3 = vals[tk]
		if _paste_to(dst, v):
			done += 1
			if mirror and Clips.MIRROR.has(dst) and not (bool(key_buf["all"]) and vals.has(Clips.MIRROR[dst])):
				_paste_to(Clips.MIRROR[dst], v if dst == "lift" else Vector3(v.x, -v.y, -v.z))
	if done == 0:
		note_label.text = tr("このトラックのキーはこれ以上打てません")
		return
	_changed()
	refresh()
	note_label.text = tr("貼りつけました (時間 %.2f 秒)") % t


func _paste_to(tk: String, v: Vector3) -> bool:
	var key := _ensure_key(tk, t)
	if key.is_empty():
		return false
	key[1] = v.x
	key[2] = v.y
	key[3] = v.z
	return true


func _sync_copy_buttons() -> void:
	if paste_button != null:
		paste_button.disabled = clip().is_empty() or key_buf.is_empty()
		copy_button.disabled = clip().is_empty()


func _unhandled_key_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if not (event.ctrl_pressed or event.meta_pressed):
		return
	if event.keycode == KEY_C:
		copy_key()
		get_viewport().set_input_as_handled()
	elif event.keycode == KEY_V:
		paste_key()
		get_viewport().set_input_as_handled()


func prev_key() -> void:
	var c := clip()
	if c.is_empty():
		return
	playing = false
	var best := -1.0
	for e in (c["tracks"] as Dictionary).get(track, []):
		if float(e[0]) < t - KEY_NEAR:
			best = float(e[0])
	if best >= 0.0:
		set_time(best)
	_sync_play()


func next_key() -> void:
	var c := clip()
	if c.is_empty():
		return
	playing = false
	for e in (c["tracks"] as Dictionary).get(track, []):
		if float(e[0]) > t + KEY_NEAR:
			set_time(float(e[0]))
			break
	_sync_play()


# ---- クリップ ----

func _unique_name(base: String) -> String:
	var names := _clip_names()
	var nm := base.substr(0, Clips.NAME_MAX)
	var n := 2
	while names.has(nm):
		var tail := " %d" % n
		nm = base.substr(0, Clips.NAME_MAX - tail.length()) + tail
		n += 1
	return nm


func _add_clip(nm: String, c: Dictionary) -> void:
	var cs := cset()
	if cs.is_empty():
		return
	if (cs["clips"] as Dictionary).size() >= Clips.CLIPS_MAX:
		note_label.text = tr("クリップはこれ以上作れません。使わないクリップを削除してください。")
		return
	cs["clips"][nm] = c
	clip_name = nm
	t = 0.0
	_changed()
	refresh()


func new_clip() -> void:
	_add_clip(_unique_name(tr("動き")), Clips.new_clip())


func duplicate_clip() -> void:
	var c := clip()
	if c.is_empty():
		return
	_add_clip(_unique_name(clip_name), c.duplicate(true))


func delete_clip() -> void:
	var cs := cset()
	if clip().is_empty():
		return
	(cs["clips"] as Dictionary).erase(clip_name)
	for slot in (cs["slots"] as Dictionary).keys():
		if cs["slots"][slot] == clip_name:
			(cs["slots"] as Dictionary).erase(slot)
	clip_name = ""
	_changed()
	refresh()


func rename_clip(s: String) -> void:
	if syncing or clip().is_empty():
		return
	var nm := Clips.clean_name(s)
	if nm == "" or nm == clip_name or _clip_names().has(nm):
		name_edit.text = clip_name
		return
	var cs := cset()
	cs["clips"][nm] = cs["clips"][clip_name]
	(cs["clips"] as Dictionary).erase(clip_name)
	for slot in cs["slots"]:
		if cs["slots"][slot] == clip_name:
			cs["slots"][slot] = nm
	clip_name = nm
	_changed()
	refresh()


func select_clip(nm: String) -> void:
	clip_name = nm
	t = 0.0
	refresh()


func _on_len(v: float) -> void:
	var c := clip()
	if syncing or c.is_empty():
		return
	c["len"] = snappedf(v, 0.1)
	# 長さより後ろにあったキーは、いちばん後ろの時間に寄せる
	for k in c["tracks"]:
		for e in c["tracks"][k]:
			if float(e[0]) > float(c["len"]):
				e[0] = float(c["len"])
	t = minf(t, float(c["len"]))
	len_value.text = "%.1f %s" % [float(c["len"]), tr("秒")]
	_changed()
	_sync_values()


# 動きの表から作る (そのモデルのいまの動き)
func bake_from(kind: String) -> void:
	var motion: Dictionary = game.player.motion
	if (mode == "witch" or mode == "plant") and doll != null:
		motion = doll.motion
	var nm := _unique_name(tr(Motion.KIND_NAMES[kind]))
	_add_clip(nm, Clips.bake(motion, kind, float(BAKE_LEN.get(kind, 2.0))))


func _on_slot(i: int, slot: String) -> void:
	var cs := cset()
	if syncing or cs.is_empty():
		return
	var names := _clip_names()
	if i <= 0 or i > names.size():
		(cs["slots"] as Dictionary).erase(slot)
	else:
		cs["slots"][slot] = names[i - 1]
	_changed()


func _on_plant(v: float, key: String) -> void:
	var cs := cset()
	if syncing or cs.is_empty():
		return
	var info: Dictionary = plant_sliders[key]
	var spec: Array = info["spec"]
	cs["plant"][key] = v / float(spec[5])
	(info["value"] as Label).text = "%d%s" % [roundi(v), spec[6]]
	_changed()


func _on_witch(v: float, key: String) -> void:
	var cs := cset()
	if syncing or cs.is_empty():
		return
	var info: Dictionary = witch_sliders[key]
	var spec: Array = info["spec"]
	cs["witch"][key] = v / float(spec[5])
	(info["value"] as Label).text = "%d%s" % [roundi(v), spec[6]]
	_changed()


# ---- プレビュー ----

func _on_preview_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			dragging = event.pressed
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			cam_dist = maxf(0.45, cam_dist * 0.88)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			cam_dist = minf(18.0, cam_dist / 0.88)
	elif event is InputEventMouseMotion and dragging:
		cam_yaw -= event.relative.x * 0.012


# プレビュー用の人形。魔女のときは、魔女のモデルを使う
func _sync_doll() -> void:
	if doll == null:
		doll = PlayerScript.new()
		stage.add_child(doll)
		doll.setup_as_doll()
		doll.lantern.visible = false
		cam.make_current()
		doll_skin = "?"
	var want: String = game.player.skin_path
	if mode == "witch":
		want = game.witch_skin_path()
	elif mode == "plant":
		want = game.plant_skin_path()
	if want != doll_skin:
		doll_skin = want
		doll.apply_skin(want)
		doll.shield_bubble.visible = false
		doll.cap_bubble.visible = false
		cam_dist = 9.0 if mode == "witch" else (8.0 if mode == "plant" else 4.2)
	_fit_stage()


# 魔女のときは、ゲームの魔女と同じ大きさ・高さ・泡にそろえる
func _fit_stage() -> void:
	var cs := cset()
	if mode == "witch" and not cs.is_empty():
		var w: Dictionary = cs["witch"]
		stage.scale = Vector3.ONE * 1.7
		stage.position.y = 0.5
		doll.scale = Vector3.ONE * WitchSkin.SCALE * float(w["scale"])
		doll.position.y = float(w["y"])
		aura.visible = true
		aura.scale = Vector3.ONE * 1.6 * float(w["aura"])
	elif mode == "plant" and not cs.is_empty():
		var pl: Dictionary = cs["plant"]
		stage.scale = Vector3.ONE
		stage.position.y = 0.0
		PlantSkin.place(doll, plant_rig, pl)
		PlantFigure.set_open(plant_rig, 1.0 if plant_open else 0.35)
		aura.visible = false
	else:
		stage.scale = Vector3.ONE
		stage.position.y = 0.0
		doll.scale = Vector3.ONE
		doll.position.y = 0.0
		aura.visible = false
	if not plant_rig.is_empty():
		(plant_rig["root"] as Node3D).visible = mode == "plant" and not cs.is_empty()


func _process(delta: float) -> void:
	if game == null or not is_visible_in_tree():
		dragging = false
		return
	if dirty > 0.0:
		dirty -= delta
		if dirty <= 0.0:
			dirty = 0.01      # flush() は dirty があるときだけ保存する
			flush()
	var want: String = game.witch_skin_path() if mode == "witch" else (game.plant_skin_path() if mode == "plant" else game.player.skin_path)
	if want != doll_skin:
		_sync_doll()
		refresh()
	_fit_stage()
	var c := clip()
	if not c.is_empty() and playing:
		t += delta * speed
		if t > float(c["len"]):
			t = fposmod(t, float(c["len"])) if bool(c["loop"]) else float(c["len"])
		_sync_values()
		timeline.queue_redraw()
	if not c.is_empty():
		doll.preview_clip(c, t)
	else:
		doll.preview_pose("idle", Time.get_ticks_msec() * 0.001, 1.0, false)
	var center := Vector3(0, 0.92, 0) if mode == "player" else (Vector3(0, 1.7, 0) if mode == "plant" else Vector3(0, 2.2, 0))
	cam.position = center + Vector3(sin(cam_yaw) * cam_dist, 0.25, -cos(cam_yaw) * cam_dist)
	cam.look_at(center)
