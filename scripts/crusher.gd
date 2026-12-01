extends Node3D
# 迫る泡の部屋: たくさんの泡がつながって壁のようになったかたまりが、両側の壁からせり出してくる。
#  3 組が、少しずつずれて出たり引っこんだりする。根元の壁から先まで泡がすき間なくつながっている。
#  組と組のあいだの帯は安全。床が光ったら、じきに寄ってくる。まん中の組の下は泡だまりで、足場を跳んで渡る。
#  挟まれると泡がむにゅっと密着して、しばらくそのまま (抵抗できない。秒数はオプション。もがくと泡がむにゅむにゅ動く) 。
#  泡がゆるむと、シャボン玉に包まれて、入ってきた入口まで運び戻される。

const FX = preload("res://scripts/fx.gd")
const Squeeze = preload("res://scripts/squeeze.gd")
const FOAM = preload("res://shaders/foam_wall.gdshader")
const CELL := 4.0

const ROW_AT := [-8.0, 0.0, 8.0]   # 壁の組の場所 (部屋のまん中から、通り道にそって)
const ROW_HALF := 1.9              # 壁の厚み (通り道にそった長さの半分)
const OPEN_X := 6.25               # 開いているときの壁の面 (まん中から横へ)
const SHUT_X := 0.72               # 閉じきったときの壁の面
const BUMP_R := 0.62               # 当たりの目安にする、手前の泡の大きさ
const FRONT_IN := 0.52             # 手前の泡が、群れの面よりこれだけ内側まで出る (体に当たってへこむ)
const ROOT_X := 6.15               # 泡の根元 (部屋の横の壁。まん中からの距離)
const FOAM_TOP := 3.2              # 泡のかたまりの高さ
const FOAM_IN := 0.22              # つながった泡の面は、手前の泡の少し奥から
# 軽くするための数 (泡を増やしたり球を細かくしたりすると、重くなる)
const SKIN_GAP := 0.66             # 端と上の泡を並べる、奥行きの間かく
const SKIN_END_N := 4              # 端の面の、たての泡の数
const SKIN_TOP_N := 5              # 上の面の、横の泡の数
const RIM_N := 10                  # 根元のまわりの泡の数
# 1 周: 開いている -> 予告 -> 閉じる -> 閉じたまま -> 開く
const T_OPEN := 3.0
const T_WARN := 1.1
const T_SHUT := 1.2
const T_HOLD := 0.8
const T_BACK := 1.1
const CYCLE := T_OPEN + T_WARN + T_SHUT + T_HOLD + T_BACK
const OFFSET := [0.0, 2.4, 4.8]
const OUT := 11.8

var game
var room_org := Vector2i.ZERO
var a_cell := Vector2i.ZERO
var b_cell := Vector2i.ZERO
var center := Vector3.ZERO
var axis := Vector3.BACK
var lat := Vector3.RIGHT
var rows: Array = []       # {s, clock, face, walls: [Node3D, Node3D], bubbles, cores, skins, mats, line_mat, pinned, warned}
var way := 1.0
var inside := false
var greeted := false
var t := 0.0


