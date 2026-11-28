extends Node3D
# 巡回の回廊: 四角い通路を、大きなシャボン玉 (割れない) がぐるぐる巡回している。
#  やりすごし方は3つ: 横のくぼみに入る / 床のくぼみに入る / 切れ目を見て全力で走り抜ける。
#  横のくぼみと床のくぼみは、ときどき床が抜けて穴になる (赤く光ったら、もうすぐ抜ける合図)。
#  ときどきシャボン玉がいっせいに速くなる (床の矢印が赤く点滅するのが合図)。
#  巻き込まれると、シャボン玉に包まれたまま回廊をころころ回りつづける。この泡は、転がりながらでも
#  もがいて割ることができる。
#
#  道のりは、部屋のまん中を中心にした一辺 16m の正方形 (1周 64m)。s はその上の位置。

const FX = preload("res://scripts/fx.gd")

const HALF := 8.0                 # まん中から通路の中心線まで
const SIDE := HALF * 2.0
const LOOP := SIDE * 4.0
const ROUND := 2.0                # 角を丸く曲がるときの半径
const BALL_R := 1.55
const CATCH_LEN := 1.7            # 道のり上でこれより近いと巻き込まれる
const BAND_IN := 6.2              # 通路の中 (まん中からの距離がこの範囲)
const BAND_OUT := 9.85
const SPEED := 8.0
const FAST_SPEED := 11.0
const FAST_WARN := 1.2
const FAST_TIME := 3.0
const START_S := [0.0, 19.0, 40.0]   # はじめの位置 (間隔をそろえない)
const RIDE_POWER := 14.0

var game
var room_org := Vector2i.ZERO
var turn := 1.0                   # 回る向き (+1 時計回り / -1 反時計回り)
var balls: Array = []             # [{node, s, grow, lift}]
var speed := SPEED
var fast_t := 11.0                # 次に速くなるまで
var fast_state := 0               # 0 ふつう, 1 予告, 2 速い
var shake_t := 2.5                # 次にくぼみが抜けるまで
var rider = null                  # 転がされているプレイヤー
var ride_ball: Dictionary = {}
var ride_s := 0.0
var ride_lift := 0.0
var arrow_mat: StandardMaterial3D
var pits: Array = []              # 抜けることのあるくぼみ (落とし穴の床 / 床のくぼみ)
var hinted := false
var roll_sfx_t := 0.0


func _ready() -> void:
	add_to_group("bubble_loop")
	for i in START_S.size():
		var mi := FX.kind_bubble("capture", BALL_R, true)
		add_child(mi)
		balls.append({"node": mi, "s": float(START_S[i]), "grow": 0.0, "lift": 0.0})
	# 床の矢印 (回る向き)
	arrow_mat = FX.mat(Color(0.55, 0.9, 1.0, 0.55), 0.4, 0.0, 1.0)
	var tri := PrismMesh.new()
	tri.size = Vector3(0.9, 0.8, 0.02)
	for i in 16:
		var s := i * LOOP / 16.0 + 2.0
		var cell := _cell_at(s)
		if game.level.hollows.has(cell):
			continue
		var pos := local_point(s)
		var dir := (local_point(s + turn * 0.5) - pos).normalized()
		var holder := Node3D.new()
		holder.position = pos + Vector3(0, 0.03, 0)
		holder.rotation.y = atan2(-dir.x, -dir.z)
		add_child(holder)
		FX.mesh(holder, tri, arrow_mat, Vector3.ZERO, Vector3(-PI * 0.5, 0, 0))
	for c in game.level.tiles:
		if _in_room_cell(c):
			pits.append(game.level.tiles[c])
	for c in game.level.hollows:
		if _in_room_cell(c):
			pits.append(game.level.hollows[c])
	_place_balls(0.0)


func _in_room_cell(c: Vector2i) -> bool:
	return c.x >= room_org.x and c.y >= room_org.y and c.x < room_org.x + 7 and c.y < room_org.y + 7


