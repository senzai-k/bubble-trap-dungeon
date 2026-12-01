extends Node3D
# 迫る泡の部屋: 大小のシャボン玉の群れが、両側から迫ってくる。3 組の群れが、少しずつずれて集まったり離れたりする。
#  群れと群れのあいだの帯は安全。床が光ったら、じきに寄ってくる。まん中の組の下は泡だまりで、足場を跳んで渡る。
#  挟まれると泡がむにゅっと密着して、しばらくそのまま (抵抗できない。秒数はオプション。もがくと泡がむにゅむにゅ動く) 。
#  泡がゆるむと、シャボン玉に包まれて、入ってきた入口まで運び戻される。

const FX = preload("res://scripts/fx.gd")
const Squeeze = preload("res://scripts/squeeze.gd")
const CELL := 4.0

const ROW_AT := [-8.0, 0.0, 8.0]   # 壁の組の場所 (部屋のまん中から、通り道にそって)
const ROW_HALF := 1.9              # 壁の厚み (通り道にそった長さの半分)
const OPEN_X := 6.25               # 開いているときの壁の面 (まん中から横へ)
const SHUT_X := 0.72               # 閉じきったときの壁の面
const BUMP_R := 0.62               # 当たりの目安にする、手前の泡の大きさ
const FRONT_IN := 0.52             # 手前の泡が、群れの面よりこれだけ内側まで出る (体に当たってへこむ)
const BACK_N := 20                 # うしろに続く、飾りの小さな泡の数 (1 つの群れ)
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
var rows: Array = []       # {s, clock, face, walls: [Node3D, Node3D], bubbles, mats, line_mat, pinned, warned}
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
	var mesh := Squeeze.membrane_mesh()
	var basis_w := Basis(lat, Vector3.UP, lat.cross(Vector3.UP))
	var tints := [Color(0.7, 0.88, 1.0), Color(1.0, 0.8, 0.95), Color(0.82, 1.0, 0.92), Color(0.92, 0.86, 1.0)]
	var rng := RandomNumberGenerator.new()
	rng.seed = 6161
	for i in ROW_AT.size():
		var walls: Array = []
		var mats: Array = []
		var bubbles: Array = []
		for side_i in 2:
			var side := 1.0 if side_i == 0 else -1.0
			var wall := Node3D.new()
			add_child(wall)
			# 手前の泡 (大小まちまち。体に当たると、そこだけへこむ)
			var set_mats: Array = []
			for k in 2:
				var mat := Squeeze.membrane_mat(tints[(i + side_i + k * 2) % tints.size()], lat * side, 0.4)
				mat.set_shader_parameter("alpha_mul", 0.8)
				set_mats.append(mat)
				mats.append(mat)
			for row in 3:
				for k in 3:
					var r := rng.randf_range(0.5, 0.78)
					if row == 1:
						r = rng.randf_range(0.6, 0.8)
					var node := MeshInstance3D.new()
					node.mesh = mesh
					node.material_override = set_mats[(row + k) % 2]
					node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					node.extra_cull_margin = 1.0
					wall.add_child(node)
					bubbles.append({"node": node, "side": side, "r": r, "front": true,
						"u": (float(k) - 1.0) * 1.22 + (0.34 if row == 1 else -0.12) + rng.randf_range(-0.18, 0.18),
						"y": 0.55 + row * 1.04 + rng.randf_range(-0.16, 0.16),
						"d": r - FRONT_IN + rng.randf_range(-0.06, 0.08),
						"ph": rng.randf() * TAU, "w": rng.randf_range(0.8, 1.4)})
			# すき間を埋める中くらいの泡と、うしろに続く小さな泡 (飾り)
			for k in BACK_N:
				var r := rng.randf_range(0.14, 0.5)
				var node := FX.bubble(1.0, tints[rng.randi() % tints.size()], 0.35, 0.05)
				(node.material_override as ShaderMaterial).set_shader_parameter("alpha_mul", 0.7)
				wall.add_child(node)
				bubbles.append({"node": node, "side": side, "r": r, "front": false,
					"u": rng.randf_range(-ROW_HALF + 0.15, ROW_HALF - 0.15), "y": rng.randf_range(0.2, 3.5),
					"d": rng.randf_range(0.35, 2.9), "ph": rng.randf() * TAU, "w": rng.randf_range(0.7, 1.6)})
			walls.append(wall)
		# 寄ってくる場所がわかる、床の帯のふち
		var line_mat := FX.mat(Color(1.0, 0.55, 0.8, 0.25), 0.4, 0.0, 1.2)
		line_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		for e in [-1.0, 1.0]:
			var line := FX.mesh(self, FX.box(Vector3(12.0, 0.03, 0.14)), line_mat, Vector3.ZERO)
			line.basis = basis_w
			line.position = axis * (float(ROW_AT[i]) + e * ROW_HALF) + Vector3(0, 0.035, 0)
		rows.append({"s": float(ROW_AT[i]), "clock": float(OFFSET[i]), "face": OPEN_X, "walls": walls, "bubbles": bubbles, "mats": mats,
			"line_mat": line_mat, "pinned": false, "warned": false})
		_place_row(rows[i], 0.0, 0.0)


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
	# 離れているほどゆったり散らばって漂い、寄ってくるほど、ぎゅっと集まる
	var loose := clampf((face - SHUT_X) / (OPEN_X - SHUT_X), 0.0, 1.0)
	for e in r["bubbles"]:
		var node: MeshInstance3D = e["node"]
		var side: float = e["side"]
		var ph: float = e["ph"]
		var w: float = e["w"]
		var front: bool = e["front"]
		var rad: float = e["r"]
		var depth: float = e["d"]
		var u: float = e["u"]
		var y: float = e["y"]
		var amp := 0.1 + 0.26 * loose
		u += sin(t * 0.9 * w + ph) * amp * 0.6
		y += sin(t * 1.3 * w + ph * 2.0) * amp
		# 手前の泡は、離れている間だけ前後にばらける (寄りきると、そろって密着する)
		depth += (sin(t * 1.1 * w + ph * 3.0) * 0.5 + 0.5) * loose * (0.55 if front else 0.35) + sin(t * 1.7 * w + ph) * 0.05
		if r["pinned"] and front:
			var turn := 1.0 if int(ph * 7.0) % 2 == 0 else -1.0
			depth += jig * 0.7 + sway * turn
			y += sway * turn * 0.9
		node.position = axis * u + lat * (side * depth) + Vector3(0, y, 0)
		var pulse := sin(t * 2.4 * w + ph) * 0.06
		if r["pinned"] and front:
			pulse -= jig * 0.5
		node.scale = Vector3(rad * (1.0 + pulse), rad * (1.0 - pulse), rad * (1.0 + pulse * 0.5))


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
