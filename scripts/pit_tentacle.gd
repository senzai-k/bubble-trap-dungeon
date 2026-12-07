extends Node3D
# シャボンオクトパスの戦いの場の仕掛け: 崩れた床の穴から生えてくる、虹色の触手。
#  床が割れる (trapdoor.gd の warn → 崩れる) と、その穴から立ち上がる。穴は触手が生えている間は元に戻らない。
#  action  "sweep" 薙ぎ払い: 床の光る点の上を、横にふり抜く (当たると吹き飛ばされる。高く跳べば越えられる)。
#                  ねらいは、ふり抜く直前までプレイヤーを追う。side は向き。double なら、ふり抜いたあとで逆にも戻る。
#          "shoot" 吸盤から泡を撃つ (吸盤が光ってから、ねらって順に撃つ)
#          "snare" 足をとらえる: 足もとへすばやく伸びて、足首にからみつく。とらえられるとほとんど動けず、跳べない (連打でほどける)。
#          "coil"  包みこみ: 複数本 (group) が別々の穴から伸びて、体のまわりをらせんにまく。側面で、いろいろな向きから押してくる。
#                  輪の中にいると膜に挟まれた状態 (squeeze.gd の "coil") になり、押し返せないと泡に包まれる。
#                  grip_limb が 0〜3 (右手・左手・右足・左足) のときは、体ではなくその手足首にまきつく。4 本そろうと大の字にされる (squeeze.gd の spread)。
#                  巻きつく高さ・輪の大きさ・つかむ位置は、モーション設定の「触手の当て方」(motion.gd の tent)。
#          "press" 包囲: 複数本 (group) が別々の穴から伸びて、上から・横から・斜めから、先についた泡で挟みこむ (スライムに囲まれたときのように)。
#                  先に泡 (tip_bub) をつけて体を取りかこみ、そろうと膜に挟まれた状態 (squeeze.gd の "tangle") になる。
#                  触手は、挟んでいる間も膜のうしろを追って押しつける。押し返せないと泡に包まれる。
#  立ち上がる (rise) → ねらう (aim。光って合図) → 動く (act) → [つかまえている (hold)] → ほどく・沈む (sink)。ボス (octo_boss.gd) が作る。
#  触手は針では割れない (戦う相手は本体)。グループ boss_prop に入れてあるので、戦いが終わると片づく。

const FX = preload("res://scripts/fx.gd")
const Squeeze = preload("res://scripts/squeeze.gd")
const Motion = preload("res://scripts/motion.gd")

const SEGS := 26
const BASE_DEPTH := 0.5       # 穴の底 (泡だまり) の水面より下から生える
const ARM_Y := 0.95           # 横に伸びたところの、床からの高さ
const REACH_MAX := 7.2
const RISE_T := 0.6
const SINK_T := 0.7
const UNWIND_T := 0.5         # まきついた触手がほどけるまで
const SWEEP_AIM := 1.0
const SWEEP_LOCK := 0.3       # ふり抜く直前のこの時間は、ねらいを変えない
const SWEEP_T := 0.62
const SWEEP_HALF := 1.25      # 薙ぎ払う角度の半分 (ラジアン)
const SWEEP_BACK_T := 0.5     # 戻りの薙ぎ払い
const KNOCK := 12.0           # 吹き飛ばす強さ (横向き。上へはほとんど飛ばさない)
const SHOOT_AIM := 0.7
const SHOT_AT := [0.0, 0.28, 0.56, 0.84, 1.12]
const SHOT_SPEED := 6.8
const SNARE_AIM := 0.8
const SNARE_LUNGE := 0.36
const SNARE_HIT := 1.0        # 足もとのこの中にいると、足をとらえられる
const SNARE_TIME := 5.0
const COIL_AIM := 0.55
const COIL_T := 0.85          # まきつくまで
const COIL_LOCK := 0.55       # まきつきはじめて、この割合を過ぎたら輪の中心を動かさない
const COIL_HIT := 1.5         # 輪がそろったとき、中心のこの中にいると挟まれる
const RHO_FAR := 1.1          # 輪の半径 (はじめ)
const RHO_NEAR := 0.56        # 輪の半径 (押しつけきったとき。体のすぐ外がわ)
const HELIX_SPLIT := 0.5      # 道のりのうち、穴から輪まで伸びる部分 (残りが、まきつく部分)
const PRESS_ELEV := [1.25, 0.12, 0.6, 0.95]   # "press": 体の中心から見た触手の先の高さ (ラジアン)。上・横・斜め・斜め上 (どの 3 本にも、上・横・斜めがそろう)。水平の向きは穴の向きで決まる
const PRESS_DIST := 1.0       # "press": 泡が迫ってくる前の、体の中心から泡までの距離

