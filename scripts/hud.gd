extends CanvasLayer
# 画面表示いっさい: ステータス、メッセージ、タイトル/ポーズ/ゲームオーバー/クリア画面

const FX = preload("res://scripts/fx.gd")
const MinimapScript = preload("res://scripts/minimap.gd")
const PlayerScript = preload("res://scripts/player.gd")
const Lang = preload("res://scripts/lang.gd")
const MotionEditor = preload("res://scripts/motion_editor.gd")
const FitEditor = preload("res://scripts/fit_editor.gd")
const ClipEditor = preload("res://scripts/clip_editor.gd")
const FaceEditor = preload("res://scripts/face_editor.gd")
const RoomEditor = preload("res://scripts/room_editor.gd")
const LinesEditor = preload("res://scripts/lines_editor.gd")
const SkinList = preload("res://scripts/skin_list.gd")

# これらの画面の間は、遊びの表示 (ゲージ・地図など) を隠す
const NO_PLAY_UI := ["title", "clear", "options", "rates", "motion", "face", "fit", "clips", "lines", "bans", "favs", "skins", "rooms", "ending", "witch_over"]
const Rates = preload("res://scripts/rates.gd")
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

const CONTROLS_TEXT := "W A S D : 移動      マウス : 視点      左クリック : 針を投げる (シャボン玉を割る)\nSPACE : ジャンプ      SHIFT : ダッシュ      E : 調べる      Q : 護符      R : 香水\nV : 一人称 / 三人称      ホイール : ズーム      ESC : ポーズ      M : 音のON/OFF      F11 : フルスクリーン"

# 巨大泡スライムの中: 画面ぜんたいが、ゆらゆら揺れるぬめりごしになる
const GEL_CODE := """
shader_type canvas_item;
uniform float amount = 0.0;
uniform float depth = 0.0;
void fragment() {
	vec2 p = UV - 0.5;
	float d = length(p * vec2(1.4, 1.0));
	float w = sin(UV.x * 9.0 + TIME * 1.6) * 0.5 + sin(UV.y * 11.0 - TIME * 1.2 + UV.x * 4.0) * 0.5;
	vec3 col = mix(vec3(0.25, 0.85, 0.7), vec3(0.8, 1.0, 0.95), smoothstep(0.55, 1.0, w));
	float a = mix(0.06, 0.12, depth) + smoothstep(0.15, 0.7, d + w * 0.04) * mix(0.34, 0.4, depth) + smoothstep(0.7, 1.0, w) * 0.06;
	COLOR = vec4(col, clamp(a, 0.0, 1.0) * amount);
}
"""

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
var pc_only: Array = []              # キーボードとマウス向けの表示 (スマホでは隠す。touch_menu.gd)
var pause_row: HBoxContainer
var clear_stats: Label
var over_label: Label
var start_button: Button
var course_buttons: Array = []     # ホーム画面の「冒険の道のり」(ふつう / ハード / ボスラッシュ)
var course_hint: Label
const COURSE_NAMES := ["ふつう", "ハード", "ボスラッシュ"]
const COURSE_HINTS := [
	"第1層 → 第2層 → 中ボス\n→ 第3層 → 泡の大塔 → 魔女",
	"層の間に中ボスが入る\n(1層 → 中ボス → 2層 → 中ボス\n→ 塔 → 中ボス → 3層 → 魔女)",
	"中ボス 6 体と、ランダムな順で\n続けて戦ってから、魔女へ",
]
var menu_buttons: Array = []
var title_focus: Control
var pause_focus: Control
var options_focus: Control
var motion_editor: Control
var face_editor: Control
var fit_editor: Control
var clip_editor: Control
var room_editor: Control
var ending_title: Label
var ending_sub: Label
var ending_cta: Label
var ending_tween: Tween
var pause_back_rooms: Button
var pause_retry_run: Button
var pause_restart: Button
var witch_sub: Label
var witch_buttons: Array = []
var lines_editor: Control
var speech_panel: PanelContainer      # 主人公のひとりごと (ふきだし)
var speech_label: Label
var speech_t := 0.0
const VOLUME_MAX := 200          # 音量のつまみの上限 (%)
# 一人称で泡の中にいるときの視界 (オプションの "fp_thick" 濃さ / "fp_hole" 見える範囲 が 100% のときの値。v1.8 の濃さは約 120%)
const FP_HOLE := 0.04
const FP_EDGE := 0.34
const FP_ALPHA_EDGE := 0.64
const FP_ALPHA_CENTER := 0.164
const FP_THICK_MAX := 150
const FP_HOLE_MIN := 50
const FP_HOLE_MAX := 300
var opt_controls: Dictionary = {}   # オプションの名前 -> SpinBox / OptionButton / HSlider
var drain_hint: Label               # 気力の減りの説明 (「満タンから約○秒」を数字に合わせて作り直す)
var gallery_hint: Label
var warp_panel: PanelContainer
var warp_title: Label
var warp_lines: Array = []
var warp_shown := ""         # いま描いている中身 (変わったら作り直す)
var help_label: Label
var crosshair: ColorRect
var play_ui: Control
var blink := 0.0
var fog_mat: ShaderMaterial
var fog_amount := 0.0
var gel_mat: ShaderMaterial
var gel_amount := 0.0
var gimmick_label: Label
var goal_label: Label        # 部屋づくりの部屋の「次へ進む条件」と進み具合
var event_label: Label
var skin_labels: Array = []
var opt_char_note: Label          # オプション「キャラクター」のページの、いまのキャラクターの名前
var opt_gallery_note: Label       # オプション「遊びやすさ」のページの、ギャラリーの注意書き
var screen_name := ""             # いま出している画面 ("" = プレイ中)
var overlay_rects: Array = []     # 画面の効果 (泡の膜・暗闇など。撮影で隠せる)
var opt_pages: Array = []         # オプションのページ (0 遊びやすさ / 1 敵と泡の出現 / 2 見た目と言葉 / 3 挟まれ / 4 音量 / 5 キャラクター)
var opt_tabs: Array = []
var rates_focus: Control
var qte_label: Label
var bans_focus: Control
var ban_buttons: Dictionary = {}   # 泡の種類 -> ボタン
var ban_button: Button             # オプションの「出る泡・出禁の泡…」
var ban_summary: Label
var favs_focus: Control
var fav_group := "kind"            # 「よく出る…」の画面で、いま選んでいるもの ("kind" 泡 / "enemy" 敵)
var fav_buttons: Array = []        # 選ぶボタン (種類の数ぶん。使わないぶんは隠す)
var fav_open_buttons: Dictionary = {}   # オプションの「よく出る敵」「よく出る泡」の行のボタン
var fav_title: Label
var fav_note: Label
var fav_summary: Label
var skin_list: Control             # キャラクターの一覧の画面 (skin_list.gd)
var rate_group := "enemy"         # 出現率の高度な設定で、いま開いている項目
var rate_tabs: Dictionary = {}    # 項目 -> ボタン
var rate_rows: Array = []         # [{box, name, spin, pct, key}]
var rate_title: Label
var rate_summary: Label
var rate_note: Label
var photo_panel: PanelContainer
var photo_label: Label
var photo_grid: Control
var toast_label: Label
var toast_t := 0.0
var photo_capturing := false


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
	_button_theme(theme)
	root.theme = theme
	_build_overlays()
	_build_play_ui()
	_build_speech()
	_build_screens()
	_build_photo_ui()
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


# ホーム画面などのボタン (シャボン玉っぽい丸い角)
func _button_theme(theme: Theme) -> void:
	var looks := {
		"normal": [Color(0.22, 0.14, 0.38, 0.82), Color(0.75, 0.65, 1.0, 0.7)],
		"hover": [Color(0.38, 0.24, 0.6, 0.92), Color(0.9, 0.85, 1.0, 0.95)],
		"pressed": [Color(0.5, 0.3, 0.7, 0.95), Color(1.0, 0.95, 0.7, 1.0)],
		"focus": [Color(0, 0, 0, 0), Color(1.0, 0.92, 0.55, 1.0)],
		"disabled": [Color(0.15, 0.12, 0.2, 0.6), Color(0.4, 0.4, 0.5, 0.5)],
	}
	for k in looks:
		var sb := StyleBoxFlat.new()
		sb.bg_color = looks[k][0]
		sb.border_color = looks[k][1]
		sb.set_border_width_all(3 if k == "focus" else 2)
		sb.set_corner_radius_all(22)
		sb.content_margin_left = 22.0
		sb.content_margin_right = 22.0
		sb.content_margin_top = 6.0
		sb.content_margin_bottom = 6.0
		sb.draw_center = k != "focus"
		theme.set_stylebox(k, "Button", sb)
	theme.set_color("font_color", "Button", Color(1.0, 0.95, 1.0))
	theme.set_color("font_hover_color", "Button", Color(1.0, 1.0, 1.0))
	theme.set_color("font_focus_color", "Button", Color(1.0, 0.97, 0.8))
	theme.set_color("font_pressed_color", "Button", Color(1.0, 0.95, 0.6))
	var pm := StyleBoxFlat.new()
	pm.bg_color = Color(0.12, 0.08, 0.22, 0.96)
	pm.border_color = Color(0.75, 0.65, 1.0, 0.8)
	pm.set_border_width_all(2)
	pm.set_corner_radius_all(10)
	pm.set_content_margin_all(8.0)
	theme.set_stylebox("panel", "PopupMenu", pm)
	theme.set_font_size("font_size", "PopupMenu", 22)


