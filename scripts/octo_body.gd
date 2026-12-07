extends Node3D
# シャボンタコの体 (中ボス octo_boss.gd が使う)。半透明のまるい頭・目 (顔は目だけ)・墨のかわりに泡を吐く管 (漏斗)・
# 8本の足と吸盤を作って動かす。体の向きは -Z が前。漏斗は正面の目の下にあり、泡を吐く・吐き出すときだけ出る (funnel_hold)。
#  build(大きさ, 色, 虹色か) のあと、持ち主が毎フレーム animate() を呼ぶ。
#  足の動き (leg_mode): rest 立ち止まり / walk 歩く / raise 前の足を高くあげる / umbrella 飛びかかり (足をひろげる) /
#                       flop 倒れて動けない / hold 取り込み中 (その場で、ゆっくり足ぶみ) / spin 足をひろげて回る
#  取り込んでいる間は、頭をほんの少しだけ揺らす (shake_amount)。中の人は動かさない。

const FX = preload("res://scripts/fx.gd")

const LEGS := 8
const SEGS := 4
const SEG_LEN := [0.8, 0.74, 0.68, 0.62]
const SEG_R := [0.2, 0.16, 0.125, 0.085]
const ROOT_R := 0.72         # 足のつけ根の、体の中心からの距離
const ROOT_Y := 0.56
const HEAD_Y := 1.66         # 頭の中心の高さ
const HEAD_RX := 1.18        # 頭の横の半径 (縦とほぼ同じ: ほとんど球)
const HEAD_RY := 1.26        # 頭の縦の半径
const SUCKERS_PER_LEG := 3   # 吸盤を持つ足の節 (1〜3 番目)

var head: Node3D
var skin_mat: ShaderMaterial
var sucker_mat: StandardMaterial3D
var mouth: Marker3D          # 口の位置 (見えない目印。泡を吐くときの出どころ)
var siphon: Node3D
var siphon_tip_node: Marker3D
var funnel_amount := 0.0     # 漏斗の出ぐあい (0 で頭の中、1 で出きる)
var funnel_t := 0.0          # あと何秒、漏斗を出しておくか
var squint := false          # 取り込んでいる間は、目を細めてごきげん (中泡スライムと同じ)
var eyes: Array = []
var legs: Array = []         # {"root": Node3D, "segs": Array[Node3D], "angle": float, "cur": Array[Vector2], "suckers": Array}
var t := 0.0
var scale_mult := 1.0
var shake_amount := 0.0
var flash_amount := 0.0
var prime_amount := 0.0
var prime_color := Color(1.0, 0.8, 0.9)
var spin_yaw := 0.0
var ground_y := 0.0          # 足が床にふれる高さの目安 (大きい体では持ち主が足もとを合わせる)


