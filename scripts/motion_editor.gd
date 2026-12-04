extends Control
# オプションの「モーションの設定」画面。左にいまのキャラクターのプレビュー、右で関節ごとの数値を変える。
#  変えた値はすぐゲーム中のキャラクター (player.motion) に反映され、モデルごとに保存される (motion.gd)。
#  画面の枠 (背景) は hud.gd の _screen("motion")。この Control はその上に乗せる。

const FX = preload("res://scripts/fx.gd")
const Motion = preload("res://scripts/motion.gd")
const PlayerScript = preload("res://scripts/player.gd")

const SAVE_DELAY := 0.6
# プレビューを見る向き [ボタンの名前, 向き]
const VIEWS := [["正面", 0.0], ["ななめ", 0.45], ["横", PI * 0.5], ["後ろ", PI]]

# スライダーの行: [名前, 項目, 軸 (-1 は数ひとつ), 最小, 最大, きざみ, 度で表示するか]
const ROWS_A := [
	["head", "基本の向き"],
	["前後", "base", 0, -180, 180, 1, true], ["ひねり", "base", 1, -180, 180, 1, true], ["開き", "base", 2, -180, 180, 1, true],
	["head", "揺れの幅"],
	["前後", "wave", 0, -180, 180, 1, true], ["ひねり", "wave", 1, -180, 180, 1, true], ["開き", "wave", 2, -180, 180, 1, true],
	["head", "揺れ方"],
	["速さ", "freq", -1, 0, 30, 0.1, false], ["タイミングのずれ", "phase", -1, 0, 360, 1, true],
]
const ROWS_B := [
	["head", "連打したときに加わる向き"],
	["前後", "push", 0, -180, 180, 1, true], ["ひねり", "push", 1, -180, 180, 1, true], ["開き", "push", 2, -180, 180, 1, true],
	["head", "ゆっくりした揺れ (連打しなくても動く)"],
	["前後", "idle", 0, -180, 180, 1, true], ["ひねり", "idle", 1, -180, 180, 1, true], ["開き", "idle", 2, -180, 180, 1, true],
	["速さ", "idle_freq", -1, 0, 30, 0.1, false],
]
const BODY_ROWS := [
	["head", "全身の回り方"],
	["前後の揺れ", "body", 0, 0, 180, 1, true], ["回る速さ (1秒あたり)", "body", 1, -360, 360, 1, true], ["左右の揺れ", "body", 2, 0, 180, 1, true],
]

var game
var hud
var kind := "idle"
var joint := "arm_r"
var mirror := true
var dirty := 0.0           # 0 より大きい間は、まだ保存していない
var t := 0.0
var walk_t := 0.0
var walk_amp := 1.0
var struggle_amp := 0.7
var spin := false
var cam_yaw := 0.45
var cam_dist := 4.2
var dragging := false

var viewport: SubViewport
var cam: Camera3D
var doll: Node3D = null
var doll_skin := "?"

var model_label: Label
var note_label: Label
var hint_label: Label
var kind_buttons: Dictionary = {}
var joint_buttons: Dictionary = {}
var mirror_box: CheckBox
var half_box: CheckBox
var col_a: VBoxContainer
var col_b: VBoxContainer
var sliders: Array = []       # {spec, slider, value}
var body_sliders: Array = []
var col_body: VBoxContainer
var amp_row: HBoxContainer
var amp_label: Label
var amp_slider: HSlider
var spin_box: CheckBox
var back_button: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_preview()
	_build_controls()


# ---- 組み立て ----

