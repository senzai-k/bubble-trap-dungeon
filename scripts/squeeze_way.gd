extends Node3D
# 泡壁の細道: 両側がシャボン玉の壁になった狭い通路。膜を押し分けながら、横歩きでゆっくり進む。
#  途中の 3 か所で両側の膜が迫ってくる。連打 (オプションで QTE) で押し返せれば、そのまま先へ。
#  押し返せないと、壁の泡に取り込まれて、そのまま通路の入口まで戻される。
#  続けて失敗すると、少しずつ膜の閉じ方がゆっくりになる (通れなくならないように)。

const FX = preload("res://scripts/fx.gd")
const Squeeze = preload("res://scripts/squeeze.gd")
const CELL := 4.0

const HALF := 10.0             # 細道の半分の長さ (まん中の 5 マス)
const WALL_R := 1.0
const WALL_AT := 1.72          # 壁の泡の中心 (通路のまん中から横へ)
const PINCH_AT := [-5.5, 0.0, 5.5]   # 膜が迫る場所 (進む向きに数えた、まん中からの距離)
const OUT := 11.8              # 失敗して戻される場所 (まん中からの距離)
const EASE_STEP := 0.35        # 失敗 1 回ごとに、膜の閉じ方がこれだけゆっくりに

var game
var room_org := Vector2i.ZERO
var a_cell := Vector2i.ZERO
var b_cell := Vector2i.ZERO
var center := Vector3.ZERO
var axis := Vector3.BACK
var lat := Vector3.RIGHT
var inside := false
var way := 1.0                 # いま進んでいる向き (axis の + か -)
var done: Array = [false, false, false]
var active := -1               # いま挟んでいる場所の番号
var swelling := -1.0           # ふくらんでいる場所 (axis 上の位置)
var swell := 0.0
var fails := 0
var greeted := false
var t := 0.0
var bubbles: Array = []        # {node, s, side, y, r, ph}
var mats: Array = []


func _ready() -> void:
	var lv = game.level
	center = lv.center(room_org + Vector2i(3, 3))
	var a: Vector3 = lv.center(a_cell)
	var b: Vector3 = lv.center(b_cell)
	axis = (b - a).normalized()
	lat = Vector3(-axis.z, 0, axis.x)
	global_position = center
	var tints := [Color(0.65, 0.9, 1.0), Color(1.0, 0.78, 0.94)]
	var mesh := Squeeze.membrane_mesh()
	for side_i in 2:
		var side := 1.0 if side_i == 0 else -1.0
		var mat := Squeeze.membrane_mat(tints[side_i], lat * side, 0.4)
		mat.set_shader_parameter("alpha_mul", 0.56)    # 何枚も重なって見えるので、うすめに
		mats.append(mat)
		var s := -HALF + 0.6
		var k := 0
		while s <= HALF - 0.4:
			for row in 3:
				var y: float = [0.5, 1.55, 2.65][row]
				var r := WALL_R * (1.0 if (k + row) % 2 == 0 else 0.84)
				var node := MeshInstance3D.new()
				node.mesh = mesh
				node.material_override = mat
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				node.extra_cull_margin = 1.0
				add_child(node)
				var entry := {"node": node, "s": s + (0.6 if row == 1 else 0.0), "side": side, "y": y, "r": r, "ph": randf() * TAU}
				bubbles.append(entry)
				_place_bubble(entry, 0.0)
			s += 1.3
			k += 1
	# 入口の足もとの目印
	var mark := FX.mat(Color(1.0, 0.85, 0.95, 0.6), 0.4, 0.0, 1.0)
	for e in [-1.0, 1.0]:
		var line := FX.mesh(self, FX.box(Vector3(2.0, 0.03, 0.18)), mark, Vector3.ZERO)
		line.basis = Basis(lat, Vector3.UP, lat.cross(Vector3.UP))
		line.position = axis * (HALF * e) + Vector3(0, 0.03, 0)
	var sign := Label3D.new()
	sign.text = "泡壁の細道"
	sign.font = FX.ui_font()
	sign.font_size = 64
	sign.pixel_size = 0.006
	sign.outline_size = 14
	sign.modulate = Color(0.95, 0.9, 1.0)
	sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign.position = -axis * (HALF + 0.6) + Vector3(0, 4.0, 0)
	sign.add_to_group("sign3d")
	add_child(sign)
	game.level.dungeon_text(sign, "泡壁の細道")


func _place_bubble(e: Dictionary, shake: float) -> void:
	var s: float = e["s"]
	var side: float = e["side"]
	var bulge := 0.0
	if swelling > -100.0 and swell > 0.0:
		bulge = swell * 0.42 * clampf(1.0 - absf(s - swelling) / 2.2, 0.0, 1.0)
	var wob := sin(t * 1.7 + float(e["ph"])) * 0.05 + shake
	var off := WALL_AT - bulge - wob
	var node: MeshInstance3D = e["node"]
	node.position = axis * s + lat * (side * off) + Vector3(0, float(e["y"]), 0)
	var r: float = e["r"]
	node.scale = Vector3.ONE * r * (1.0 + sin(t * 2.3 + float(e["ph"]) * 2.0) * 0.03)


