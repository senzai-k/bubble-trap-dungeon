extends Node3D
# 中泡スライム: 泡スライムと巨大泡スライムの間くらいの大きさ。
#  少ししゃがんでから「ぽよんっ」と小さく跳んで近づいてくる。体に触れると丸呑みされる。
#  取り込んだまま小さく跳ねて歩き回り、少したつとシャボン玉に包んで吐き出す (状態異常はつけない)。
#  オプションの「スライムの自動解放」がオフだと、もがいて抜け出すまで中のまま (抜けてもシャボン玉の中)。
#  泡投げ・分裂などの攻撃はしない。割れる泡の壁や巡回する大シャボンの中に隠れていることもある。

const FX = preload("res://scripts/fx.gd")

const MAX_HP := 8
const BODY_R := 1.25         # 体の半径 (体力が満タンのとき)
const BODY_H := 2.1          # 体の高さ (同じ)
const MOVE_R := 0.9          # 壁や柱にぶつかる半径
const HOLD_TIME := 3.5       # 取り込んでから吐き出すまで
const ESCAPE_POWER := 10.0   # 自動で吐き出さない設定のとき、抜け出すのに必要な連打の量 (巨大泡スライムは 14)
const SPIT_POWER := 9.0      # 吐き出すときのシャボン玉の膜の厚さ (巨大泡スライムは 13)
const SPIT_SPEED := 3.8
const SIGHT := 15.0          # 見つける距離
const CROUCH_T := 0.4        # 跳ぶ前にしゃがむ時間
const AIR_T := 0.55          # 跳んでいる時間
const REST_T := 0.3          # 着地してから、次にしゃがむまで
const HOP_LEN := 2.8         # 1回で進む距離
const HOP_H := 0.9           # 跳ぶ高さ
const RISE_T := 1.2          # 罠泡から出てきたとき、起き上がるまで (この間は取り込まない)
const COLOR := Color(0.42, 0.95, 0.74)

var game
var hp := MAX_HP
var hit_radius := 1.1
var awake := false
var mode := "rest"   # rise / rest / crouch / air / hold
var mt := 0.8
var air := 0.0
var hop := 0.0
var hop_vel := Vector3.ZERO    # 跳んでいる間の進む速さ
var hop_high := HOP_H
var knock := Vector3.ZERO
var swallow_cd := 0.0
var flash := 0.0
var t := 0.0
var rise := 0.0                # 0 より大きい間は、起き上がっている途中
var squash := Vector2(1.0, 1.0)   # 横, 縦
var fig: Node3D
var body_mat: StandardMaterial3D
var eyes: Array = []
var inner: Array = []
var spread := 0.0


func _ready() -> void:
	add_to_group("target")
	add_to_group("enemy")
	add_to_group("mid_slime")
	t = randf() * 10.0
	mt = randf_range(0.4, 1.4)
	fig = Node3D.new()
	add_child(fig)
	# 半透明のぷるぷるの体 (中に取り込まれたプレイヤーが透けて見える)
	body_mat = FX.mat(Color(COLOR.r, COLOR.g, COLOR.b, 0.38), 0.08, 0.0, 0.3)
	var sy := BODY_H / (BODY_R * 2.0)
	FX.mesh(fig, FX.sphere(BODY_R, 28), body_mat, Vector3(0, BODY_H * 0.45, 0), Vector3.ZERO, Vector3(1.0, sy, 1.0))
	FX.mesh(fig, FX.sphere(BODY_R * 1.08, 24), body_mat, Vector3(0, 0.08, 0), Vector3.ZERO, Vector3(1.0, 0.18, 1.0))
	var shell := FX.bubble(1.0, COLOR.lerp(Color.WHITE, 0.35), 0.28, 0.04)
	shell.position = Vector3(0, BODY_H * 0.46, 0)
	shell.scale = Vector3(BODY_R * 1.05, BODY_H * 0.54, BODY_R * 1.05)
	fig.add_child(shell)
	for i in 6:
		var b := FX.bubble(randf_range(0.09, 0.2), Color(0.85, 1.0, 0.93), 0.3, 0.05)
		fig.add_child(b)
		inner.append({"node": b, "a": randf() * TAU, "r": randf_range(0.25, BODY_R * 0.7),
			"y": randf_range(0.3, BODY_H * 0.72), "s": randf_range(0.2, 0.6) * (1.0 if randf() < 0.5 else -1.0), "base": b.scale})
	var white := FX.mat(Color(1, 1, 1), 0.3, 0.0, 0.5)
	var black := FX.mat(Color(0.05, 0.08, 0.12), 0.3)
	for sx in [-1.0, 1.0]:
		var x: float = sx
		var eye := Node3D.new()
		eye.position = Vector3(0.4 * x, BODY_H * 0.62, -BODY_R * 0.9)
		fig.add_child(eye)
		FX.mesh(eye, FX.sphere(0.2, 12), white)
		FX.mesh(eye, FX.sphere(0.1, 10), black, Vector3(0, 0, -0.15))
		FX.mesh(eye, FX.sphere(0.035, 8), white, Vector3(0.045, 0.05, -0.235))
		eyes.append(eye)
	_animate_body(0.0)


