extends Node3D
# 「膜に挟まれる」状態。シャボン玉の膜が体の両側 (まわり / 上) から迫り、閉じきると泡の中に包まれる。
#  連打 (か QTE) で膜を押し返すと、包まれずに抜け出せる。抜け出せなかったときは泡の中 (膜の効果もうつる)。
#  使い方: Squeeze.make(game, style, anchor, 設定) → player.start_squeeze(…)。
#    style  "sides" 両側から / "converge" いろいろな向きから集まる / "above" 上から押し倒される /
#           "walls" 迫る泡の群れに挟まれる (泡は部屋の側が描く。抜け出せず、決まった時間で終わる)
#           "coil" 触手が体にまきついて、いろいろな向きから押してくる (膜は作らない。触手 pit_tentacle.gd が press / jig / sway を見て、まきつく輪を縮める)
#                  spread が true のときは、4 本が両手首・両足首をつかんで大の字にする (grip_limb)
#           "tangle" 上から・横から・斜めから、触手の先についた泡の膜に挟まれる (スライムに囲まれたときのように)。膜の向きは dirs (単位ベクトルの並び)。
#                  触手 pit_tentacle.gd の "press" が、膜のうしろから押しつける (触手は膜の位置 membranes[番号] を追う)
#    mode   "mash" 連打 / "qte" 出たキーを順に押す / "pinned" 抵抗できない (wait 秒)
#  体は変形させず、膜のほうがへこむ (shaders/squeeze.gdshader)。
#  終わると on_end(結果) を呼ぶ: "free" 抜け出した / "wrapped" 包まれた / "released" ほかの理由で終わった (護符・C・やり直し)。
#  wrap が false なら、包まれたときの閉じ込めは呼んだ側が行う。

const FX = preload("res://scripts/fx.gd")
const SHADER = preload("res://shaders/squeeze.gdshader")

const START := 0.35                      # 膜の閉じぐあいのはじめ (0 で抜け出し、1 で包まれる)
const FILL_T := [6.0, 11.0, 22.0, 14.0]  # 何もしないと閉じきるまでの秒数 (オプション「挟まれている長さ」)
const HOLD_CAP := 0.9                    # 「自分で抜けるまで」のときは、ここより閉じない
const PRESS_STEP := 0.055                # 連打 1 回で押し返す量
const QTE_N := 4                         # QTE で押すキーの数
const QTE_MISS := 2                      # この回数まちがえる (間に合わない) と包まれる
const QTE_T := [1.7, 2.4, 3.4, 999.0]    # 1 つのキーの制限時間
const QTE_KEYS := ["move_f", "move_l", "move_b", "move_r", "jump"]
const QTE_NAMES := {"move_f": "W", "move_l": "A", "move_b": "S", "move_r": "D", "jump": "SPACE"}
# むにゅむにゅ: 連打に合わせて膜がばねのように揺れる
const JIG_KICK := 2.0        # 1 回の連打で加える勢い
const JIG_K := 190.0         # ばねの強さ (大きいほど、こまかく揺れる)
const JIG_DAMP := 7.5        # 揺れのおさまりやすさ
const JIG_MAX := 0.16        # 揺れの大きさの上限 (m)。体から離れすぎないように