func _button(parent: Control, text: String, size: int, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", size)
	b.pressed.connect(func() -> void:
		if game != null:
			game.sfx.play("click")
		cb.call())
	parent.add_child(b)
	return b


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
	overlay_rects.append(r)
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
	overlay_rects.append(fr)
	# 巨大泡スライムの中
	var gsh := Shader.new()
	gsh.code = GEL_CODE
	gel_mat = ShaderMaterial.new()
	gel_mat.shader = gsh
	var gr := _rect(root, Color.WHITE)
	gr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	gr.material = gel_mat
	overlay_rects.append(gr)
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
	overlay_rects.append(r)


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
	goal_label = _lbl(play_ui, "", 20, Color(1.0, 0.92, 0.6))
	_anchor(goal_label, 1, 0, -424, 346, 400, 28)
	goal_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	# 右寄せの文が枠より長いとき (英語の長い層の名前など) は、画面の外ではなく左へはみ出させる
	for rl in [floor_label, key_label, charm_label, gimmick_label, goal_label]:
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
	# 膜に挟まれたときの QTE: 押すキーを大きく出す
	qte_label = _center_label(play_ui, "", 76, Color(1.0, 0.97, 0.7), 0.56, 0.0)
	qte_label.visible = false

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

	gallery_hint = _center_label(play_ui, "C : 体についた泡をぜんぶ解除    X : いまの姿の分身を置く    Z : 近くの分身を片づける", 18, Color(0.75, 1.0, 0.9, 0.8), 1.0, -60.0)
	gallery_hint.visible = false
	_build_warp_panel()
	help_label = _center_label(play_ui, "WASD 移動 / マウス 視点 / クリック 針 / SPACE ジャンプ / SHIFT ダッシュ / E 調べる / Q 護符 / R 香水 / V 視点切替 / ホイール ズーム / ESC ポーズ / F1 撮影", 16, Color(1, 1, 1, 0.55), 1.0, -34.0)
	help_label.add_theme_constant_override("outline_size", 4)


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
	_center_label(t, "シャボン玉の罠だらけの迷宮へようこそ。迷宮の形は入るたびに変わる。\n閉じ込められ、くっつかれ、転がされながら、最深部の「泡の魔女」を目指そう。", 24, Color(1, 1, 1), 0.38, 0.0)
	# ホーム画面のボタン
	var menu := VBoxContainer.new()
	menu.add_theme_constant_override("separation", 10)
	_anchor(menu, 0.5, 0.52, -200, 0, 400, 230)
	t.add_child(menu)
	start_button = _button(menu, "ゲーム開始", 30, func() -> void: game.start_game())
	start_button.custom_minimum_size = Vector2(400, 50)
	var gb := _button(menu, "ギャラリー", 30, func() -> void: game.start_gallery())
	gb.custom_minimum_size = Vector2(400, 50)
	var rb := _button(menu, "部屋づくり", 30, func() -> void: game.open_rooms(true))
	rb.custom_minimum_size = Vector2(400, 50)
	pc_only.append(rb)
	var ob := _button(menu, "オプション", 30, func() -> void: game.open_options(true))
	ob.custom_minimum_size = Vector2(400, 50)
	title_focus = start_button
	menu_buttons = [start_button, gb, ob, rb]     # 並びの番号はテストも使う (部屋づくりは画面では 3 番目)
	# 冒険の道のり (ハードやボスラッシュは、ここで選ぶ)
	var cp := VBoxContainer.new()
	cp.add_theme_constant_override("separation", 8)
	_anchor(cp, 0.5, 0.52, 240, 0, 360, 260)
	t.add_child(cp)
	_lbl(cp, "冒険の道のり", 26, Color(1.0, 0.92, 0.6))
	for i in COURSE_NAMES.size():
		var cb := _button(cp, COURSE_NAMES[i], 26, func() -> void: game.set_opt("course", i))
		cb.custom_minimum_size = Vector2(360, 44)
		course_buttons.append(cb)
	course_hint = _lbl(cp, "", 19, Color(0.85, 0.95, 1.0))
	_refresh_course()
	pc_only.append(_center_label(t, "ギャラリー : 泡と罠を自由に見学・体験できる部屋 (ゲームオーバーなし)", 20, Color(0.75, 1.0, 0.9), 0.52, 240.0))
	skin_labels.append(_center_label(t, "", 22, Color(1.0, 0.85, 0.95), 0.52, 272.0))
	pc_only.append(skin_labels[skin_labels.size() - 1])
	pc_only.append(_center_label(t, CONTROLS_TEXT, 20, Color(0.85, 0.9, 1.0), 0.86, 0.0))
	var sl := _button(t, "キャラクターの一覧", 22, func() -> void: game.open_skin_list(true))
	_anchor(sl, 0, 0, 24, 20, 280, 46)
	pc_only.append(sl)
	# 言語の切り替え (英語モードでは「L : 日本語」と出る)
	var lt := _lbl(t, "L : English", 26, Color(0.85, 0.95, 1.0))
	_anchor(lt, 1, 0, -424, 20, 400, 36)
	lt.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lt.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	pc_only.append(lt)

	var p := _screen("pause", Color(0.03, 0.02, 0.1, 0.65))
	_center_label(p, "ポーズ", 80, Color(1.0, 0.9, 1.0), 0.16, 0.0)
	pc_only.append(_center_label(p, CONTROLS_TEXT, 24, Color(0.85, 0.9, 1.0), 0.36, 0.0))
	pc_only.append(_center_label(p, "撮影 : H 画面の表示    P 時間を止める    F フリーカメラ    G カメラ固定    F2 画面を保存    F1 くわしい操作", 22, Color(0.75, 1.0, 0.9), 0.47, 0.0))
	_center_label(p, COLORS_TEXT, 21, Color(1.0, 0.95, 0.8), 0.52, 0.0)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	_anchor(row, 0.5, 0.71, -780, 0, 1560, 56)
	p.add_child(row)
	pause_row = row
	pause_focus = _button(row, "ゲームに戻る (ESC)", 26, func() -> void: game.set_pause(false))
	_button(row, "オプション", 26, func() -> void: game.open_options(true))
	pause_restart = _button(row, "この層をやり直す (R)", 26, func() -> void: game.restart_floor())
	pause_retry_run = _button(row, "はじめから挑戦する (R)", 26, func() -> void: game.ending_confirm())
	pause_back_rooms = _button(row, "部屋づくりにもどる", 26, func() -> void: game.back_to_rooms())
	_button(row, "タイトルへ戻る (T)", 26, func() -> void: game.to_title())
	seed_label = _center_label(p, "", 18, Color(0.8, 0.85, 1.0, 0.7), 0.92, 0.0)
	skin_labels.append(_center_label(p, "", 20, Color(1.0, 0.85, 0.95), 0.81, 0.0))
	pc_only.append(skin_labels[skin_labels.size() - 1])
	pc_only.append(_center_label(p, "L : English", 20, Color(0.85, 0.95, 1.0), 0.87, 0.0))
	var psl := _button(p, "キャラクターの一覧", 22, func() -> void: game.open_skin_list(true))
	_anchor(psl, 0, 0, 24, 20, 280, 46)
	pc_only.append(psl)

	_build_options()
	_build_rates()
	var ms := _screen("motion", Color(0.03, 0.02, 0.1, 0.93))
	_center_label(ms, "モーションの設定", 44, Color(1.0, 0.9, 1.0), 0.01, 0.0)
	motion_editor = MotionEditor.new()
	motion_editor.game = game
	motion_editor.hud = self
	ms.add_child(motion_editor)
	var fs := _screen("face", Color(0.03, 0.02, 0.1, 0.93))
	_center_label(fs, "表情の設定", 44, Color(1.0, 0.9, 1.0), 0.01, 0.0)
	face_editor = FaceEditor.new()
	face_editor.game = game
	face_editor.hud = self
	fs.add_child(face_editor)
	var fts := _screen("fit", Color(0.03, 0.02, 0.1, 0.93))
	_center_label(fts, "泡のあわせ方", 44, Color(1.0, 0.9, 1.0), 0.01, 0.0)
	fit_editor = FitEditor.new()
	fit_editor.game = game
	fit_editor.hud = self
	fts.add_child(fit_editor)
	var cps := _screen("clips", Color(0.03, 0.02, 0.1, 0.93))
	_center_label(cps, "タイムラインの動き", 44, Color(1.0, 0.9, 1.0), 0.01, 0.0)
	clip_editor = ClipEditor.new()
	clip_editor.game = game
	clip_editor.hud = self
	cps.add_child(clip_editor)
	var rs := _screen("rooms", Color(0.03, 0.02, 0.1, 0.94))
	_center_label(rs, "部屋づくり", 44, Color(1.0, 0.9, 1.0), 0.01, 0.0)
	room_editor = RoomEditor.new()
	room_editor.game = game
	room_editor.hud = self
	rs.add_child(room_editor)
	_build_ending()
	_build_witch_over()
	var ls := _screen("lines", Color(0.03, 0.02, 0.1, 0.93))
	_center_label(ls, "セリフの変更", 44, Color(1.0, 0.9, 1.0), 0.01, 0.0)
	lines_editor = LinesEditor.new()
	lines_editor.game = game
	lines_editor.hud = self
	ls.add_child(lines_editor)
	_build_bans()
	_build_favs()
	var ks := _screen("skins", Color(0.03, 0.02, 0.1, 0.93))
	_center_label(ks, "キャラクターの一覧", 44, Color(1.0, 0.9, 1.0), 0.02, 0.0)
	skin_list = SkinList.new()
	skin_list.game = game
	skin_list.hud = self
	ks.add_child(skin_list)

	var o := _screen("over", Color(0.12, 0.02, 0.12, 0.6))
	over_label = _center_label(o, "泡に囚われてしまった…", 84, Color(1.0, 0.7, 0.9), 0.24, 0.0)
	over_sub = _center_label(o, "", 26, Color(1, 1, 1), 0.46, 0.0)
	over_cta = _center_label(o, "", 34, Color(1.0, 0.95, 0.6), 0.62, 0.0)

	var c := _screen("clear", Color(0.02, 0.05, 0.14, 0.7))
	_center_label(c, "DUNGEON CLEAR!", 100, Color(1.0, 0.95, 0.6), 0.12, 0.0)
	_center_label(c, "泡の魔女を打ち破り、迷宮のシャボン玉はすべてはじけて消えた。", 28, Color(1, 1, 1), 0.34, 0.0)
	clear_stats = _center_label(c, "", 30, Color(0.8, 1.0, 1.0), 0.46, 0.0)
	_center_label(c, "Enter : タイトルへ戻る", 32, Color(1.0, 0.95, 0.6), 0.84, 0.0)


# オプション画面 (ホーム画面・ポーズの「オプション」)
func _build_options() -> void:
	var o := _screen("options", Color(0.03, 0.02, 0.1, 0.8))
	_center_label(o, "オプション", 64, Color(1.0, 0.9, 1.0), 0.04, 0.0)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 12)
	tabs.alignment = BoxContainer.ALIGNMENT_CENTER
	_anchor(tabs, 0.5, 0.16, -640, 0, 1280, 48)
	o.add_child(tabs)
	# ページの番号は、もとの 5 つ + 「キャラクター」(5)。タブの並びは、キャラクターを 3 番目に出す
	for i in 6:
		var tb := _button(tabs, ["遊びやすさ", "敵と泡の出現", "見た目と言葉", "挟まれ", "音量", "キャラクター"][i], 24, show_option_page.bind(i))
		tb.custom_minimum_size = Vector2(200, 46)
		tb.toggle_mode = true
		opt_tabs.append(tb)
	tabs.move_child(opt_tabs[5], 3)
	for i in 6:
		var grid := GridContainer.new()
		grid.columns = 3
		grid.add_theme_constant_override("h_separation", 22)
		grid.add_theme_constant_override("v_separation", 4)
		_anchor(grid, 0.5, 0.24, -760, 0, 1520, 420)
		o.add_child(grid)
		opt_pages.append(grid)

	# ---- 遊びやすさ ----
	var g0: GridContainer = opt_pages[0]
	var spin := _spin("stick_time", 999)
	_opt_row(g0, "泡がくっついている時間 (秒)", spin, "0 = 泡ごとの標準の時間   999 = 消えない\n(手錠・足かせ、鈍足・混乱などの状態異常)")
	opt_controls["stick_time"] = spin
	options_focus = spin.get_line_edit()
	_opt_choice(g0, "stack", "泡効果の累積", ["オフ", "オン"], "オン: 同じ泡をもう一度受けると、残り時間が足されて延びる")
	_opt_choice(g0, "boss", "ラスボス (泡の魔女) の強さ", ["やさしい", "ふつう", "むずかしい"], "攻撃の間隔・追いかけてくる泡の数・体力が変わる")
	_opt_choice(g0, "film", "シャボン玉の膜のかたさ", ["やわらかい", "ふつう", "かたい", "とてもかたい"], "閉じ込められたとき、割るのに必要な連打の数")
	var dspin := _spin("drain_pct", PlayerScript.DRAIN_PCT_MAX)
	drain_hint = _opt_row(g0, "閉じ込め中の気力の減り (%)", dspin, "")
	dspin.value_changed.connect(func(_v: float) -> void: update_drain_hint())
	opt_controls["drain_pct"] = dspin
	update_drain_hint()
	_opt_choice(g0, "slime_hold", "スライムの自動解放", ["オン", "オフ"], "巨大泡スライム・中泡スライムに丸呑みされたとき。オフ: もがかないと\n出られず、抜けてもシャボン玉の中 (ゲージを2回ためる)")
	_opt_choice(g0, "gameover", "ゲームオーバー", ["専用の部屋へ (敗れた中ボスに合わせる)", "専用の部屋へ (自分の部屋だけ)", "出さない (すぐ入口へ)"],
		"灯がすべて消えたときの流れ。「合わせる」は、中ボスに敗れたら\nそのボスの部屋へ。どの部屋も部屋づくりで作りかえられる", [0, 2, 1])
	for row in [["塔のもろい足場 (秒)", "fragile_sec", "泡の大塔: 乗っていて消えるまで (0 = 消えない。はじめは 2)"],
			["塔のふつうの足場 (秒)", "stone_sec", "泡の大塔: 乗っていて消えるまで (0 = 消えない。はじめは 7)"]]:
		var fade_spin := _spin(row[1], 60)
		_opt_row(g0, row[0], fade_spin, row[2])
		opt_controls[row[1]] = fade_spin

	# ---- 敵と泡の出現 ----
	var g1: GridContainer = opt_pages[1]
	_opt_choice(g1, "enemies", "敵の数", ["少ない", "ふつう", "多い", "とても多い"], "次に作られる層から反映 (ランダムの層)")
	_opt_choice(g1, "traps", "罠の数", ["少ない", "ふつう", "多い"], "次に作られる層から反映 (ランダムの層)")
	_opt_choice(g1, "mimic", "中泡スライム入りの罠泡", ["なし", "ふつう", "多い"], "割れる泡の壁や大シャボンに、ひそむことがある (次に作られる層から)")
	for grp in ["enemy", "kind"]:
		var group: String = grp
		var fb := _button(g1, "", 22, func() -> void: game.open_favs(true, group))
		fb.custom_minimum_size = Vector2(240, 44)
		g1.remove_child(fb)      # 見出し → ボタン → 説明 の順に並べる
		fav_open_buttons[group] = fb
		_opt_row(g1, "よく出る敵" if group == "enemy" else "よく出る泡", fb,
			"いくつでも選べる。選んだ敵が出やすくなる (次に作られる層から)" if group == "enemy" else "いくつでも選べる。敵や罠が使う泡のうち、選んだ泡が増える")
		_opt_choice(g1, "fav_enemy_rate" if group == "enemy" else "fav_kind_rate", "よく出る敵の割合" if group == "enemy" else "よく出る泡の割合",
			["少し多め", "多め", "そればかり"], "選んだものが、ほかより増える度合い")
	var adv := _button(g1, "高度な設定…", 22, func() -> void: game.open_rates(true))
	adv.custom_minimum_size = Vector2(240, 44)
	g1.remove_child(adv)
	_opt_row(g1, "出現率の細かい調整", adv, "敵や泡の割合を、数で決める")
	ban_button = _button(g1, "出る泡・出禁の泡…", 22, func() -> void: game.open_bans(true))
	ban_button.custom_minimum_size = Vector2(240, 44)
	g1.remove_child(ban_button)
	_opt_row(g1, "出禁の泡", ban_button, "出したくない泡を、まとめて止める")

	# ---- 見た目と言葉 ----
	var g2: GridContainer = opt_pages[2]
	_opt_choice(g2, "meter", "ゲージの呼び方", ["気力 (標準)", "酸素"], "「酸素」を選ぶと、ゲージやメッセージが酸素の言い方になる\n(ゲームの難しさは変わらない)")
	_opt_choice(g2, "hints", "ダンジョンの説明の文", ["出さない", "出す"], "本編の迷宮の案内板・階の見出し・仕掛けの説明・操作の案内。持ち物や灯の知らせは出ます")
	_opt_choice(g2, "water_look", "水の泡の見た目 (酸素のとき)", ["頭まで", "腰まで", "満タン", "オフ"], "閉じ込められた泡に水が入り、口もとから泡がのぼる\n(見た目だけ。水の高さを選べる。満タンは泡の中が水でいっぱい)", [0, 1, 3, 2])
	_opt_volume(g2, "fp_thick", "泡の中の濃さ (一人称)", "一人称で閉じ込められたときの、白いかすみの濃さ。100% がはじめ。0% でかすみをなくす", 0, FP_THICK_MAX)
	_opt_volume(g2, "fp_hole", "泡の中の見える範囲 (一人称)", "大きくするほど、まん中のはっきり見える所が広がる。100% がはじめ", FP_HOLE_MIN, FP_HOLE_MAX)
	_opt_button(g2, "ゲームの文", "セリフの変更…", func() -> void: game.open_lines(true), "ゲームの文を書き換える / 主人公のひとりごとを足す")

	# ---- 挟まれ (膜に挟まれる遊び) ----
	var g3: GridContainer = opt_pages[3]
	_opt_choice(g3, "squeeze_time", "挟まれている長さ", ["ふつう", "ゆっくり", "とてもゆっくり", "自分で抜けるまで"], "何もしないと膜が閉じて包まれるまでの時間。「自分で抜けるまで」は閉じきらないので、\nじっくり味わえる (連打で抜け出せる)")
	_opt_choice(g3, "drop_style", "天井の泡の包み方", ["すぐ包む", "押し倒してむにゅっと"], "「押し倒して…」は、天井から降る泡に押し倒され、上から押しつぶされる (連打で抜け出せる)")
	_opt_choice(g3, "slime_ring", "スライム包囲", ["3体で囲む", "2体で囲む", "4体で囲む", "オフ"], "泡スライムが集まると、まわりを取り囲んで挟んでくる")
	_opt_choice(g3, "squeeze_input", "泡壁の細道の抜け方", ["連打", "キー入力 (QTE)"], "QTE: 出たキー (W A S D SPACE) を順に 4 つ押す。2 回まちがえるか、時間切れで取り込まれる")
	var wspin := _spin("wall_wait", 60)
	wspin.min_value = 1
	_opt_row(g3, "迫る泡に挟まれる時間 (秒)", wspin, "迫るシャボン玉の部屋で挟まれたとき、入口へ戻されるまでの秒数 (はじめは 8 秒)")
	_opt_choice(g3, "grip4", "手足をつかむ攻撃 (大の字)", ["あり", "なし"], "タコの足・アルラウネのツタが、4 本で両手両足をつかむ攻撃。「なし」では、体にまきつく攻撃になる")
	opt_controls["wall_wait"] = wspin
	_opt_choice(g3, "onslaught", "つかまっている間の敵の攻撃", ["ひかえる (ふつう)", "受けていない効果で", "おかまいなし"], "泡の中・拘束中・状態異常のときも攻めてくるか。「受けていない効果で」は、ついている効果の泡は撃たない。\n拘束の上に拘束は重ならない (泡・ガス・手足の泡が飛んでくる)")

	# ---- 音量 ----
	var g4: GridContainer = opt_pages[4]
	_opt_volume(g4, "bgm_vol", "BGM の音量", "100% がはじめの大きさ。0% で BGM だけを消す")
	_opt_volume(g4, "se_vol", "効果音の音量", "100% がはじめの大きさ。0% で効果音だけを消す。動かすと、ためしに音が鳴る")
	_lbl(g4, "", 18)
	_lbl(g4, "", 18)
	_lbl(g4, "※ M キーは、これまでどおり すべての音の ON / OFF", 18, Color(0.8, 0.88, 1.0))

	# ---- キャラクター ----
	var g5: GridContainer = opt_pages[5]
	_opt_button(g5, "使うキャラクター", "キャラクターの一覧…", func() -> void: game.open_skin_list(true), "モデルを一覧から選ぶ (見た目を確かめながら選べる)")
	_opt_button(g5, "次のキャラクター (K)", "つぎへ切りかえる", func() -> void: game.cycle_skin(), "一覧を開かずに、順番に切りかえる")
	_opt_button(g5, "基本の動き", "モーションの設定…", func() -> void: game.open_motion(true), "待機・歩き・もがきの動きを、関節ごとに数値で変える")
	_opt_button(g5, "時間で動かす動き", "タイムラインの動き…", func() -> void: game.open_clips(true), "キーを打って、時間に沿った動きを作る。待機・攻撃・睡眠などの場面に当てはめる (魔女のモデルの大きさと動きもここ)")
	_opt_button(g5, "表情", "表情の設定…", func() -> void: game.open_face(true), "場面ごとの表情を変える (表情の入った MMD / VRM / glb のモデル)")
	_opt_button(g5, "大きさと泡", "泡のあわせ方…", func() -> void: game.open_fit(true), "モデルの大きさと、体につく泡 (手首・足首・粘着・ガムなど) の大きさ・位置・動きを、モデルごとに合わせる")
	_opt_choice(g5, "handed", "利き手", ["両利き", "右利き", "左利き"], "針を投げる手。利き手だけが泡に包まれると、針の連射がおそくなる\n(空いている手で投げる。両利きは変わらない。両手が包まれたら投げられない)")
	_opt_choice(g5, "pool_return", "見学中に泡だまりに落ちたら", ["近くの床へ運び戻す", "戻さない"], "ギャラリーと部屋づくりの「試しに遊ぶ」だけ。「戻さない」は泡だまりの表面にとどまり、ジャンプで床まで跳ね上がれる")
	skin_labels.append(_center_label(o, "", 20, Color(1.0, 0.85, 0.95), 0.79, 0.0))
	opt_char_note = skin_labels[skin_labels.size() - 1]

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	_anchor(row, 0.5, 0.84, -600, 0, 1200, 46)
	o.add_child(row)
	var ln := _button(row, "L : English", 22, func() -> void: game.toggle_language())
	ln.custom_minimum_size = Vector2(240, 0)
	opt_gallery_note = _center_label(o, "※ ギャラリーでは C キーで、体についた泡をいつでもぜんぶ解除できる", 20, Color(0.75, 1.0, 0.9), 0.745, 0.0)
	var back := _button(o, "もどる (ESC)", 28, func() -> void: game.open_options(false))
	_anchor(back, 0.5, 0.9, -150, 0, 300, 54)
	show_option_page(0)