func _place(c: Control, x: float, y: float, w: float, h: float) -> void:
	# 1600x900 の画面の中央を基準に置く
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

	amp_row = HBoxContainer.new()
	amp_row.add_theme_constant_override("separation", 10)
	add_child(amp_row)
	_place(amp_row, 24, 792, 500, 34)
	amp_label = _text(amp_row, "", 19, Color(1.0, 0.95, 0.75))
	amp_label.custom_minimum_size = Vector2(190, 30)
	amp_slider = HSlider.new()
	amp_slider.min_value = 0.0
	amp_slider.max_value = 1.2
	amp_slider.step = 0.05
	amp_slider.custom_minimum_size = Vector2(290, 30)
	amp_slider.value_changed.connect(func(v: float) -> void:
		if kind in Motion.GAIT_KINDS:
			walk_amp = v
		else:
			struggle_amp = v)
	amp_row.add_child(amp_slider)
	spin_box = CheckBox.new()
	spin_box.text = "全身を回して見る"
	spin_box.add_theme_font_size_override("font_size", 19)
	spin_box.toggled.connect(func(on: bool) -> void: spin = on)
	add_child(spin_box)
	_place(spin_box, 24, 832, 300, 34)


func _build_controls() -> void:
	model_label = _text(self, "", 21, Color(1.0, 0.85, 0.95))
	_place(model_label, 24, 78, 1100, 30)

	var kinds := HBoxContainer.new()
	kinds.add_theme_constant_override("separation", 12)
	add_child(kinds)
	_place(kinds, 548, 112, 700, 44)
	for k in Motion.KINDS:
		var b: Button = hud._button(kinds, Motion.KIND_NAMES[k], 24, show_kind.bind(k))
		b.custom_minimum_size = Vector2(132, 42)
		b.toggle_mode = true
		kind_buttons[k] = b
	var skin_btn: Button = hud._button(self, "キャラクター変更", 20, _change_skin)
	_place(skin_btn, 1316, 112, 260, 42)

	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 8)
	add_child(grid)
	_place(grid, 548, 168, 1028, 90)
	for j in ["arm_r", "arm_l", "elbow_r", "elbow_l", "spine", "body", "leg_r", "leg_l", "knee_r", "knee_l", "head"]:
		var title: String = Motion.JOINT_NAMES.get(j, "全身の回り方")
		var b: Button = hud._button(grid, title, 20, show_joint.bind(j))
		b.custom_minimum_size = Vector2(162, 38)
		b.toggle_mode = true
		joint_buttons[j] = b

	var checks := HBoxContainer.new()
	checks.add_theme_constant_override("separation", 40)
	add_child(checks)
	_place(checks, 548, 266, 1028, 34)
	mirror_box = CheckBox.new()
	mirror_box.text = "左右を一緒に変える (ずれは別々)"
	mirror_box.button_pressed = mirror
	mirror_box.add_theme_font_size_override("font_size", 19)
	mirror_box.toggled.connect(func(on: bool) -> void: mirror = on)
	checks.add_child(mirror_box)
	half_box = CheckBox.new()
	half_box.text = "揺れを片側だけにする (ひじ・ひざが逆に折れないように)"
	half_box.add_theme_font_size_override("font_size", 19)
	half_box.toggled.connect(_on_half)
	checks.add_child(half_box)

	col_a = _column(548, 308)
	col_b = _column(1076, 308)
	col_body = _column(548, 308)
	for spec in ROWS_A:
		_row(col_a, spec, sliders)
	for spec in ROWS_B:
		_row(col_b, spec, sliders)
	for spec in BODY_ROWS:
		_row(col_body, spec, body_sliders)
	hint_label = _text(self, "", 18, Color(0.8, 0.88, 1.0))
	_place(hint_label, 1076, 320, 500, 300)
	hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	var resets := HBoxContainer.new()
	resets.add_theme_constant_override("separation", 12)
	add_child(resets)
	_place(resets, 548, 718, 1028, 40)
	for pair in [["この関節を標準に戻す", reset_joint], ["この動きを標準に戻す", reset_kind], ["ぜんぶ標準に戻す", reset_all]]:
		var b: Button = hud._button(resets, pair[0], 19, pair[1])
		b.custom_minimum_size = Vector2(300, 38)

	var presets := HBoxContainer.new()
	presets.add_theme_constant_override("separation", 12)
	add_child(presets)
	_place(presets, 548, 768, 1028, 40)
	var pl := _text(presets, "この動きにまとめて適用:", 19, Color(1.0, 0.95, 0.75))
	pl.custom_minimum_size = Vector2(250, 38)
	pl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	for name in Motion.PRESETS:
		var b: Button = hud._button(presets, Motion.PRESET_NAMES[name], 19, apply_preset.bind(name))
		b.custom_minimum_size = Vector2(170, 38)

	note_label = _text(self, "", 17, Color(0.75, 1.0, 0.9))
	_place(note_label, 548, 814, 760, 70)
	note_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	back_button = hud._button(self, "もどる (ESC)", 26, func() -> void: game.open_motion(false))
	_place(back_button, 1316, 832, 260, 52)