var game
var boss
var vine := false             # アルラウネの蔓 (緑で、虹色ではない)
var preview := false          # モーション画面の見本 (ゲームなし。preview_grip() で形を決める)
var preview_motion: Dictionary = {}
var grip_limb := -1           # "coil": 0 右手 / 1 左手 / 2 右足 / 3 左足の手足首をつかむ (-1 は体にまきつく)
var leg_root: Node3D = null   # 本体の足から伸びる触手 (近づいたときの絡めとり)。穴ではなく、この足のつけ根から出る (足は触手のあいだ隠れる)
var action := "sweep"
var kinds: Array = ["bind"]
var tile: Node3D = null       # 崩れた床 (trapdoor.gd)
var group: Dictionary = {}    # "coil": 仲間の触手 {"members": [], "total": 3, "done": false}
var slot := 0                 # "coil": 仲間の中の番号 (まきつく高さが変わる)
var side := 1.0               # "sweep": 薙ぎ払う向き (+1 / -1)
var double := false           # "sweep": 戻りもふり抜く
var yaw := 0.0
var yaw_a := 0.0
var yaw_b := 0.0
var yaw_vel := 0.0
var reach := 0.0
var reach_goal := 5.0
var rise := 0.0
var grow := 0.0               # "snare" / "coil": どこまで伸びたか (0〜1)
var grow_sink := 0.0
var state := "rise"
var st := 0.0
var t := 0.0
var shot_i := 0
var hit_done := false
var back_swing := false
var resolved := false
var released := false
var ready_to_close := false
var resolved_miss := false    # "press": 挟めなかった (輪の外へ逃げられた)
var hold_limit := 0.0
var prime := 0.0
var base_y := 0.0
var sq: Node3D = null         # "coil" / "press": いま挟んでいる膜 (squeeze.gd)
var press_dir := Vector3.UP   # "press": 体の中心から、この触手の先がある向き (単位ベクトル)
var tip_bub: MeshInstance3D = null   # "press": 先についた泡 (挟みこむ前の見た目。挟んでいる間は膜が代わる)
var hx_c := Vector3.ZERO      # らせんの中心 (このノードのローカル座標。足もと)
var hx_sgn := 1.0
var hx_y0 := 0.15
var hx_y1 := 1.0
var hx_turns := 1.1
var hx_rho := RHO_FAR
var r_tip := 0.14
var segs: Array = []
var suckers: Array = []
var marks: Array = []
var pts: Array = []
var skin_mat: ShaderMaterial
var sucker_mat: StandardMaterial3D


func _ready() -> void:
	if preview:
		set_process(false)
		_build_look()
		return
	add_to_group("boss_prop")
	base_y = float(game.level.PIT_Y) - BASE_DEPTH
	if leg_root != null:
		base_y = leg_root.global_position.y - global_position.y
		leg_root.visible = false
		rise = 1.0
		state = "aim"
	_build_look()
	var p = game.player
	var pp: Vector3 = p.global_position
	match action:
		"sweep":
			for i in 10:
				var m := FX.mesh(self, FX.cyl(0.42, 0.42, 0.04, 14), _mark_mat())
				m.visible = false
				marks.append(m)
			_aim_sweep(pp, p)
			yaw = yaw_a
			reach_goal = clampf(Vector2(pp.x - global_position.x, pp.z - global_position.z).length() + 1.6, 3.5, REACH_MAX)
		"shoot":
			yaw = _yaw_to(pp)
			reach_goal = 3.2
		"snare":
			r_tip = 0.1
			hx_rho = 0.3
			hx_y0 = 0.08
			hx_y1 = 0.75
			hx_turns = 1.7
			hx_sgn = 1.0 if randf() < 0.5 else -1.0
			hx_c = to_local(Vector3(pp.x, 0.0, pp.z))
		"press":
			r_tip = 0.2
			hx_c = to_local(Vector3(pp.x, 0.0, pp.z))
			var away := Vector3(global_position.x - pp.x, 0.0, global_position.z - pp.z)
			if away.length() < 0.1:
				away = Vector3.FORWARD
			away = away.normalized()
			var el: float = PRESS_ELEV[slot % PRESS_ELEV.size()]
			press_dir = (away * cos(el) + Vector3.UP * sin(el)).normalized()
			tip_bub = FX.kind_bubble(kinds[0] if not kinds.is_empty() else "bind", 0.6)
			tip_bub.visible = false
			add_child(tip_bub)
		"coil":
			r_tip = 0.2
			hx_rho = _far_rho()
			hx_y0 = 0.12 + (0.55 if leg_root != null else 0.34) * float(slot) + _tent("coil_y") * 0.01 * _body_k()
			hx_y1 = hx_y0 + 0.95
			hx_turns = 1.1
			if grip_limb >= 0:
				r_tip = 0.15
				hx_turns = 1.7
			hx_sgn = 1.0 if slot % 2 == 0 else -1.0
			hx_c = to_local(Vector3(pp.x, 0.0, pp.z))
	_compute()


