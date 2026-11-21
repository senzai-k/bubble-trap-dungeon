extends CanvasLayer
# 画面表示いっさい: ステータス、メッセージ、タイトル/ポーズ/ゲームオーバー/クリア画面

const FX = preload("res://scripts/fx.gd")
const MinimapScript = preload("res://scripts/minimap.gd")
const Lang = preload("res://scripts/lang.gd")
# 画面の文は日本語で書く。英語モードでは Label が scripts/lang.gd の表で自動的に英語にする
#  (%d などで組み立てる文だけは、組み立てる前に tr() で訳す)

const OVERLAY_CODE := """
shader_type canvas_item;
uniform float amount = 0.0;
uniform float hole = 0.08;
uniform float edge = 0.45;
uniform float max_alpha = 0.85;
uniform float min_alpha = 0.12;
uniform float irid_mix = 0.3;
uniform float film = 0.0;
void fragment() {
	vec2 p = UV - 0.5;
	float d = length(p * vec2(1.5, 1.0));
	float swirl = sin(UV.x * 12.0 + TIME * 0.7) * 0.2 + cos(UV.y * 9.0 - TIME * 0.5) * 0.2;
	vec3 irid = 0.5 + 0.5 * cos(6.2831 * (d * 1.5 + swirl + TIME * 0.05 + vec3(0.0, 0.33, 0.67)));
	// film > 0: 泡の膜ごしに見ているような、流れる虹色の縞 (一人称で閉じ込められたとき)
	float bands = sin((UV.y + sin(UV.x * 3.0 + TIME * 0.4) * 0.12) * 26.0 - TIME * 0.9) * 0.5 + 0.5;
	vec3 irid2 = 0.5 + 0.5 * cos(6.2831 * (bands * 0.6 + d + swirl * 1.5 + TIME * 0.08 + vec3(0.0, 0.33, 0.67)));
	irid = mix(irid, irid2, film);
	float a = smoothstep(hole, edge, d) * max_alpha + min_alpha + film * bands * 0.08;
	COLOR = vec4(mix(vec3(1.0), irid, irid_mix), clamp(a, 0.0, 1.0) * amount);
}
"""

const DARK_CODE := """
shader_type canvas_item;
uniform float amount = 0.0;
void fragment() {
	vec2 p = UV - 0.5;
	float d = length(p * vec2(1.6, 1.0));
	float a = smoothstep(0.06, 0.32, d) * 0.97 + 0.25;
	COLOR = vec4(0.02, 0.0, 0.05, clamp(a, 0.0, 1.0) * amount);
}
"""

const COLORS_TEXT := "【シャボン玉の色】 透明:閉じ込め  水色:手錠・足かせ  青:鈍足  ピンク:混乱  緑:浮遊  白:泡視界  紫:縮小  クリーム:粘着  藤色:催眠\nオレンジ:帰還 (時間内に割らないと灯火へ戻される)  黄:弾力 (弾き飛ばす)  赤:しゃっくり  黒:暗闇  桜色:泡魅了 (包まれると気力の減りが速い)  虹:何かが起こる\n金の縞のシャボン玉は針で割れない!"

const CONTROLS_TEXT := "W A S D : 移動      マウス : 視点      左クリック : 針を投げる (シャボン玉を割る)\nSPACE : ジャンプ      SHIFT : ダッシュ      E : 調べる      Q : 泡除けの護符\nV : 一人称 / 三人称      ホイール : ズーム      ESC : ポーズ      M : 音のON/OFF      F11 : フルスクリーン"

const FOG_CODE := """
shader_type canvas_item;
uniform float amount = 0.0;
void fragment() {
	vec2 p = UV - 0.5;
	float d = length(p * vec2(1.4, 1.0));
	float n = sin(UV.x * 7.0 + TIME * 0.35) * 0.5 + sin(UV.y * 5.0 - TIME * 0.27 + UV.x * 3.0) * 0.5;
	float a = 0.22 + smoothstep(0.15, 0.7, d) * 0.3 + n * 0.05;
	COLOR = vec4(0.88, 0.93, 1.0, a * amount);
}
"""

