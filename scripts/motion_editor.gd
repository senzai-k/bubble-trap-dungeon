extends Control
# オプションの「モーションの設定」画面。左にいまのキャラクターのプレビュー、右で関節ごとの数値を変える。
#  変えた値はすぐゲーム中のキャラクター (player.motion) に反映され、モデルごとに保存される (motion.gd)。
#  画面の枠 (背景) は hud.gd の _screen("motion")。この Control はその上に乗せる。

const FX = preload("res://scripts/fx.gd")
const PitTentacle = preload("res://scripts/pit_tentacle.gd")
const PlantFigure = preload("res://scripts/plant_figure.gd")
const PlantSkin = preload("res://scripts/plant_skin.gd")
const Clips = preload("res://scripts/clips.gd")
const SkinLoader = preload("res://scripts/skin_loader.gd")
const SharePanel = preload("res://scripts/share_panel.gd")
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
# 触手の当て方 (オクトパス・アルラウネの触手が、体のどこに当たるか)。スライダーの値は motion["tentacle"] の値そのまま (cm / %)
#  番号 0〜1 は巻きつき。2〜5 は手足をつかむ触手で、上のボタンで選んだ 1 本 (右腕・左腕・右足・左足) の値
const TENT_ROWS := [
	["head", "体にまきつく触手"],
	["巻きつく高さ (cm)", "tent", 0, -60, 60, 1, false],
	["巻きつく輪の大きさ (%)", "tent", 1, 50, 170, 1, false],
]
const TENT_LIMB_ROWS := [
	["つかむ位置 (%)", "tent", 2, 0, 130, 1, false],
	["左右 (cm。+ で右)", "tent", 3, -80, 80, 1, false],
	["高さ (cm。+ で上)", "tent", 4, -80, 80, 1, false],
	["前後 (cm。+ で前)", "tent", 5, -80, 80, 1, false],
]
# スキンの中心位置 (cm) と大きさ (%)。スライダーの値は motion["center"] の値そのまま (番号 3 は大きさ)
const CENTER_ROWS := [
	["head", "モデルの中心と大きさ (モデルだけを変える)"],
	["大きさ (%)", "center", 3, 5, 500, 1, false],
	["左右 (cm。+ で右)", "center", 0, -600, 600, 1, false],
	["前後 (cm。+ で前)", "center", 2, -600, 600, 1, false],
	["高さ (cm。+ で上)", "center", 1, -600, 600, 1, false],
]
# アルラウネに使うときの、モデルと下半身の花。値はタイムラインの動きの "plant" と同じもの (番号は PLANT_KEYS)
const PLANT_KEYS := ["flower", "fy", "fz", "scale", "y"]
const PLANT_ROWS := [
	["head", "アルラウネの花"],
	["花の大きさ (%)", "plant", 0, 30, 300, 1, false],
	["花の高さ (cm)", "plant", 1, -300, 300, 1, false],
	["花の前後 (cm)", "plant", 2, -300, 300, 1, false],
	["head", "花の上のモデル"],
	["モデルの大きさ (%)", "plant", 3, 30, 300, 1, false],
	["モデルの高さ (cm)", "plant", 4, -300, 300, 1, false],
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
var col_tent: VBoxContainer
var tent_sliders: Array = []
var tent_limb := 0            # 調整中の触手 (0 右腕 / 1 左腕 / 2 右足 / 3 左足)
var tent_limb_buttons: Array = []
var col_center: VBoxContainer
var center_sliders: Array = []
var show_props := true        # 泡・触手を見せるか (挟まれ・大の字・もがきのプレビュー)
var props_box: CheckBox
var props_root: Node3D
var props_kind := ""
var prop_membranes: Array = []
var prop_tentacles: Array = []
var rainbow := true           # 大の字の触手の見た目: true = タコの虹色の触手 / false = アルラウネのツタ
var rainbow_box: CheckBox
var tent_vine := false        # いま作ってある触手がツタか
var size_label: Label         # モデルの中心: いまの身長とおすすめ
var rec_button: Button
var col_plant: VBoxContainer
var plant_sliders: Array = []
var plant_rig: Dictionary = {}
var plant_open := false       # 花を開いた形で見る
var plant_open_box: CheckBox
var plant_set: Dictionary = {}     # 編集中のモデル (アルラウネ用) の組
var plant_set_key := ""
var plant_dirty := 0.0
var plant_view := false       # いまプレビューが「花の上」になっているか
var cam_before := 4.2
var axis_line: MeshInstance3D
var amp_row: HBoxContainer
var amp_label: Label
var amp_slider: HSlider
var spin_box: CheckBox
var back_button: Button
var share: Control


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
	# 体の中心 (ここにモデルの中心が合う)。中心がずれたモデルを合わせる目安
	var axis_mat := FX.mat(Color(1.0, 0.9, 0.4, 0.5), 0.3, 0.0, 0.8)
	axis_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	axis_line = FX.mesh(viewport, FX.cyl(0.006, 0.006, 2.2, 6), axis_mat, Vector3(0, 1.1, 0))
	var plant_stage := Node3D.new()
	viewport.add_child(plant_stage)
	plant_rig = PlantFigure.build(plant_stage)
	(plant_rig["upper"] as Node3D).visible = false
	(plant_rig["root"] as Node3D).visible = false
	props_root = Node3D.new()
	viewport.add_child(props_root)
	cam = Camera3D.new()
	cam.fov = 40.0
	cam.near = 0.03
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
	props_box = CheckBox.new()
	props_box.text = "シャボン玉・触手を表示 (挟まれ・大の字・もがき)"
	props_box.button_pressed = show_props
	props_box.add_theme_font_size_override("font_size", 17)
	props_box.toggled.connect(func(on: bool) -> void: show_props = on)
	add_child(props_box)
	_place(props_box, 24, 864, 500, 30)
	rainbow_box = CheckBox.new()
	rainbow_box.text = "虹色のタコの触手 (外すとツタ)"
	rainbow_box.button_pressed = rainbow
	rainbow_box.add_theme_font_size_override("font_size", 17)
	rainbow_box.toggled.connect(func(on: bool) -> void: rainbow = on)
	rainbow_box.visible = false
	add_child(rainbow_box)
	_place(rainbow_box, 24, 832, 300, 30)


func _build_controls() -> void:
	model_label = _text(self, "", 21, Color(1.0, 0.85, 0.95))
	_place(model_label, 24, 78, 1100, 30)

	var kinds := HBoxContainer.new()
	kinds.add_theme_constant_override("separation", 12)
	add_child(kinds)
	_place(kinds, 548, 112, 750, 44)
	for k in Motion.KINDS:
		var b: Button = hud._button(kinds, Motion.KIND_NAMES[k], 22, show_kind.bind(k))
		b.custom_minimum_size = Vector2(112, 42)
		b.toggle_mode = true
		kind_buttons[k] = b
	var skin_btn: Button = hud._button(self, "キャラクター変更", 20, _change_skin)
	_place(skin_btn, 1316, 112, 260, 42)

	var grid := GridContainer.new()
	grid.columns = 7
	grid.add_theme_constant_override("h_separation", 7)
	grid.add_theme_constant_override("v_separation", 8)
	add_child(grid)
	_place(grid, 548, 168, 1028, 90)
	for j in ["arm_r", "arm_l", "elbow_r", "elbow_l", "spine", "body", "center", "leg_r", "leg_l", "knee_r", "knee_l", "head", "tentacle", "flower"]:
		var title: String = Motion.JOINT_NAMES.get(j, {"tentacle": "触手の当て方", "center": "モデルの中心", "flower": "アルラウネの花"}.get(j, "全身の回り方"))
		var b: Button = hud._button(grid, title, 16, show_joint.bind(j))
		b.custom_minimum_size = Vector2(130, 38)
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
	col_tent = _column(548, 308)
	col_center = _column(548, 308)
	for spec in ROWS_A:
		_row(col_a, spec, sliders)
	for spec in ROWS_B:
		_row(col_b, spec, sliders)
	for spec in BODY_ROWS:
		_row(col_body, spec, body_sliders)
	for spec in TENT_ROWS:
		_row(col_tent, spec, tent_sliders)
	var th := _text(col_tent, "手足をつかむ触手 (1 本ずつ)", 20, Color(1.0, 0.95, 0.75))
	th.custom_minimum_size = Vector2(0, 28)
	var pick := HBoxContainer.new()
	pick.add_theme_constant_override("separation", 8)
	col_tent.add_child(pick)
	for i in 4:
		var lb: Button = hud._button(pick, ["右腕", "左腕", "右足", "左足"][i], 17, show_tent_limb.bind(i))
		lb.custom_minimum_size = Vector2(112, 36)
		lb.toggle_mode = true
		tent_limb_buttons.append(lb)
	for spec in TENT_LIMB_ROWS:
		_row(col_tent, spec, tent_sliders)
	for spec in CENTER_ROWS:
		_row(col_center, spec, center_sliders)
	size_label = _text(col_center, "", 18, Color(0.75, 1.0, 0.9))
	rec_button = hud._button(col_center, "おすすめの大きさと中心にする", 19, apply_recommend)
	rec_button.custom_minimum_size = Vector2(360, 40)
	col_plant = _column(548, 308)
	for spec in PLANT_ROWS:
		_row(col_plant, spec, plant_sliders)
	plant_open_box = CheckBox.new()
	plant_open_box.text = "花を開く (むき出しのときの形)"
	plant_open_box.add_theme_font_size_override("font_size", 19)
	plant_open_box.toggled.connect(func(on: bool) -> void: plant_open = on)
	col_plant.add_child(plant_open_box)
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
	# 設定の共有 (ほかのモデルからコピー / コード / ファイル)
	var share_btn: Button = hud._button(self, "設定の共有…", 18, func() -> void: share.open_for("motion"))
	_place(share_btn, 340, 826, 190, 34)
	share = SharePanel.new()
	share.game = game
	share.hud = hud
	share.on_applied = refresh
	add_child(share)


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
	_flush_plant()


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
	_flush_plant()
	joint = j
	if j == "tentacle" and not (kind in ["squeeze", "spread"]):
		kind = "spread"          # 触手が見える姿勢にする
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
		b.modulate = Color(1, 1, 1) if j in ["body", "tentacle", "center", "flower"] or game.player.joint_driven(j) else Color(0.7, 0.7, 0.8, 0.75)
	var is_body := joint == "body"
	var is_tent := joint == "tentacle"
	var is_center := joint == "center"
	var is_flower := joint == "flower"
	var is_joint := not is_body and not is_tent and not is_center and not is_flower
	col_plant.visible = is_flower
	col_a.visible = is_joint
	col_b.visible = is_joint and kind in Motion.PUSH_KINDS
	col_body.visible = is_body
	col_tent.visible = is_tent
	col_center.visible = is_center
	hint_label.visible = is_tent or is_center or is_flower or (is_joint and not (kind in Motion.PUSH_KINDS))
	if is_flower:
		var key := _plant_key()
		hint_label.text = tr("アルラウネに使うモデル: %s\n下半身の花の大きさと位置、花の上のモデルの大きさと高さを決めます。タイムラインの動きの「アルラウネのモデル」と同じ値です。\nアルラウネに使うモデルは「キャラクターの一覧」で選びます。") % (key if key != "" else tr("(なし)"))
	elif is_center:
		hint_label.text = tr("モデルの中心が体の真ん中からずれているときに、モデルだけを動かして合わせます。
プレビューの黄色い線が、ゲームでの体の中心 (当たり・泡・触手の中心) です。
大きさと位置を変えると、泡や触手との位置もそろいます (泡の大きさは変わりません)。モデルごとに保存されます。")
	elif is_tent:
		hint_label.text = tr("体にまきつく触手の高さと輪の大きさ、大の字のときに手足をつかむ触手の位置を決めます。
手足の触手は、右腕・左腕・右足・左足を 1 本ずつ動かせます。手足の動きとは別に、左右・高さ・前後へずらせます。
つかむ位置は、100% が手首・足首、小さいほど肩・つけ根に近づきます。")
	else:
		hint_label.text = tr("待機: 立ち止まっているときの動き。\n基本の向き = いつもの姿勢。揺れの幅 = そこから動く大きさ。") if kind == "idle" \
		else (tr("横歩き: 泡壁の細道 (両側が泡の壁の狭い通路) を横に進むときの動き。\n手は前の膜についたまま、足を片方ずつ横へ送ります。\n速さは足どりに対する倍率です。左右のずれを半分 (180°) 変えると、交互に動きます。") if kind == "side" \
			else tr("歩き: 歩いている間の動き。速く歩くほど大きく揺れます。\n速さは足どりに対する倍率です (1 = 一歩で 1 回)。\n左右のずれを半分 (180°) 変えると、交互に動きます。"))
	mirror_box.visible = is_joint
	mirror_box.disabled = not Motion.MIRROR.has(joint)
	half_box.visible = is_joint
	var e: Dictionary = {} if not is_joint else motion()[kind][joint]
	if is_joint:
		half_box.set_pressed_no_signal(bool(e["half"]))
	for row in center_sliders:
		var ck: String = _center_key(int(row["spec"][2]))
		var cv: float = float((motion().get("center", Motion.CENTER_STD) as Dictionary).get(ck, Motion.CENTER_STD[ck]))
		(row["slider"] as HSlider).set_value_no_signal(cv)
		(row["value"] as SpinBox).set_value_no_signal(cv)
	if is_center:
		_update_size_label()
	if is_flower:
		var pc := _plant_clips()
		for row in plant_sliders:
			var pv: float = roundf(float((pc.get("plant", Clips.plant_std()) as Dictionary)[PLANT_KEYS[int(row["spec"][2])]]) * 100.0)
			(row["slider"] as HSlider).set_value_no_signal(pv)
			(row["value"] as SpinBox).set_value_no_signal(pv)
			(row["slider"] as HSlider).editable = not pc.is_empty()
			(row["value"] as SpinBox).editable = not pc.is_empty()
		plant_open_box.set_pressed_no_signal(plant_open)
	for i in tent_limb_buttons.size():
		(tent_limb_buttons[i] as Button).set_pressed_no_signal(i == tent_limb)
	for row in tent_sliders:
		var tv: float = Motion.tent(motion(), _tent_key(int(row["spec"][2])))
		(row["slider"] as HSlider).set_value_no_signal(tv)
		(row["value"] as SpinBox).set_value_no_signal(tv)
	for row in ([] if (is_tent or is_center or is_flower) else (body_sliders if is_body else sliders)):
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
	if field == "center":
		if not (m.get("center") is Dictionary):
			m["center"] = Motion.CENTER_STD.duplicate()
		m["center"][_center_key(axis)] = value
		_changed()
		_update_labels()
		_update_size_label()
		return
	if field == "plant":
		var pc := _plant_clips()
		if not pc.is_empty():
			pc["plant"][PLANT_KEYS[axis]] = value / 100.0
			plant_dirty = SAVE_DELAY
		return
	if field == "tent":
		if not (m.get("tentacle") is Dictionary):
			m["tentacle"] = Motion.TENT_STD.duplicate()
		m["tentacle"][_tent_key(axis)] = value
		_changed()
		_update_labels()
		return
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
	if joint in ["body", "tentacle", "center", "flower"]:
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
	if joint == "flower":
		var pc := _plant_clips()
		if not pc.is_empty():
			pc["plant"] = Clips.plant_std()
			plant_dirty = SAVE_DELAY
		refresh()
		return
	if joint == "center":
		m["center"] = std["center"]
	elif joint == "tentacle":
		m["tentacle"] = std["tentacle"]
	elif joint == "body":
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
			cam_dist = maxf(0.45, cam_dist * 0.88)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			cam_dist = minf(9.0, cam_dist / 0.88)
	elif event is InputEventMouseMotion and dragging:
		cam_yaw -= event.relative.x * 0.012


# プレビュー用の人形 (ゲーム中のプレイヤーと同じ作りで、動かすだけ)
func _tent_key(axis: int) -> String:
	if axis < 2:
		return Motion.TENT_KEYS[axis]
	return Motion.TENT_LIMBS[tent_limb] + ["_pos", "_x", "_y", "_z"][axis - 2]


# 調整する触手を選ぶ。触手が見えるように、大の字の見本にする
func show_tent_limb(i: int) -> void:
	tent_limb = i
	if kind != "spread":
		kind = "spread"
	refresh()


func _center_key(axis: int) -> String:
	return "size" if axis == 3 else Motion.CENTER_KEYS[axis]


func _update_size_label() -> void:
	var p = game.player
	var info: Dictionary = p.skin_box_info()
	rec_button.disabled = info.is_empty()
	if info.is_empty():
		size_label.text = tr("標準の体は、大きさと中心を変える必要がありません。")
		return
	var rec: Dictionary = p.skin_recommend()
	size_label.text = tr("いまの身長: %d cm   おすすめ: %d cm (大きさ %d%%)") % [
		roundi(float(info["height"]) * Motion.skin_size(motion()) * 100.0), roundi(SkinLoader.TARGET_H * 100.0), int(rec.get("size", 100))]


# おすすめ: 身長をそろえて、足もとのまん中を体の中心に合わせる
func apply_recommend() -> void:
	var rec: Dictionary = game.player.skin_recommend()
	if rec.is_empty():
		return
	motion()["center"] = rec.duplicate()
	_changed()
	refresh()


# ---- アルラウネの花 ----

# アルラウネに使うモデル。決めていなければ、いまのキャラクター ("" = 標準の体。花の調整はできない)
func _plant_path() -> String:
	var path: String = game.plant_skin_path()
	return path if path != "" else game.player.skin_path


func _plant_key() -> String:
	var path := _plant_path()
	return "" if path == "" else Clips.key_of(path)


# 編集する組 (いまのキャラクターと同じモデルなら、同じものを使う)
func _plant_clips() -> Dictionary:
	var key := _plant_key()
	if key == "":
		return {}
	if key == Clips.key_of(game.player.skin_path):
		return game.player.clips
	if plant_set_key != key or plant_set.is_empty():
		plant_set_key = key
		plant_set = Clips.set_for(key)
	return plant_set


func _flush_plant() -> void:
	if plant_dirty <= 0.0:
		return
	plant_dirty = 0.0
	var pc := _plant_clips()
	if not pc.is_empty():
		game.save_clips(_plant_key(), pc)
	plant_set = {}


# プレビューを「花の上」の形にする / もどす
func _update_plant_view() -> void:
	var on := joint == "flower"
	if on != plant_view:
		plant_view = on
		if on:
			cam_before = cam_dist
			cam_dist = maxf(cam_dist, 8.0)
		else:
			cam_dist = cam_before
			doll.scale = Vector3.ONE
			doll.position = Vector3.ZERO
	(plant_rig["root"] as Node3D).visible = on
	axis_line.visible = not on
	if on:
		var pc := _plant_clips()
		var pl: Dictionary = pc["plant"] if not pc.is_empty() else Clips.plant_std()
		PlantSkin.place(doll, plant_rig, pl)
		PlantFigure.set_open(plant_rig, 1.0 if plant_open else 0.35)


func _sync_doll() -> void:
	if doll == null:
		doll = PlayerScript.new()
		viewport.add_child(doll)
		doll.setup_as_doll()
		cam.make_current()
		doll_skin = ""
	var want: String = _plant_path() if joint == "flower" else game.player.skin_path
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
	if plant_dirty > 0.0:
		plant_dirty -= delta
		if plant_dirty <= 0.0:
			plant_dirty = 0.01
			_flush_plant()
	var shown: String = _plant_path() if joint == "flower" else game.player.skin_path
	var skin_changed: bool = doll_skin != shown
	_sync_doll()
	if skin_changed:
		refresh()
	t += delta
	walk_t += delta * PlayerScript.SPEED * walk_amp * (Motion.SIDE_STRIDE if kind == "side" else 1.9)
	if doll_skin == game.player.skin_path:
		doll.motion = motion()
	var when := walk_t if kind in Motion.GAIT_KINDS else t
	var amp := walk_amp if kind in Motion.GAIT_KINDS else (struggle_amp if kind in Motion.PUSH_KINDS else 1.0)
	if joint == "flower":
		doll.preview_pose("idle", t, 1.0, false)
	else:
		doll.preview_pose(kind, when, amp, spin)
	_update_plant_view()
	doll.cap_bubble.visible = doll.cap_bubble.visible and show_props
	_update_props()
	var center := Vector3(0, 1.7 if joint == "flower" else 0.92, 0)
	cam.position = center + Vector3(sin(cam_yaw) * cam_dist, 0.25, -cos(cam_yaw) * cam_dist)
	cam.look_at(center)


# ---- 泡・触手の表示 (挟まれ = 手で押している膜 / 大の字 = 手足をつかむ触手 / もがき = 閉じ込めの泡) ----

# 大の字の触手の根もと (右手・左手・右足・左足)。ステージでは、まわりの穴から生える
const TENT_ROOTS := [Vector3(2.0, 0.0, 0.9), Vector3(-2.0, 0.0, 0.9), Vector3(1.5, 0.0, 1.4), Vector3(-1.5, 0.0, 1.4)]


func _update_props() -> void:
	var want_mem := show_props and kind == "squeeze" and joint != "flower"
	var want_ten := show_props and kind == "spread" and joint != "flower"
	rainbow_box.visible = kind == "spread" and joint != "flower"
	rainbow_box.disabled = not show_props
	if want_mem and prop_membranes.is_empty():
		for i in 2:
			var b := FX.bubble(1.0, Color(0.85, 0.95, 1.0), 0.4, 0.0)
			props_root.add_child(b)
			prop_membranes.append(b)
	# 触手は、ゲームのもの (pit_tentacle.gd) をそのまま使う
	if not prop_tentacles.is_empty() and tent_vine == rainbow:
		for old in prop_tentacles:
			(old as Node).queue_free()
		prop_tentacles.clear()
	if want_ten and prop_tentacles.is_empty():
		tent_vine = not rainbow
		for i in 4:
			var pt := PitTentacle.new()
			pt.preview = true
			pt.vine = tent_vine
			pt.position = TENT_ROOTS[i]
			props_root.add_child(pt)
			prop_tentacles.append(pt)
	for b in prop_membranes:
		(b as Node3D).visible = want_mem
	for pt2 in prop_tentacles:
		(pt2 as Node3D).visible = want_ten
	if want_mem:
		# 両手が押している、横から迫る膜 (手のあたりにへこむ)
		for i in 2:
			var g: Vector3 = doll.limb_grip(i)
			var m: Node3D = prop_membranes[i]
			var side := 1.0 if i == 0 else -1.0
			m.position = g + Vector3(0.12 * side, 0.0, 0.0)
			m.scale = Vector3(0.14, 1.0, 1.0)
	if want_ten:
		for i in 4:
			var pt3 = prop_tentacles[i]
			pt3.preview_motion = motion()
			pt3.preview_grip(doll.tent_grip(i), i, t)
