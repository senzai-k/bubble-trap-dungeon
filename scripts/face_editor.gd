extends Control
# オプションの「表情の設定」画面。左にいまのキャラクターの顔のプレビュー、右で場面ごとに表情の強さを変える。
#  変えた値はすぐ player.face_set に反映され、モデルごとに保存される (face_book.gd)。
#  画面の枠 (背景) は hud.gd の _screen("face")。この Control はその上に乗せる。

const FX = preload("res://scripts/fx.gd")
const SharePanel = preload("res://scripts/share_panel.gd")
const FaceBook = preload("res://scripts/face_book.gd")
const FaceRig = preload("res://scripts/face_rig.gd")
const PlayerScript = preload("res://scripts/player.gd")

const SAVE_DELAY := 0.6
const VIEWS := [["正面", 0.0], ["ななめ", 0.45], ["横", PI * 0.5]]
# 一覧の絞り込み [ボタンの名前, 分類 (0 ぜんぶ / -1 使っているもの)]
const FILTERS := [["ぜんぶ", 0], ["目", 2], ["眉", 1], ["口", 3], ["その他", 4], ["使用中", -1]]
const NEAR := 0.9           # 顔を見るときのカメラの距離
const WIDE := 3.6           # 全身を見るときの距離

var game
var hud
var situation := "normal"
var filter := 0
var words := ""
var dirty := 0.0
var cam_yaw := 0.0
var cam_dist := NEAR
var dragging := false
var shown_skin := "?"

var viewport: SubViewport
var cam: Camera3D
var doll: Node3D = null
var doll_skin := "?"

var model_label: Label
var note_label: Label
var empty_label: Label
var sit_buttons: Dictionary = {}
var filter_buttons: Array = []
var own_box: CheckBox
var blink_box: CheckBox
var search: LineEdit
var scroll: ScrollContainer
var grid: GridContainer
var rows: Array = []        # {name, box, slider, value}
var back_button: Button
var share: Control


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


func _check(text: String, on_toggle: Callable) -> CheckBox:
	var b := CheckBox.new()
	b.text = text
	b.add_theme_font_size_override("font_size", 19)
	b.toggled.connect(on_toggle)
	return b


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
	env.ambient_light_color = Color(0.86, 0.86, 0.96)
	env.ambient_light_energy = 0.8
	var we := WorldEnvironment.new()
	we.environment = env
	viewport.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.5, PI * 0.85, 0)
	sun.light_energy = 0.8
	viewport.add_child(sun)
	cam = Camera3D.new()
	cam.fov = 32.0
	cam.near = 0.02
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
	var wide: Button = hud._button(views, "全身", 18, func() -> void: cam_dist = NEAR if cam_dist > 2.0 else WIDE)
	wide.custom_minimum_size = Vector2(108, 36)
	var tip := _text(self, "ドラッグで回転 / ホイールでズーム", 16, Color(0.8, 0.88, 1.0))
	_place(tip, 24, 764, 500, 24)
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var skin_btn: Button = hud._button(self, "キャラクター変更", 20, _change_skin)
	_place(skin_btn, 144, 800, 260, 42)