# 罠泡から出てきた: 小さくうずくまった所から起き上がる
func start_rise() -> void:
	mode = "rise"
	mt = RISE_T
	rise = RISE_T
	awake = true
	squash = Vector2(0.55, 0.3)


func size_k() -> float:
	return lerpf(0.84, 1.0, clampf(float(hp) / float(MAX_HP), 0.0, 1.0))


func body_r() -> float:
	return BODY_R * size_k()


func aim_point() -> Vector3:
	return global_position + Vector3(0, hop + BODY_H * 0.45 * size_k(), 0)


# 取り込んだプレイヤーを置く位置 (足もと)。体のまん中あたりに浮かぶ
func belly_pos() -> Vector3:
	var h := maxf(0.08, BODY_H * size_k() * 0.45 - 0.95)
	return global_position + Vector3(sin(t * 1.4) * 0.08, hop + h + sin(t * 2.2) * 0.06, cos(t * 1.2) * 0.08)


func holding() -> bool:
	return mode == "hold"


func _process(delta: float) -> void:
	t += delta
	swallow_cd = maxf(0.0, swallow_cd - delta) if not game.player.captured else swallow_cd
	var p = game.player
	var pp: Vector3 = p.global_position
	var to := pp - global_position
	to.y = 0.0
	var d := to.length()
	if knock.length() > 0.05:
		position = game.level.slide(position, knock * delta, MOVE_R)
		knock = knock.lerp(Vector3.ZERO, minf(1.0, delta * 8.0))

	if rise > 0.0:
		rise = maxf(0.0, rise - delta)
	if mode != "hold":
		if d < SIGHT and not p.frozen and (awake or game.level.los(aim_point(), pp + Vector3(0, 1, 0))):
			awake = true
		elif d > SIGHT + 5.0:
			awake = false

	match mode:
		"rise":
			mt -= delta
			_face_to(to, delta * 4.0)
			squash = squash.lerp(Vector2(1.0, 1.0), minf(1.0, delta * 3.5))
			if mt <= 0.0:
				mode = "rest"
				mt = REST_T
		"rest":
			mt -= delta
			if awake:
				_face_to(to, delta * 5.0)
			var w := sin(t * 4.0) * 0.035
			squash = squash.lerp(Vector2(1.0 + w, 1.0 - w), minf(1.0, delta * 10.0))
			if mt <= 0.0:
				mode = "crouch"
				mt = CROUCH_T
		"crouch":
			mt -= delta
			if awake:
				_face_to(to, delta * 7.0)
			squash = squash.lerp(Vector2(1.18, 0.74), minf(1.0, delta * 10.0))
			if mt <= 0.0:
				_start_hop(to, d)
		"air", "hold":
			if mode == "hold":
				_hold_move(delta)
			else:
				_air_move(delta)
	if mode == "rest" or mode == "crouch" or mode == "air":
		if swallow_cd <= 0.0 and _touching(pp, d):
			try_swallow()
	_animate_body(delta)