var game
var root: Control
var hp_fill: ColorRect
var hp_label: Label
var status_labels: Array = []
var floor_label: Label
var key_label: Label
var charm_label: Label
var msg_label: Label
var msg_t := 0.0
var life_label: Label
var needle_label: Label
var over_sub: Label
var over_cta: Label
var banner_label: Label
var banner_t := 0.0
var prompt_label: Label
var struggle_box: Control
var struggle_fill: ColorRect
var struggle_label: Label
var blind_mat: ShaderMaterial
var cap_mat: ShaderMaterial
var dark_mat: ShaderMaterial
var blind_amount := 0.0
var cap_amount := 0.0
var cap_fp := 0.0
var dark_amount := 0.0
var boss_name: Label
var seed_label: Label
var fade: ColorRect
var boss_box: Control
var boss_fill: ColorRect
var screens: Dictionary = {}
var clear_stats: Label
var over_label: Label
var start_label: Label
var crosshair: ColorRect
var play_ui: Control
var blink := 0.0
var fog_mat: ShaderMaterial
var fog_amount := 0.0
var gimmick_label: Label
var event_label: Label
var skin_labels: Array = []


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	root = Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	var theme := Theme.new()
	theme.default_font = FX.ui_font()
	theme.default_font_size = 22
	root.theme = theme
	_build_overlays()
	_build_play_ui()
	_build_screens()
	fade = _rect(root, Color(0, 0, 0, 0))
	fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


# ---- 部品 ----

func _lbl(parent: Control, text: String, size: int, color: Color = Color.WHITE) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0.05, 0.02, 0.12, 0.92))
	l.add_theme_constant_override("outline_size", maxi(5, size / 4))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _rect(parent: Control, color: Color) -> ColorRect:
	var r := ColorRect.new()
	r.color = color
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)
	return r


func _anchor(c: Control, ax: float, ay: float, x: float, y: float, w: float, h: float) -> void:
	c.anchor_left = ax
	c.anchor_right = ax
	c.anchor_top = ay
	c.anchor_bottom = ay
	c.offset_left = x
	c.offset_top = y
	c.offset_right = x + w
	c.offset_bottom = y + h


func _center_label(parent: Control, text: String, size: int, color: Color, ay: float, y: float) -> Label:
	var l := _lbl(parent, text, size, color)
	_anchor(l, 0.5, ay, -760.0, y, 1520.0, size * 1.6)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.grow_horizontal = Control.GROW_DIRECTION_BOTH
	return l


func _overlay(hole: float, edge: float, max_alpha: float, min_alpha: float) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = OVERLAY_CODE
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("hole", hole)
	m.set_shader_parameter("edge", edge)
	m.set_shader_parameter("max_alpha", max_alpha)
	m.set_shader_parameter("min_alpha", min_alpha)
	var r := _rect(root, Color.WHITE)
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	r.material = m
	return m


func _build_overlays() -> void:
	# フロアギミック「泡の霧」
	var fsh := Shader.new()
	fsh.code = FOG_CODE
	fog_mat = ShaderMaterial.new()
	fog_mat.shader = fsh
	var fr := _rect(root, Color.WHITE)
	fr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fr.material = fog_mat
	# 閉じ込められているときの虹色の縁
	cap_mat = _overlay(0.3, 0.8, 0.55, 0.0)
	# 頭を泡で覆われたときの視界不良
	blind_mat = _overlay(0.07, 0.42, 0.7, 0.1)
	# 暗闇の泡
	var sh := Shader.new()
	sh.code = DARK_CODE
	dark_mat = ShaderMaterial.new()
	dark_mat.shader = sh
	var r := _rect(root, Color.WHITE)
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	r.material = dark_mat