func _build_controls() -> void:
	model_label = _text(self, "", 21, Color(1.0, 0.85, 0.95))
	_place(model_label, 24, 76, 1500, 30)
	model_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED

	var sits := HBoxContainer.new()
	sits.add_theme_constant_override("separation", 8)
	add_child(sits)
	_place(sits, 548, 112, 1030, 44)
	# 2 段め: 状態異常のときの表情 (専用の表があるときだけ使われる)
	var sits2 := HBoxContainer.new()
	sits2.add_theme_constant_override("separation", 8)
	add_child(sits2)
	_place(sits2, 548, 158, 1030, 44)
	var tag := _text(sits2, "状態異常のとき:", 17, Color(0.8, 0.88, 1.0))
	tag.custom_minimum_size = Vector2(130, 42)
	tag.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	for s in FaceBook.SITUATIONS:
		var row: Control = sits2 if FaceBook.OVERLAYS.has(s) else sits
		var b: Button = hud._button(row, FaceBook.NAMES[s], 17, show_situation.bind(s))
		b.custom_minimum_size = Vector2(172 if s == "over" or s == "doze" else 135, 42)
		b.toggle_mode = true
		b.clip_text = true
		sit_buttons[s] = b

	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 30)
	add_child(line)
	_place(line, 548, 208, 1030, 34)
	own_box = _check("この場面だけの表情にする", _on_own)
	line.add_child(own_box)
	blink_box = _check("まばたきする", func(on: bool) -> void:
		game.player.face_set["blink"] = on
		_changed())
	line.add_child(blink_box)

	var fl := HBoxContainer.new()
	fl.add_theme_constant_override("separation", 8)
	add_child(fl)
	_place(fl, 548, 248, 1030, 40)
	for f in FILTERS:
		var code: int = f[1]
		var b: Button = hud._button(fl, f[0], 18, show_filter.bind(code))
		b.custom_minimum_size = Vector2(106, 36)
		b.toggle_mode = true
		filter_buttons.append([b, code])
	search = LineEdit.new()
	search.placeholder_text = "名前でさがす"
	search.custom_minimum_size = Vector2(260, 36)
	search.add_theme_font_size_override("font_size", 18)
	search.add_theme_font_override("font", FX.ui_font())
	search.text_changed.connect(func(s: String) -> void:
		words = s.strip_edges()
		_apply_filter())
	fl.add_child(search)

	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	_place(scroll, 548, 296, 1030, 430)
	grid = GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 4)
	scroll.add_child(grid)
	empty_label = _text(self, "", 22, Color(1.0, 0.95, 0.8))
	_place(empty_label, 580, 300, 960, 300)
	empty_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	var resets := HBoxContainer.new()
	resets.add_theme_constant_override("separation", 12)
	add_child(resets)
	_place(resets, 548, 736, 1030, 42)
	for pair in [["この場面の表情をぜんぶ 0 にする", reset_situation], ["このキャラクターの表情の設定を消す", reset_all]]:
		var b: Button = hud._button(resets, pair[0], 19, pair[1])
		b.custom_minimum_size = Vector2(400, 40)

	note_label = _text(self, "", 17, Color(0.75, 1.0, 0.9))
	_place(note_label, 548, 790, 740, 90)
	note_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	back_button = hud._button(self, "もどる (ESC)", 26, func() -> void: game.open_face(false))
	_place(back_button, 1316, 832, 260, 52)
	# 設定の共有 (ほかのモデルからコピー / コード / ファイル)
	var share_btn: Button = hud._button(self, "設定の共有…", 20, func() -> void: share.open_for("face"))
	_place(share_btn, 1316, 782, 260, 42)
	share = SharePanel.new()
	share.game = game
	share.hud = hud
	share.on_applied = refresh
	add_child(share)


# いまのキャラクターの表情の一覧を作り直す
func _build_rows() -> void:
	for r in rows:
		(r["box"] as Node).queue_free()
	rows.clear()
	var face: RefCounted = game.player.face
	if face == null:
		return
	# 目 → 眉 → 口 → その他 の順に並べる
	var names: Array = []
	for g in [FaceRig.GROUP_EYE, FaceRig.GROUP_BROW, FaceRig.GROUP_MOUTH, FaceRig.GROUP_OTHER]:
		for n in face.names():
			if face.group_of(n) == g:
				names.append(n)
	for nm in names:
		var box := HBoxContainer.new()
		box.add_theme_constant_override("separation", 8)
		grid.add_child(box)
		var label := _text(box, "", 17)
		# モデルに入っている名前は、翻訳しないでそのまま出す
		label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		label.text = nm
		label.clip_text = true
		label.custom_minimum_size = Vector2(176, 28)
		label.tooltip_text = nm
		var s := HSlider.new()
		s.min_value = 0.0
		s.max_value = 1.0
		s.step = 0.05
		s.custom_minimum_size = Vector2(246, 28)
		s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		s.scrollable = false     # ホイールは一覧のスクロールに使う
		box.add_child(s)
		var val := _text(box, "0", 17, Color(0.75, 1.0, 0.9))
		val.custom_minimum_size = Vector2(46, 28)
		val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		var row := {"name": nm, "box": box, "slider": s, "value": val}
		rows.append(row)
		s.value_changed.connect(_on_slider.bind(row))