# 跳び出す。追っているときはプレイヤーへ、泡に包まれている相手からは少し離れ、そうでなければ気ままに
func _start_hop(to: Vector3, d: float) -> void:
	var p = game.player
	var dir := Vector3.ZERO
	var dist := 0.0
	hop_high = HOP_H
	if awake and not p.captured and not p.frozen and swallow_cd <= 1.0:
		dir = to / maxf(d, 0.01)
		dist = minf(HOP_LEN, d)
	elif awake and d < body_r() + 2.8:
		dir = -to / maxf(d, 0.01)
		dist = 1.6
		hop_high = 0.5
	elif randf() < 0.45:
		var a := randf() * TAU
		dir = Vector3(cos(a), 0, sin(a))
		dist = randf_range(0.8, 1.6)
		hop_high = 0.5
		rotation.y = atan2(-dir.x, -dir.z)
	else:
		mode = "rest"
		mt = randf_range(0.8, 2.0)
		return
	hop_vel = dir * dist / AIR_T
	mode = "air"
	air = 0.0
	game.sfx.play_at("boing", global_position, -12.0)


func _air_move(delta: float) -> void:
	air += delta
	var u := clampf(air / AIR_T, 0.0, 1.0)
	position = game.level.slide(position, hop_vel * delta, MOVE_R)
	hop = 4.0 * hop_high * u * (1.0 - u)
	squash = squash.lerp(Vector2(0.9, 1.13), minf(1.0, delta * 10.0))
	if u >= 1.0:
		hop = 0.0
		mode = "rest"
		mt = REST_T if awake else randf_range(1.0, 2.5)
		squash = Vector2(1.24, 0.72)
		game.sfx.play_at("blub", global_position, -12.0)


# 取り込んでいる間は、小さく跳ねながら、あてもなく歩き回る (中の人は振り回さない程度にゆっくり)
func _hold_move(delta: float) -> void:
	air += delta
	if air < 0.0:
		var w := sin(t * 5.0) * 0.04
		squash = squash.lerp(Vector2(1.0 + w, 1.0 - w), minf(1.0, delta * 8.0))
		return
	var u := clampf(air / AIR_T, 0.0, 1.0)
	var before := position
	position = game.level.slide(position, hop_vel * delta, MOVE_R)
	if u < 0.5 and position.distance_to(before) < hop_vel.length() * delta * 0.3:
		hop_vel = -hop_vel
	hop = 4.0 * 0.28 * u * (1.0 - u)
	squash = squash.lerp(Vector2(0.95, 1.06), minf(1.0, delta * 8.0))
	if u >= 1.0:
		hop = 0.0
		air = -randf_range(0.5, 1.1)
		squash = Vector2(1.12, 0.88)
		var a := randf() * TAU
		hop_vel = Vector3(cos(a), 0, sin(a)) * 1.5
		rotation.y = atan2(-hop_vel.x, -hop_vel.z)


# 体に触れるほど近い
func _touching(pp: Vector3, d: float) -> bool:
	return d < body_r() * 0.9 + 0.2 and pp.y < position.y + hop + BODY_H * size_k() * 0.82 and pp.y > position.y - 1.2


func try_swallow() -> bool:
	var p = game.player
	if hp <= 0 or rise > 0.0 or p.captured or p.frozen or p.invuln > 0.0:
		return false
	if not p.swallow(self, HOLD_TIME, ESCAPE_POWER):
		swallow_cd = 2.0    # 泡の盾にはじかれた
		return false
	mode = "hold"
	air = -0.7
	hop = 0.0
	var a := randf() * TAU
	hop_vel = Vector3(cos(a), 0, sin(a)) * 1.5
	FX.pop(game.level, global_position + Vector3(0, 1.0, 0), COLOR, 1.0)
	game.sfx.play_at("blub", global_position, 3.0)
	game.message("ずぶっ… 中泡スライムの中に取り込まれた! (中にいる間も気力は減る)", 3.5)
	return true


# シャボン玉に包んで吐き出す (broke = もがいて抜け出された)
func spit(broke: bool = false) -> void:
	var p = game.player
	if not p.swallowed or p.swallower != self:
		return
	var dir := _open_dir()
	p.spit_out(dir * SPIT_SPEED, "", SPIT_POWER, broke)
	FX.pop(game.level, global_position + Vector3(0, 1.0, 0) + dir * body_r(), Color(0.85, 1.0, 0.93), 0.9)
	game.sfx.play_at("bigpop", global_position, -4.0)
	rotation.y = atan2(-dir.x, -dir.z)
	on_player_left()