# 見た目の部品 (節と吸盤・葉)
func _build_look() -> void:
	skin_mat = FX.bubble_mat(Color(0.95, 0.75, 1.0), 0.1, 0.02)
	skin_mat.set_shader_parameter("rainbow", 1.0)
	skin_mat.set_shader_parameter("alpha_base", 0.16)
	skin_mat.set_shader_parameter("alpha_rim", 0.9)
	skin_mat.set_shader_parameter("glow", 1.2)
	sucker_mat = FX.mat(Color(1.0, 0.85, 0.93, 0.92), 0.25, 0.0, 0.5)
	if vine:
		# 蔓: 緑の半透明。吸盤のかわりに、ところどころに桃色のつぼみ
		skin_mat = FX.bubble_mat(Color(0.5, 0.9, 0.4), 0.55, 0.02)
		skin_mat.set_shader_parameter("rainbow", 0.0)
		skin_mat.set_shader_parameter("alpha_base", 0.42)
		skin_mat.set_shader_parameter("alpha_rim", 0.95)
		skin_mat.set_shader_parameter("glow", 0.45)
		skin_mat.set_shader_parameter("alpha_base", 0.9)       # ツタは、ほぼ中身のつまった緑
		sucker_mat = FX.mat(Color(0.42, 0.74, 0.34), 0.6)
	for i in SEGS:
		segs.append(FX.mesh(self, FX.sphere(1.0, 14), skin_mat))
	for i in 6:
		# ツタは吸盤のかわりに、まっすぐな茎のところどころに葉をつける (ボコボコさせない)
		suckers.append(FX.mesh(self, FX.sphere(1.0 if vine else 0.1, 8), sucker_mat))
	for i in SEGS + 1:
		pts.append(Vector3.ZERO)


# モーション画面の見本: 手足首 (grip) にまきついた形にする。このノードは触手の根もと
func preview_grip(grip: Vector3, limb: int, tm: float) -> void:
	action = "coil"
	grip_limb = limb
	state = "hold"
	rise = 1.0
	grow = 1.0
	t = tm
	base_y = 0.0
	r_tip = 0.15
	hx_turns = 1.7
	hx_sgn = 1.0 if limb % 2 == 0 else -1.0
	var lp := to_local(grip)
	hx_c = Vector3(lp.x, 0.0, lp.z)
	hx_y0 = lp.y - 0.15
	hx_y1 = lp.y + 0.15
	_compute()


func _exit_tree() -> void:
	if leg_root != null and is_instance_valid(leg_root):
		leg_root.visible = true
	if tile != null and is_instance_valid(tile):
		tile.release_hold(2.5)
	if game != null and game.player != null and game.player.snare_by == self:
		game.player.release_snare()


func _mark_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(1.0, 0.55, 0.85, 0.5)
	return m


func _yaw_to(world: Vector3) -> float:
	return atan2(-(world.x - global_position.x), -(world.z - global_position.z))


func _dir(y: float) -> Vector3:
	return Vector3(-sin(y), 0.0, -cos(y))


# モーション設定の「触手の当て方」の値 (単位は motion.gd の TENT_KEYS の説明)
func _tent(key: String) -> float:
	if preview:
		return Motion.tent(preview_motion, key)
	if game == null or game.player == null:
		return float(Motion.TENT_STD[key])
	return Motion.tent(game.player.motion, key)


func _body_k() -> float:
	return game.player.size_scale if game != null and game.player != null else 1.0


# 輪の半径 (はじめ・押しつけきったとき)。手足首をつかむときは小さい輪
func _far_rho() -> float:
	return (0.34 if grip_limb >= 0 else RHO_FAR) * _tent("coil_r") * 0.01


func _near_rho() -> float:
	return (0.17 if grip_limb >= 0 else RHO_NEAR) * _tent("coil_r") * 0.01


# 手足首をつかむとき: 輪の中心と高さを、いまの手足首に合わせる
func _grip_follow() -> void:
	var gp: Vector3 = game.player.tent_grip(grip_limb)
	var lp := to_local(gp)
	hx_c = Vector3(lp.x, 0.0, lp.z)
	hx_y0 = lp.y - 0.15
	hx_y1 = lp.y + 0.15


func _helix() -> bool:
	return action == "snare" or action == "coil" or action == "press"