var game
var style := "sides"
var mode := "mash"
var anchor := Vector3.ZERO     # 挟まれている間の足もとの位置
var axis := Vector3.RIGHT      # "sides" の膜の向き
var yaw := 0.0                 # 体の向き
var colors: Array = [Color(0.8, 0.92, 1.0)]
var kinds: Array = []          # 包まれたときにうつる泡の効果
var power := 18.0              # 包まれたときの膜の強さ
var wrap := true
var wrap_msg := "むぎゅうぅ… 膜がぴったり閉じて、シャボン玉の中に包まれてしまった!"
var free_msg := "ぷるんっ! 膜を押し返して、すき間から抜け出した!"
var wait := 8.0                # "pinned" の秒数
var ease := 1.0                # 大きいほど、ゆっくり閉じる (続けて失敗したとき用)
var forever := false           # ゲームオーバーの部屋: ずっと挟まれたまま (連打すると、むにゅむにゅ動くだけ)
var dirs: Array = []           # "tangle": 膜の向き (体の中心から外へ向かう単位ベクトル。上や斜めもよい)
var dur_mult := 1.0            # 包まれたときにうつる泡の効果の、時間の倍率 (寄せ集まる泡)
var spread := false            # "coil": 触手に両腕と両足をつかまれて、大の字になる (姿勢はモーション設定の「大の字」)
var on_end := Callable()
var wrap_shot := Callable()    # 包まれる直前に呼ぶ (呼ぶと shot_t 秒のあいだ待ってから包む。オクトパスが泡を吹きつける演出)
var shooting := false
var shot_t := 0.0

var press := START
var left_t := 0.0              # "pinned" の残り秒数
var qte_key := ""
var qte_left := 0.0
var qte_total := 1.0
var qte_done := 0
var qte_miss := 0
var done := false
var t := 0.0
var squeak_t := 0.0
var membranes: Array = []      # {node, mat, dir, radius, scale, near, far, y, wob}
var jig := 0.0                 # むにゅむにゅの揺れ (押し返すと +、はね返って -)
var jig_v := 0.0
var sway := 0.0                # 左右 (向かい合う膜) が交互にむにゅっとする揺れ
var sway_v := 0.0
var sway_side := 1.0


static func make(g, st: String, at: Vector3, props: Dictionary = {}) -> Node3D:
	var s: Node3D = load("res://scripts/squeeze.gd").new()
	s.game = g
	s.style = st
	s.anchor = at
	for k in props:
		s.set(k, props[k])
	return s


# 膜 1 枚ぶんのマテリアル (部屋の仕掛けの泡も、これを使うと体に沿ってへこむ)
static func membrane_mat(tint: Color, side: Vector3, tint_amount: float = 0.35) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("tint_amount", tint_amount)
	m.set_shader_parameter("side", side)
	m.set_shader_parameter("phase", randf() * 10.0)
	return m


static func membrane_mesh() -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = 1.0
	m.height = 2.0
	m.radial_segments = 40
	m.rings = 24
	return m


# 体の形 (膜をへこませる芯) を、マテリアルに伝える
static func set_body(m: ShaderMaterial, a: Vector3, b: Vector3, r: float) -> void:
	m.set_shader_parameter("cap_a", a)
	m.set_shader_parameter("cap_b", b)
	m.set_shader_parameter("cap_r", r)


# いまのプレイヤーの体の形 [足側, 頭側, 太さ]
static func body_capsule(p) -> Array:
	var s: float = p.size_scale
	if p.squeeze != null and is_instance_valid(p.squeeze) and p.squeeze.style == "above":
		var back: Vector3 = Basis(Vector3.UP, p.face_yaw).z
		var mid: Vector3 = p.global_position + Vector3(0, 0.3, 0)
		return [mid - back * 0.65 * s, mid + back * 0.72 * s, 0.32 * s]
	var foot: Vector3 = p.global_position + Vector3(0, 0.3 + p.float_y, 0)
	return [foot, foot + Vector3(0, 1.28 * s, 0), 0.34 * s]


func _ready() -> void:
	if game != null:
		var i: int = clampi(game.opt("squeeze_time"), 0, FILL_T.size() - 1)
		set_meta("len", i)
	global_position = anchor
	left_t = wait
	_build()
	_update_membranes(0.0)
	if mode == "qte":
		_next_key()


func length_opt() -> int:
	return int(get_meta("len", 0))


# 「自分で抜けるまで」: 膜は閉じきらない
func endless() -> bool:
	return forever or length_opt() == 3