# 見出し → ボタン → 説明 の行 (サブ画面を開くボタンなど)
func _opt_button(grid: GridContainer, title: String, caption: String, cb: Callable, hint: String) -> void:
	var b := _button(grid, caption, 22, cb)
	b.custom_minimum_size = Vector2(240, 44)
	grid.remove_child(b)
	_opt_row(grid, title, b, hint)


func show_option_page(i: int) -> void:
	for k in opt_pages.size():
		(opt_pages[k] as Control).visible = k == i
		(opt_tabs[k] as Button).set_pressed_no_signal(k == i)
	# 今のキャラクターの名前は「キャラクター」のページだけ、ギャラリーの注意書きは「遊びやすさ」のページだけ
	if opt_char_note != null:
		opt_char_note.visible = i == 5
	if opt_gallery_note != null:
		opt_gallery_note.visible = i == 0


# 出る泡・出禁の泡: 泡の種類ごとのボタンを押すと、出る ⇔ 出禁 が切り替わる
func _build_bans() -> void:
	var s := _screen("bans", Color(0.03, 0.02, 0.1, 0.88))
	_center_label(s, "出る泡・出禁の泡", 52, Color(1.0, 0.9, 1.0), 0.05, 0.0)
	var note := _center_label(s, "ボタンを押すと切り替わる。出禁の泡は、敵・罠・仕掛け・層の異変のどこからも出てこない (代わりに、出る泡のどれかになる)。\nすでに置かれている敵や仕掛けの見た目は、次の層 (この層のやり直し) から変わるものがある。ギャラリーの見本の泡と、撮影で自分につける泡は別。", 21, Color(0.8, 0.88, 1.0), 0.15, 0.0)
	note.autowrap_mode = TextServer.AUTOWRAP_OFF
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 18)
	_anchor(grid, 0.5, 0.28, -560, 0, 1120, 400)
	s.add_child(grid)
	for k in Rates.KINDS:
		var key: String = k
		var b := _button(grid, "", 25, func() -> void:
			game.set_ban(key, not game.is_banned(key))
			_refresh_bans())
		b.custom_minimum_size = Vector2(357, 60)
		b.disabled = not Rates.BANNABLE.has(key)
		ban_buttons[key] = b
	ban_summary = _center_label(s, "", 24, Color(1.0, 0.85, 0.95), 0.75, 0.0)
	var btns := HBoxContainer.new()
	btns.add_theme_constant_override("separation", 18)
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	_anchor(btns, 0.5, 0.87, -600, 0, 1200, 56)
	s.add_child(btns)
	bans_focus = _button(btns, "すべて出す", 26, func() -> void:
		game.set_all_bans(false)
		_refresh_bans())
	_button(btns, "すべて出禁 (閉じ込めだけ)", 26, func() -> void:
		game.set_all_bans(true)
		_refresh_bans())
	_button(btns, "もどる (ESC)", 26, func() -> void: game.open_bans(false))