func _build_play_ui() -> void:
	play_ui = Control.new()
	play_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	play_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(play_ui)

	var l := _lbl(play_ui, "気力", 22, Color(1.0, 0.85, 0.95))
	_anchor(l, 0, 0, 24, 18, 60, 30)
	var back := _rect(play_ui, Color(0.05, 0.03, 0.12, 0.75))
	_anchor(back, 0, 0, 82, 22, 328, 26)
	hp_fill = _rect(play_ui, Color(1.0, 0.45, 0.7))
	_anchor(hp_fill, 0, 0, 86, 26, 320, 18)
	hp_label = _lbl(play_ui, "100", 18)
	_anchor(hp_label, 0, 0, 420, 20, 80, 28)

	for i in 10:
		var s := _lbl(play_ui, "", 22)
		_anchor(s, 0, 0, 24, 90 + i * 32, 500, 30)
		status_labels.append(s)

	floor_label = _lbl(play_ui, "", 24, Color(0.9, 0.95, 1.0))
	_anchor(floor_label, 1, 0, -424, 16, 400, 32)
	floor_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	key_label = _lbl(play_ui, "", 22, Color(1.0, 0.9, 0.5))
	_anchor(key_label, 1, 0, -424, 50, 400, 30)
	key_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	charm_label = _lbl(play_ui, "", 22, Color(0.7, 1.0, 0.9))
	_anchor(charm_label, 1, 0, -424, 80, 400, 30)
	charm_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	life_label = _lbl(play_ui, "", 22, Color(1.0, 0.8, 0.5))
	_anchor(life_label, 0, 0, 24, 52, 500, 30)
	gimmick_label = _lbl(play_ui, "", 20, Color(0.85, 0.95, 1.0))
	_anchor(gimmick_label, 1, 0, -424, 316, 400, 28)
	gimmick_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	# 右寄せの文が枠より長いとき (英語の長い層の名前など) は、画面の外ではなく左へはみ出させる
	for rl in [floor_label, key_label, charm_label, gimmick_label]:
		(rl as Label).grow_horizontal = Control.GROW_DIRECTION_BEGIN

	var mm: Control = MinimapScript.new()
	mm.set("game", game)
	mm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	play_ui.add_child(mm)
	_anchor(mm, 1, 0, -244, 118, 220, 190)

	msg_label = _center_label(play_ui, "", 28, Color(1.0, 0.97, 1.0), 0.0, 130.0)
	msg_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	needle_label = _lbl(play_ui, "", 22, Color(1.0, 0.95, 0.7))
	_anchor(needle_label, 0, 0, 335, 52, 300, 30)
	banner_label = _center_label(play_ui, "", 54, Color(1.0, 0.9, 1.0), 0.3, 0.0)
	prompt_label = _center_label(play_ui, "", 26, Color(0.8, 1.0, 1.0), 0.62, 0.0)
	event_label = _center_label(play_ui, "", 40, Color(1.0, 0.85, 0.6), 0.0, 190.0)

	crosshair = _rect(play_ui, Color(1, 1, 1, 0.7))
	_anchor(crosshair, 0.5, 0.5, -3, -3, 6, 6)

	struggle_box = Control.new()
	struggle_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	play_ui.add_child(struggle_box)
	_anchor(struggle_box, 0.5, 0.72, -260, 0, 520, 80)
	struggle_label = _lbl(struggle_box, "ガチャガチャ!  SPACE / クリック / 移動キー 連打で脱出!", 24, Color(1.0, 0.8, 0.95))
	_anchor(struggle_label, 0.5, 0, -400, 0, 800, 34)
	struggle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var sb := _rect(struggle_box, Color(0.05, 0.03, 0.12, 0.8))
	_anchor(sb, 0, 0, 0, 42, 520, 24)
	struggle_fill = _rect(struggle_box, Color(0.5, 0.95, 1.0))
	_anchor(struggle_fill, 0, 0, 4, 46, 512, 16)
	struggle_box.visible = false

	boss_box = Control.new()
	boss_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	play_ui.add_child(boss_box)
	_anchor(boss_box, 0.5, 0, -330, 64, 660, 60)
	boss_name = _lbl(boss_box, "泡の魔女", 22, Color(1.0, 0.7, 0.9))
	_anchor(boss_name, 0.5, 0, -200, 0, 400, 28)
	boss_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var bb := _rect(boss_box, Color(0.05, 0.03, 0.12, 0.8))
	_anchor(bb, 0, 0, 0, 32, 660, 18)
	boss_fill = _rect(boss_box, Color(1.0, 0.4, 0.8))
	_anchor(boss_fill, 0, 0, 3, 35, 654, 12)
	boss_box.visible = false

	var help := _center_label(play_ui, "WASD 移動 / マウス 視点 / クリック 針 / SPACE ジャンプ / SHIFT ダッシュ / E 調べる / Q 護符 / V 視点切替 / ホイール ズーム / ESC ポーズ", 16, Color(1, 1, 1, 0.55), 1.0, -34.0)
	help.add_theme_constant_override("outline_size", 4)