func _ready() -> void:
	var lv = game.level
	center = lv.center(room_org + Vector2i(3, 3))
	axis = (lv.center(b_cell) - lv.center(a_cell)).normalized()
	lat = Vector3(-axis.z, 0, axis.x)
	global_position = center
	# 手前の泡の形 (体に当たってへこむので、少し細かめ) と、飾りの泡の形 (小さく見えるので粗くてよい)
	var mesh := _ball(24, 14)
	var small := _ball(12, 8)
	var basis_w := Basis(lat, Vector3.UP, lat.cross(Vector3.UP))
	var tints := [Color(0.7, 0.88, 1.0), Color(1.0, 0.8, 0.95), Color(0.82, 1.0, 0.92), Color(0.92, 0.86, 1.0)]
	var rng := RandomNumberGenerator.new()
	rng.seed = 6161
	for i in ROW_AT.size():
		var walls: Array = []
		var mats: Array = []
		var bubbles: Array = []
		var cores: Array = []
		var skins: Array = []
		for side_i in 2:
			var side := 1.0 if side_i == 0 else -1.0
			var wall := Node3D.new()
			add_child(wall)
			# 手前の面の泡 (大小まちまちに、すき間なく重ねる。体に当たると、そこだけへこむ)
			var set_mats: Array = []
			for k in 2:
				var mat := Squeeze.membrane_mat(tints[(i + side_i + k * 2) % tints.size()], lat * side, 0.45)
				mat.set_shader_parameter("alpha_mul", 0.7)
				set_mats.append(mat)
				mats.append(mat)
			for row in 5:
				var count := 5 if row % 2 == 0 else 4
				for k in count:
					var r := rng.randf_range(0.43, 0.6)
					var node := MeshInstance3D.new()
					node.mesh = mesh
					node.material_override = set_mats[(row + k) % 2]
					node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					node.extra_cull_margin = 1.0
					wall.add_child(node)
					bubbles.append({"node": node, "side": side, "r": r, "front": true,
						"u": (float(k) - (count - 1) * 0.5) * 0.76 + rng.randf_range(-0.08, 0.08),
						"y": 0.34 + row * 0.69 + rng.randf_range(-0.08, 0.08),
						"d": r - FRONT_IN + rng.randf_range(-0.05, 0.07),
						"ph": rng.randf() * TAU, "w": rng.randf_range(0.8, 1.4)})
			# つながった泡のかたまり: 手前の面から根元の壁まで (長さは毎フレーム合わせる)
			var core_mat := ShaderMaterial.new()
			core_mat.shader = FOAM
			core_mat.render_priority = -1     # 先に描く (上に重なる泡が、模様の奥に隠れないように)
			core_mat.set_shader_parameter("tint", tints[(i + side_i) % tints.size()])
			core_mat.set_shader_parameter("phase", float(i * 2 + side_i))
			var core := FX.mesh(self, FX.box(Vector3(1.0, FOAM_TOP + 0.1, (ROW_HALF - 0.2) * 2.0)), core_mat, Vector3.ZERO)
			core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			cores.append({"node": core, "mat": core_mat, "side": side})
			# 左右の端と上の面の泡。面からの奥行きを決めて並べ、根元より奥のものは隠れる (壁からせり出して見える)
			var items: Array = []
			var depth := 0.34
			while depth < ROOT_X - SHUT_X + 0.2:
				for e in [-1.0, 1.0]:
					for k in SKIN_END_N:
						items.append([e * (ROW_HALF - 0.22) + rng.randf_range(-0.05, 0.05), 0.34 + k * 0.84 + rng.randf_range(-0.16, 0.16),
							depth + rng.randf_range(-0.18, 0.18), rng.randf_range(0.34, 0.52), rng.randf() * TAU, false])
				for k in SKIN_TOP_N:
					items.append([(float(k) - (SKIN_TOP_N - 1) * 0.5) * 0.72 + rng.randf_range(-0.14, 0.14), FOAM_TOP + rng.randf_range(-0.08, 0.1),
						depth + rng.randf_range(-0.18, 0.18), rng.randf_range(0.34, 0.52), rng.randf() * TAU, false])
				depth += SKIN_GAP
			# 根元のまわり: 部屋の壁に貼りついた泡 (ここから泡が出てくる)。奥行きは固定 (最後の値が true)
			for n in RIM_N:
				var u := (1.0 if n % 2 == 0 else -1.0) * (ROW_HALF + rng.randf_range(-0.1, 0.14))
				var y := 0.3 + float(n / 2) * 0.66 + rng.randf_range(-0.12, 0.12)
				if n >= RIM_N - 3:
					u = rng.randf_range(-ROW_HALF, ROW_HALF)
					y = FOAM_TOP + rng.randf_range(0.05, 0.3)
				items.append([u, y, ROOT_X - 0.12, rng.randf_range(0.2, 0.38), rng.randf() * TAU, true])
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.mesh = small
			mm.instance_count = items.size()
			for n in items.size():
				mm.set_instance_color(n, tints[rng.randi() % tints.size()])
			var skin := MultiMeshInstance3D.new()
			skin.multimesh = mm
			var skin_mat := FX.bubble_mat(Color.WHITE, 0.36, 0.03)
			skin_mat.set_shader_parameter("alpha_mul", 0.75)
			skin.material_override = skin_mat
			skin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			skin.extra_cull_margin = 8.0
			add_child(skin)
			skins.append({"node": skin, "items": items, "side": side})
			walls.append(wall)
		# 寄ってくる場所がわかる、床の帯のふち
		var line_mat := FX.mat(Color(1.0, 0.55, 0.8, 0.25), 0.4, 0.0, 1.2)
		line_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		for e in [-1.0, 1.0]:
			var line := FX.mesh(self, FX.box(Vector3(12.0, 0.03, 0.14)), line_mat, Vector3.ZERO)
			line.basis = basis_w
			line.position = axis * (float(ROW_AT[i]) + e * ROW_HALF) + Vector3(0, 0.035, 0)
		rows.append({"s": float(ROW_AT[i]), "clock": float(OFFSET[i]), "face": OPEN_X, "walls": walls, "bubbles": bubbles, "cores": cores,
			"skins": skins, "mats": mats, "line_mat": line_mat, "pinned": false, "warned": false})
		_place_row(rows[i], 0.0, 0.0)