# [通路にそった位置, 横の位置]
func _local(pos: Vector3) -> Vector2:
	var rel := pos - center
	return Vector2(rel.dot(axis), rel.dot(lat))


func _in_way(pos: Vector3) -> bool:
	var l := _local(pos)
	return absf(l.x) < HALF + 0.2 and absf(l.y) < 2.2 and pos.y < 2.6 and pos.y > -0.5


# いま次に膜が迫る場所の番号 (なければ -1)
func next_pinch() -> int:
	for i in PINCH_AT.size():
		if not done[i]:
			return i
	return -1


func _reset() -> void:
	done = [false, false, false]
	swell = 0.0
	swelling = -1000.0


func _process(delta: float) -> void:
	t += delta
	var p = game.player
	var pp: Vector3 = p.global_position
	if center.distance_to(pp) > 45.0:
		return
	var now_in := _in_way(pp)
	if p.cramped == self and (not now_in or p.captured):
		p.cramped = null
	var want_swell := 0.0
	if now_in and not p.captured and not p.frozen:
		var l := _local(pp)
		if not inside:
			inside = true
			# 入ってきた側から、まん中へ向かって進む
			way = 1.0 if l.x < 0.0 else -1.0
			_reset()
			if not greeted:
				greeted = true
				game.message("泡壁の細道! 膜を押し分けて横歩きで進もう。膜が迫ってきたら、押し返せ!", 3.5)
		if p.cramped != self:
			p.cramped = self
		p.cramp_axis = axis
		p.cramp_center = center + axis * l.x
		var u := l.x * way
		var i := next_pinch()
		if i >= 0:
			var at: float = PINCH_AT[i]
			if u >= at - 2.6:
				swelling = at * way
				want_swell = clampf((u - (at - 2.6)) / 2.4, 0.0, 1.0)
			if u >= at - 0.15 and u < at + 2.0:
				_pinch(i, l.x)
	elif not now_in and inside and not p.captured:
		inside = false
		_reset()
	if active >= 0:
		want_swell = 0.6
	swell = move_toward(swell, want_swell, delta * 2.5)
	var shake: float = p.cap_pulse * 0.08 if active >= 0 else 0.0
	var cap: Array = Squeeze.body_capsule(p)
	for m in mats:
		if absf(_local(pp).x) < HALF + 2.0 and absf(_local(pp).y) < 2.5:
			Squeeze.set_body(m, cap[0], cap[1], cap[2])
		else:
			Squeeze.set_body(m, Vector3(0, -100, 0), Vector3(0, -99, 0), 0.3)
	for e in bubbles:
		_place_bubble(e, shake * sin(t * 31.0 + float(e["ph"])) if absf(float(e["s"]) - swelling) < 2.2 else 0.0)


func _pinch(i: int, s: float) -> void:
	var p = game.player
	var anchor := center + axis * s
	anchor.y = maxf(game.level.floor_h(p.global_position), 0.0)
	var face := atan2(-lat.x, -lat.z)
	if lat.dot(-Basis(Vector3.UP, p.face_yaw).z) < 0.0:
		face = atan2(lat.x, lat.z)
	var shields: int = p.shield
	var sq := Squeeze.make(game, "sides", anchor, {
		"axis": lat, "yaw": face, "mode": "qte" if game.opt("squeeze_input") == 1 else "mash",
		"colors": [Color(0.65, 0.9, 1.0), Color(1.0, 0.78, 0.94)], "wrap": false, "ease": 1.0 + EASE_STEP * mini(fails, 3),
		"free_msg": "ぷはっ… 膜のすき間をすり抜けた!",
		"on_end": _on_pinch.bind(i, anchor)})
	if p.start_squeeze(sq):
		active = i
		game.message("むぎゅうっ! 両側の膜が迫ってきた! 押し返せ!", 2.5)
	elif p.shield < shields:
		done[i] = true     # 泡の盾が膜をはじいた


func _on_pinch(result: String, i: int, anchor: Vector3) -> void:
	active = -1
	if result == "wrapped":
		fails += 1
		_swallow_into_wall(anchor)
	else:
		done[i] = true
		if result == "free" and next_pinch() < 0:
			fails = 0


# 壁の泡に取り込まれて、そのまま入口まで運び戻される
func _swallow_into_wall(anchor: Vector3) -> void:
	var p = game.player
	var side := 1.0 if randf() < 0.5 else -1.0
	var wall := anchor + lat * (side * 1.15) + Vector3(0, 0.25, 0)
	var path: Array = [wall,
		wall + axis * 0.3 + Vector3(0, 0.2, 0), wall - axis * 0.3, wall + Vector3(0, 0.25, 0), wall,
		anchor + Vector3(0, 0.15, 0), center - axis * (way * OUT) + Vector3(0, 0.05, 0)]
	p.invuln = 0.0
	p.capture(14.0, "とぷんっ… 壁の泡に取り込まれた! 泡の中をぷかぷかと、入口まで押し戻されていく…",
		{"force": true, "carry": path, "speed": 2.4, "after": 7.0, "tint": Color(0.8, 0.85, 1.0)})
	_reset()
	inside = false