func _refresh_bans() -> void:
	if game == null or ban_button == null:
		return
	var out_names: Array = []
	for k in ban_buttons:
		var b: Button = ban_buttons[k]
		var banned: bool = game.is_banned(k)
		var nm := tr(Rates.KIND_NAMES[k])
		if not Rates.BANNABLE.has(k):
			b.text = tr("○ %s (いつも出る)") % nm
		else:
			b.text = tr("× %s : 出禁") % nm if banned else tr("○ %s : 出る") % nm
		var col: Color = Color(0.55, 0.5, 0.62) if banned else FX.kind_color(k).lerp(Color.WHITE, 0.55)
		for part in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
			b.add_theme_color_override(part, col)
		b.modulate = Color(0.8, 0.75, 0.85) if banned else Color.WHITE
		if banned:
			out_names.append(Rates.KIND_NAMES[k])
	ban_summary.text = "いまは: 出禁の泡はなし" if out_names.is_empty() else tr("出禁: %s") % Lang.join(out_names)
	ban_summary.autowrap_mode = TextServer.AUTOWRAP_OFF if out_names.size() <= 8 else TextServer.AUTOWRAP_WORD_SMART
	ban_button.text = tr("出る泡・出禁の泡…") if out_names.is_empty() else tr("出禁の泡: %d 種類…") % out_names.size()


# よく出る敵・泡: ボタンを押すと、選ぶ ⇔ はずす が切り替わる (いくつでも選べる)
func _build_favs() -> void:
	var s := _screen("favs", Color(0.03, 0.02, 0.1, 0.88))
	fav_title = _center_label(s, "よく出る泡", 52, Color(1.0, 0.9, 1.0), 0.05, 0.0)
	fav_note = _center_label(s, "", 21, Color(0.8, 0.88, 1.0), 0.15, 0.0)
	fav_note.autowrap_mode = TextServer.AUTOWRAP_OFF
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 14)
	_anchor(grid, 0.5, 0.26, -560, 0, 1120, 420)
	s.add_child(grid)
	for i in maxi(Rates.KINDS.size(), Rates.ENEMIES.size()):
		var b := _button(grid, "", 25, func() -> void: pass)
		b.custom_minimum_size = Vector2(357, 56)
		b.pressed.connect(_on_fav_pressed.bind(b))
		fav_buttons.append(b)
	fav_summary = _center_label(s, "", 24, Color(1.0, 0.85, 0.95), 0.77, 0.0)
	var btns := HBoxContainer.new()
	btns.add_theme_constant_override("separation", 18)
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	_anchor(btns, 0.5, 0.87, -600, 0, 1200, 56)
	s.add_child(btns)
	favs_focus = _button(btns, "すべてはずす (標準にもどす)", 26, func() -> void:
		game.clear_favs(fav_group)
		_refresh_favs())
	_button(btns, "もどる (ESC)", 26, func() -> void: game.open_favs(false))


func _on_fav_pressed(b: Button) -> void:
	var key: String = b.get_meta("key", "")
	if key == "":
		return
	game.set_fav(fav_group, key, not (game.fav_keys(fav_group) as Array).has(key))
	_refresh_favs()