func build(mult: float, tint: Color, rainbow: bool) -> void:
	scale_mult = mult
	scale = Vector3.ONE * mult
	skin_mat = FX.bubble_mat(tint, 0.5, 0.025)
	skin_mat.set_shader_parameter("alpha_base", 0.15)
	skin_mat.set_shader_parameter("alpha_rim", 0.9)
	if rainbow:
		skin_mat.set_shader_parameter("rainbow", 1.0)
		skin_mat.set_shader_parameter("tint_amount", 0.1)
		skin_mat.set_shader_parameter("glow", 1.25)
	else:
		skin_mat.set_shader_parameter("glow", 1.1)
	sucker_mat = FX.mat(Color(1.0, 0.85, 0.93, 0.92), 0.25, 0.0, 0.5)
	head = Node3D.new()
	head.position = Vector3(0, HEAD_Y, 0)
	add_child(head)
	FX.mesh(head, FX.sphere(1.0, 32), skin_mat, Vector3.ZERO, Vector3.ZERO, Vector3(HEAD_RX, HEAD_RY, HEAD_RX))
	# 頭の中で、ゆらゆらする小さな泡
	for i in 5:
		var b := FX.bubble(randf_range(0.08, 0.16), tint.lerp(Color.WHITE, 0.5), 0.3, 0.05)
		b.position = Vector3(randf_range(-0.6, 0.6), randf_range(-0.8, 0.9), randf_range(-0.6, 0.6))
		head.add_child(b)
	var white := FX.mat(Color(1, 1, 1), 0.3, 0.0, 0.5)
	var black := FX.mat(Color(0.06, 0.04, 0.12), 0.3)
	for sx in [-1.0, 1.0]:
		var x: float = sx
		var eye := Node3D.new()
		eye.position = Vector3(0.5 * x, 0.12, -HEAD_RX * 0.84)
		head.add_child(eye)
		FX.mesh(eye, FX.sphere(0.3, 16), white)
		FX.mesh(eye, FX.sphere(0.16, 12), black, Vector3(0, 0, -0.21))
		FX.mesh(eye, FX.sphere(0.055, 8), white, Vector3(0.06, 0.08, -0.33))
		eyes.append(eye)
	# 顔は目だけ。口はない (泡を吐くときの出どころだけ、見えない目印で決めておく)
	mouth = Marker3D.new()
	mouth.position = Vector3(0, -0.3, -HEAD_RX * 0.95)
	head.add_child(mouth)
	# 漏斗 (墨のかわりに、泡を吹き出す管。正面の目の下。ふだんは頭の中にしまってあり、攻撃の瞬間だけ出る)
	siphon = Node3D.new()
	siphon.position = Vector3(0, -0.5, -HEAD_RX * 0.8)
	siphon.rotation.x = deg_to_rad(-98.0)
	head.add_child(siphon)
	var tube_mat := FX.mat(tint.lerp(Color(0.5, 0.2, 0.6), 0.45).lightened(0.1), 0.35, 0.0, 0.25)
	tube_mat.albedo_color.a = 0.78
	tube_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	FX.mesh(siphon, FX.cyl(0.14, 0.23, 0.8, 14), tube_mat, Vector3(0, 0.3, 0))
	FX.mesh(siphon, FX.torus(0.1, 0.17), tube_mat, Vector3(0, 0.7, 0), Vector3.ZERO, Vector3(1, 0.5, 1))
	siphon_tip_node = Marker3D.new()
	siphon_tip_node.position = Vector3(0, 0.78, 0)
	siphon.add_child(siphon_tip_node)
	siphon.scale = Vector3.ONE * 0.001
	siphon.visible = false
	# 足
	for i in LEGS:
		var a := TAU * float(i) / float(LEGS) + TAU / 16.0
		var root := Node3D.new()
		root.position = Vector3(sin(a) * ROOT_R, ROOT_Y, cos(a) * ROOT_R)
		add_child(root)
		var leg := {"root": root, "segs": [], "angle": a, "cur": [], "suckers": []}
		var parent: Node3D = root
		for j in SEGS:
			var seg := Node3D.new()
			if j > 0:
				seg.position = Vector3(0, 0, -float(SEG_LEN[j - 1]))
			parent.add_child(seg)
			var cap := FX.mesh(seg, FX.capsule(float(SEG_R[j]), float(SEG_LEN[j]) + float(SEG_R[j]) * 1.2), skin_mat,
				Vector3(0, 0, -float(SEG_LEN[j]) * 0.5), Vector3(PI * 0.5, 0, 0))
			cap.name = "Cap"
			if j >= 1 and j <= SUCKERS_PER_LEG:
				for k in 2:
					var s := FX.mesh(seg, FX.sphere(0.07 - 0.008 * j, 8), sucker_mat,
						Vector3((float(k) - 0.5) * 0.07, -float(SEG_R[j]) * 0.78, -float(SEG_LEN[j]) * (0.32 + 0.36 * float(k))))
					leg["suckers"].append(s)
			leg["segs"].append(seg)
			leg["cur"].append(Vector2.ZERO)
			parent = seg
		legs.append(leg)
	animate(0.0, "rest", 0.0, [])


# 足の姿勢: {節の番号: Vector2(上下の向き, 左右の向き)} の目標を返す (i = 足の番号)
func _target(i: int, mode: String, tm: float, move: float, raised: Array) -> Array:
	var out: Array = []
	var ph := tm * 1.7 + float(i) * 0.85
	for j in SEGS:
		var pitch := 0.0
		var yaw := 0.0
		match mode:
			"walk":
				var w := tm * 5.5 * clampf(move, 0.0, 1.5) + float(i) * PI * 0.25
				pitch = (-0.5 if j == 0 else (0.35 if j == 1 else 0.18)) + sin(w) * (0.34 if j == 0 else 0.18) * clampf(move, 0.0, 1.0)
				yaw = cos(w) * 0.28 * (1.0 if j == 0 else 0.5) * clampf(move, 0.0, 1.0)
			"raise":
				if raised.has(i):
					pitch = (1.0 if j == 0 else (0.15 if j == 1 else -0.1)) + sin(tm * 9.0 + float(i)) * 0.06
					yaw = sin(tm * 2.0 + float(i)) * 0.1
				else:
					pitch = (-0.5 if j == 0 else (0.3 if j == 1 else 0.15)) + sin(ph + float(j) * 0.7) * 0.07
			"umbrella":
				pitch = (0.55 if j == 0 else (0.18 if j == 1 else -0.15))
				yaw = sin(tm * 6.0 + float(i)) * 0.06
			"flop":
				pitch = (-0.22 if j == 0 else (0.0 if j == 1 else 0.06)) + sin(tm * 3.5 + float(i) * 1.3 + float(j)) * 0.1
				yaw = sin(tm * 2.5 + float(i)) * 0.15
			"hold":
				# 取り込んでいる間: 足は、いつもの歩きかたのまま、その場でゆっくり足ぶみ (大きくは動かさない)
				var w2 := tm * 3.2 + float(i) * PI * 0.25
				pitch = (-0.5 if j == 0 else (0.35 if j == 1 else 0.18)) + sin(w2) * (0.2 if j == 0 else 0.1)
				yaw = cos(w2) * (0.16 if j == 0 else 0.08)
			"spin":
				pitch = (-0.12 if j == 0 else (0.05 if j == 1 else 0.02)) + sin(tm * 10.0 + float(j) * 0.8) * 0.03
				yaw = -0.1 * float(j)
			_:
				pitch = (-0.5 if j == 0 else (0.3 if j == 1 else 0.15)) + sin(ph + float(j) * 0.7) * 0.1
				yaw = sin(ph * 0.6 + float(j)) * 0.1
		out.append(Vector2(pitch, yaw))
	return out