func _add_membrane(dir: Vector3, radius_scale: Vector3, near: float, far: float, y: float, tint: Color) -> void:
	var node := MeshInstance3D.new()
	node.mesh = membrane_mesh()
	var mat := membrane_mat(tint, dir.normalized())
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.extra_cull_margin = 2.0
	add_child(node)
	# 膜の向き (x) を dir に合わせる
	var x := dir.normalized()
	var up := Vector3.UP if absf(x.y) < 0.9 else Vector3.FORWARD
	var z := x.cross(up).normalized()
	var yv := z.cross(x).normalized()
	node.basis = Basis(x, yv, z)
	membranes.append({"node": node, "mat": mat, "dir": x, "scale": radius_scale, "near": near, "far": far, "y": y, "wob": randf() * 6.0})


func _color(i: int) -> Color:
	return colors[i % colors.size()] if not colors.is_empty() else Color(0.8, 0.92, 1.0)


func _build() -> void:
	match style:
		"sides":
			var a := Vector3(axis.x, 0, axis.z).normalized()
			_add_membrane(a, Vector3(0.85, 1.4, 1.25), 0.9, 1.17, 0.98, _color(0))
			_add_membrane(-a, Vector3(0.85, 1.4, 1.25), 0.9, 1.17, 0.98, _color(1))
		"converge":
			var n := 6
			for i in n:
				var ang := TAU * i / float(n) + yaw
				var d := Vector3(cos(ang), 0.0, sin(ang))
				var h := 0.65 if i % 2 == 0 else 1.35
				_add_membrane(d, Vector3(0.62, 0.68, 0.68), 0.64, 0.9, h, _color(i))
			_add_membrane(Vector3.UP, Vector3(0.6, 0.8, 0.8), 0.76, 1.02, 1.5, _color(2))
		"above":
			_add_membrane(Vector3.UP, Vector3(1.05, 1.5, 1.5), 1.1, 1.4, 0.3, _color(0))
		"tangle":
			for i in dirs.size():
				var d: Vector3 = (dirs[i] as Vector3).normalized()
				# 上に近い向きほど、体の中心から高い所に置く (頭の上で押さえる)
				var up_k := clampf((d.y - 0.3) / 0.6, 0.0, 1.0)
				_add_membrane(d, Vector3(0.62, 0.7, 0.7), lerpf(0.64, 0.76, up_k), lerpf(0.9, 1.02, up_k), lerpf(1.0, 1.5, up_k), _color(i))
		"coil":
			pass   # 膜のかわりに、触手がまきつく


func _update_membranes(delta: float) -> void:
	var p = game.player
	var cap: Array = body_capsule(p)
	var shake: float = p.cap_pulse if p.squeeze == self else 0.0
	for i in membranes.size():
		var m: Dictionary = membranes[i]
		var d: Vector3 = m["dir"]
		var wob: float = m["wob"]
		# 向かい合う膜が交互に押しつけてくる向き (+1 / -1)
		var turn := 1.0 if i % 2 == 0 else -1.0
		var off: float = lerpf(float(m["far"]), float(m["near"]), clampf(press, 0.0, 1.0))
		# 何もしていなくても、ゆっくり押したりゆるめたりする
		off += sin(t * 2.3 + (0.0 if i % 2 == 0 else PI)) * 0.025 + sin(t * 3.1 + wob) * 0.015
		off += jig * 0.7 + sway * turn
		var node: MeshInstance3D = m["node"]
		# 体の表面をこするように、上下にもむにっと動く
		var lift := Vector3(0, sway * turn * 0.7 + sin(t * 1.9 + wob) * 0.03, 0) if absf(d.y) < 0.5 else Vector3.ZERO
		var at: Vector3 = anchor + Vector3(0, float(m["y"]), 0) + d * off + lift
		node.global_position = at
		var sc: Vector3 = m["scale"]
		# ぷるんと形も変わる (押しつけた向きにつぶれると、まわりへ広がる)
		var squash := 1.0 + sin(t * 5.3 + wob) * 0.02 - jig * 0.55 - sway * turn * 0.4
		var along := clampf(1.0 + jig * 0.45 + sway * turn * 0.35, 0.85, 1.15)
		node.scale = Vector3(sc.x * along, sc.y * squash, sc.z * (2.0 - squash))
		var mat: ShaderMaterial = m["mat"]
		set_body(mat, cap[0], cap[1], cap[2])
		mat.set_shader_parameter("pulse", shake)