# プレイヤーの少し先 (動いている向き) をねらう
func _lead(p, pp: Vector3) -> Vector3:
	return pp + Vector3(p.velocity.x, 0.0, p.velocity.z) * 0.45


func _aim_sweep(pp: Vector3, p) -> void:
	var a := _yaw_to(_lead(p, pp))
	yaw_a = a - side * SWEEP_HALF
	yaw_b = a + side * SWEEP_HALF


# 穴 (このノード) から輪まで、そしてまきつく道のり (ローカル座標)。u は 0〜1
func _helix_path(u: float) -> Vector3:
	if action == "press":
		return _press_path(u)
	var phi0 := atan2(-hx_c.z, -hx_c.x)
	if u <= HELIX_SPLIT:
		var a := u / HELIX_SPLIT
		var entry := Vector3(hx_c.x + cos(phi0) * hx_rho, hx_y0, hx_c.z + sin(phi0) * hx_rho)
		var h := smoothstep(0.1, 1.0, a)
		var v := smoothstep(0.0, 0.7, a)
		return Vector3(entry.x * h, lerpf(base_y, entry.y, v) + sin(a * PI) * 0.8, entry.z * h)
	var b := (u - HELIX_SPLIT) / (1.0 - HELIX_SPLIT)
	var phi := phi0 + hx_sgn * TAU * hx_turns * b
	return Vector3(hx_c.x + cos(phi) * hx_rho, lerpf(hx_y0, hx_y1, b), hx_c.z + sin(phi) * hx_rho)


# "press": 先の行き先 (ローカル座標)。挟んでいる間は、膜のうしろ (外がわ) を追う
func _press_goal() -> Vector3:
	if sq != null and is_instance_valid(sq) and not sq.done and slot < sq.membranes.size():
		var node: Node3D = sq.membranes[slot]["node"]
		return to_local(node.global_position + press_dir * 0.55)
	return to_local(to_global(hx_c) + Vector3(0, 1.0, 0) + press_dir * (PRESS_DIST + 0.55))


# "press": 穴から立ち上がって、行き先へ弧をえがく (u は 0〜1)
func _press_path(u: float) -> Vector3:
	var g := _press_goal()
	var p0 := Vector3(0, base_y, 0)
	var p1 := Vector3(g.x * 0.2, base_y + 3.4, g.z * 0.2)
	var p2 := g + press_dir * 1.3 + Vector3(0, 0.6, 0)
	var k := 1.0 - u
	return p0 * k * k * k + p1 * (3.0 * k * k * u) + p2 * (3.0 * k * u * u) + g * (u * u * u)