static func _ball(segments: int, rings: int) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = 1.0
	m.height = 2.0
	m.radial_segments = segments
	m.rings = rings
	return m


# その時刻の壁の面の位置と、予告中かどうか
static func face_at(clock: float) -> Array:
	var u := fposmod(clock, CYCLE)
	if u < T_OPEN:
		return [OPEN_X, false]
	u -= T_OPEN
	if u < T_WARN:
		return [OPEN_X - 0.12 * absf(sin(u * 26.0)), true]
	u -= T_WARN
	if u < T_SHUT:
		var k := u / T_SHUT
		return [lerpf(OPEN_X, SHUT_X, k * k * (3.0 - 2.0 * k)), true]
	u -= T_SHUT
	if u < T_HOLD:
		return [SHUT_X, false]
	u -= T_HOLD
	return [lerpf(SHUT_X, OPEN_X, u / T_BACK), false]


# jig / sway: 挟まれている人がもがいたときの揺れ (squeeze.gd)
func _place_row(r: Dictionary, jig: float, sway: float) -> void:
	var face: float = r["face"]
	for side_i in 2:
		var side := 1.0 if side_i == 0 else -1.0
		(r["walls"][side_i] as Node3D).position = axis * float(r["s"]) + lat * (side * face)
	# 手前の面の泡: つながったまま、少しだけゆらゆら。寄ってくるほど、ぎゅっと締まる
	var loose := clampf((face - SHUT_X) / (OPEN_X - SHUT_X), 0.0, 1.0)
	for e in r["bubbles"]:
		var node: MeshInstance3D = e["node"]
		var side: float = e["side"]
		var ph: float = e["ph"]
		var w: float = e["w"]
		var rad: float = e["r"]
		var depth: float = e["d"]
		var u: float = e["u"]
		var y: float = e["y"]
		var amp := 0.025 + 0.035 * loose
		u += sin(t * 0.9 * w + ph) * amp
		y += sin(t * 1.3 * w + ph * 2.0) * amp
		depth += sin(t * 1.5 * w + ph * 3.0) * (0.03 + 0.04 * loose)
		if r["pinned"]:
			var turn := 1.0 if int(ph * 7.0) % 2 == 0 else -1.0
			depth += jig * 0.7 + sway * turn
			y += sway * turn * 0.9
		node.position = axis * u + lat * (side * depth) + Vector3(0, y, 0)
		var pulse := sin(t * 2.4 * w + ph) * 0.05
		if r["pinned"]:
			pulse -= jig * 0.5
		node.scale = Vector3(rad * (1.0 + pulse), rad * (1.0 - pulse), rad * (1.0 + pulse * 0.5))
	var at_row: Vector3 = center + axis * float(r["s"])
	# つながった泡のかたまり: 手前の面の少し奥から、根元の壁の中まで
	var wide := ROOT_X + 0.25 - (face + FOAM_IN)
	for c in r["cores"]:
		var core: MeshInstance3D = c["node"]
		var side: float = c["side"]
		core.visible = wide > 0.04
		if not core.visible:
			continue
		var mid := face + FOAM_IN + wide * 0.5
		core.global_transform = Transform3D(Basis(lat * wide, Vector3.UP, lat.cross(Vector3.UP)), at_row + lat * (side * mid) + Vector3(0, (FOAM_TOP - 0.1) * 0.5, 0))
		(c["mat"] as ShaderMaterial).set_shader_parameter("shift", lat * (side * face))
	# 左右の端と上の泡
	for k in r["skins"]:
		var skin: MultiMeshInstance3D = k["node"]
		var side: float = k["side"]
		var items: Array = k["items"]
		var mm := skin.multimesh
		for n in items.size():
			var it: Array = items[n]
			var fixed: bool = it[5]
			var d: float = float(it[2]) if fixed else face + float(it[2])
			var size: float = it[3]
			var wob := sin(t * 1.8 + float(it[4])) * 0.025
			# 根元の壁の奥へ入ったぶんは、見えない大きさに
			if not fixed and d > ROOT_X + 0.08:
				size = 0.0001
			var at: Vector3 = axis * (float(r["s"]) + float(it[0])) + lat * (side * d) + Vector3(0, float(it[1]) + wob, 0)
			mm.set_instance_transform(n, Transform3D(Basis().scaled(Vector3.ONE * size), at))


func _local(pos: Vector3) -> Vector2:
	var rel := pos - center
	return Vector2(rel.dot(axis), rel.dot(lat))