func _screen(sname: String, dim: Color) -> Control:
	var s := Control.new()
	s.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(s)
	var d := _rect(s, dim)
	d.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	s.visible = false
	screens[sname] = s
	return s


func _build_screens() -> void:
	var t := _screen("title", Color(0.03, 0.02, 0.1, 0.5))
	_center_label(t, "泡沫の迷宮", 120, Color(1.0, 0.85, 0.97), 0.12, 0.0)
	_center_label(t, "〜 Bubble Trap Dungeon 〜", 40, Color(0.7, 0.95, 1.0), 0.12, 170.0)
	_center_label(t, "シャボン玉の罠だらけの迷宮へようこそ。迷宮の形は入るたびに変わる。\n閉じ込められ、くっつかれ、転がされながら、最深部の「泡の魔女」を目指そう。", 24, Color(1, 1, 1), 0.45, 0.0)
	start_label = _center_label(t, "クリック または Enter でスタート", 38, Color(1.0, 0.95, 0.6), 0.58, 0.0)
	_center_label(t, "G : ギャラリー (泡と罠を自由に見学・体験できる部屋。ゲームオーバーなし)", 24, Color(0.75, 1.0, 0.9), 0.58, 52.0)
	skin_labels.append(_center_label(t, "", 22, Color(1.0, 0.85, 0.95), 0.68, 0.0))
	_center_label(t, CONTROLS_TEXT, 22, Color(0.85, 0.9, 1.0), 0.78, 0.0)
	# 言語の切り替え (英語モードでは「L : 日本語」と出る)
	var lt := _lbl(t, "L : English", 26, Color(0.85, 0.95, 1.0))
	_anchor(lt, 1, 0, -424, 20, 400, 36)
	lt.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lt.grow_horizontal = Control.GROW_DIRECTION_BEGIN

	var p := _screen("pause", Color(0.03, 0.02, 0.1, 0.65))
	_center_label(p, "ポーズ", 80, Color(1.0, 0.9, 1.0), 0.16, 0.0)
	_center_label(p, CONTROLS_TEXT, 24, Color(0.85, 0.9, 1.0), 0.36, 0.0)
	_center_label(p, COLORS_TEXT, 21, Color(1.0, 0.95, 0.8), 0.52, 0.0)
	_center_label(p, "ESC : ゲームに戻る        R : この層を最初からやり直す        T : タイトルへ戻る", 28, Color(1.0, 0.95, 0.6), 0.74, 0.0)
	seed_label = _center_label(p, "", 18, Color(0.8, 0.85, 1.0, 0.7), 0.91, 0.0)
	skin_labels.append(_center_label(p, "", 20, Color(1.0, 0.85, 0.95), 0.82, 0.0))
	_center_label(p, "L : English", 20, Color(0.85, 0.95, 1.0), 0.88, 0.0)

	var o := _screen("over", Color(0.12, 0.02, 0.12, 0.6))
	over_label = _center_label(o, "泡に囚われてしまった…", 84, Color(1.0, 0.7, 0.9), 0.24, 0.0)
	over_sub = _center_label(o, "", 26, Color(1, 1, 1), 0.46, 0.0)
	over_cta = _center_label(o, "", 34, Color(1.0, 0.95, 0.6), 0.62, 0.0)

	var c := _screen("clear", Color(0.02, 0.05, 0.14, 0.7))
	_center_label(c, "DUNGEON CLEAR!", 100, Color(1.0, 0.95, 0.6), 0.12, 0.0)
	_center_label(c, "泡の魔女を打ち破り、迷宮のシャボン玉はすべてはじけて消えた。", 28, Color(1, 1, 1), 0.34, 0.0)
	clear_stats = _center_label(c, "", 30, Color(0.8, 1.0, 1.0), 0.46, 0.0)
	_center_label(c, "Enter : タイトルへ戻る", 32, Color(1.0, 0.95, 0.6), 0.84, 0.0)


# ---- 外から呼ぶもの ----

func show_screen(sname: String) -> void:
	for k in screens:
		screens[k].visible = k == sname
	play_ui.visible = sname != "title" and sname != "clear"
	if sname == "pause" and game != null:
		update_seed_label()


func update_seed_label() -> void:
	seed_label.text = tr("迷宮の種: %d   (この層: %s)") % [game.run_seed, game.floor_title(game.level.def)]


func show_message(text: String, dur: float = 3.0) -> void:
	msg_label.text = text
	msg_t = dur