func _refresh_favs() -> void:
	if game == null or fav_title == null:
		return
	var is_enemy := fav_group == "enemy"
	var keys: Array = Rates.ENEMIES if is_enemy else Rates.KINDS
	var names: Dictionary = Rates.ENEMY_NAMES if is_enemy else Rates.KIND_NAMES
	var chosen: Array = game.fav_keys(fav_group)
	fav_title.text = "よく出る敵" if is_enemy else "よく出る泡"
	fav_note.text = "ボタンを押すと、選ぶ ⇔ はずす が切り替わる。選んだ敵が、ランダムに作られる層で出やすくなる (次に作られる層から)。" if is_enemy \
		else "ボタンを押すと、選ぶ ⇔ はずす が切り替わる。選んだ泡が、敵や罠の使う泡の中で増える (割合は、オプションの「よく出る泡の割合」)。"
	for i in fav_buttons.size():
		var b: Button = fav_buttons[i]
		b.visible = i < keys.size()
		if i >= keys.size():
			continue
		var k: String = keys[i]
		b.set_meta("key", k)
		var on: bool = chosen.has(k)
		var nm := tr(names[k])
		b.text = tr("● %s : よく出る") % nm if on else tr("○ %s") % nm
		var tint: Color = Color(1.0, 0.95, 0.75) if is_enemy else FX.kind_color(k).lerp(Color.WHITE, 0.55)
		var col: Color = tint if on else Color(0.62, 0.6, 0.7)
		for part in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
			b.add_theme_color_override(part, col)
		b.modulate = Color.WHITE if on else Color(0.85, 0.85, 0.92)
	var shown: Array = chosen.map(func(k: String) -> String: return tr(names[k]))
	fav_summary.text = "いまは: 標準 (選んでいない)" if shown.is_empty() else tr("いまは: %s") % Lang.join(shown)
	fav_summary.autowrap_mode = TextServer.AUTOWRAP_OFF if shown.size() <= 8 else TextServer.AUTOWRAP_WORD_SMART
	# オプションの行のボタン
	for g in fav_open_buttons:
		var fb: Button = fav_open_buttons[g]
		var list: Array = game.fav_keys(g)
		var nm_map: Dictionary = Rates.ENEMY_NAMES if g == "enemy" else Rates.KIND_NAMES
		if list.is_empty():
			fb.text = tr("標準 (選ぶ…)")
		elif list.size() <= 2:
			fb.text = Lang.join(list.map(func(k: String) -> String: return tr(nm_map[k]))) + "…"
		else:
			fb.text = tr("%d 種類を選択中…") % list.size()


# 出現率の高度な設定: 左で項目を選び、右で数を入れる
func _build_rates() -> void:
	var s := _screen("rates", Color(0.03, 0.02, 0.1, 0.86))
	_center_label(s, "出現率の高度な設定", 52, Color(1.0, 0.9, 1.0), 0.02, 0.0)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 7)
	_anchor(list, 0.5, 0.14, -760, 0, 290, 620)
	s.add_child(list)
	for g in ["enemy"] + Rates.TARGETS:
		var b := _button(list, Rates.TARGET_NAMES[g], 20, show_rate_group.bind(g))
		b.custom_minimum_size = Vector2(290, 42)
		b.toggle_mode = true
		rate_tabs[g] = b
	rates_focus = rate_tabs["enemy"]
	rate_title = _lbl(s, "", 30, Color(1.0, 0.95, 0.75))
	_anchor(rate_title, 0.5, 0.14, -430, 0, 1180, 40)
	rate_note = _lbl(s, "", 18, Color(0.8, 0.88, 1.0))
	_anchor(rate_note, 0.5, 0.14, -430, 46, 1180, 80)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 26)
	grid.add_theme_constant_override("v_separation", 12)
	_anchor(grid, 0.5, 0.14, -430, 138, 1180, 320)
	s.add_child(grid)
	for i in Rates.KINDS.size():
		var box := HBoxContainer.new()
		box.add_theme_constant_override("separation", 8)
		grid.add_child(box)
		var nm := _lbl(box, "", 21)
		nm.custom_minimum_size = Vector2(170, 42)
		nm.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var sp := SpinBox.new()
		sp.min_value = 0
		sp.max_value = Rates.MAX_WEIGHT
		sp.step = 1
		sp.rounded = true
		sp.select_all_on_focus = true
		sp.custom_minimum_size = Vector2(120, 42)
		sp.get_line_edit().add_theme_font_size_override("font_size", 21)
		box.add_child(sp)
		var pct := _lbl(box, "", 19, Color(0.75, 1.0, 0.9))
		pct.custom_minimum_size = Vector2(62, 42)
		pct.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var row := {"box": box, "name": nm, "spin": sp, "pct": pct, "key": ""}
		sp.value_changed.connect(func(v: float) -> void:
			game.set_rate(rate_group, String(row["key"]), int(v))
			_refresh_rates())
		rate_rows.append(row)
	rate_summary = _lbl(s, "", 21, Color(1.0, 0.85, 0.95))
	_anchor(rate_summary, 0.5, 0.14, -430, 482, 1180, 90)
	rate_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var btns := HBoxContainer.new()
	btns.add_theme_constant_override("separation", 18)
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	_anchor(btns, 0.5, 0.9, -600, 0, 1200, 54)
	s.add_child(btns)
	_button(btns, "この項目を標準に戻す", 24, func() -> void:
		game.clear_rates(rate_group)
		_refresh_rates())
	_button(btns, "すべて標準に戻す", 24, func() -> void:
		game.clear_rates()
		_refresh_rates())
	_button(btns, "もどる (ESC)", 24, func() -> void: game.open_rates(false))


func show_rate_group(g: String) -> void:
	rate_group = g
	_refresh_rates()


func _refresh_rates() -> void:
	if game == null or rate_title == null:
		return
	var is_enemy := rate_group == "enemy"
	var keys: Array = Rates.ENEMIES if is_enemy else Rates.KINDS
	var names: Dictionary = Rates.ENEMY_NAMES if is_enemy else Rates.KIND_NAMES
	var cur: Dictionary = game.rates.get(rate_group, {})
	var total := Rates.total(cur)
	for g in rate_tabs:
		var b: Button = rate_tabs[g]
		b.set_pressed_no_signal(g == rate_group)
		b.text = ("● " if game.rates.has(g) else "") + tr(Rates.TARGET_NAMES[g])
	rate_title.text = Rates.TARGET_NAMES[rate_group] if is_enemy else tr("%s が使う泡") % tr(Rates.TARGET_NAMES[rate_group])
	var note := tr("数は割合の重み (0〜100)。たとえば 60 と 40 を入れると 6 : 4 になる。ぜんぶ 0 の項目は標準のまま。")
	var extra := "すでにいる敵や仕掛けには、次の層 (この層のやり直し) から反映されるものがある。"
	if is_enemy:
		extra = "ランダムに作られる層に、どの敵をどれくらい出すか。次に作られる層から反映される (敵の数はオプションの「敵の数」)。"
	elif rate_group == "cannon":
		extra = "次に作られる層から反映される。細い橋の大砲は、仕掛けのために弾力の泡のまま。"
	elif rate_group == "boss":
		extra = "中ボスと泡の魔女の、色がいろいろな攻撃に使う泡。決まった泡を使う技は変わらない。"
	rate_note.text = note + "\n" + tr(extra)
	var parts: Array = []
	for i in rate_rows.size():
		var row: Dictionary = rate_rows[i]
		(row["box"] as Control).visible = i < keys.size()
		if i >= keys.size():
			continue
		var k: String = keys[i]
		row["key"] = k
		var nm: Label = row["name"]
		nm.text = names[k]
		nm.add_theme_color_override("font_color", Color(1.0, 0.95, 0.75) if is_enemy else FX.kind_color(k).lerp(Color.WHITE, 0.5))
		var v := int(cur.get(k, 0))
		(row["spin"] as SpinBox).set_value_no_signal(v)
		var share := roundi(v * 100.0 / total) if total > 0.0 else 0
		(row["pct"] as Label).text = "%d%%" % share if v > 0 else "-"
		if v > 0:
			parts.append("%s %d%%" % [tr(names[k]), share])
	if parts.is_empty():
		var fav_on: bool = not (game.favs["enemy" if is_enemy else "kind"] as Dictionary).is_empty()
		rate_summary.text = "いまは: 標準 (かんたん設定の「よく出る…」を反映)" if fav_on else "いまは: 標準のまま"
	else:
		rate_summary.text = tr("いまは: %s") % Lang.join(parts)


# 撮影の画面: 操作の一覧 (左下)、構図の線、短いお知らせ
func _build_photo_ui() -> void:
	photo_grid = Control.new()
	photo_grid.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	photo_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	photo_grid.visible = false
	root.add_child(photo_grid)
	for i in [1, 2]:
		var v := _rect(photo_grid, Color(1, 1, 1, 0.45))
		v.anchor_left = i / 3.0
		v.anchor_right = i / 3.0
		v.anchor_bottom = 1.0
		v.offset_right = 2.0
		var h := _rect(photo_grid, Color(1, 1, 1, 0.45))
		h.anchor_top = i / 3.0
		h.anchor_bottom = i / 3.0
		h.anchor_right = 1.0
		h.offset_bottom = 2.0
	photo_panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.02, 0.12, 0.72)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(12.0)
	photo_panel.add_theme_stylebox_override("panel", sb)
	photo_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	photo_panel.anchor_top = 1.0
	photo_panel.anchor_bottom = 1.0
	photo_panel.offset_left = 18.0
	photo_panel.offset_top = -64.0
	photo_panel.offset_bottom = -64.0
	photo_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	photo_panel.visible = false
	root.add_child(photo_panel)
	photo_label = _lbl(photo_panel, "", 17, Color(0.92, 0.98, 1.0))
	photo_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	toast_label = _center_label(root, "", 24, Color(0.85, 1.0, 0.95), 1.0, -120.0)
	toast_label.visible = false