func animate(delta: float, mode: String, tm: float, raised: Array, move: float = 0.0) -> void:
	t = tm
	var k := minf(1.0, delta * 9.0) if delta > 0.0 else 1.0
	for i in LEGS:
		var leg: Dictionary = legs[i]
		var tgt := _target(i, mode, tm, move, raised)
		var root: Node3D = leg["root"]
		root.rotation = Vector3(0, float(leg["angle"]) + PI, 0)
		for j in SEGS:
			var cur: Vector2 = leg["cur"][j]
			cur = cur.lerp(tgt[j], k)
			leg["cur"][j] = cur
			var seg: Node3D = leg["segs"][j]
			seg.rotation = Vector3(cur.x, cur.y, 0)
	# 頭: ほんの少し、ふるふる揺れる (取り込んでいる間も、あまり大きくは動かさない)
	shake_amount = clampf(shake_amount, 0.0, 1.0)
	var s := sin(tm * 5.0)
	var s2 := sin(tm * 3.7 + 1.3)
	head.position.y = HEAD_Y + s * 0.06 * shake_amount
	head.scale = Vector3(1.0 - s * 0.025 * shake_amount, 1.0 + s * 0.035 * shake_amount, 1.0 - s * 0.025 * shake_amount)
	head.rotation = Vector3(s2 * 0.02 * shake_amount, 0, sin(tm * 3.1) * 0.015 * shake_amount)
	# 漏斗: 出す時間のあいだだけ、頭の中から出てくる
	funnel_t = maxf(0.0, funnel_t - delta)
	funnel_amount = move_toward(funnel_amount, 1.0 if funnel_t > 0.0 else 0.0, delta * 7.0) if delta > 0.0 else funnel_amount
	siphon.visible = funnel_amount > 0.02
	siphon.scale = Vector3.ONE * maxf(funnel_amount, 0.001)
	# 取り込んでいる間は、目を細める
	var want_eye := Vector3(0.75, 0.1, 0.3) if squint else Vector3.ONE
	for e in eyes:
		var eye: Node3D = e
		eye.scale = eye.scale.lerp(want_eye, minf(1.0, delta * 10.0)) if delta > 0.0 else want_eye
	# 吸盤の光
	var pr := prime_amount
	sucker_mat.albedo_color = Color(1.0, 0.85, 0.93, 0.92).lerp(Color(prime_color.r, prime_color.g, prime_color.b, 1.0), pr)
	sucker_mat.emission_enabled = true
	sucker_mat.emission = prime_color
	sucker_mat.emission_energy_multiplier = 0.3 + pr * 3.5
	skin_mat.set_shader_parameter("pulse", maxf(flash_amount, 0.0) * 3.0)
	skin_mat.set_shader_parameter("alpha_mul", 1.0 + maxf(flash_amount, 0.0) * 1.2)


# 吸盤の位置 (世界座標)
func sucker_pos(leg: int, n: int) -> Vector3:
	var list: Array = legs[leg]["suckers"]
	return (list[clampi(n, 0, list.size() - 1)] as Node3D).global_position


# 足の先の吸盤 (その足のいちばん外側の吸盤)
func tip_sucker_pos(leg: int) -> Vector3:
	var list: Array = legs[leg]["suckers"]
	return (list[list.size() - 1] as Node3D).global_position


# その向き (水平) にいちばん近い足を、近い順に n 本
func legs_toward(dir: Vector3, n: int) -> Array:
	var d := Vector3(dir.x, 0, dir.z).normalized()
	var scored: Array = []
	for i in LEGS:
		var a: float = legs[i]["angle"]
		var out_dir := (global_transform.basis * Vector3(sin(a), 0, cos(a))).normalized()
		scored.append([out_dir.dot(d), i])
	scored.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
	var res: Array = []
	for k in mini(n, scored.size()):
		res.append(scored[k][1])
	return res


func siphon_tip() -> Vector3:
	return siphon_tip_node.global_position


# 後ろ (水平)
func back_dir() -> Vector3:
	var b := global_transform.basis * Vector3(0, 0, 1)
	b.y = 0.0
	return b.normalized()


# 前 (漏斗の向き。水平)
func front_dir() -> Vector3:
	return -back_dir()


# 漏斗を、しばらく (sec 秒) 出しておく。now なら、すぐに出きった状態にする
func funnel_hold(sec: float, now: bool = false) -> void:
	funnel_t = maxf(funnel_t, sec)
	if now:
		funnel_amount = 1.0
		siphon.visible = true
		siphon.scale = Vector3.ONE


# 泡の出どころ: 漏斗の先 (しまっているときは、目の下の顔の面)
func mouth_pos() -> Vector3:
	return siphon_tip_node.global_position