# プレイヤーが中からいなくなった (吐き出した / 護符で抜けられた)
func on_player_left() -> void:
	if mode != "hold":
		return
	mode = "rest"
	mt = 1.2
	hop = 0.0
	swallow_cd = 3.5


# 中から出るときの場所 (体のすぐ外の、開けている側)
func exit_point() -> Vector3:
	var p: Vector3 = global_position + _open_dir() * (body_r() + 0.8)
	p.y = game.level.floor_h(p) + 0.1
	return p


# いちばん開けている向き (今向いている方を少し優先)
func _open_dir() -> Vector3:
	var lv = game.level
	var fwd := Vector3(-sin(rotation.y), 0, -cos(rotation.y))
	var best := fwd
	var best_score := -1.0
	for i in 12:
		var dir := fwd.rotated(Vector3.UP, TAU * i / 12.0)
		var run := 0.0
		for s in range(1, 9):
			if lv.blocked_at(global_position + dir * float(s) * 0.75, 0.6):
				break
			run = float(s)
		var score := run + (0.4 if i == 0 else 0.0)
		if score > best_score:
			best_score = score
			best = dir
	return best


func _face_to(to: Vector3, k: float) -> void:
	if to.length() > 0.1:
		rotation.y = lerp_angle(rotation.y, atan2(-to.x, -to.z), minf(1.0, k))


func _animate_body(delta: float) -> void:
	var k := size_k()
	fig.scale = Vector3(squash.x * k, squash.y * k, squash.x * k)
	fig.position.y = hop
	hit_radius = body_r() * 0.88
	spread = move_toward(spread, 1.0 if mode == "hold" else 0.0, delta * 2.5)
	for b in inner:
		b["a"] = float(b["a"]) + delta * float(b["s"]) * (3.0 if mode == "hold" else 1.0)
		var n: MeshInstance3D = b["node"]
		var r := lerpf(float(b["r"]), BODY_R * 0.84, spread)
		n.position = Vector3(cos(b["a"]) * r, float(b["y"]) + sin(t * 1.7 + b["a"]) * 0.12, sin(b["a"]) * r)
		n.scale = (b["base"] as Vector3) * (1.0 - 0.4 * spread)
	# 一人称で中にいるときは、内側からも膜が見えるように
	var inside_view: bool = mode == "hold" and game != null and game.player.view_fp()
	body_mat.cull_mode = BaseMaterial3D.CULL_DISABLED if inside_view else BaseMaterial3D.CULL_BACK
	# おなかに取り込んでいる間は、目を細めてごきげん
	var want_eye := Vector3(0.75, 0.1, 0.3) if mode == "hold" else Vector3.ONE
	for e in eyes:
		var eye: Node3D = e
		eye.scale = eye.scale.lerp(want_eye, minf(1.0, delta * 10.0))
	if flash > 0.0:
		flash -= delta
	body_mat.emission_energy_multiplier = 0.3 + maxf(flash, 0.0) * 6.0


func on_needle(dir: Vector3) -> void:
	if hp <= 0:
		return
	hp -= 1
	flash = 0.22
	awake = true
	knock += Vector3(dir.x, 0, dir.z) * 2.5
	squash = Vector2(1.12, 0.88)
	game.sfx.play_at("hit", global_position)
	if hp <= 0:
		_die()


func _die() -> void:
	game.stat_kills += 1
	FX.pop(game.level, aim_point(), COLOR, 1.5)
	FX.pop(game.level, aim_point() + Vector3(0.5, 0.4, 0.2), Color(0.85, 1.0, 0.95), 0.7)
	game.sfx.play_at("bigpop", global_position, 0.0)
	if randf() < 0.15 and not is_in_group("summoned"):
		game.level.spawn_pickup("potion", position)
	remove_from_group("target")
	remove_from_group("enemy")
	remove_from_group("mid_slime")
	queue_free()