func show_toast(text: String, dur: float = 1.6) -> void:
	if toast_label == null:
		return
	toast_label.text = text
	toast_t = dur


# 画面を保存する一瞬だけ、撮影の一覧・構図の線・お知らせを隠す
func set_photo_capturing(on: bool) -> void:
	photo_capturing = on
	_update_photo_ui(0.0)


func _update_photo_ui(delta: float) -> void:
	if photo_panel == null:
		return
	toast_t = maxf(0.0, toast_t - delta / maxf(Engine.time_scale, 0.01))
	toast_label.visible = toast_t > 0.0 and not photo_capturing and screen_name == ""
	toast_label.modulate.a = _fade_alpha(toast_t, 0.4)
	var ph = game.photo if game != null else null
	if ph == null:
		return
	var playing: bool = screen_name == "" and game.state == game.PLAY and not photo_capturing
	photo_panel.visible = playing and ph.ui_level == 0 and (ph.help_on or ph.active())
	if photo_panel.visible:
		photo_label.text = ph.help_text()
	photo_grid.visible = playing and ph.grid_on
	play_ui.visible = not NO_PLAY_UI.has(screen_name) and (screen_name != "" or ph.ui_level == 0)
	(screens["ending"] as Control).visible = screen_name == "ending" and ph.ui_level == 0
	for r in overlay_rects:
		(r as Control).visible = ph.ui_level < 2 or screen_name != ""


# 数を入力するオプションの入力欄
func _spin(key: String, max_v: int) -> SpinBox:
	var spin := SpinBox.new()
	spin.min_value = 0
	spin.max_value = max_v
	spin.step = 1
	spin.rounded = true
	spin.select_all_on_focus = true
	spin.custom_minimum_size = Vector2(240, 44)
	spin.get_line_edit().add_theme_font_size_override("font_size", 24)
	spin.value_changed.connect(func(v: float) -> void: game.set_opt(key, int(v)))
	return spin


# 気力が満タンから尽きるまでの秒数 (泡魅了などは含めない)
func update_drain_hint() -> void:
	if drain_hint == null or game == null:
		return
	var pct: int = game.opt("drain_pct")
	var second := tr("いまは、閉じ込められても気力が減らない")
	if pct > 0:
		var sec: float = 100.0 / (PlayerScript.DRAIN * pct / 100.0)
		second = tr("いまは、満タンから約 %d 秒で尽きる") % roundi(sec)
	drain_hint.text = tr("100 = ふつう   0 = 減らない   大きいほど速い") + "\n" + second


func _opt_row(grid: GridContainer, title: String, ctl: Control, hint: String) -> Label:
	var l := _lbl(grid, title, 24, Color(1.0, 0.95, 0.75))
	l.custom_minimum_size = Vector2(0, 44)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	grid.add_child(ctl)
	var h := _lbl(grid, hint, 18, Color(0.8, 0.88, 1.0))
	h.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return h


# ids: 並べる順と値がちがうとき、並びごとの値 (保存済みの値の意味を変えないため)
func _opt_choice(grid: GridContainer, key: String, title: String, items: Array, hint: String, ids: Array = []) -> void:
	var ob := OptionButton.new()
	for it in items:
		ob.add_item(it)
	ob.custom_minimum_size = Vector2(240, 44)
	ob.add_theme_font_size_override("font_size", 22)
	if not ids.is_empty():
		ob.set_meta("ids", ids)
	ob.item_selected.connect(func(i: int) -> void: game.set_opt(key, ids[i] if not ids.is_empty() else i))
	opt_controls[key] = ob
	_opt_row(grid, title, ob, hint)


# つまみ (音量などの %)。つまみの右に、いまの値を出す
func _opt_volume(grid: GridContainer, key: String, title: String, hint: String, lo: int = 0, hi: int = VOLUME_MAX) -> void:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	box.custom_minimum_size = Vector2(320, 44)
	var sl := HSlider.new()
	sl.min_value = lo
	sl.max_value = hi
	sl.step = 5
	sl.custom_minimum_size = Vector2(230, 30)
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	# 溝は暗い背景でも見えるように色をつける
	for part in [["slider", Color(0.55, 0.5, 0.75, 0.55)], ["grabber_area", Color(0.85, 0.55, 0.95)], ["grabber_area_highlight", Color(1.0, 0.7, 1.0)]]:
		var bar := StyleBoxFlat.new()
		bar.bg_color = part[1]
		bar.set_corner_radius_all(5)
		bar.content_margin_top = 5.0
		bar.content_margin_bottom = 5.0
		sl.add_theme_stylebox_override(part[0], bar)
	box.add_child(sl)
	var num := _lbl(box, "100%", 22)
	num.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	sl.set_meta("num", num)
	sl.set_value_no_signal(100)
	sl.value_changed.connect(func(v: float) -> void:
		game.set_opt(key, int(v))
		num.text = "%d%%" % int(v)
		if key == "se_vol":
			game.sfx.play("pop"))
	_opt_row(grid, title, box, hint)
	opt_controls[key] = sl


# オプションの表示を game.opts に合わせる
func sync_options() -> void:
	if game == null:
		return
	for k in opt_controls:
		var c: Control = opt_controls[k]
		if c is HSlider:
			(c as HSlider).set_value_no_signal(game.opt(k))
			((c as HSlider).get_meta("num") as Label).text = "%d%%" % game.opt(k)
		elif c is SpinBox:
			(c as SpinBox).set_value_no_signal(game.opt(k))
		elif c is OptionButton:
			var ob := c as OptionButton
			var at := clampi(game.opt(k), 0, ob.item_count - 1)
			if ob.has_meta("ids"):
				at = maxi((ob.get_meta("ids") as Array).find(game.opt(k)), 0)
			ob.select(at)
	update_drain_hint()
	_refresh_rates()
	_refresh_bans()
	_refresh_favs()


# ---- 外から呼ぶもの ----

# ホーム画面の「冒険の道のり」: 選んでいるものを明るくして、説明を出す
func _refresh_course() -> void:
	if game == null or course_buttons.is_empty():
		return
	var now := clampi(game.opt("course"), 0, COURSE_NAMES.size() - 1)
	for i in course_buttons.size():
		(course_buttons[i] as Button).modulate = Color(1.0, 0.95, 0.55) if i == now else Color(0.8, 0.8, 0.9)
		(course_buttons[i] as Button).flat = false
	if course_hint.text != COURSE_HINTS[now]:
		course_hint.text = COURSE_HINTS[now]


func show_screen(sname: String) -> void:
	var from_menu := screen_name == "title" or screen_name == "pause"
	screen_name = sname
	for k in screens:
		screens[k].visible = k == sname
	play_ui.visible = not NO_PLAY_UI.has(sname)
	if sname == "pause" and game != null:
		update_seed_label()
	if sname == "options":
		if from_menu:
			show_option_page(0)
		sync_options()
	if sname == "rates":
		rates_focus = rate_tabs[rate_group]
		_refresh_rates()
	if sname == "bans":
		_refresh_bans()
	if sname == "favs":
		_refresh_favs()
	if sname == "skins":
		skin_list.open()
	if sname == "motion":
		motion_editor.open()
	if sname == "face":
		face_editor.open()
	if sname == "fit":
		fit_editor.open()
	if sname == "clips":
		clip_editor.open()
	if sname == "rooms":
		room_editor.open()
	if sname == "pause" and game != null:
		pause_restart.visible = game.room_play != "over" and game.room_play != "over_test"
		pause_retry_run.visible = game.room_play == "over"
		pause_back_rooms.visible = game.room_play != "" and game.room_play != "over"
	if sname == "lines":
		lines_editor.open()
	_update_photo_ui(0.0)
	var f: Control = {"title": title_focus, "pause": pause_focus, "options": _options_focus(),
		"rates": rates_focus, "bans": bans_focus, "favs": favs_focus, "motion": motion_editor.back_button, "face": face_editor.back_button, "fit": fit_editor.back_button, "clips": clip_editor.back_button, "lines": lines_editor.back_button,
		"rooms": room_editor.back_button}.get(sname, null)
	if f != null:
		f.grab_focus.call_deferred()


# オプションを開いたとき (もどったとき) に選ぶ部品: 1ページ目は入力欄、ほかのページはそのページのタブ
func _options_focus() -> Control:
	for i in range(1, opt_pages.size()):
		if (opt_pages[i] as Control).visible:
			return opt_tabs[i]
	return options_focus


func update_seed_label() -> void:
	seed_label.text = tr("迷宮の種: %d   (この層: %s)") % [game.run_seed, game.floor_title(game.level.def)]


func show_message(text: String, dur: float = 3.0) -> void:
	if text != "":
		Lang.reroll()          # 候補がいくつかある文は、出すたびに選び直す
		msg_label.text = ""    # 同じ文が続いても、作り直させる
	msg_label.text = text
	msg_t = dur


func _in_jelly(p) -> bool:
	return p.swallower != null and is_instance_valid(p.swallower) and p.swallower.is_in_group("jelly")


func _in_octopus(p) -> bool:
	return p.swallower != null and is_instance_valid(p.swallower) and p.swallower.is_in_group("octopus_boss")