func _column(x: float, y: float) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	add_child(v)
	_place(v, x, y, 500, 400)
	return v


func _row(parent: VBoxContainer, spec: Array, into: Array) -> void:
	if spec[0] == "head":
		var h := _text(parent, spec[1], 20, Color(1.0, 0.95, 0.75))
		h.custom_minimum_size = Vector2(0, 28)
		return
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	parent.add_child(box)
	var nm := _text(box, spec[0], 18)
	nm.custom_minimum_size = Vector2(160, 28)
	var s := HSlider.new()
	s.min_value = spec[3]
	s.max_value = spec[4]
	s.step = spec[5]
	s.custom_minimum_size = Vector2(196, 28)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.add_child(s)
	# 数を直接打ち込める欄 (スライダーと同じ範囲・きざみ。打ち込むとスライダーも動く)
	var val := SpinBox.new()
	val.min_value = spec[3]
	val.max_value = spec[4]
	val.step = spec[5]
	val.suffix = "°" if spec[6] else ""
	val.custom_minimum_size = Vector2(116, 28)
	val.get_line_edit().add_theme_font_size_override("font_size", 17)
	val.value_changed.connect(func(v: float) -> void:
		if not is_equal_approx(s.value, v):
			s.value = v)
	box.add_child(val)
	var row := {"spec": spec, "slider": s, "value": val, "name": nm}
	into.append(row)
	s.value_changed.connect(_on_slider.bind(row))


# ---- 開く・閉じる ----

func motion() -> Dictionary:
	return game.player.motion


func open() -> void:
	t = 0.0
	walk_t = 0.0
	dirty = 0.0
	_sync_doll()
	refresh()


func close() -> void:
	flush()


# まだ保存していない変更を保存する
func flush() -> void:
	if dirty > 0.0:
		dirty = 0.0
		game.save_motion()


func _changed() -> void:
	dirty = SAVE_DELAY


func _change_skin() -> void:
	flush()
	game.cycle_skin()


func show_kind(k: String) -> void:
	kind = k
	if joint == "body" and kind != "struggle":
		joint = "arm_r"
	refresh()


func show_joint(j: String) -> void:
	joint = j
	if j == "body":
		kind = "struggle"
		spin = true
	refresh()


# ---- 値の表示と変更 ----

func _shown(row: Dictionary, e: Dictionary) -> float:
	var spec: Array = row["spec"]
	var field: String = spec[1]
	var axis: int = spec[2]
	var v: float
	if field == "body":
		v = (motion()["body"] as Vector3)[axis]
	elif axis >= 0:
		v = (e[field] as Vector3)[axis]
	else:
		v = e[field]
	if spec[6]:
		v = rad_to_deg(v)
		if field == "phase":
			v = fposmod(v, 360.0)
	return v


func _show_value(row: Dictionary, v: float) -> void:
	var spec: Array = row["spec"]
	var box: SpinBox = row["value"]
	var s: HSlider = row["slider"]
	box.max_value = s.max_value
	box.min_value = s.min_value
	box.set_value_no_signal(roundf(v) if spec[6] else snappedf(v, 0.1))


