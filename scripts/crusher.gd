extends Node3D
# 迫る泡壁の部屋: 半球の泡が並んだ壁が、両側から迫ってくる。3 組の壁が、少しずつずれて開いたり閉じたりする。
#  壁と壁のあいだの帯は安全。床が光ったら、じきに閉じる。まん中の組の下は泡だまりで、足場を跳んで渡る。
#  挟まれると泡がむにゅっと密着して、しばらくそのまま (抵抗できない。秒数はオプション) 。
#  壁がゆるむと、シャボン玉に包まれて、入ってきた入口まで運び戻される。

const FX = preload("res://scripts/fx.gd")
const Squeeze = preload("res://scripts/squeeze.gd")
const CELL := 4.0

const ROW_AT := [-8.0, 0.0, 8.0]   # 壁の組の場所 (部屋のまん中から、通り道にそって)
const ROW_HALF := 1.9              # 壁の厚み (通り道にそった長さの半分)
const OPEN_X := 6.25               # 開いているときの壁の面 (まん中から横へ)
const SHUT_X := 0.72               # 閉じきったときの壁の面
const BUMP_R := 0.62               # 壁の面に並ぶ半球の泡の大きさ
const THICK := 5.8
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
var rows: Array = []       # {s, clock, face, walls: [Node3D, Node3D], mats, line_mat, pinned, warned}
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
	var slab := FX.mat(Color(0.44, 0.40, 0.66), 0.55, 0.2)
	var trim := FX.mat(Color(0.9, 0.8, 1.0), 0.4, 0.3, 0.5)
	var mesh := Squeeze.membrane_mesh()
	var basis_w := Basis(lat, Vector3.UP, lat.cross(Vector3.UP))
	for i in ROW_AT.size():
		var walls: Array = []
		var mats: Array = []
		for side_i in 2:
			var side := 1.0 if side_i == 0 else -1.0
			var wall := Node3D.new()
			add_child(wall)
			var body := FX.mesh(wall, FX.box(Vector3(THICK, 3.7, ROW_HALF * 2.0)), slab, Vector3.ZERO)
			body.basis = basis_w
			body.position = lat * (side * THICK * 0.5) + Vector3(0, 1.85, 0)
			var edge := FX.mesh(wall, FX.box(Vector3(0.12, 0.16, ROW_HALF * 2.0)), trim, Vector3.ZERO)
			edge.basis = basis_w
			edge.position = lat * (side * 0.04) + Vector3(0, 3.7, 0)
			# 手前と奥の面にも、小さな泡がぷつぷつと半分うまっている
			for end in [-1.0, 1.0]:
				for k in 9:
					var dot := FX.bubble(0.2 + 0.16 * float((k * 7 + side_i + i) % 3) * 0.5, Color(0.85, 0.82, 1.0), 0.35, 0.02)
					dot.position = lat * (side * (0.45 + 0.52 * k)) + axis * (end * ROW_HALF) + Vector3(0, 0.45 + 0.95 * float((k * 2 + i) % 4), 0)
					wall.add_child(dot)
			# 壁の面に並ぶ、半分うまった泡 (体に当たると、そこだけへこむ)
			var mat := Squeeze.membrane_mat(Color(0.7, 0.88, 1.0) if (i + side_i) % 2 == 0 else Color(1.0, 0.8, 0.95), lat * side, 0.45)
			mats.append(mat)
			for row in 3:
				var count := 3 if row != 1 else 2
				for k in count:
					var node := MeshInstance3D.new()
					node.mesh = mesh
					node.material_override = mat
					node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					node.extra_cull_margin = 1.0
					wall.add_child(node)
					node.position = axis * ((float(k) - (count - 1) * 0.5) * 1.22) + Vector3(0, 0.55 + row * 1.02, 0)
					node.scale = Vector3.ONE * BUMP_R
			walls.append(wall)
		# 閉じる場所がわかる、床の帯のふち
		var line_mat := FX.mat(Color(1.0, 0.55, 0.8, 0.25), 0.4, 0.0, 1.2)
		line_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		for e in [-1.0, 1.0]:
			var line := FX.mesh(self, FX.box(Vector3(12.0, 0.03, 0.14)), line_mat, Vector3.ZERO)
			line.basis = basis_w
			line.position = axis * (float(ROW_AT[i]) + e * ROW_HALF) + Vector3(0, 0.035, 0)
		rows.append({"s": float(ROW_AT[i]), "clock": float(OFFSET[i]), "face": OPEN_X, "walls": walls, "mats": mats,
			"line_mat": line_mat, "pinned": false, "warned": false})
		_place_row(rows[i])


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


func _place_row(r: Dictionary) -> void:
	var face: float = r["face"]
	for side_i in 2:
		var side := 1.0 if side_i == 0 else -1.0
		(r["walls"][side_i] as Node3D).position = axis * float(r["s"]) + lat * (side * face)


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
			game.message("迫る泡壁の部屋! 床の線が光ったら、壁が両側から迫ってくる。開いたすきに渡ろう!", 4.0)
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
		_place_row(r)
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
		game.message("むぎゅうぅぅっ… 両側の泡の壁に挟まれて、身動きがとれない…!", 3.5)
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
	p.capture(12.0, "壁がゆるんで… ぷるんっとシャボン玉に包まれたまま、入口まで運び戻される…",
		{"force": true, "carry": [lane, center - axis * (way * OUT) + Vector3(0, 0.05, 0)], "speed": 4.5, "after": 4.0})
	inside = false
