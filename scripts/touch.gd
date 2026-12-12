extends CanvasLayer
# スマホ (タッチ操作) で遊ぶときの、プレイ中の操作。指で操作する端末でブラウザ版を開くと使われる
#  (PC で確かめるときは、起動に --touch を付けるか、ブラウザ版の URL に ?touch=1 を付ける)。
#   左側をなぞる : 移動 (指を置いた所がスティックの中心)     右側をなぞる : 見回す     右側で 2 本指 : ズーム
#   泡の中・丸呑み・挟まれの間は、左右どちらをなぞっても見回し、ボタンのない所を叩くと「もがく」
#  ボタンは、キーと同じ「操作の名前」(jump / attack …) を押したことにするだけなので、ゲームの側は PC と同じ。
#  メニュー画面の直しは touch_menu.gd、キーの案内文の差し替えは touch_wording.gd。

const Lang = preload("res://scripts/lang.gd")
const FX = preload("res://scripts/fx.gd")

static var on := false            # タッチ操作で遊んでいる

const STICK_R := 120.0
const STICK_DEAD := 0.2
const LOOK_RATE := 0.0048         # 指を 1 ドット動かしたときに回る角度
const TAP_TIME := 0.3             # これより短く、ほとんど動かさずに離すと「軽いタップ」
const TAP_MOVE := 24.0
const TARGET_3D_H := 720.0        # 3D はこの高さをめやすに描いて、画面へ引きのばす (スマホは画面のドットが多い)

var game
var root: Control
var buttons := {}                 # 名前 -> {"node", "label", "size", "anchor", "offset", "action", "round"}
var fingers := {}                 # 指の番号 -> {"kind", "id", "from", "at", "t", "moved"}
var stick_base: Panel
var stick_knob: Panel
var held := {}                    # 押している操作 -> 押したときの物理フレーム
var releasing := {}               # 次に離す操作 (同じフレームで離すと、押したことが伝わらないので少し待つ)
var hidden := false               # 「表示を隠す」(撮影用。軽いタップで戻る)
var tools_open := false           # ギャラリーの道具の一覧
var menu: Control                 # 道具・ワープの一覧
var menu_items: Array = []        # [ボタン, 押したときにすること]
var menu_key := ""
var was_live := false
var woke_frame := -1              # 遊びに戻ったフレーム (その指の押し下げは、ボタンとして使わない)


# 指で操作する端末か
static func detect() -> bool:
	if OS.get_cmdline_user_args().has("--touch"):
		return true
	if OS.has_feature("web"):
		var js := "location.search.indexOf('touch=1') >= 0 || (!!window.matchMedia && matchMedia('(pointer: coarse)').matches && !matchMedia('(any-pointer: fine)').matches)"
		return bool(JavaScriptBridge.eval(js, true))
	return false


func _ready() -> void:
	layer = 11
	process_mode = Node.PROCESS_MODE_ALWAYS
	root = Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var theme := Theme.new()
	theme.default_font = FX.ui_font()
	root.theme = theme
	root.visible = false
	add_child(root)
	stick_base = _panel(root, Vector2.ONE * STICK_R * 2.0, true, Color(0.6, 0.55, 0.9, 0.16))
	stick_knob = _panel(root, Vector2.ONE * 110.0, true, Color(0.85, 0.8, 1.0, 0.45))
	# 右下: 動きのボタン (anchor は画面の中の割合、offset はそこからのずれ。どちらもボタンの中心)
	_make("jump", "ジャンプ", Vector2(200, 200), Vector2(1, 1), Vector2(-170, -180), "jump", true, 34)
	_make("attack", "投げ針", Vector2(176, 176), Vector2(1, 1), Vector2(-400, -140), "attack", true, 36)
	_make("dash", "ダッシュ", Vector2(144, 144), Vector2(1, 1), Vector2(-140, -400), "dash", true, 28)
	_make("interact", "調べる", Vector2(156, 156), Vector2(1, 1), Vector2(-350, -345), "interact", true, 30)
	_make("charm", "護符", Vector2(124, 124), Vector2(1, 1), Vector2(-575, -105), "charm", true, 24)
	_make("remedy", "香水", Vector2(124, 124), Vector2(1, 1), Vector2(-575, -250), "remedy", true, 24)
	# 地図の左: ポーズなど
	_make("pause", "一時停止", Vector2(130, 90), Vector2(1, 0), Vector2(-330, 165), "", false, 26)
	_make("hide", "表示を隠す", Vector2(130, 90), Vector2(1, 0), Vector2(-330, 265), "", false, 22)
	_make("view", "視点", Vector2(130, 90), Vector2(1, 0), Vector2(-330, 365), "", false, 26)
	_make("tools", "道具", Vector2(130, 90), Vector2(1, 0), Vector2(-470, 265), "", false, 26)
	# 下のまん中: ゲームオーバーの部屋などで使う
	_make("confirm", "はじめから挑戦する", Vector2(460, 100), Vector2(0.5, 1), Vector2(0, -90), "", false, 30)
	menu = Control.new()
	menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu.visible = false
	root.add_child(menu)
	get_window().size_changed.connect(_fit_resolution)
	_fit_resolution()