func refresh() -> void:
	if game == null or col_a == null:
		return
	for k in kind_buttons:
		(kind_buttons[k] as Button).set_pressed_no_signal(k == kind)
	for j in joint_buttons:
		var b: Button = joint_buttons[j]
		b.set_pressed_no_signal(j == joint)
		b.disabled = j == "body" and kind != "struggle"
		b.modulate = Color(1, 1, 1) if j == "body" or game.player.joint_driven(j) else Color(0.7, 0.7, 0.8, 0.75)
	var is_body := joint == "body"
	col_a.visible = not is_body
	col_b.visible = not is_body and kind in Motion.PUSH_KINDS
	col_body.visible = is_body
	hint_label.visible = not is_body and not (kind in Motion.PUSH_KINDS)
	hint_label.text = tr("待機: 立ち止まっているときの動き。\n基本の向き = いつもの姿勢。揺れの幅 = そこから動く大きさ。") if kind == "idle" \
		else (tr("横歩き: 泡壁の細道 (両側が泡の壁の狭い通路) を横に進むときの動き。\n手は前の膜についたまま、足を片方ずつ横へ送ります。\n速さは足どりに対する倍率です。左右のずれを半分 (180°) 変えると、交互に動きます。") if kind == "side" \
			else tr("歩き: 歩いている間の動き。速く歩くほど大きく揺れます。\n速さは足どりに対する倍率です (1 = 一歩で 1 回)。\n左右のずれを半分 (180°) 変えると、交互に動きます。"))
	mirror_box.visible = not is_body
	mirror_box.disabled = not Motion.MIRROR.has(joint)
	half_box.visible = not is_body
	var e: Dictionary = {} if is_body else motion()[kind][joint]
	if not is_body:
		half_box.set_pressed_no_signal(bool(e["half"]))
	for row in (body_sliders if is_body else sliders):
		var spec: Array = row["spec"]
		var s: HSlider = row["slider"]
		if not is_body and (not (kind in Motion.PUSH_KINDS) and spec[1] in ["push", "idle", "idle_freq"]):
			continue
		if spec[1] == "freq":
			# 歩きの速さは、足どりに対する倍率
			s.max_value = 4.0 if kind in Motion.GAIT_KINDS else Motion.FREQ_MAX
		if not is_body and spec[2] == 0:
			# 背骨と頭は上向きの関節なので、腕や足と前後の向きが逆になる
			(row["name"] as Label).text = "前後 (+で反る)" if joint in ["spine", "head"] else "前後"
		var v := _shown(row, e)
		s.set_value_no_signal(v)
		_show_value(row, v)
	amp_row.visible = kind != "idle"
	amp_label.text = "プレビューの歩く速さ" if kind in Motion.GAIT_KINDS else "プレビューの連打の勢い"
	amp_slider.set_value_no_signal(walk_amp if kind in Motion.GAIT_KINDS else struggle_amp)
	spin_box.visible = kind == "struggle"
	spin_box.set_pressed_no_signal(spin)
	_update_labels()


func _update_labels() -> void:
	var p = game.player
	var nm: String = tr(p.SkinLoader.display_name(p.skin_path))
	var changed := "" if Motion.is_standard(motion()) else "  " + tr("(変更あり)")
	model_label.text = tr("モデル: %s  (動きはモデルごとに保存されます)") % nm + changed
	var missing: Array = Motion.JOINTS.filter(func(j: String) -> bool: return not p.joint_driven(j))
	if missing.is_empty():
		note_label.text = "このモデルは、10か所の関節をぜんぶ動かせます。"
	elif p.skin_path == "":
		note_label.text = "標準の体には、ひじ・ひざ・背骨・頭の関節がありません (腕と足だけ動きます)。"
	else:
		var names: Array = missing.map(func(j: String) -> String: return tr(Motion.JOINT_NAMES[j]))
		note_label.text = tr("このモデルで見つからなかった関節 (動かしても変わりません): %s") % p.Lang.join(names)