# ---- 開く・閉じる ----

func open() -> void:
	shown_skin = "?"
	dirty = 0.0
	cam_yaw = 0.0
	cam_dist = NEAR
	_sync_doll()
	refresh()


func close() -> void:
	flush()


func flush() -> void:
	if dirty > 0.0:
		dirty = 0.0
		FaceBook.save_book()


func _changed() -> void:
	dirty = SAVE_DELAY
	game.player.face_ready()


func _change_skin() -> void:
	flush()
	game.cycle_skin()


# ---- 表示 ----

func _sets() -> Dictionary:
	var e: Dictionary = game.player.face_set
	if not e.has("sets"):
		e["sets"] = {}
	return e["sets"]


# この場面に、専用の表があるか (「ふだん」はいつも自分の表)
func has_own() -> bool:
	return situation == "normal" or (game.player.face != null and _sets().has(situation))


# いま画面に出す値
func current() -> Dictionary:
	if game.player.face == null:
		return {}
	return FaceBook.weights_for(game.player.face_set, situation)


func show_situation(s: String) -> void:
	situation = s
	refresh()


func show_filter(code: int) -> void:
	filter = code
	refresh()


func refresh() -> void:
	if game == null or grid == null:
		return
	var p = game.player
	if shown_skin != p.skin_path:
		shown_skin = p.skin_path
		_build_rows()
	var face: RefCounted = p.face
	model_label.text = tr("モデル: %s  (表情はモデルごとに保存されます)") % tr(p.SkinLoader.display_name(p.skin_path))
	for s in sit_buttons:
		var b: Button = sit_buttons[s]
		b.set_pressed_no_signal(s == situation)
		b.modulate = Color(1, 1, 1) if face != null and (s == "normal" or _sets().has(s)) else Color(0.78, 0.78, 0.86, 0.85)
	for pair in filter_buttons:
		(pair[0] as Button).set_pressed_no_signal(pair[1] == filter)
	own_box.visible = situation != "normal" and face != null
	own_box.set_pressed_no_signal(face != null and has_own())
	blink_box.visible = face != null and face.blink_name() != ""
	blink_box.set_pressed_no_signal(bool(p.face_set.get("blink", true)))
	var now := current()
	for r in rows:
		var v := float(now.get(r["name"], 0.0))
		var sl: HSlider = r["slider"]
		sl.set_value_no_signal(v)
		sl.editable = has_own()
		(r["value"] as Label).text = str(roundi(v * 100.0))
	empty_label.visible = face == null
	scroll.visible = face != null
	if face == null:
		if p.skin_path == "":
			empty_label.text = "標準の体には顔の表情がありません。\n「キャラクター変更」で、表情の入ったモデルを選んでください (MMD の .pmx のモーフ、VRM の表情、glb のシェイプキー)。"
		else:
			empty_label.text = "このモデルには、動かせる表情が見つかりませんでした。\n(MMD の .pmx は頂点・材質・グループのモーフ、VRM は表情、glb はシェイプキーが使えます)"
		note_label.text = ""
	elif not has_own() and FaceBook.OVERLAYS.has(situation):
		note_label.text = tr("専用の表情がないあいだは、そのときの場面 (泡がついた・泡の中など) の表情のままです。この状態になったときだけ変えるときは、上の「この場面だけの表情にする」を入れてください。")
	elif not has_own():
		var from: String = FaceBook.FALLBACK[situation]
		while from != "normal" and not _sets().has(from):
			from = FaceBook.FALLBACK[from]
		note_label.text = tr("いまは「%s」と同じ表情です。この場面だけ変えるときは、上の「この場面だけの表情にする」を入れてください。") % tr(FaceBook.NAMES[from])
	else:
		note_label.text = tr("表情 %d 種類。数字は強さ (0〜100)。いくつでも重ねられます。変えた表情は、ゲーム中のその場面で使われます。") % rows.size()
	_apply_filter()