# 膜に挟まれている間のゲージ: 膜がどれだけ閉じたか (QTE は押すキーと残り時間、迫る泡は残り秒数)
func _show_squeeze(sq) -> void:
	var fill := clampf(sq.press, 0.0, 1.0)
	var color := Color(0.75, 0.92, 1.0).lerp(Color(1.0, 0.55, 0.75), clampf(sq.press, 0.0, 1.0))
	if sq.mode == "pinned":
		struggle_label.text = tr("むぎゅうっ… シャボン玉に挟まれて動けない (あと %d 秒)") % ceili(maxf(sq.left_t, 0.0))
		fill = clampf(sq.left_t / maxf(sq.wait, 0.1), 0.0, 1.0)
		color = Color(1.0, 0.75, 0.9)
	elif sq.mode == "qte":
		struggle_label.text = tr("光ったキーを順に押して抜け出せ!  %d / %d") % [sq.qte_done, sq.QTE_N]
		fill = 1.0 if sq.endless() else clampf(sq.qte_left / maxf(sq.qte_total, 0.01), 0.0, 1.0)
		color = Color(1.0, 0.9, 0.5) if sq.qte_miss == 0 else Color(1.0, 0.6, 0.45)
		qte_label.text = "【 %s 】" % sq.QTE_NAMES.get(sq.qte_key, "")
	elif sq.endless():
		struggle_label.text = "ぎゅむむ… 好きなだけ挟まれていられる。連打で膜を押し返して抜け出そう"
	else:
		struggle_label.text = "ぎゅむむ… 膜が閉じてくる! 連打で押し返せ!  (ゲージ = 膜の閉じぐあい)"
	struggle_fill.offset_right = struggle_fill.offset_left + 512.0 * fill
	struggle_fill.color = color
	struggle_label.modulate = Color(1, 1, 1).lerp(Color(1.0, 1.0, 0.5), 0.5 + 0.5 * sin(blink * 12.0))


# ---- 主人公のひとりごと ----

func _build_speech() -> void:
	speech_panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1.0, 0.98, 1.0, 0.92)
	sb.border_color = Color(0.75, 0.6, 1.0, 0.95)
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(20)
	sb.content_margin_left = 20.0
	sb.content_margin_right = 20.0
	sb.content_margin_top = 8.0
	sb.content_margin_bottom = 10.0
	speech_panel.add_theme_stylebox_override("panel", sb)
	speech_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	speech_label = Label.new()
	speech_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED    # 書いたとおりに出す
	speech_label.add_theme_font_size_override("font_size", 24)
	speech_label.add_theme_color_override("font_color", Color(0.22, 0.12, 0.35))
	speech_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	speech_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	speech_panel.add_child(speech_label)
	speech_panel.visible = false
	play_ui.add_child(speech_panel)


func show_speech(text: String, dur: float = 3.2) -> void:
	speech_label.text = text
	# 長い文は折り返す
	var wide: float = speech_label.get_theme_font("font").get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
	speech_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wide > 520.0 else TextServer.AUTOWRAP_OFF
	speech_label.custom_minimum_size = Vector2(520.0, 0.0) if wide > 520.0 else Vector2.ZERO
	speech_t = dur
	speech_panel.visible = true
	speech_panel.reset_size()
	_move_speech()


func clear_speech() -> void:
	speech_t = 0.0
	if speech_panel != null:
		speech_panel.visible = false


func speech_busy() -> bool:
	return speech_t > 0.0


# 頭の上に出す。一人称や、頭が画面の外のときは、下のほうのまん中に
func _move_speech() -> void:
	var p = game.player
	var view: Vector2 = root.get_viewport_rect().size
	speech_panel.size = speech_panel.get_combined_minimum_size()
	var sz: Vector2 = speech_panel.size
	var at := Vector2(view.x * 0.5, view.y * 0.62)
	var head: Vector3 = p.global_position + Vector3(0, 2.15 * p.size_scale + p.float_y, 0)
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam != null and not p.view_fp() and not cam.is_position_behind(head):
		var s := cam.unproject_position(head)
		if s.x > 0.0 and s.x < view.x and s.y > 0.0 and s.y < view.y:
			at = s
	var pos := at - Vector2(sz.x * 0.5, sz.y)
	pos.x = clampf(pos.x, 16.0, view.x - sz.x - 16.0)
	pos.y = clampf(pos.y, 170.0, view.y - sz.y - 220.0)
	speech_panel.position = pos


func set_over(lives_left: int) -> void:
	if lives_left > 0:
		over_label.text = "泡に囚われてしまった…"
		over_sub.text = tr("気力が尽き、胸の灯がひとつ消えた…  (残りの灯 %d)") % lives_left
		over_cta.text = "クリック または Enter : 灯火からやり直す"
	else:
		over_label.text = "すべての灯が消えた…"
		var in_room: bool = game != null and game.room_play == "play"
		over_sub.text = "シャボン玉の中でぷかぷかと漂いつづける…  部屋はもとの姿にもどっていく。" if in_room else "シャボン玉の中でぷかぷかと漂いつづける…  迷宮はまた姿を変えてしまった。"
		over_cta.text = "クリック または Enter : 部屋のはじめからやり直す" if in_room else "クリック または Enter : 迷宮の入口からやり直す"


# ゲームオーバーの部屋の文字 (画面は暗くしない。部屋のようすを眺められるように)
func _build_ending() -> void:
	var s := _screen("ending", Color(0, 0, 0, 0.0))
	ending_title = _center_label(s, "GAME OVER", 96, Color(1.0, 0.82, 0.94), 0.06, 0.0)
	ending_sub = _center_label(s, "", 24, Color(0.95, 0.95, 1.0), 0.06, 128.0)
	ending_cta = _center_label(s, "", 21, Color(1.0, 0.95, 0.8), 0.92, 0.0)


# 魔女に敗れたときの選択
func _build_witch_over() -> void:
	var s := _screen("witch_over", Color(0.08, 0.02, 0.14, 0.78))
	_center_label(s, "泡の魔女に敗れた…", 72, Color(1.0, 0.82, 0.94), 0.17, 0.0)
	witch_sub = _center_label(s, "", 26, Color(0.95, 0.95, 1.0), 0.34, 0.0)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 22)
	_anchor(box, 0.5, 0.47, -360, 0, 720, 190)
	s.add_child(box)
	for item in [["コンティニュー (魔女の間の灯火から)    Enter", func() -> void: game.choose_continue()],
			["最後の部屋へ行く (ゲームオーバーの部屋)    G", func() -> void: game.choose_final()]]:
		var b := _button(box, item[0], 30, item[1])
		b.custom_minimum_size = Vector2(720, 70)
		# もがく連打 (SPACE など) で押してしまわないように、キーでは選ばれない部品にする
		b.focus_mode = Control.FOCUS_NONE
		witch_buttons.append(b)


func set_witch_over(lives_left: int) -> void:
	if lives_left > 0:
		witch_sub.text = tr("胸の灯がひとつ消えた…  (残りの灯 %d)") % lives_left
	else:
		witch_sub.text = "胸の灯はすべて消えた… それでもコンティニューすれば、灯がもう一度ともる。"


# test: 部屋づくりからの試し見 / witch: 魔女に敗れて最後の部屋を選んだ
func set_ending(test: bool, witch: bool = false) -> void:
	if test:
		ending_sub.text = "ゲームオーバーの部屋のようすを見ています"
		ending_cta.text = "Enter : 部屋づくりにもどる      ESC : メニュー      マウス : 見回す      連打 : もがく      H : 文字を隠す"
	else:
		ending_sub.text = "泡の魔女の泡に抱かれて、最後の部屋にやさしく包まれた…" if witch else "すべての灯が消えて、泡の迷宮にやさしく抱きとめられた…"
		ending_cta.text = "Enter : はじめから挑戦する      ESC : メニュー      マウス : 見回す      連打 : もがく      H : 文字を隠す"
	# はじめは大きく出して、少しすると眺めのじゃまにならないように薄くする
	if ending_tween != null and ending_tween.is_valid():
		ending_tween.kill()
	ending_title.modulate.a = 0.0
	ending_sub.modulate.a = 0.0
	ending_tween = ending_title.create_tween()
	ending_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	ending_tween.tween_property(ending_title, "modulate:a", 1.0, 1.6)
	ending_tween.parallel().tween_property(ending_sub, "modulate:a", 1.0, 1.6).set_delay(0.8)
	ending_tween.tween_interval(4.0)
	ending_tween.tween_property(ending_title, "modulate:a", 0.42, 2.0)
	ending_tween.parallel().tween_property(ending_sub, "modulate:a", 0.0, 2.0)


# ギャラリーのワープの一覧 (T キー)
func _build_warp_panel() -> void:
	warp_panel = PanelContainer.new()
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.05, 0.03, 0.14, 0.86)
	back.set_corner_radius_all(14)
	back.set_content_margin_all(16)
	warp_panel.add_theme_stylebox_override("panel", back)
	warp_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	play_ui.add_child(warp_panel)
	warp_panel.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	warp_panel.position = Vector2(24, 300)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	warp_panel.add_child(box)
	warp_title = _lbl(box, "", 20, Color(1.0, 0.95, 0.75))
	for i in 9:
		warp_lines.append(_lbl(box, "", 22))
	warp_panel.visible = false