# 触手の形 (ローカル座標。このノードは穴のまん中の、床の高さ)
func _compute() -> void:
	var shift := (1.0 - rise) * (ARM_Y - base_y + 0.8)
	if _helix():
		if grip_limb >= 0 and action == "coil" and state != "sink" and not preview:
			_grip_follow()
		_update_ring()
		for i in SEGS + 1:
			var u := minf(float(i) / float(SEGS), grow)
			var pt := _helix_path(u)
			pt.y += sin(t * 3.1 + u * 5.0) * 0.05 * u - shift
			pts[i] = pt
	else:
		var lag := yaw_vel * 0.09
		for i in SEGS + 1:
			var s := float(i) / float(SEGS)
			var up := smoothstep(0.0, 0.5, s)
			var y := lerpf(base_y, ARM_Y, up) - shift
			var rr := reach * smoothstep(0.26, 1.0, s)
			var ys := yaw - lag * s
			var d := _dir(ys)
			var perp := Vector3(cos(ys), 0.0, -sin(ys))
			var wob := 0.3 if state == "act" else 1.0
			if vine:
				wob *= 0.25      # ツタは、まっすぐのびる
			var wave := sin(t * 2.6 + s * 7.0) * 0.2 * s * wob
			y += sin(t * 3.1 + s * 5.0) * 0.08 * s * (0.3 if vine else 1.0)
			pts[i] = Vector3(0, y, 0) + d * rr + perp * wave
	var span := maxf(grow, 0.3) if _helix() else 1.0
	for i in SEGS:
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		var seg_dir := b - a
		var ln := seg_dir.length()
		var mid := (a + b) * 0.5
		var sm := minf(1.0, (float(i) + 0.5) / float(SEGS) / span)
		var r := lerpf(0.3 if preview else 0.5, r_tip, pow(sm, 0.85))
		if vine:
			r = lerpf(0.17, 0.075, sm)       # 細くて、太さがほぼ一定のツタ
		var m: MeshInstance3D = segs[i]
		if ln < 0.001:
			m.scale = Vector3.ONE * 0.001
			continue
		var upv := Vector3.UP if absf(seg_dir.normalized().y) < 0.97 else Vector3.RIGHT
		var basis := Basis.looking_at(seg_dir.normalized(), upv).scaled_local(Vector3(r, r, ln * 0.62 + r * 0.25))
		if vine:
			basis = Basis.looking_at(seg_dir.normalized(), upv).scaled_local(Vector3(r, r, ln * 0.58 + r * 0.9))
		m.transform = Transform3D(basis, mid)
	if vine:
		# 葉: ところどころに、左右ちがいに
		for k in suckers.size():
			var li := clampi(int(float(SEGS) * (0.14 + 0.13 * float(k)) * (1.0 if not _helix() else span)), 0, SEGS - 1)
			var la: Vector3 = pts[li]
			var lb: Vector3 = pts[mini(li + 1, SEGS)]
			var dv: Vector3 = (lb - la).normalized() if lb.distance_to(la) > 0.001 else Vector3.UP
			var out := dv.cross(Vector3.UP)
			if out.length() < 0.1:
				out = Vector3.RIGHT
			out = out.normalized() * (1.0 if k % 2 == 0 else -1.0)
			var lsm := minf(1.0, float(li) / float(SEGS) / span)
			var lf := suckers[k] as Node3D
			lf.transform = Transform3D(Basis.looking_at(out + dv * 0.5 + Vector3.UP * 0.25, Vector3.UP).scaled_local(Vector3(0.18, 0.035, 0.4)), (la + lb) * 0.5 + out * lerpf(0.17, 0.075, lsm) * 0.9)
			lf.visible = float(li) / float(SEGS) <= maxf(grow, 0.3) + 0.001 if _helix() else true
	# 吸盤: 先に近い節の、下がわ
	for k in (0 if vine else suckers.size()):
		var idx := mini(SEGS - 1, int(float(SEGS) * (0.5 + 0.07 * float(k)) * (1.0 if not _helix() else span)))
		var a2: Vector3 = pts[idx]
		var b2: Vector3 = pts[mini(idx + 1, SEGS)]
		var sm2 := minf(1.0, float(idx) / float(SEGS) / span)
		(suckers[k] as Node3D).position = (a2 + b2) * 0.5 + Vector3(0, -lerpf(0.3 if preview else 0.5, r_tip, pow(sm2, 0.85)) * 0.8, 0)
	var glow := clampf(prime, 0.0, 1.0)
	sucker_mat.emission_enabled = true
	sucker_mat.emission_energy_multiplier = 0.3 + glow * 3.5
	skin_mat.set_shader_parameter("pulse", glow * 1.5)
	visible = rise > 0.01
	if tip_bub != null:
		var showing: bool = (sq == null or not is_instance_valid(sq) or sq.done) and state != "sink" and rise > 0.3 and not resolved_miss
		tip_bub.visible = showing
		if showing:
			tip_bub.position = pts[SEGS] - press_dir * 0.55
			tip_bub.scale = Vector3.ONE * (0.6 + 0.04 * sin(t * 6.0) + prime * 0.08)


# まきつく輪の半径: 挟んでいる間は、押し返すほど広がり、押されるほど縮む
func _update_ring() -> void:
	if action != "coil":
		return
	if preview:
		hx_rho = lerpf(_far_rho(), _near_rho(), 0.75)
		return
	if sq != null and is_instance_valid(sq) and not sq.done:
		var turn := 1.0 if slot % 2 == 0 else -1.0
		var kick := 0.4 if grip_limb >= 0 else 1.0
		hx_rho = lerpf(_far_rho(), _near_rho(), clampf(sq.press, 0.0, 1.0)) + (sq.jig * 0.7 + sq.sway * turn) * kick
	else:
		hx_rho = _far_rho() if not released else hx_rho


# 先 (世界座標)
func tip() -> Vector3:
	return to_global(pts[SEGS])


func sucker_pos(k: int) -> Vector3:
	return (suckers[clampi(k, 0, suckers.size() - 1)] as Node3D).global_position


func _process(delta: float) -> void:
	if boss == null or not is_instance_valid(boss) or boss.dead:
		queue_free()
		return
	t += delta
	st += delta
	var p = game.player
	var pp: Vector3 = p.global_position
	var prev_yaw := yaw
	match state:
		"rise":
			var u := clampf(st / RISE_T, 0.0, 1.0)
			rise = u * u * (3.0 - 2.0 * u)
			if _helix():
				grow = 0.3 * u
			else:
				reach = reach_goal * u * u
			if st >= RISE_T:
				_enter("aim")
		"aim":
			prime = minf(1.0, st / _aim_time())
			_aim(delta, p, pp)
			if st >= _aim_time():
				_enter("act")
		"act":
			_act(delta, p, pp)
		"hold":
			hold_limit -= delta
			_hold(p)
			if released or hold_limit <= 0.0:
				_enter("sink")
		"sink":
			_sink(delta)
			if st >= _sink_total():
				queue_free()
				return
	yaw_vel = lerpf(yaw_vel, angle_difference(prev_yaw, yaw) / maxf(delta, 0.001), minf(1.0, delta * 12.0))
	_compute()