# 画面のドットが多いスマホでは、3D を少し粗く描いて軽くする (文字やボタンはくっきりのまま)
func _fit_resolution() -> void:
	var vp := get_viewport()
	vp.msaa_3d = Viewport.MSAA_DISABLED
	vp.scaling_3d_scale = clampf(TARGET_3D_H / maxf(float(get_window().size.y), 1.0), 0.45, 1.0)


# ---- 部品 ----

func _panel(parent: Control, size: Vector2, round: bool, color: Color) -> Panel:
	var p := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.border_color = Color(0.9, 0.85, 1.0, 0.6)
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(int(size.y * 0.5) if round else 24)
	p.add_theme_stylebox_override("panel", sb)
	p.size = size
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(p)
	return p


func _text(parent: Control, text: String, font: int) -> Label:
	var l := Label.new()
	l.text = text
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", font)
	l.add_theme_color_override("font_color", Color(1.0, 0.97, 1.0))
	l.add_theme_color_override("font_outline_color", Color(0.05, 0.02, 0.12, 0.92))
	l.add_theme_constant_override("outline_size", 7)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _make(id: String, text: String, size: Vector2, anchor: Vector2, offset: Vector2, action: String, round: bool, font: int) -> void:
	var p := _panel(root, size, round, Color(0.22, 0.14, 0.38, 0.5))
	buttons[id] = {"node": p, "label": _text(p, text, font), "size": size, "anchor": anchor, "offset": offset, "action": action, "round": round}


func _view() -> Vector2:
	return get_viewport().get_visible_rect().size


func center_of(id: String) -> Vector2:
	var b: Dictionary = buttons[id]
	return _view() * (b["anchor"] as Vector2) + (b["offset"] as Vector2)


func shown(id: String) -> bool:
	return root.visible and (buttons[id]["node"] as Control).visible


func _hit(id: String, at: Vector2) -> bool:
	var b: Dictionary = buttons[id]
	var c := center_of(id)
	var size: Vector2 = b["size"]
	if b["round"]:
		return at.distance_to(c) <= size.x * 0.5 + 10.0
	return Rect2(c - size * 0.5, size).grow(6.0).has_point(at)


# ---- 操作の名前を押す / 離す ----

func _send(action: String, pressed: bool, strength: float = 1.0) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = pressed
	e.strength = strength if pressed else 0.0
	Input.parse_input_event(e)


func press(action: String, strength: float = 1.0) -> void:
	if releasing.has(action):
		_lift(action)
	if held.has(action):
		return
	held[action] = Engine.get_physics_frames()
	_send(action, true, strength)


func release(action: String) -> void:
	if held.has(action):
		releasing[action] = true


# 押している操作を、すぐに離す
func _lift(action: String) -> void:
	if held.has(action):
		releasing.erase(action)
		held.erase(action)
		_send(action, false)


# もがく 1 回ぶん。前の指がまだ押したままでも、押し直して数える
func mash_tap() -> void:
	_lift("jump")
	press("jump")
	release("jump")


func _flush() -> void:
	for a in releasing.keys():
		if Engine.get_physics_frames() > int(held.get(a, 0)) + 1:
			releasing.erase(a)
			held.erase(a)
			_send(a, false)