# 道のり s の位置 (部屋のまん中から見た座標)。角は丸く曲がる
func local_point(s: float) -> Vector3:
	var u := fposmod(s, LOOP)
	var side := int(u / SIDE)
	var a := u - side * SIDE - HALF
	var p := Vector2.ZERO
	match side:
		0:
			p = Vector2(a, -HALF)
		1:
			p = Vector2(HALF, a)
		2:
			p = Vector2(-a, HALF)
		_:
			p = Vector2(-HALF, -a)
	var inner := HALF - ROUND
	if absf(p.x) > inner and absf(p.y) > inner:
		var c := Vector2(signf(p.x) * inner, signf(p.y) * inner)
		p = c + (p - c).normalized() * ROUND
	return Vector3(p.x, 0, p.y)


# 部屋のまん中から見た位置を、道のりに直す
func project(local: Vector3) -> float:
	var u := local.x
	var v := local.z
	if absf(v) >= absf(u):
		if v < 0.0:
			return clampf(u + HALF, 0.0, SIDE)
		return SIDE * 2.0 + clampf(HALF - u, 0.0, SIDE)
	if u > 0.0:
		return SIDE + clampf(v + HALF, 0.0, SIDE)
	return SIDE * 3.0 + clampf(HALF - v, 0.0, SIDE)


# 通路の中にいるか (横のくぼみや出入口の先は外)
func in_corridor(wp: Vector3) -> bool:
	var l := wp - global_position
	var m := maxf(absf(l.x), absf(l.z))
	return m >= BAND_IN and m <= BAND_OUT


# 道のり上の近さ (回りこみを考える)
static func loop_gap(a: float, b: float) -> float:
	var d := fposmod(a - b, LOOP)
	return minf(d, LOOP - d)


func _cell_at(s: float) -> Vector2i:
	return game.level.cell_of(global_position + local_point(s))


# 床のくぼみの上では、ぽよんと少し浮いて越える (底にいる人にぶつからないように)
func _lift_at(s: float) -> float:
	var wp := global_position + local_point(s)
	var best := 0.0
	for c in game.level.hollows:
		if not _in_room_cell(c):
			continue
		var hc: Vector3 = game.level.center(c)
		var d := Vector2(wp.x - hc.x, wp.z - hc.z).length()
		best = maxf(best, 0.75 * clampf(1.0 - (d - 0.8) / 2.2, 0.0, 1.0))
	return best


func _place_balls(delta: float) -> void:
	for b in balls:
		var mi: MeshInstance3D = b["node"]
		var s: float = b["s"]
		b["lift"] = _lift_at(s)
		var pos := local_point(s) + Vector3(0, BALL_R + float(b["lift"]), 0)
		var ahead := local_point(s + turn * 0.6) - local_point(s)
		mi.position = pos
		if delta > 0.0 and ahead.length() > 0.01:
			var axis := Vector3.UP.cross(ahead.normalized()).normalized()
			mi.rotate(axis, speed * delta / BALL_R)
		var g := clampf(1.0 - float(b["grow"]) / 1.2, 0.05, 1.0)
		mi.scale = Vector3.ONE * BALL_R * g


func _process(delta: float) -> void:
	var p = game.player
	var near: bool = game.level.in_room(p.global_position, room_org - Vector2i(1, 1), Vector2i(9, 9))
	var inside: bool = game.level.in_room(p.global_position, room_org)
	if inside and not hinted:
		hinted = true
		game.message("巡回の回廊! 大きなシャボン玉が回っている。横のくぼみか床のくぼみに隠れるか、切れ目を見て走り抜けろ!\n(くぼみは、ときどき床が抜ける。赤く光ったら出よう)", 5.0)
	_tick_speed(delta, near)
	for b in balls:
		b["s"] = fposmod(float(b["s"]) + turn * speed * delta, LOOP)
		b["grow"] = maxf(0.0, float(b["grow"]) - delta)
	_place_balls(delta)
	if rider != null:
		if rider.ride != self:
			release()
		else:
			ride_s = fposmod(ride_s + turn * speed * delta, LOOP)
			ride_lift = _lift_at(ride_s)
	if near:
		_tick_pits(delta)
		roll_sfx_t -= delta
		if roll_sfx_t <= 0.0:
			roll_sfx_t = 1.4
			var nb: MeshInstance3D = balls[0]["node"]
			for b in balls:
				var n: MeshInstance3D = b["node"]
				if n.visible and n.global_position.distance_to(p.global_position) < nb.global_position.distance_to(p.global_position):
					nb = n
			game.sfx.play_at("roll", nb.global_position, -8.0)
	_check_catch(p)