func _aim_time() -> float:
	match action:
		"sweep":
			return SWEEP_AIM
		"shoot":
			return SHOOT_AIM
		"snare":
			return SNARE_AIM
	return 0.2 if leg_root != null else COIL_AIM


func _sink_total() -> float:
	return SINK_T + (UNWIND_T if _helix() and grow_sink > 0.35 else 0.0)


func _sink(delta: float) -> void:
	prime = maxf(0.0, prime - delta * 3.0)
	for m in marks:
		(m as Node3D).visible = false
	var wind := UNWIND_T if _helix() and grow_sink > 0.35 else 0.0
	if st < wind:
		grow = lerpf(grow_sink, 0.3, st / wind)
		return
	if _helix():
		grow = 0.3
	var u2 := clampf((st - wind) / SINK_T, 0.0, 1.0)
	rise = 1.0 - u2 * u2 * (3.0 - 2.0 * u2)


func _aim(delta: float, p, pp: Vector3) -> void:
	match action:
		"sweep":
			# ふり抜く直前までは、プレイヤーを追って向きを変える (歩きまわっても、薙ぎ払いからは逃げきれない)
			if st < SWEEP_AIM - SWEEP_LOCK:
				_aim_sweep(pp, p)
				var flat := Vector2(pp.x - global_position.x, pp.z - global_position.z)
				reach_goal = clampf(flat.length() + 1.6, 3.5, REACH_MAX)
			yaw = lerp_angle(yaw, yaw_a, minf(1.0, delta * 10.0))
			reach = lerpf(reach, reach_goal, minf(1.0, delta * 6.0))
			for i in marks.size():
				_place_mark(i)
		"shoot":
			yaw = lerp_angle(yaw, _yaw_to(pp), minf(1.0, delta * 3.0))
		"snare":
			hx_c = hx_c.lerp(to_local(Vector3(pp.x, 0.0, pp.z)), minf(1.0, delta * 9.0))
			grow = 0.3 + 0.04 * sin(t * 9.0)
		"coil", "press":
			if grip_limb < 0:
				hx_c = hx_c.lerp(to_local(Vector3(pp.x, 0.0, pp.z)), minf(1.0, delta * 5.0))
			grow = 0.3 + 0.04 * sin(t * 7.0 + float(slot))


func _enter(s: String) -> void:
	state = s
	st = 0.0
	if s == "act":
		match action:
			"sweep":
				hit_done = false
				game.sfx.play_at("wind", global_position + Vector3(0, 1, 0), 2.0)
			"shoot":
				shot_i = 0
				prime = 1.0
			"snare":
				game.sfx.play_at("charge", global_position + Vector3(0, 1, 0), 0.0)
			"coil", "press":
				game.sfx.play_at("charge", global_position + Vector3(0, 1, 0), 0.0)
	elif s == "sink":
		prime = 0.0
		grow_sink = grow
		if sq != null and is_instance_valid(sq) and not sq.done:
			sq = null


func _place_mark(i: int) -> void:
	var m: MeshInstance3D = marks[i]
	m.visible = true
	var u := float(i % 5) / 4.0
	var ring := 0 if i < 5 else 1
	var y_ang := lerpf(yaw_a, yaw_b, u)
	var rr := reach_goal * (0.95 if ring == 0 else 0.62)
	m.position = _dir(y_ang) * rr + Vector3(0, 0.05, 0)
	var pulse := 0.35 + 0.35 * sin(t * 12.0 + float(i))
	(m.material_override as StandardMaterial3D).albedo_color.a = pulse * clampf(st / 0.3, 0.0, 1.0)