func _process(delta: float) -> void:
	t += delta
	var p = game.player
	var pp: Vector3 = p.global_position
	if center.distance_to(pp) > 45.0:
		return
	var l := _local(pp)
	var now_in := absf(l.x) < 10.0 and absf(l.y) < 6.4 and pp.y < 3.6
	if now_in and not inside and not p.captured:
		way = 1.0 if l.x < 0.0 else -1.0
		inside = true
		if not greeted:
			greeted = true
			game.message("迫るシャボン玉の部屋! 床の線が光ったら、泡の群れが両側から寄ってくる。離れたすきに渡ろう!", 4.0)
	elif not now_in and not p.captured:
		inside = false
	var cap: Array = Squeeze.body_capsule(p)
	for i in rows.size():
		var r: Dictionary = rows[i]
		var warn := false
		if r["pinned"]:
			r["face"] = move_toward(float(r["face"]), SHUT_X, delta * 4.0)
		else:
			r["clock"] = float(r["clock"]) + delta
			var at := face_at(r["clock"])
			r["face"] = at[0]
			warn = at[1]
		if warn and not r["warned"] and absf(l.x - float(r["s"])) < 14.0 and absf(l.y) < 8.0:
			game.sfx.play_at("charge", center + axis * float(r["s"]), -10.0)
		r["warned"] = warn
		(r["line_mat"] as StandardMaterial3D).albedo_color.a = (0.45 + 0.5 * absf(sin(t * 9.0))) if warn else 0.22
		var sq = p.squeeze
		var mine: bool = r["pinned"] and sq != null and is_instance_valid(sq)
		_place_row(r, sq.jig if mine else 0.0, sq.sway if mine else 0.0)
		var near := absf(l.x - float(r["s"])) < ROW_HALF + 0.5
		for m in r["mats"]:
			if near:
				Squeeze.set_body(m, cap[0], cap[1], cap[2])
			else:
				Squeeze.set_body(m, Vector3(0, -100, 0), Vector3(0, -99, 0), 0.3)
		_check_player(r, l)


# 閉じてくる壁に押され、閉じきったら挟まれる
func _check_player(r: Dictionary, l: Vector2) -> void:
	var p = game.player
	var pp: Vector3 = p.global_position
	if r["pinned"] or p.captured or p.frozen:
		return
	if absf(l.x - float(r["s"])) > ROW_HALF - 0.05 or absf(l.y) > OPEN_X + 0.4 or pp.y > 3.4 or pp.y < -0.7:
		return
	var face: float = r["face"]
	var reach := face - BUMP_R * 0.7
	if absf(l.y) <= reach - 0.3:
		return
	if face > SHUT_X + 0.25:
		# まだすき間がある: まん中へ押される
		var keep := maxf(reach - 0.3, 0.0)
		p.global_position += lat * (clampf(l.y, -keep, keep) - l.y)
		return
	_pin(r, l)


func _pin(r: Dictionary, l: Vector2) -> void:
	var p = game.player
	var anchor := center + axis * clampf(l.x, float(r["s"]) - 0.7, float(r["s"]) + 0.7)
	anchor.y = maxf(p.global_position.y, 0.0)
	if p.invuln > 0.0:
		return
	var wait_s: int = game.opt("wall_wait")
	var sq := Squeeze.make(game, "walls", anchor, {
		"mode": "pinned", "wait": float(wait_s if wait_s > 0 else 8), "wrap": false,
		"yaw": atan2(-axis.x, -axis.z) if way > 0.0 else atan2(axis.x, axis.z),
		"on_end": _on_pin_end.bind(r, anchor)})
	var shields: int = p.shield
	if p.start_squeeze(sq):
		r["pinned"] = true
		p.face_yaw = sq.yaw
		game.sfx.play_at("blub", anchor, 2.0)
		game.message("むぎゅうぅぅっ… 両側から寄ってきた泡に挟まれて、身動きがとれない…!", 3.5)
	elif p.shield < shields:
		p.invuln = maxf(p.invuln, 2.0)


func _on_pin_end(result: String, r: Dictionary, anchor: Vector3) -> void:
	r["pinned"] = false
	r["clock"] = T_OPEN + T_WARN + T_SHUT + T_HOLD     # ここから開いていく
	var p = game.player
	if result != "wrapped":
		return
	var lane := center + axis * (anchor - center).dot(axis) + Vector3(0, maxf(anchor.y, 0.0) + 0.35, 0)
	p.invuln = 0.0
	p.capture(12.0, "泡の群れがゆるんで… ぷるんっとシャボン玉に包まれたまま、入口まで運び戻される…",
		{"force": true, "carry": [lane, center - axis * (way * OUT) + Vector3(0, 0.05, 0)], "speed": 4.5, "after": 4.0})
	inside = false