func _apply_filter() -> void:
	var face: RefCounted = game.player.face
	if face == null:
		return
	var now := current()
	for r in rows:
		var nm: String = r["name"]
		var show := true
		if filter > 0:
			show = face.group_of(nm) == filter
		elif filter < 0:
			show = float(now.get(nm, 0.0)) > 0.001
		if words != "":
			show = show and nm.to_lower().contains(words.to_lower())
		(r["box"] as Control).visible = show


# ---- 値の変更 ----

func _on_slider(value: float, row: Dictionary) -> void:
	(row["value"] as Label).text = str(roundi(value * 100.0))
	set_value(row["name"], value)


# この場面の表情を 1 つ変える (テストからも呼ぶ)
func set_value(nm: String, value: float) -> void:
	if game.player.face == null or not has_own():
		return
	var sets := _sets()
	if not sets.has(situation):
		sets[situation] = {}
	if value <= 0.001:
		(sets[situation] as Dictionary).erase(nm)
	else:
		sets[situation][nm] = clampf(value, 0.0, 1.0)
	_changed()


func _on_own(on: bool) -> void:
	if game.player.face == null or situation == "normal":
		return
	var sets := _sets()
	if on:
		# いま使っている表情を写してから、変えられるようにする
		sets[situation] = FaceBook.weights_for(game.player.face_set, situation).duplicate()
	else:
		sets.erase(situation)
	_changed()
	refresh()


func reset_situation() -> void:
	if game.player.face == null:
		return
	_sets()[situation] = {}
	_changed()
	refresh()


func reset_all() -> void:
	if game.player.face == null:
		return
	_sets().clear()
	game.player.face_set["blink"] = true
	_changed()
	refresh()


# ---- プレビュー ----

func _on_preview_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			dragging = event.pressed
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			cam_dist = maxf(0.45, cam_dist * 0.9)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			cam_dist = minf(5.0, cam_dist / 0.9)
	elif event is InputEventMouseMotion and dragging:
		cam_yaw -= event.relative.x * 0.012


func _sync_doll() -> void:
	if doll == null:
		doll = PlayerScript.new()
		viewport.add_child(doll)
		doll.setup_as_doll()
		cam.make_current()
		doll_skin = ""
		doll.preview_pose("idle", 0.0, 1.0, false)
	var want: String = game.player.skin_path
	if want != doll_skin:
		doll_skin = want
		doll.apply_skin(want)
		# プレビューは、どの表情を動かしても引っかからないように、はじめにまとめて用意する
		if doll.face != null:
			doll.face.prepare(doll.face.names())


# 顔の高さ (頭のボーンがあれば、その少し上)
func _face_center() -> Vector3:
	if doll.skin_sk != null:
		for r in doll.skin_rig:
			if r["limb"] == "head":
				var at: Vector3 = doll.SkinLoader.xf_to(doll, doll.skin_sk) * doll.skin_sk.get_bone_global_rest(int(r["bone"])).origin
				return Vector3(0, clampf(at.y + 0.13, 0.9, 1.6), 0)
	return Vector3(0, 1.45, 0)


func _process(delta: float) -> void:
	if game == null or not is_visible_in_tree():
		dragging = false
		return
	if dirty > 0.0:
		dirty -= delta
		if dirty <= 0.0:
			dirty = 0.0
			FaceBook.save_book()
	var skin_changed: bool = shown_skin != game.player.skin_path
	_sync_doll()
	if skin_changed:
		refresh()
	if doll.face != null:
		var want := current()
		if doll.face.weights.hash() != want.hash():
			doll.set_face_now(want)
	var center := _face_center()
	if cam_dist > 2.0:
		center = Vector3(0, 0.92, 0)
	cam.position = center + Vector3(sin(cam_yaw) * cam_dist, 0.0, -cos(cam_yaw) * cam_dist)
	cam.look_at(center)