func set_over(lives_left: int) -> void:
	if lives_left > 0:
		over_label.text = "泡に囚われてしまった…"
		over_sub.text = tr("気力が尽き、胸の灯がひとつ消えた…  (残りの灯 %d)") % lives_left
		over_cta.text = "クリック または Enter : 灯火からやり直す"
	else:
		over_label.text = "すべての灯が消えた…"
		over_sub.text = "シャボン玉の中でぷかぷかと漂いつづける…  迷宮はまた姿を変えてしまった。"
		over_cta.text = "クリック または Enter : 迷宮の入口からやり直す"


func show_banner(text: String, dur: float = 3.5) -> void:
	banner_label.text = text
	banner_t = dur


func set_skin_text(text: String) -> void:
	for l in skin_labels:
		(l as Label).text = text


func set_floor(text: String) -> void:
	floor_label.text = text


func set_clear_stats(text: String) -> void:
	clear_stats.text = text


func fade_to(a: float, dur: float) -> void:
	var tw := create_tween()
	tw.tween_property(fade, "color:a", a, dur)
	await tw.finished


func _fade_alpha(t: float, fade_time: float = 0.5) -> float:
	return clampf(t / fade_time, 0.0, 1.0)


func _process(delta: float) -> void:
	blink += delta
	start_label.modulate.a = 0.6 + 0.4 * sin(blink * 4.0)
	msg_t = maxf(0.0, msg_t - delta)
	banner_t = maxf(0.0, banner_t - delta)
	msg_label.modulate.a = _fade_alpha(msg_t)
	banner_label.modulate.a = _fade_alpha(banner_t, 1.0)

	if game == null or game.player == null:
		return
	var p = game.player
	var ratio: float = clampf(p.hp / p.max_hp, 0.0, 1.0)
	hp_fill.offset_right = hp_fill.offset_left + 320.0 * ratio
	hp_fill.color = Color(1.0, 0.45, 0.7) if ratio > 0.3 else Color(1.0, 0.25, 0.3).lerp(Color.WHITE, 0.3 + 0.3 * sin(blink * 10.0))
	hp_label.text = str(int(ceil(p.hp)))
	key_label.text = tr("虹のしずく × %d") % p.keys
	charm_label.text = tr("泡除けの護符 × %d  [Q]") % p.charms
	life_label.text = tr("灯") + " " + "●".repeat(maxi(game.lives, 0)) + "○".repeat(maxi(0, game.START_LIVES - game.lives)) + "   " + tr("かけら %d/3") % game.embers
	needle_label.text = tr("針") + " " + "◆".repeat(p.needles) + "◇".repeat(p.NEEDLE_MAX - p.needles)
	needle_label.modulate.a = 1.0 if p.needles < p.NEEDLE_MAX else 0.75

	var lines: Array = []
	if p.captured:
		lines.append(["● 閉じ込め中!  気力が減っていく…", Color(1.0, 0.6, 0.9)])
	if p.bind_count() > 0:
		var parts: Array = []
		for i in 4:
			if p.limb_t[i] > 0.0:
				parts.append(p.LIMB_NAMES[i])
		var extra := ""
		if p.legs_bound():
			extra += tr("  (足の泡玉: 歩くだけ)")
		if p.arms_bound():
			extra += tr("  (泡のグローブ: 針不可)")
		lines.append([tr("● 泡の手錠・足かせ: %s%s") % [Lang.join(parts), extra], FX.kind_color("bind")])
	for k in p.status:
		var c: Color = FX.kind_color("hypno" if k == "sleep" else k).lerp(Color.WHITE, 0.35)
		var sname: String = tr(p.STATUS_NAMES.get(k, k))
		if k == String(game.gimmick):
			lines.append([tr("● %s  (この層の間ずっと)") % sname, c])
		else:
			lines.append([tr("● %s  %d秒") % [sname, int(ceil(p.status[k]))], c])
	if p.invuln > 0.0 and not p.captured:
		lines.append(["● 泡除け中", Color(1.0, 0.9, 0.5)])
	if p.spread_t > 0.0:
		lines.append([tr("◆ 散弾針  %d秒") % int(ceil(p.spread_t)), Color(0.7, 1.0, 0.8)])
	if p.shield > 0:
		lines.append([tr("◆ 泡の盾 × %d") % p.shield, Color(1.0, 0.85, 0.45)])
	for i in status_labels.size():
		var sl: Label = status_labels[i]
		if i < lines.size():
			sl.text = lines[i][0]
			sl.add_theme_color_override("font_color", lines[i][1])
			sl.visible = true
		else:
			sl.visible = false

	struggle_box.visible = p.captured and game.state == game.PLAY
	if p.captured:
		var sr: float = clampf(p.cap_progress / maxf(p.cap_strength, 1.0), 0.0, 1.0)
		if p.is_carried():
			struggle_label.text = "ころころ… シャボン玉ごと運ばれている!"
			sr = 0.0
		elif p.return_t > 0.0 and game.level.def.get("return_to_boss", false):
			struggle_label.text = tr("あと %.1f 秒で魔女に吸い込まれる! 連打で割れ!") % p.return_t
		elif p.return_t > 0.0:
			struggle_label.text = tr("あと %.1f 秒で灯火まで戻される! 連打で割れ!") % p.return_t
		else:
			struggle_label.text = "ガチャガチャ!  SPACE / クリック / 移動キー 連打で脱出!"
		struggle_fill.offset_right = struggle_fill.offset_left + 512.0 * sr
		struggle_fill.color = Color(1.0, 0.65, 0.3) if p.return_t > 0.0 else Color(0.5, 0.95, 1.0)
		struggle_label.modulate = Color(1, 1, 1).lerp(Color(1.0, 1.0, 0.5), 0.5 + 0.5 * sin(blink * 12.0))
	crosshair.visible = not p.captured
	var want_dark := 1.0 if p.has_status("dark") else 0.0
	dark_amount = move_toward(dark_amount, want_dark, delta * 2.0)
	dark_mat.set_shader_parameter("amount", dark_amount)

	var want_blind := 1.0 if p.has_status("blind") else 0.0
	blind_amount = move_toward(blind_amount, want_blind, delta * 3.0)
	blind_mat.set_shader_parameter("amount", blind_amount)
	var want_cap := 1.0 if p.captured else 0.0
	cap_amount = move_toward(cap_amount, want_cap, delta * 3.0)
	cap_mat.set_shader_parameter("amount", cap_amount)
	# 一人称で閉じ込められると、「泡視界」(白い泡) を少し強くしたような、白くかすんだ泡の膜ごしの視界になる
	#  (泡視界: 穴 0.07 / 縁 0.42 / 最大 0.7 / 最小 0.1 → 穴をせまく、全体をもう一段白く)
	cap_fp = move_toward(cap_fp, 1.0 if p.first_person else 0.0, delta * 4.0)
	cap_mat.set_shader_parameter("hole", lerpf(0.3, 0.04, cap_fp))
	cap_mat.set_shader_parameter("edge", lerpf(0.8, 0.34, cap_fp))
	cap_mat.set_shader_parameter("max_alpha", lerpf(0.55, 0.78, cap_fp))
	cap_mat.set_shader_parameter("min_alpha", lerpf(0.0, 0.2, cap_fp))
	cap_mat.set_shader_parameter("irid_mix", lerpf(0.3, 0.26, cap_fp))
	cap_mat.set_shader_parameter("film", 0.0)

	prompt_label.text = game.prompt_text
	event_label.text = game.event_text
	event_label.modulate = Color(1, 1, 1).lerp(Color(1.0, 0.6, 0.6), 0.5 + 0.5 * sin(blink * 6.0)) if game.event_text != "" else Color.WHITE
	gimmick_label.text = (tr("層の異変") + ": " + tr(game.gimmick_name())) if game.gimmick != "" else ""
	fog_amount = move_toward(fog_amount, 1.0 if game.gimmick == "fog" else 0.0, delta * 1.5)
	fog_mat.set_shader_parameter("amount", fog_amount)
	var b = game.boss
	if b != null and is_instance_valid(b) and b.active and not b.dead:
		boss_box.visible = true
		boss_name.text = b.display_name
		boss_fill.offset_right = boss_fill.offset_left + 654.0 * clampf(float(b.hp) / float(b.max_hp), 0.0, 1.0)
		boss_fill.color = Color(1.0, 0.4, 0.8) if not b.enraged() else Color(1.0, 0.3, 0.4)
	else:
		boss_box.visible = false