# 連打に合わせて、むにゅっと揺らす (膜の閉じぐあいは変えない)
func kick(amount: float = 1.0) -> void:
	var k := JIG_KICK * clampf(amount, 0.0, 2.0)
	jig_v += k * 0.6
	sway_side = -sway_side
	sway_v += k * sway_side


func _jiggle(delta: float) -> void:
	# 処理が重いコマでも、ばねが暴れないように刻んで計算する
	var left := minf(delta, 0.1)
	while left > 0.0:
		var step := minf(left, 1.0 / 120.0)
		left -= step
		jig_v += (-JIG_K * jig - JIG_DAMP * jig_v) * step
		jig = clampf(jig + jig_v * step, -JIG_MAX, JIG_MAX)
		sway_v += (-JIG_K * 0.7 * sway - JIG_DAMP * sway_v) * step
		sway = clampf(sway + sway_v * step, -JIG_MAX, JIG_MAX)


# ---- プレイヤーから呼ぶ ----

# 挟まれている間の毎フレーム (player._captured_move から)
func player_tick(delta: float) -> void:
	if done:
		return
	var p = game.player
	p.global_position = p.global_position.lerp(anchor, 1.0 - exp(-delta * 10.0))
	p.velocity = Vector3.ZERO
	p.cap_pulse = move_toward(p.cap_pulse, 0.0, delta * 4.0)
	if shooting:
		# 吹きつけられた大きな泡が届くのを待つ (もがいても、もう間に合わない)
		shot_t -= delta
		if shot_t <= 0.0:
			finish("wrapped")
		return
	if mode == "pinned":
		# 抜け出せないけれど、もがけば泡はむにゅむにゅ動く
		var tried := 0
		for a in p.STRUGGLE_ACTIONS:
			if p._just(a):
				tried += 1
		if tried > 0:
			wriggle()
		press = move_toward(press, 1.0, delta * 3.0)
		left_t -= delta
		if left_t <= 0.0:
			_end_wrapped()
		return
	if p._just("charm"):
		if p.charms > 0:
			p.charms -= 1
			game.notice("泡除けの護符が輝き、シャボン玉がはじけ飛んだ!")
			p.escape()
		else:
			game.notice("護符を持っていない!")
		return
	if mode == "qte":
		_tick_qte(delta)
	else:
		_tick_mash(delta)


func _tick_mash(delta: float) -> void:
	var p = game.player
	var pressed := 0
	for a in p.STRUGGLE_ACTIONS:
		if p._just(a):
			pressed += 1
	if pressed > 0:
		push_back(float(mini(pressed, 2)))
		if done:
			return
	var rise: float = (1.0 - START) / (FILL_T[length_opt()] * ease)
	press = minf(HOLD_CAP if endless() else 1.0, press + rise * delta)
	if press >= 1.0:
		_end_wrapped()


# 包まれる。wrap_shot があれば、その演出 (泡が飛んでくる) のあとで包む
func _end_wrapped() -> void:
	if wrap_shot.is_valid() and not shooting and wrap:
		shooting = true
		shot_t = 0.9
		wrap_shot.call(self)
		return
	finish("wrapped")


# もがく (抜け出せない挟まれ方でも、むにゅむにゅ揺れる)
func wriggle() -> void:
	if done:
		return
	var p = game.player
	kick()
	p.cap_pulse = 1.0
	p._say("struggle")
	if squeak_t <= 0.0:
		squeak_t = 0.07
		game.sfx.play("squeak", -8.0, randf_range(0.75, 1.05))