func release_all() -> void:
	for a in held.keys():
		_send(a, false)
	held.clear()
	releasing.clear()
	fingers.clear()
	for id in buttons:
		(buttons[id]["node"] as Control).modulate = Color.WHITE


func _stick(v: Vector2) -> void:
	for pair in [["move_r", v.x], ["move_l", -v.x], ["move_b", v.y], ["move_f", -v.y]]:
		var a: String = pair[0]
		var s: float = pair[1]
		if s > STICK_DEAD:
			if held.has(a) and not releasing.has(a):
				_send(a, true, s)       # 倒し具合だけを伝える (押し直しにはならない)
			else:
				press(a, s)
		elif held.has(a):
			releasing.erase(a)
			held.erase(a)
			_send(a, false)


# ---- 指 ----

# 指の操作を受けつける場面か
func live() -> bool:
	return game != null and game.player != null and game.state == game.PLAY and not game.options_open and not game.list_open and not game.rooms_open


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_down(event.index, event.position)
		else:
			_up(event.index, event.canceled)
	elif event is InputEventScreenDrag:
		_drag(event.index, event.position)


func _held_fast() -> bool:
	var p = game.player
	return p.captured or p.squeeze != null or p.snare_t > 0.0


# 歩けないつかまり方 (泡の中・丸呑み・挟まれ)
func _stuck() -> bool:
	return game.player.captured or game.player.squeeze != null


# 少し置いたままか、動かした指 (連打の指は、押してすぐ離すので当てはまらない)
func _resting(f: Dictionary) -> bool:
	return float(f["moved"]) >= TAP_MOVE or Time.get_ticks_msec() * 0.001 - float(f["t"]) >= TAP_TIME


func _down(index: int, at: Vector2) -> void:
	if not live() or not was_live or Engine.get_process_frames() == woke_frame:
		return
	var f := {"kind": "", "id": "", "from": at, "at": at, "t": Time.get_ticks_msec() * 0.001, "moved": 0.0}
	if menu.visible:
		for it in menu_items:
			if (it[0] as Control).get_global_rect().has_point(at):
				game.sfx.play("click")
				(it[1] as Callable).call()
				return
		_close_menu()
		return
	if not hidden:
		for id in buttons:
			if shown(id) and _hit(id, at):
				f["kind"] = "button"
				f["id"] = id
				fingers[index] = f
				# つかまっている間の連打は、取りこぼさない
				if _held_fast():
					if id in ["jump", "attack"]:
						_lift(buttons[id]["action"])
					elif id == "dash":
						mash_tap()
				_button_down(id)
				return
	if at.x < _view().x * 0.45 and _finger_of("stick") < 0:
		f["kind"] = "stick"
	else:
		f["kind"] = "look"
	# つかまっている間は、ボタンのない所のどこを叩いても「もがく」
	if not hidden and _held_fast():
		mash_tap()
	fingers[index] = f


func _finger_of(kind: String) -> int:
	for i in fingers:
		if fingers[i]["kind"] == kind:
			return i
	return -1


# 指の移動量は、自分で覚えた前の位置との差で測る。InputEventScreenDrag.relative は使わない
#  (ブラウザ版は指が 2 本あると「もう片方の指との差」が入り、視点が一気に回る)
func _drag(index: int, at: Vector2) -> void:
	if not fingers.has(index):
		return
	var f: Dictionary = fingers[index]
	var before: Vector2 = f["at"]
	var rel := at - before
	f["moved"] = float(f["moved"]) + rel.length()
	f["at"] = at
	if f["kind"] == "stick":
		if _stuck():
			# 歩けない間は、左側の指でも見回す (抜けたあとは、指のある所がスティックの中心)
			_stick(Vector2.ZERO)
			f["from"] = at
			look(rel)
		else:
			_stick(((at - (f["from"] as Vector2)) / STICK_R).limit_length(1.0))
		return
	# 針やジャンプを押したまま、指をずらしても見回せる
	if f["kind"] == "button" and not (f["id"] in ["jump", "attack", "dash"]):
		return
	for i in fingers:
		if i != index and fingers[i]["kind"] == "look" and f["kind"] == "look":
			# もがいている間は、連打の指をズームの相手にしない (見回しが止まってしまうので)
			if _held_fast() and not (_resting(f) and _resting(fingers[i])):
				continue
			var other: Vector2 = fingers[i]["at"]
			var d0 := before.distance_to(other)
			var d1 := at.distance_to(other)
			if d0 > 20.0 and d1 > 20.0:
				var p = game.player
				p.cam_dist = clampf(p.cam_dist * d0 / d1, p.CAM_MIN, p.CAM_MAX)
			return
	look(rel)