func _update_warp_panel() -> void:
	warp_panel.visible = game.warp_menu and game.state == game.PLAY and game.touch == null   # スマホは touch.gd の一覧
	if not warp_panel.visible:
		warp_shown = ""
		return
	var key := "%s|%d|%s" % [game.gallery_arena, game.warp_group, game.Lang.lang]
	if key == warp_shown:
		return
	warp_shown = key
	var top: bool = game.gallery_arena == "" and game.warp_group < 0
	warp_title.text = "ワープ : 数字キーで分類を選ぶ  (T で閉じる)" if top else "ワープ : 数字キーで行き先を選ぶ  (BackSpace で戻る / T で閉じる)"
	var list: Array = game.warp_entries()
	for i in warp_lines.size():
		var l: Label = warp_lines[i]
		l.visible = i < list.size()
		if not l.visible:
			continue
		var e: Dictionary = list[i]
		var nm: String
		if top:
			nm = tr(e["name"])
		else:
			# 展示の案内文は、訳してから 1 行目だけを使う (戦いの場の名前は 2 行を 1 行に)
			var full: PackedStringArray = tr(e["title"]).split("\n")
			nm = "  ".join(full) if e.get("join", false) else full[0]
		l.text = "%d : %s" % [i + 1, nm]
	warp_panel.reset_size()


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
	if screen_name == "title":
		_refresh_course()
	start_button.modulate = Color(1, 1, 1).lerp(Color(1.0, 0.97, 0.8), 0.5 + 0.5 * sin(blink * 3.0))
	msg_t = maxf(0.0, msg_t - delta)
	banner_t = maxf(0.0, banner_t - delta)
	msg_label.modulate.a = _fade_alpha(msg_t)
	banner_label.modulate.a = _fade_alpha(banner_t, 1.0)

	if game == null or game.player == null:
		return
	_update_photo_ui(delta)
	var p = game.player
	if speech_t > 0.0:
		if not get_tree().paused:
			speech_t -= delta
		speech_panel.modulate.a = _fade_alpha(speech_t, 0.4)
		if speech_t <= 0.0:
			speech_panel.visible = false
		else:
			_move_speech()
	gallery_hint.visible = game.sandbox() and game.state == game.PLAY and game.touch == null
	var hint_text := "T : ワープ    C : 体についた泡をぜんぶ解除    X : いまの姿の分身を置く    Z : 近くの分身を片づける" if game.gallery_mode \
			else "C : 体についた泡をぜんぶ解除    X : いまの姿の分身を置く    Z : 近くの分身を片づける"
	if gallery_hint.text != hint_text:
		gallery_hint.text = hint_text
	_update_warp_panel()
	# 本編で説明の文を出さない設定のときは、操作の案内も出さない (ゲージは出す)
	var hush: bool = game.quiet()
	help_label.visible = not hush and game.touch == null
	struggle_label.visible = not hush
	var ratio: float = clampf(p.hp / p.max_hp, 0.0, 1.0)
	hp_fill.offset_right = hp_fill.offset_left + 320.0 * ratio
	var full_col := Color(0.35, 0.78, 1.0) if game.opt("meter") == 1 else Color(1.0, 0.45, 0.7)
	hp_fill.color = full_col if ratio > 0.3 else Color(1.0, 0.25, 0.3).lerp(Color.WHITE, 0.3 + 0.3 * sin(blink * 10.0))
	hp_label.text = str(int(ceil(p.hp)))
	key_label.text = tr("虹のしずく × %d") % p.keys
	if p.unlimited_items():
		charm_label.text = tr("香水 × ∞  [R]      泡除けの護符 × ∞  [Q]")
	elif p.remedies > 0:
		charm_label.text = tr("香水 × %d  [R]      泡除けの護符 × %d  [Q]") % [p.remedies, p.charms]
	else:
		charm_label.text = tr("泡除けの護符 × %d  [Q]") % p.charms
	life_label.text = tr("灯") + " " + "●".repeat(maxi(game.lives, 0)) + "○".repeat(maxi(0, game.START_LIVES - game.lives)) + "   " + tr("かけら %d/3") % game.embers
	needle_label.text = tr("針") + " " + "◆".repeat(p.needles) + "◇".repeat(p.NEEDLE_MAX - p.needles)
	needle_label.modulate.a = 1.0 if p.needles < p.NEEDLE_MAX else 0.75

	var lines: Array = []
	var squeezed: bool = p.squeeze != null and is_instance_valid(p.squeeze)
	if squeezed:
		lines.append(["● 膜に挟まれている!", Color(0.75, 0.92, 1.0)])
	elif p.captured:
		var draining: bool = game.opt("drain_pct") > 0
		if p.swallowed and _in_jelly(p):
			lines.append(["● クラゲのかさの中!  気力が減っていく…" if draining else "● クラゲのかさの中!", Color(1.0, 0.75, 0.95)])
		elif p.swallowed and _in_octopus(p):
			lines.append(["● タコの頭の中!  気力が吸われていく…" if draining else "● タコの頭の中!", Color(1.0, 0.7, 0.92)])
		elif p.swallowed:
			lines.append(["● スライムの中!  気力が減っていく…" if draining else "● スライムの中!", Color(0.6, 1.0, 0.85)])
		else:
			lines.append(["● 閉じ込め中!  気力が減っていく…" if draining else "● 閉じ込め中!", Color(1.0, 0.6, 0.9)])
	if p.snare_t > 0.0:
		lines.append(["● 触手に足をとらえられている!  連打でほどく", Color(1.0, 0.75, 0.95)])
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
		elif p.dominant_bound():
			extra += tr("  (利き手: 針の連射がおそい)")
		lines.append([tr("● 泡の手錠・足かせ: %s%s") % [Lang.join(parts), extra], FX.kind_color("bind")])
	for k in p.status:
		var c: Color = FX.kind_color("hypno" if k == "sleep" else ("sleepy" if k == "doze" else k)).lerp(Color.WHITE, 0.35)
		var sname: String = tr(p.STATUS_NAMES.get(k, k))
		if k == "sleepy":
			lines.append([tr("● %s  %d / %d  (%d秒)") % [sname, p.sleepy_n, p.SLEEPY_NEED, int(ceil(p.status[k]))], c])
		elif k == String(game.gimmick):
			lines.append([tr("● %s  (この層の間ずっと)") % sname, c])
		elif float(p.status[k]) > 99999.0:
			lines.append([tr("● %s  (消えない)") % sname, c])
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
	qte_label.visible = squeezed and p.squeeze.mode == "qte" and game.state == game.PLAY
	if squeezed:
		_show_squeeze(p.squeeze)
	elif p.captured:
		var sr: float = clampf(p.cap_progress / maxf(p.cap_strength, 1.0), 0.0, 1.0)
		if p.swallowed:
			if p.auto_release():
				struggle_label.text = "クラゲのかさの中でゆらゆら… 連打すると、少し早く吐き出される" if _in_jelly(p) else ("タコの頭の中でぷかぷか… 連打すると、少し早く吐き出される" if _in_octopus(p) else "スライムの中でぷかぷか… 連打すると、少し早く吐き出される")
				sr = clampf(1.0 - p.swallow_t / maxf(p.swallow_total, 0.1), 0.0, 1.0)
			else:
				struggle_label.text = "クラゲのかさの中! 連打でゲージをためて、外へ抜け出せ!" if _in_jelly(p) else ("タコの頭の中! 連打でゲージをためて、外へ抜け出せ!" if _in_octopus(p) else "スライムの中! 連打でゲージをためて、体の外へ抜け出せ!")
		elif p.swept:
			struggle_label.text = "泡の天井に包み込まれた… このまま塔のてっぺんからやり直し"
			sr = 0.0
		elif p.ride != null:
			struggle_label.text = "ころころ… 回りつづける! 転がりながら連打で割れ!"
		elif p.is_carried():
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
	crosshair.visible = not p.captured and not game.photo.cam_active()
	var want_dark := 1.0 if p.has_status("dark") else 0.0
	dark_amount = move_toward(dark_amount, want_dark, delta * 2.0)
	dark_mat.set_shader_parameter("amount", dark_amount)

	var want_blind := 1.0 if p.has_status("blind") else 0.0
	blind_amount = move_toward(blind_amount, want_blind, delta * 3.0)
	blind_mat.set_shader_parameter("amount", blind_amount)
	var want_cap := 1.0 if p.captured and not p.swallowed and not squeezed else 0.0
	gel_amount = move_toward(gel_amount, 1.0 if p.swallowed else 0.0, delta * 3.0)
	gel_mat.set_shader_parameter("amount", gel_amount)
	gel_mat.set_shader_parameter("depth", 1.0 if p.view_fp() else 0.0)
	cap_amount = move_toward(cap_amount, want_cap, delta * 3.0)
	cap_mat.set_shader_parameter("amount", cap_amount)
	# 一人称で閉じ込められると、「泡視界」(白い泡) を少し強くしたような、白くかすんだ泡の膜ごしの視界になる
	#  (泡視界: 穴 0.07 / 縁 0.42 / 最大 0.7 / 最小 0.1 → 穴をせまく、全体をもう一段白く)
	cap_fp = move_toward(cap_fp, 1.0 if p.view_fp() else 0.0, delta * 4.0)
	#  濃さと、まん中の見える範囲はオプションで変えられる
	var thick: float = clampi(game.opt("fp_thick"), 0, FP_THICK_MAX) / 100.0
	var wide: float = clampi(game.opt("fp_hole"), FP_HOLE_MIN, FP_HOLE_MAX) / 100.0
	cap_mat.set_shader_parameter("hole", lerpf(0.3, FP_HOLE * wide, cap_fp))
	cap_mat.set_shader_parameter("edge", lerpf(0.8, FP_EDGE * wide, cap_fp))
	cap_mat.set_shader_parameter("max_alpha", lerpf(0.55, FP_ALPHA_EDGE * thick, cap_fp))
	cap_mat.set_shader_parameter("min_alpha", lerpf(0.0, FP_ALPHA_CENTER * thick, cap_fp))
	cap_mat.set_shader_parameter("irid_mix", lerpf(0.3, 0.26, cap_fp))
	cap_mat.set_shader_parameter("film", 0.0)

	prompt_label.text = game.prompt_text
	event_label.text = game.event_text
	event_label.modulate = Color(1, 1, 1).lerp(Color(1.0, 0.6, 0.6), 0.5 + 0.5 * sin(blink * 6.0)) if game.event_text != "" else Color.WHITE
	gimmick_label.text = ((tr("部屋の異変") if not game.custom_room.is_empty() else tr("層の異変")) + ": " + tr(game.gimmick_name())) if game.gimmick != "" else ""
	goal_label.text = game.room_rule_text()
	# 泡の大塔: 地図の下に、いまの高さと水面の高さ
	if game.level != null and game.level.tower != null:
		gimmick_label.text = tr("高さ %d m  /  水面 %d m") % [ceili(maxf(p.global_position.y - 0.3, 0.0)), ceili(maxf(game.level.tower.water_y, 0.0))]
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