# 膜を押し返す (連打 1 回ぶん = 1.0)
func push_back(amount: float) -> void:
	if done:
		return
	if mode == "pinned":
		wriggle()
		return
	if mode != "mash":
		return
	var p = game.player
	var step: float = PRESS_STEP / p.film_mult() * p.mash_boost()
	if p.has_status("hypno"):
		step *= 0.6
	if not forever:
		step *= p.mash_k(t)      # 時間がかかるほど、連打が効きにくくなる
	press -= step * amount
	if forever:
		press = maxf(press, 0.15)
	kick(amount)
	p.cap_pulse = 1.0
	p._say("struggle")
	if squeak_t <= 0.0:
		squeak_t = 0.07
		game.sfx.play("squeak", -6.0, 0.8 + 0.5 * (1.0 - clampf(press, 0.0, 1.0)))
	if press <= 0.0:
		finish("free")


func _next_key() -> void:
	var prev := qte_key
	while qte_key == prev:
		qte_key = QTE_KEYS[randi() % QTE_KEYS.size()]
	qte_total = QTE_T[length_opt()] * ease
	qte_left = qte_total


func _tick_qte(delta: float) -> void:
	var p = game.player
	var got := ""
	for a in QTE_KEYS:
		if p._just(a):
			got = a
			if a == qte_key:
				break
	if got != "":
		qte_input(got)
		return
	if not endless():
		qte_left -= delta
		if qte_left <= 0.0:
			_qte_fail()
	press = _qte_press()


func _qte_press() -> float:
	var base := START + (1.0 - START) * float(qte_miss) / float(QTE_MISS) - 0.3 * float(qte_done) / float(QTE_N)
	var slip := (1.0 - clampf(qte_left / maxf(qte_total, 0.01), 0.0, 1.0)) * 0.2
	return clampf(base + slip, 0.05, HOLD_CAP if endless() else 0.99)


# QTE のキーが押された (テストからも呼ぶ)
func qte_input(action: String) -> void:
	if done or mode != "qte":
		return
	var p = game.player
	if action == qte_key:
		qte_done += 1
		kick(1.5)
		p.cap_pulse = 1.0
		p._say("struggle")
		game.sfx.play("squeak", -5.0, 0.9 + 0.12 * qte_done)
		if qte_done >= QTE_N:
			finish("free")
			return
		_next_key()
	else:
		_qte_fail()
		return
	press = _qte_press()


func _qte_fail() -> void:
	qte_miss += 1
	kick(0.6)
	game.sfx.play("blub", -4.0, 0.7)
	if qte_miss >= QTE_MISS and not endless():
		press = 1.0
		_end_wrapped()
		return
	qte_miss = mini(qte_miss, QTE_MISS - 1) if endless() else qte_miss
	_next_key()
	press = _qte_press()


# 終わらせる。result: "free" / "wrapped" / "released"
func finish(result: String) -> void:
	if done:
		return
	done = true
	var p = game.player
	if p.squeeze == self:
		p.end_squeeze(result)
	_burst(result)
	if on_end.is_valid():
		on_end.call(result)
	queue_free()


func _burst(result: String) -> void:
	if game.level == null:
		return
	for m in membranes:
		var node: MeshInstance3D = m["node"]
		if result != "wrapped":
			var col: Color = (m["mat"] as ShaderMaterial).get_shader_parameter("tint")
			FX.pop(game.level, node.global_position, col, 0.7)
	if result == "free":
		game.sfx.play("bigpop", -2.0)


func _process(delta: float) -> void:
	if done:
		return
	t += delta
	squeak_t = maxf(0.0, squeak_t - delta)
	var p = game.player
	if p.squeeze != self:
		return
	_jiggle(delta)
	_update_membranes(delta)