func _act(delta: float, p, pp: Vector3) -> void:
	match action:
		"sweep":
			var span := SWEEP_BACK_T if back_swing else SWEEP_T
			var u := clampf(st / span, 0.0, 1.0)
			var e := u * u * (3.0 - 2.0 * u)
			yaw = lerpf(yaw_b, yaw_a, e) if back_swing else lerpf(yaw_a, yaw_b, e)
			for i in marks.size():
				(marks[i] as Node3D).visible = u < 0.4
			if not hit_done and not p.captured and not p.frozen and p.invuln <= 0.0:
				_sweep_hit(p, pp)
			if st >= span + 0.12:
				if double and not back_swing:
					back_swing = true
					hit_done = false
					st = 0.0
					game.sfx.play_at("wind", global_position + Vector3(0, 1, 0), 2.0)
				else:
					_enter("sink")
		"shoot":
			if shot_i < SHOT_AT.size() and st >= float(SHOT_AT[shot_i]):
				_fire(shot_i, pp)
				shot_i += 1
			yaw = lerp_angle(yaw, _yaw_to(pp), minf(1.0, delta * 2.0))
			if shot_i >= SHOT_AT.size() and st > float(SHOT_AT[SHOT_AT.size() - 1]) + 0.5:
				_enter("sink")
		"snare":
			grow = lerpf(0.3, 1.0, clampf(st / SNARE_LUNGE, 0.0, 1.0))
			if st >= SNARE_LUNGE + 0.05:
				_catch_feet(p, pp)
		"coil", "press":
			if st < COIL_T * COIL_LOCK and grip_limb < 0:
				hx_c = hx_c.lerp(to_local(Vector3(pp.x, 0.0, pp.z)), minf(1.0, delta * 4.0))
			grow = lerpf(0.3, 1.0, clampf(st / COIL_T, 0.0, 1.0))
			if st >= COIL_T and not ready_to_close:
				ready_to_close = true
			if ready_to_close and not resolved:
				_try_close_coil()
			if st > COIL_T + 3.0:
				_enter("sink")


func _sweep_hit(p, pp: Vector3) -> void:
	var pc := Vector2(pp.x, pp.z)
	var centre_y := pp.y + 0.95
	for i in range(int(SEGS * 0.42), SEGS + 1):
		var gp: Vector3 = to_global(pts[i])
		var sm := float(i) / float(SEGS)
		var r := lerpf(0.5, r_tip, pow(sm, 0.85))
		if Vector2(gp.x, gp.z).distance_to(pc) < r + 0.5 and absf(gp.y - centre_y) < r + 1.0:
			hit_done = true
			var sgn := signf(yaw_b - yaw_a) * (-1.0 if back_swing else 1.0)
			var tangent := Vector3(-cos(yaw), 0.0, sin(yaw)) * sgn
			p.knock(tangent * KNOCK + Vector3(0, 1.5, 0), 0.55)
			game.sfx.play("boing")
			game.message("触手に薙ぎ払われた!")
			FX.pop(game.level, gp, Color(1.0, 0.8, 0.95), 0.6)
			return


func _fire(i: int, pp: Vector3) -> void:
	var from := sucker_pos(i + 1)
	var kind: String = kinds[i % kinds.size()]
	var goal := pp + Vector3(0, 0.95, 0)
	var dir := (goal - from).normalized().rotated(Vector3.UP, randf_range(-0.06, 0.06))
	game.level.shoot(kind, from, dir * SHOT_SPEED, 0.45, 5.0, 0.0, 14.0)
	FX.pop(game.level, from, FX.kind_color(kind), 0.35)
	game.sfx.play_at("foam", from, -3.0)
	if i + 1 < SHOT_AT.size():
		sucker_mat.emission = FX.kind_color(kinds[(i + 1) % kinds.size()]).lerp(Color.WHITE, 0.2)


# ---- 足をとらえる ----

func _catch_feet(p, pp: Vector3) -> void:
	var foot := to_global(hx_c)
	var near := Vector2(pp.x - foot.x, pp.z - foot.z).length() < SNARE_HIT and pp.y < maxf(game.level.floor_h(pp), 0.0) + 0.7
	FX.pop(game.level, foot + Vector3(0, 0.2, 0), Color(1.0, 0.85, 0.95), 0.6)
	game.sfx.play_at("blub", foot, 0.0)
	if near and not p.captured and not p.frozen and p.snare(SNARE_TIME, self):
		hold_limit = SNARE_TIME + 1.0
		_enter("hold")
		game.message("触手が足首にからみついた! ほとんど動けない… 連打でほどこう!", 3.0)
	else:
		_enter("sink")


func _hold(p) -> void:
	if action == "snare":
		if p.snare_by != self or p.snare_t <= 0.0 or p.captured:
			released = true
		else:
			hx_c = hx_c.lerp(to_local(Vector3(p.global_position.x, 0.0, p.global_position.z)), 0.3)
	elif action == "coil" or action == "press":
		if sq == null or not is_instance_valid(sq) or sq.done:
			released = true


# ---- 包みこみ ----