func _tick_speed(delta: float, near: bool) -> void:
	if not near and fast_state == 0:
		return
	fast_t -= delta
	match fast_state:
		0:
			if fast_t <= 0.0:
				fast_state = 1
				fast_t = FAST_WARN
				game.sfx.play_at("charge", global_position, 2.0)
		1:
			var blink := fmod(fast_t, 0.3) > 0.15
			var c := Color(1.0, 0.3, 0.35, 0.9) if blink else Color(0.55, 0.9, 1.0, 0.55)
			arrow_mat.albedo_color = c
			arrow_mat.emission = Color(c.r, c.g, c.b)
			if fast_t <= 0.0:
				fast_state = 2
				fast_t = FAST_TIME
				arrow_mat.albedo_color = Color(1.0, 0.45, 0.4, 0.8)
				arrow_mat.emission = Color(1.0, 0.45, 0.4)
		2:
			if fast_t <= 0.0:
				fast_state = 0
				fast_t = randf_range(10.0, 15.0)
				arrow_mat.albedo_color = Color(0.55, 0.9, 1.0, 0.55)
				arrow_mat.emission = Color(0.55, 0.9, 1.0)
	var want := FAST_SPEED if fast_state == 2 else SPEED
	speed = move_toward(speed, want, delta * 6.0)


# くぼみがときどき抜ける (一度に抜けているのは3つまで)
func _tick_pits(delta: float) -> void:
	shake_t -= delta
	if shake_t > 0.0:
		return
	shake_t = randf_range(2.2, 3.6)
	var ready: Array = []
	for n in pits:
		if is_instance_valid(n) and n.state == 0:
			ready.append(n)
	if pits.size() - ready.size() >= 3 or ready.is_empty():
		return
	ready[randi() % ready.size()].warn(1.2)


func _check_catch(p) -> void:
	if rider != null or p.frozen or p.swallowed or p.is_carried() or p.ride != null:
		return
	if not p.captured and p.invuln > 0.0:
		return
	var wp: Vector3 = p.global_position
	# 床のくぼみの底や、穴の中にいる人には当たらない
	if wp.y < -0.7 or wp.y > 2.6 or not game.level.in_room(wp, room_org) or not in_corridor(wp):
		return
	var ps := project(wp - global_position)
	for b in balls:
		if float(b["grow"]) > 0.4 or loop_gap(float(b["s"]), ps) > CATCH_LEN:
			continue
		if p.ride_loop(self, RIDE_POWER):
			rider = p
			ride_ball = b
			ride_s = ps
			ride_lift = _lift_at(ps)
			(b["node"] as MeshInstance3D).visible = false
		else:
			# 泡の盾にはじかれた: このシャボン玉は少しの間すり抜ける
			b["grow"] = 1.2
		return


# 転がされている人の足もとの位置
func ride_pos() -> Vector3:
	return global_position + local_point(ride_s) + Vector3(0, BALL_R - 0.95 + ride_lift, 0)


# 進んでいる向き
func ride_dir() -> Vector3:
	var d := local_point(ride_s + turn * 0.6) - local_point(ride_s)
	return d.normalized() if d.length() > 0.01 else Vector3.RIGHT


# 脱出した / やり直しなどで、転がすのをやめる。包んでいた分のシャボン玉は、少し後ろでまた膨らむ
func release() -> void:
	if rider == null:
		return
	rider = null
	if not ride_ball.is_empty():
		ride_ball["s"] = fposmod(ride_s - turn * 14.0, LOOP)
		ride_ball["grow"] = 1.2
		(ride_ball["node"] as MeshInstance3D).visible = true
	ride_ball = {}