func look(rel: Vector2) -> void:
	var p = game.player
	var k: float = LOOK_RATE * game.opt("look_speed") / 100.0
	p.yaw -= rel.x * k
	var low := -1.4 if p.first_person else -1.25
	var high := 1.3 if p.first_person else 0.5
	p.pitch = clampf(p.pitch - rel.y * k, low, high)


func _up(index: int, canceled: bool) -> void:
	if not fingers.has(index):
		return
	var f: Dictionary = fingers[index]
	fingers.erase(index)
	if f["kind"] == "stick":
		_stick(Vector2.ZERO)
	elif f["kind"] == "button":
		var id: String = f["id"]
		(buttons[id]["node"] as Control).modulate = Color.WHITE
		var a: String = buttons[id]["action"]
		if a != "":
			release(a)
	if hidden and not canceled and float(f["moved"]) < TAP_MOVE and Time.get_ticks_msec() * 0.001 - float(f["t"]) < TAP_TIME:
		set_hidden_ui(false)


func _button_down(id: String) -> void:
	(buttons[id]["node"] as Control).modulate = Color(1.5, 1.4, 1.1)
	var a: String = buttons[id]["action"]
	if a != "":
		press(a)
		return
	game.sfx.play("click")
	match id:
		"pause":
			release_all()
			game.set_pause(true)
		"hide":
			set_hidden_ui(true)
		"view":
			game.player.toggle_view()
			if OS.get_cmdline_user_args().is_empty():
				game._save_settings()
		"tools":
			release_all()
			tools_open = true
		"confirm":
			if game.ending:
				if game.ending_t >= game.ENDING_WAIT:
					game.ending_confirm()
			else:
				game.gallery_over_pose()


# 文字・ゲージ・ボタンを隠す (端末のスクリーンショットで撮るため)
func set_hidden_ui(v: bool) -> void:
	if v == hidden:
		return
	hidden = v
	release_all()
	game.photo.set_ui_level(1 if v else 0)


# ---- 道具・ワープの一覧 ----

func _close_menu() -> void:
	tools_open = false
	if game.warp_menu:
		game.close_warp()
	menu.visible = false
	menu_key = ""


func _fill_menu(title: String, items: Array) -> void:
	for c in menu.get_children():
		menu.remove_child(c)
		c.queue_free()
	menu_items.clear()
	var view := _view()
	var rows := ceili(items.size() / 2.0)
	var size := Vector2(minf(620.0, view.x * 0.45), 96.0)
	var top := maxf(110.0, view.y * 0.5 - rows * 55.0)
	var back := _panel(menu, Vector2(size.x * 2.0 + 60.0, rows * 112.0 + 100.0), false, Color(0.05, 0.03, 0.14, 0.9))
	back.position = Vector2((view.x - back.size.x) * 0.5, top - 80.0)
	var head := _text(back, title, 28)
	head.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	head.offset_bottom = 76.0
	for i in items.size():
		var b := _panel(menu, size, false, Color(0.28, 0.18, 0.48, 0.95))
		b.position = Vector2(view.x * 0.5 + (-size.x - 10.0 if i % 2 == 0 else 10.0), top + (i / 2) * 112.0)
		_text(b, items[i][0], 28)
		menu_items.append([b, items[i][1]])
	menu.visible = true


func _tool(f: Callable) -> Callable:
	return func() -> void:
		_close_menu()
		f.call()