# 仲間のぜんいんが輪をまき終えたら、輪の中にいるか見て、いれば挟みこむ
func _try_close_coil() -> void:
	var members: Array = group.get("members", [])
	if members.size() < int(group.get("total", 1)):
		return
	for m in members:
		if not is_instance_valid(m) or not m.ready_to_close:
			return
	if group.get("done", false):
		return
	group["done"] = true
	var p = game.player
	var pp: Vector3 = p.global_position
	var centre := to_global(hx_c) if grip_limb < 0 else pp
	for m in members:
		m.resolved = true
	var near := Vector2(pp.x - centre.x, pp.z - centre.z).length() < COIL_HIT and pp.y < maxf(game.level.floor_h(pp), 0.0) + 1.2
	game.sfx.play_at("blub", centre, 2.0)
	FX.pop(game.level, centre + Vector3(0, 0.9, 0), Color(1.0, 0.85, 0.95), 0.9)
	if not near or p.captured or p.frozen or p.invuln > 0.0:
		for m in members:
			m.hold_limit = 0.4
			m.state = "hold"
			m.st = 0.0
			m.released = false
			if m.action == "press":
				m.resolved_miss = true
				if m.tip_bub != null:
					FX.pop(game.level, m.tip_bub.global_position, FX.kind_color(m.kinds[0]), 0.7)
		return
	var cols: Array = []
	for k in kinds:
		cols.append(FX.kind_color(k).lerp(Color.WHITE, 0.4))
	if cols.is_empty():
		cols = [Color(1.0, 0.85, 0.95), Color(0.85, 0.9, 1.0)]
	var mine: Array = members.duplicate()
	var press_mode := action == "press"
	var props := {
		"colors": cols, "kinds": kinds.duplicate(), "yaw": p.face_yaw, "power": 20.0, "ease": 0.5,
		"wrap_msg": "むぎゅうぅ… 触手に体じゅうをぐるぐる巻かれて、シャボン玉の中に包み込まれてしまった!",
		"free_msg": "ぷるんっ! 巻きついた触手を押し返して、すき間から抜け出した!",
		"on_end": func(_result: String) -> void:
			for m in mine:
				if is_instance_valid(m):
					m.released = true}
	if grip_limb >= 0:
		props["spread"] = true
		# 大の字にされるときは、つかんでいる本体のほうを向く。包まれるときは、本体が大きなシャボン玉を吹きつける
		if boss != null and is_instance_valid(boss):
			var face: Vector3 = boss.global_position - pp
			face.y = 0.0
			if face.length() > 0.1:
				var fy := atan2(-face.x, -face.z)
				p.face_yaw = fy
				props["yaw"] = fy
			if boss.has_method("shoot_wrap_bubble"):
				props["wrap_shot"] = Callable(boss, "shoot_wrap_bubble")
		props["wrap_msg"] = "むぎゅうぅ… 触手に両腕と両足をつかまれて、大の字のまま シャボン玉の中に包み込まれてしまった!"
		props["free_msg"] = "ぷるんっ! つかんだ触手を振りほどいて、抜け出した!"
	if press_mode:
		# 上・横・斜めの触手の先の泡に、四方八方から挟まれる (膜の向きは、触手の番号の順)
		var by_slot: Array = members.duplicate()
		by_slot.sort_custom(func(a, b) -> bool: return a.slot < b.slot)
		var dirs: Array = []
		for m in by_slot:
			dirs.append(m.press_dir)
		props["dirs"] = dirs
		props["wrap_msg"] = "むぎゅうぅ… 触手の先の泡に上からも横からも挟まれて、シャボン玉の中に包み込まれてしまった!"
		props["free_msg"] = "ぷるんっ! 迫る触手の泡を押し返して、すき間から抜け出した!"
	var s := Squeeze.make(game, "tangle" if press_mode else "coil", Vector3(pp.x, maxf(game.level.floor_h(pp), 0.0), pp.z), props)
	if p.start_squeeze(s):
		for m in members:
			m.sq = s
			m.state = "hold"
			m.st = 0.0
			m.hold_limit = 60.0
			m.released = false
		if press_mode:
			game.message("むぎゅっ! 上からも横からも斜めからも、触手の先の泡がぎゅうぎゅうに迫ってくる! 連打で押し返せ!  (抵抗しないと泡に包まれる)", 3.0)
		elif grip_limb >= 0:
			game.message("むぎゅっ! 触手に両腕と両足をつかまれて、大の字にされた! 連打で振りほどけ!  (抵抗しないと泡に包まれる)", 3.0)
		else:
			game.message("むぎゅっ! 触手が体にぐるぐる巻きついて、あちこちから押してくる! 連打で押し返せ!  (抵抗しないと泡に包まれる)", 3.0)
	else:
		for m in members:
			m.hold_limit = 0.4
			m.state = "hold"
			m.st = 0.0