func _on_slider(value: float, row: Dictionary) -> void:
	var spec: Array = row["spec"]
	var field: String = spec[1]
	var axis: int = spec[2]
	_show_value(row, value)
	var v := deg_to_rad(value) if spec[6] else value
	var m := motion()
	if field == "body":
		var b: Vector3 = m["body"]
		b[axis] = v
		m["body"] = b
		_changed()
		_update_labels()
		return
	var e: Dictionary = m[kind][joint]
	var other = m[kind][Motion.MIRROR[joint]] if mirror and Motion.MIRROR.has(joint) else null
	if axis >= 0:
		var vec: Vector3 = e[field]
		var old := vec[axis]
		vec[axis] = v
		e[field] = vec
		if other != null:
			var ov: Vector3 = other[field]
			ov[axis] = Motion.mirror_value(old, ov[axis], v, axis)
			other[field] = ov
	else:
		e[field] = v
		# 速さは左右そろえる。ずれは左右で別 (交互に動くか、そろって動くかを決めるので)
		if other != null and field != "phase":
			other[field] = v
	_changed()
	_update_labels()


func _on_half(on: bool) -> void:
	if joint == "body":
		return
	var m := motion()
	m[kind][joint]["half"] = on
	if mirror and Motion.MIRROR.has(joint):
		m[kind][Motion.MIRROR[joint]]["half"] = on
	_changed()
	_update_labels()


func reset_joint() -> void:
	var std := Motion.defaults()
	var m := motion()
	if joint == "body":
		m["body"] = std["body"]
	else:
		m[kind][joint] = std[kind][joint]
		if mirror and Motion.MIRROR.has(joint):
			m[kind][Motion.MIRROR[joint]] = std[kind][Motion.MIRROR[joint]]
	_changed()
	refresh()


func reset_kind() -> void:
	apply_preset("standard")


func reset_all() -> void:
	var std := Motion.defaults()
	var m := motion()
	for k in std:
		m[k] = std[k]
	_changed()
	refresh()


func apply_preset(name: String) -> void:
	var m := motion()
	m[kind] = Motion.preset(kind, name)
	if kind == "struggle":
		var spd: float = {"calm": 0.6, "big": 1.3, "limp": 0.35}.get(name, 1.0)
		m["body"] = Motion.BODY_STD * Vector3(1.0, spd, 1.0)
	_changed()
	refresh()


# ---- プレビュー ----

func _on_preview_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			dragging = event.pressed
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			cam_dist = maxf(1.6, cam_dist * 0.9)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			cam_dist = minf(6.0, cam_dist / 0.9)
	elif event is InputEventMouseMotion and dragging:
		cam_yaw -= event.relative.x * 0.012


# プレビュー用の人形 (ゲーム中のプレイヤーと同じ作りで、動かすだけ)
func _sync_doll() -> void:
	if doll == null:
		doll = PlayerScript.new()
		viewport.add_child(doll)
		doll.setup_as_doll()
		cam.make_current()
		doll_skin = ""
	var want: String = game.player.skin_path
	if want != doll_skin:
		doll_skin = want
		doll.apply_skin(want)


func _process(delta: float) -> void:
	if game == null or not is_visible_in_tree():
		dragging = false
		return
	if dirty > 0.0:
		dirty -= delta
		if dirty <= 0.0:
			dirty = 0.0
			game.save_motion()
	var skin_changed: bool = doll_skin != game.player.skin_path
	_sync_doll()
	if skin_changed:
		refresh()
	t += delta
	walk_t += delta * PlayerScript.SPEED * walk_amp * (Motion.SIDE_STRIDE if kind == "side" else 1.9)
	doll.motion = motion()
	var when := walk_t if kind in Motion.GAIT_KINDS else t
	var amp := walk_amp if kind in Motion.GAIT_KINDS else (struggle_amp if kind in Motion.PUSH_KINDS else 1.0)
	doll.preview_pose(kind, when, amp, spin)
	var center := Vector3(0, 0.92, 0)
	cam.position = center + Vector3(sin(cam_yaw) * cam_dist, 0.25, -cos(cam_yaw) * cam_dist)
	cam.look_at(center)