func _update_menu() -> void:
	if game.warp_menu:
		tools_open = false
		var key := "w|%s|%d|%s" % [game.gallery_arena, game.warp_group, Lang.lang]
		if key == menu_key:
			return
		menu_key = key
		var top_level: bool = game.gallery_arena == "" and game.warp_group < 0
		var items: Array = []
		var list: Array = game.warp_entries()
		for i in list.size():
			var e: Dictionary = list[i]
			var nm: String
			if top_level:
				nm = tr(e["name"])
			else:
				var full: PackedStringArray = tr(e["title"]).split("\n")
				nm = "  ".join(full) if e.get("join", false) else full[0]
			var code: int = KEY_1 + i
			items.append([nm, func() -> void: game.warp_key(code)])
		if game.warp_group >= 0:
			items.append(["もどる", func() -> void: game.warp_key(KEY_BACKSPACE)])
		items.append(["閉じる", func() -> void: _close_menu()])
		_fill_menu("ワープ", items)
	elif tools_open:
		var key := "t|%s|%s" % [str(game.gallery_mode), Lang.lang]
		if key == menu_key:
			return
		menu_key = key
		var items: Array = []
		if game.gallery_mode:
			items.append(["ワープ", _tool(func() -> void: game.warp_key(KEY_T))])
		items.append(["泡をぜんぶ消す", _tool(game._gallery_clear)])
		items.append(["分身を置く", _tool(game.place_doll)])
		items.append(["分身を片づける", _tool(game.remove_doll)])
		items.append(["空中飛行", _tool(game.toggle_fly)])
		items.append(["閉じる", func() -> void: _close_menu()])
		_fill_menu("道具", items)
	elif menu.visible:
		menu.visible = false
		menu_key = ""


# ---- 毎フレーム ----

func _physics_process(_delta: float) -> void:
	_flush()


func _process(_delta: float) -> void:
	_flush()
	if game == null or game.player == null:
		return
	# 縦向きにされたら止める (横向き専用)
	var win := get_window().size
	if OS.has_feature("web") and win.x < win.y and game.state == game.PLAY:
		game.set_pause(true)
	var now := live()
	if now != was_live:
		was_live = now
		if now:
			woke_frame = Engine.get_process_frames()
		else:
			release_all()
			_close_menu()
	if hidden and not now and game.state != game.TRANSITION:
		set_hidden_ui(false)
	# 隠している間は何も出さない (指の操作だけが効く)
	root.visible = now and not hidden
	if not root.visible:
		return
	_update_menu()
	_update_buttons()


func _update_buttons() -> void:
	var p = game.player
	var view := _view()
	for id in buttons:
		var node: Control = buttons[id]["node"]
		node.position = center_of(id) - (buttons[id]["size"] as Vector2) * 0.5
	var fast := _held_fast()
	var fly: bool = p.fly_active()
	_label("jump", "もがく!" if fast else ("上昇" if fly else "ジャンプ"))
	_label("dash", "下降" if fly else "ダッシュ")
	var ending: bool = game.ending
	_show("attack", not ending)
	_show("dash", not ending)
	_show("interact", not ending and game.prompt_text != "")
	var free: bool = p.unlimited_items()
	_show("charm", not ending and (free or p.charms > 0))
	_show("remedy", not ending and (free or p.remedies > 0))
	_label("charm", tr("護符 %s") % ("∞" if free else str(p.charms)))
	_label("remedy", tr("香水 %s") % ("∞" if free else str(p.remedies)))
	_show("tools", game.sandbox() and not ending)
	var posing: bool = game.gallery_arena == "over" or game._fly_pose_ok()
	_show("confirm", (ending and game.ending_t >= game.ENDING_WAIT) or posing)
	_label("confirm", "はじめから挑戦する" if ending else "姿になる / 抜ける")
	# スティック: 指を置いた所に出す。置いていないときは、左下に目安を出す
	var i := _finger_of("stick")
	var base := Vector2(250.0, view.y - 220.0)
	var knob := base
	if i >= 0:
		base = fingers[i]["from"]
		knob = base + ((fingers[i]["at"] as Vector2) - base).limit_length(STICK_R)
	stick_base.position = base - stick_base.size * 0.5
	stick_knob.position = knob - stick_knob.size * 0.5


func _show(id: String, v: bool) -> void:
	(buttons[id]["node"] as Control).visible = v


func _label(id: String, text: String) -> void:
	var l: Label = buttons[id]["label"]
	if l.text != text:
		l.text = text
