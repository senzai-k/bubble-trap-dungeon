extends Node3D
# 中ボス: 巨大泡スライム
#  近づきすぎると体の中に取り込まれる。少しのあいだ中にいたあと、シャボン玉に包まれて、
#  ランダムな状態異常をつけられて吐き出される (中にいる間も気力は減る)。
#  オプションの「スライムの自動解放」がオフだと、もがいて抜け出すまで出られない (抜けてもシャボン玉の中)。
#  取り込んでいる間は、ごきげんで沼の広間をうろうろする (オン・オフどちらでも)。
#  攻撃: 泡の山なり投げ / 泡スライムを分裂させて呼ぶ / 跳び上がって上から降ってくる (下にいると取り込まれる)。
#  泡沼もばらまく (foam_patch.gd。しばらくのあいだ床に残る)。通ったあとと着地点には、粘着泡の跡が残る。
#  戦いの場には「天井の大泡」(big_bubble.gd) があり、真下にいるときに割られると、下じきになって潰れる。
#  跳び降りたあとは、べしゃっと潰れて動けない (針のダメージ2倍。この間は触れても取り込まれない)。
#  体力が減るほど体が少し小さくなる。半分を切ると色が変わり、続けて2回跳ぶようになる。

const FX = preload("res://scripts/fx.gd")
const FoamPatch = preload("res://scripts/foam_patch.gd")

const MAX_HP := 46
const BODY_R := 2.3          # 体の半径 (体力が満タンのとき)
const BODY_H := 3.3          # 体の高さ (同じ)
const MOVE_R := 1.9          # 壁や柱にぶつかる半径
const HOLD_TIME := 4.5       # 取り込んでから吐き出すまで (連打で少し早くなる)
const SPIT_POWER := 13.0     # 吐き出すときのシャボン玉の膜の厚さ
const SPIT_SPEED := 4.5
const SPIT_DEBUFFS := ["heavy", "confuse", "float", "blind", "shrink", "hiccup", "dark", "allure", "sticky", "hypno"]
const LOB_KINDS := ["capture", "bind", "heavy", "bind", "sticky", "confuse"]
const LOB_G := 12.0          # 投げた泡にかかる重力
const WINDUP := 0.9          # 跳ぶ前にしゃがむ時間
const AIR_TIME := 1.35       # 跳んでから降りるまで
const AIR_LOCK := 0.55       # 跳んでからこの秒数たつと、降りる場所が決まる (それまではプレイヤーを追う)
const JUMP_H := 3.9          # 跳ぶ高さ
const CRUSH_DMG := 3         # 天井の大泡の下じきになったときに減る体力
const CRUSH_T := 3.5         # そのあと潰れて動けない秒数
const COLOR_CALM := Color(0.35, 0.95, 0.8)
const COLOR_RAGE := Color(0.75, 0.55, 1.0)

var game
var display_name := "巨大泡スライム"
var hp := MAX_HP
var max_hp := MAX_HP
var hit_radius := 2.0
var active := false
var dead := false
var home := Vector3.ZERO
var phase_t := 2.5
var bag: Array = []   # 次に出す攻撃 (投げる・跳ぶ・分裂・泡沼が、かたよらず出るように)
var queue: Array = []
var mode := "idle"   # idle / lob / spray / windup / jump / flat / hold
var mt := 0.0
var t := 0.0
var flash := 0.0
var swallow_cd := 0.0
var ball_hinted := false       # 天井の大泡の使い方を、この戦いでもう知らせたか
var trail_t := 2.0
var stroll_to := Vector3.ZERO   # 取り込んでいる間の、散歩の行き先
var stroll_t := 0.0
var air := 0.0                 # 跳んでいる時間
var hop := 0.0                 # いまの体の高さ
var jump_from := Vector3.ZERO
var jump_to := Vector3.ZERO
var jumps_left := 0
var marker: Node3D = null
var squash := Vector2(1.0, 1.0)   # 横, 縦
var fig: Node3D
var body_mat: StandardMaterial3D
var shell: MeshInstance3D
var face: Node3D
var eyes: Array = []
var spread := 0.0               # 取り込んでいる間は、中の泡が外側に寄る (中の人が見えるように)
var ending_still := false       # ゲームオーバーの部屋: 取り込んだまま、その場から動かない (main._apply_ending_pose)
var inner: Array = []


func _ready() -> void:
	add_to_group("target")
	add_to_group("enemy")
	home = position
	fig = Node3D.new()
	add_child(fig)
	# 半透明のぷるぷるの体 (中に取り込まれたプレイヤーが透けて見える)
	body_mat = FX.mat(Color(COLOR_CALM.r, COLOR_CALM.g, COLOR_CALM.b, 0.36), 0.08, 0.0, 0.3)
	var sy := BODY_H / (BODY_R * 2.0)
	FX.mesh(fig, FX.sphere(BODY_R, 32), body_mat, Vector3(0, BODY_H * 0.44, 0), Vector3.ZERO, Vector3(1.0, sy, 1.0))
	# 床にとろりと広がるすそ
	FX.mesh(fig, FX.sphere(BODY_R * 1.1, 28), body_mat, Vector3(0, 0.12, 0), Vector3.ZERO, Vector3(1.0, 0.2, 1.0))
	shell = FX.bubble(1.0, COLOR_CALM.lerp(Color.WHITE, 0.35), 0.28, 0.035)
	shell.position = Vector3(0, BODY_H * 0.45, 0)
	shell.scale = Vector3(BODY_R * 1.05, BODY_H * 0.54, BODY_R * 1.05)
	fig.add_child(shell)
	# 中でゆらゆら漂う泡
	for i in 12:
		var b := FX.bubble(randf_range(0.14, 0.34), Color(0.85, 1.0, 0.95), 0.3, 0.05)
		fig.add_child(b)
		inner.append({"node": b, "a": randf() * TAU, "r": randf_range(0.4, BODY_R * 0.75),
			"y": randf_range(0.5, BODY_H * 0.75), "s": randf_range(0.2, 0.6) * (1.0 if randf() < 0.5 else -1.0)})
	# 顔
	face = Node3D.new()
	fig.add_child(face)
	var white := FX.mat(Color(1, 1, 1), 0.3, 0.0, 0.5)
	var black := FX.mat(Color(0.05, 0.08, 0.12), 0.3)
	for sx in [-1.0, 1.0]:
		var x: float = sx
		var eye := Node3D.new()
		eye.position = Vector3(0.72 * x, BODY_H * 0.62, -BODY_R * 0.9)
		face.add_child(eye)
		FX.mesh(eye, FX.sphere(0.34, 14), white)
		FX.mesh(eye, FX.sphere(0.17, 10), black, Vector3(0, 0, -0.26))
		FX.mesh(eye, FX.sphere(0.06, 8), white, Vector3(0.07, 0.08, -0.4))
		eyes.append(eye)


# 体力が減るほど少し小さくなる
func size_k() -> float:
	return lerpf(0.78, 1.0, clampf(float(hp) / float(max_hp), 0.0, 1.0))


func body_r() -> float:
	return BODY_R * size_k()


func aim_point() -> Vector3:
	return global_position + Vector3(0, hop + BODY_H * 0.45 * size_k(), 0)


# 取り込んだプレイヤーを置く位置 (足もと)。体のまん中あたりに浮かぶ
func belly_pos() -> Vector3:
	var h := maxf(0.15, BODY_H * size_k() * 0.45 - 0.95)
	return global_position + Vector3(sin(t * 1.3) * 0.18, hop + h + sin(t * 2.1) * 0.12, cos(t * 1.1) * 0.18)


func enraged() -> bool:
	return hp <= max_hp / 2


func holding() -> bool:
	return mode == "hold"


func _later(delay: float, f: Callable) -> void:
	queue.append([delay, f])


func _process(delta: float) -> void:
	if dead:
		return
	t += delta
	var p = game.player
	var pp: Vector3 = p.global_position
	var lv = game.level
	var to := pp - global_position
	to.y = 0.0
	var d := to.length()
	_animate_body(delta)
	if ending_still:
		var wob := sin(t * 2.2) * 0.04
		squash = squash.lerp(Vector2(1.0 + wob, 1.0 - wob), minf(1.0, delta * 8.0))
		return
	if not active:
		if not p.frozen and d < 20.0 and lv.cell_of(pp).y <= 10 and not game.over_quiet():
			active = true
			phase_t = 2.2
			game.message("巨大泡スライム「ぽよ… ぷるるるん!」  大きなかたまりが、ゆっくりと身を起こした…", 4.5)
			_summon(2)
		return

	for i in range(queue.size() - 1, -1, -1):
		queue[i][0] -= delta
		if queue[i][0] <= 0.0:
			var f: Callable = queue[i][1]
			queue.remove_at(i)
			f.call()

	if not p.spared():
		swallow_cd = maxf(0.0, swallow_cd - delta)

	match mode:
		"idle":
			_crawl(delta, to, d)
			# 取り込めなかったとき (泡除け中など) は、ほかの行動を続ける
			if not _swallow_if_near(pp, d) and not p.spared() and not p.frozen:
				phase_t -= delta
				if phase_t <= 0.0:
					_next_attack()
		"lob":
			mt -= delta
			_face_to(to, delta * 4.0)
			squash = squash.lerp(Vector2(0.9, 1.14), minf(1.0, delta * 7.0))
			if not _swallow_if_near(pp, d) and mt <= 0.0:
				mode = "idle"
		"spray":
			mt -= delta
			_face_to(to, delta * 4.0)
			var w := sin(t * 22.0) * 0.1
			squash = squash.lerp(Vector2(1.1 + w, 0.9 - w), minf(1.0, delta * 12.0))
			if not _swallow_if_near(pp, d) and mt <= 0.0:
				mode = "idle"
		"windup":
			mt -= delta
			_face_to(to, delta * 6.0)
			squash = squash.lerp(Vector2(1.2, 0.68), minf(1.0, delta * 5.0))
			jump_to = _landing_spot(pp)
			_update_marker()
			if not _swallow_if_near(pp, d) and mt <= 0.0:
				mode = "jump"
				air = 0.0
				jump_from = position
				game.sfx.play_at("boing", global_position, 5.0)
		"jump":
			air += delta
			if air < AIR_LOCK and not p.captured:
				jump_to = _landing_spot(pp)
			_update_marker()
			var u := clampf(air / AIR_TIME, 0.0, 1.0)
			var flat := jump_from.lerp(jump_to, u)
			position = Vector3(flat.x, jump_from.y, flat.z)
			hop = 4.0 * JUMP_H * u * (1.0 - u)
			squash = squash.lerp(Vector2(0.9, 1.12), minf(1.0, delta * 8.0))
			if u >= 1.0:
				_land()
		"flat":
			mt -= delta
			squash = squash.lerp(Vector2(1.28, 0.58), minf(1.0, delta * 9.0))
			if mt <= 0.0:
				if jumps_left > 0 and not p.captured:
					jumps_left -= 1
					_start_jump(0.55)
				else:
					jumps_left = 0
					mode = "idle"
					swallow_cd = maxf(swallow_cd, 0.8)   # 起き上がるまでの、ひと呼吸
					phase_t = 1.6 if enraged() else 2.2
		"hold":
			_stroll(delta)


# 近づきすぎていたら取り込む (取り込めたら true)
func _swallow_if_near(pp: Vector3, d: float) -> bool:
	return swallow_cd <= 0.0 and _touching(pp, d) and try_swallow()


# 体に触れるほど近い
func _touching(pp: Vector3, d: float) -> bool:
	return d < body_r() + 0.2 and pp.y < position.y + hop + BODY_H * size_k() * 0.85


func try_swallow() -> bool:
	var p = game.player
	if dead or p.captured or p.frozen or p.invuln > 0.0:
		return false
	if not p.swallow(self, HOLD_TIME):
		# 泡の盾にはじかれた
		swallow_cd = 2.0
		return false
	mode = "hold"
	stroll_t = 0.0
	queue.clear()
	jumps_left = 0
	hop = 0.0
	_remove_marker()
	FX.pop(game.level, global_position + Vector3(0, 1.4, 0), COLOR_CALM, 1.6)
	game.sfx.play_at("blub", global_position, 6.0)
	game.message("ずぶぶっ… 巨大泡スライムの中に取り込まれた! (中にいる間も気力は減る)", 3.5)
	return true


# 取り込んでいる間: 沼の広間を、ぷよんぷよんとあてもなく歩き回る
func _stroll(delta: float) -> void:
	stroll_t -= delta
	var to := stroll_to - position
	to.y = 0.0
	if stroll_t <= 0.0 or to.length() < 0.6:
		_pick_stroll()
		to = stroll_to - position
		to.y = 0.0
	var moved := false
	if to.length() > 0.3:
		var n := to.normalized()
		_face_to(n, delta * 2.5)
		var spd := 2.1 if enraged() else 1.7
		var before := position
		position = game.level.slide(position, n * spd * delta, MOVE_R)
		moved = position.distance_to(before) > spd * delta * 0.3
		if not moved:
			stroll_t = minf(stroll_t, 0.2)   # 壁や柱に当たったら、行き先を決め直す
	var w := sin(t * 5.0) * (0.08 if moved else 0.04)
	squash = squash.lerp(Vector2(1.0 + w, 1.0 - w), minf(1.0, delta * 8.0))
	if moved:
		trail_t -= delta
		if trail_t <= 0.0:
			trail_t = 2.4
			game.level.spawn_lingering("sticky", global_position - to.normalized() * body_r() * 1.15)


# まっすぐ歩いて行ける、少し離れた所を選ぶ (出入口の通路には入らない)
func _pick_stroll() -> void:
	var lv = game.level
	stroll_t = randf_range(3.5, 6.0)
	stroll_to = home
	for tries in 24:
		var c := Vector2i(randi_range(1, lv.w - 2), randi_range(1, 10))
		if lv.ch(c) != "." and lv.ch(c) != "~":
			continue
		var q: Vector3 = lv.center(c, position.y)
		var d := Vector2(q.x - position.x, q.z - position.z).length()
		if d < 6.0 or lv.blocked_at(q, MOVE_R):
			continue
		var clear := true
		for i in range(1, int(d / 1.5) + 1):
			if lv.blocked_at(position.lerp(q, i * 1.5 / d), MOVE_R):
				clear = false
				break
		if clear:
			stroll_to = q
			return


# シャボン玉に包んで、状態異常をひとつつけて吐き出す (broke = もがいて抜け出された)
func spit(broke: bool = false) -> void:
	var p = game.player
	if not p.swallowed or p.swallower != self:
		return
	var dir := _open_dir()
	var pool: Array = SPIT_DEBUFFS.duplicate()
	pool.erase(String(game.gimmick))
	var k: String = pool[randi() % pool.size()]
	p.spit_out(dir * SPIT_SPEED, k, SPIT_POWER, broke)
	FX.pop(game.level, global_position + Vector3(0, 1.4, 0) + dir * body_r(), Color(0.85, 1.0, 0.95), 1.2)
	game.sfx.play_at("bigpop", global_position, -2.0)
	rotation.y = atan2(-dir.x, -dir.z)
	on_player_left()


# プレイヤーが中からいなくなった (吐き出した / 護符で抜けられた)
func on_player_left() -> void:
	if mode != "hold":
		return
	mode = "idle"
	swallow_cd = 3.5
	phase_t = 2.6


# 中から出るときの場所 (体のすぐ外の、開けている側)
func exit_point() -> Vector3:
	var p: Vector3 = global_position + _open_dir() * (body_r() + 0.9)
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
			if lv.blocked_at(global_position + dir * float(s), 0.9):
				break
			run = float(s)
		var score := run + (0.4 if i == 0 else 0.0)
		if score > best_score:
			best_score = score
			best = dir
	return best


# ずるずると這い寄る。相手が泡の中にいる間と、吐き出した直後は離れて待つ
func _crawl(delta: float, to: Vector3, d: float) -> void:
	if d < 0.1:
		return
	var p = game.player
	var n := to / d
	_face_to(to, delta * 2.5)
	var mv := Vector3.ZERO
	if p.captured or swallow_cd > 1.0:
		if d < body_r() + 3.0:
			mv = -n * 1.6
	else:
		mv = n * (2.3 if enraged() else 1.7)
	var before := position
	position = game.level.slide(position, mv * delta, MOVE_R)
	var moved := position.distance_to(before) > 0.2 * delta
	# ぷよん、ぷよんと伸び縮み
	var w := sin(t * 5.0) * (0.07 if moved else 0.03)
	squash = squash.lerp(Vector2(1.0 + w, 1.0 - w), minf(1.0, delta * 8.0))
	# 通ったあとに、粘着泡の跡が残る
	if moved:
		trail_t -= delta
		if trail_t <= 0.0:
			trail_t = 1.8 if enraged() else 2.4
			game.level.spawn_lingering("sticky", global_position - n * body_r() * 1.15)


func _face_to(to: Vector3, k: float) -> void:
	if to.length() > 0.1:
		rotation.y = lerp_angle(rotation.y, atan2(-to.x, -to.z), minf(1.0, k))


func _animate_body(delta: float) -> void:
	var k := size_k()
	fig.scale = Vector3(squash.x * k, squash.y * k, squash.x * k)
	fig.position.y = hop
	hit_radius = body_r() * 0.85
	for b in inner:
		b["a"] = float(b["a"]) + delta * float(b["s"]) * (3.0 if mode == "hold" else 1.0)
		var n: MeshInstance3D = b["node"]
		var r := lerpf(float(b["r"]), BODY_R * 0.84, spread)
		n.position = Vector3(cos(b["a"]) * r, float(b["y"]) + sin(t * 1.7 + b["a"]) * 0.2, sin(b["a"]) * r)
		if not b.has("base"):
			b["base"] = n.scale
		n.scale = (b["base"] as Vector3) * (1.0 - 0.45 * spread)
	spread = move_toward(spread, 1.0 if mode == "hold" else 0.0, delta * 2.5)
	# 一人称で中にいるときは、内側からも膜が見えるように
	var inside_view: bool = mode == "hold" and game.player.view_fp()
	body_mat.cull_mode = BaseMaterial3D.CULL_DISABLED if inside_view else BaseMaterial3D.CULL_BACK
	# おなかに取り込んでいる間は、目を細めてごきげん
	var want_eye := Vector3.ONE
	if mode == "hold":
		want_eye = Vector3(0.7, 0.09, 0.25)
	elif mode == "flat":
		want_eye = Vector3(1.0, 0.45, 1.0)
	for e in eyes:
		var eye: Node3D = e
		eye.scale = eye.scale.lerp(want_eye, minf(1.0, delta * 10.0))
	var base := COLOR_RAGE if enraged() else COLOR_CALM
	body_mat.albedo_color = body_mat.albedo_color.lerp(Color(base.r, base.g, base.b, 0.36), minf(1.0, delta * 3.0))
	body_mat.emission = Color(base.r, base.g, base.b)
	if flash > 0.0:
		flash -= delta
	var glow := 0.3 + maxf(flash, 0.0) * 6.0
	if mode == "windup":
		glow += absf(sin(t * 18.0)) * 0.9
	body_mat.emission_energy_multiplier = glow


func _next_attack() -> void:
	if bag.is_empty():
		bag = [0, 1, 2, 3]
		bag.shuffle()
	var pick: int = bag.pop_back()
	# 小さな泡スライムがもう多いときは、分裂のかわりに投げるか跳ぶ
	if pick == 2 and get_tree().get_nodes_in_group("summoned").filter(_is_slime).size() >= (5 if enraged() else 3):
		pick = randi() % 2
	# 泡沼がもういっぱいのときは、投げるか跳ぶ
	if pick == 3 and _foam_count() >= FoamPatch.MAX_ACTIVE - 2:
		pick = randi() % 2
	var rage := enraged()
	phase_t = 2.4 if rage else 3.2
	match pick:
		0:
			lob(5 if rage else randi_range(3, 4))
		1:
			jumps_left = 1 if rage else 0
			_start_jump(WINDUP)
		2:
			_summon(3 if rage else 2)
			game.message("巨大泡スライム「ぷるっ… ぽこんっ!」  体がちぎれて、小さな泡スライムが生まれた!", 2.5)
		3:
			spray(6 if rage else 4)


static func _is_slime(n: Node) -> bool:
	return n.is_in_group("enemy") and not n.is_queued_for_deletion()


# ---- 泡の山なり投げ ----
func lob(n: int) -> void:
	mode = "lob"
	mt = 0.45 + n * 0.2
	for i in n:
		_later(0.4 + i * 0.2, _throw_one.bind(i))
	game.sfx.play_at("foam", global_position, 3.0)


func _throw_one(i: int) -> void:
	var p = game.player
	var lv = game.level
	var pp: Vector3 = p.global_position
	var tgt := Vector3(pp.x + p.velocity.x * 0.5, 0, pp.z + p.velocity.z * 0.5)
	if i > 0:
		var a := randf() * TAU
		tgt += Vector3(cos(a), 0, sin(a)) * randf_range(1.8, 4.5)
	if lv.solid_at(tgt, 0.6):
		tgt = Vector3(pp.x, 0, pp.z)
	var fy: float = lv.floor_h(tgt)
	var from := global_position + Vector3(0, hop + BODY_H * size_k() + 0.3, 0)
	var time := randf_range(1.45, 1.75)
	var diff := Vector3(tgt.x, fy + 0.5, tgt.z) - from
	var vel := Vector3(diff.x / time, (diff.y + 0.5 * LOB_G * time * time) / time, diff.z / time)
	var lobs: Array = game.bubble_kinds("boss", LOB_KINDS)
	var kind: String = lobs[randi() % lobs.size()]
	lv.shoot(kind, from, vel, 0.55, time + 0.8, 0.0, 14.0, {"gravity": LOB_G})
	_lob_mark(Vector3(tgt.x, fy + 0.05, tgt.z), kind, time)
	squash = Vector2(1.08, 0.9)
	game.sfx.play_at("blub", global_position, -2.0)


# 落ちてくる場所に、うっすら輪を出す
func _lob_mark(pos: Vector3, kind: String, time: float) -> void:
	var c: Color = FX.kind_color(kind)
	var m := FX.mat(Color(c.r, c.g, c.b, 0.7), 0.4, 0.0, 1.3)
	var ring := FX.mesh(game.level, FX.torus(0.62, 0.74), m, pos, Vector3.ZERO, Vector3(1.4, 0.2, 1.4))
	ring.add_to_group("summoned")
	var tw := ring.create_tween()
	tw.tween_property(ring, "scale", Vector3(0.8, 0.2, 0.8), time)
	tw.tween_callback(ring.queue_free)


# ---- 泡沼をばらまく ----
func spray(n: int) -> void:
	mode = "spray"
	mt = 0.7 + n * 0.1
	var spots := _foam_spots(mini(n, FoamPatch.MAX_ACTIVE - _foam_count()))
	for i in spots.size():
		_later(0.55 + i * 0.1, _fling_foam.bind(spots[i]))
	game.sfx.play_at("blub", global_position, 5.0)
	game.message("巨大泡スライム「ぶるぶるっ… ぼちゃぼちゃっ!」  泡沼がばらまかれる! (白い輪が落ちる場所)", 2.5)


func _foam_count() -> int:
	var n := 0
	for f in get_tree().get_nodes_in_group("foam_patch"):
		if not f.is_queued_for_deletion():
			n += 1
	return n


# 落とす場所を決める。1つめはプレイヤーの行く手、残りはそのまわり。壁・柱や、ほかの泡沼とは重ねない
func _foam_spots(n: int) -> Array:
	var lv = game.level
	var p = game.player
	var pp: Vector3 = p.global_position
	var used: Array = []
	for f in get_tree().get_nodes_in_group("foam_patch"):
		if not f.is_queued_for_deletion():
			used.append(f.to)
	var out: Array = []
	for i in n:
		for tries in 16:
			var a := randf() * TAU
			var q := Vector3(pp.x, 0, pp.z)
			if i == 0 and tries == 0:
				q += Vector3(p.velocity.x, 0, p.velocity.z) * 0.8
			else:
				q += Vector3(cos(a), 0, sin(a)) * randf_range(3.0, 9.5)
			if lv.blocked_at(q, 1.3) or not lv.is_ground_cell(lv.cell_of(q)):
				continue
			q.y = lv.floor_h(q)
			var near := false
			for u in used:
				if Vector2(u.x - q.x, u.z - q.z).length() < FoamPatch.RADIUS * 1.7:
					near = true
					break
			if near:
				continue
			used.append(q)
			out.append(q)
			break
	return out


func _fling_foam(spot: Vector3) -> void:
	var f: Node3D = FoamPatch.new()
	f.game = game
	f.from = global_position + Vector3(0, hop + BODY_H * size_k() * 0.9, 0)
	f.to = spot
	f.flight = randf_range(1.15, 1.45)
	game.level.add_child(f)
	squash = Vector2(1.15, 0.86)
	game.sfx.play_at("blub", global_position, -4.0)


# ---- 天井の大泡 ----
func can_be_crushed() -> bool:
	return not dead and active and hop < 0.5 and mode in ["idle", "lob", "spray", "windup", "hold"]


# 体のてっぺんの高さ
func body_top() -> float:
	return global_position.y + hop + BODY_H * size_k() * squash.y


func hint_big_bubble() -> void:
	if ball_hinted:
		return
	ball_hinted = true
	game.message("大泡が金色に光った! 真下に巨大泡スライムがいる。今、針で割れば落とせる!", 3.5)


# 大泡の下じきになった
func crush() -> void:
	if dead:
		return
	if mode == "hold":
		spit()
	queue.clear()
	_remove_marker()
	jumps_left = 0
	hop = 0.0
	mode = "flat"
	mt = CRUSH_T
	squash = Vector2(1.5, 0.4)
	game.message("どぱーんっ! 大泡の下じきになって、巨大泡スライムが潰れた! 今だ!", 3.0)
	_damage(CRUSH_DMG)


# ---- 跳び上がって、上から降ってくる ----
func _start_jump(windup: float) -> void:
	mode = "windup"
	mt = windup
	jump_to = _landing_spot(game.player.global_position)
	_make_marker()
	game.sfx.play_at("drop", global_position, 4.0)


# プレイヤーの足もと。壁や柱にめり込むときは、手前にずらす
func _landing_spot(pp: Vector3) -> Vector3:
	var want := Vector3(pp.x, position.y, pp.z)
	for i in 9:
		var q := want.lerp(Vector3(position.x, position.y, position.z), i / 8.0)
		if not game.level.blocked_at(q, MOVE_R):
			return q
	return position


func _catch_r() -> float:
	return body_r() + 0.35


func _make_marker() -> void:
	_remove_marker()
	marker = Node3D.new()
	var disc := FX.mat(Color(0.35, 0.95, 0.8, 0.24), 0.5, 0.0, 0.6)
	FX.mesh(marker, FX.cyl(1.0, 1.0, 0.02, 32), disc, Vector3(0, 0.05, 0))
	FX.mesh(marker, FX.torus(0.93, 1.0), FX.mat(Color(1.0, 0.4, 0.75, 0.8), 0.4, 0.0, 0.9), Vector3(0, 0.08, 0), Vector3.ZERO, Vector3(1, 0.15, 1))
	marker.add_to_group("summoned")
	game.level.add_child(marker)
	_update_marker()


func _update_marker() -> void:
	if marker == null or not is_instance_valid(marker):
		return
	marker.global_position = Vector3(jump_to.x, game.level.floor_h(jump_to), jump_to.z)
	var s := _catch_r() * (1.0 + sin(t * 14.0) * 0.04)
	marker.scale = Vector3(s, 1.0, s)


func _remove_marker() -> void:
	if marker != null and is_instance_valid(marker):
		marker.queue_free()
	marker = null


func _land() -> void:
	hop = 0.0
	position = jump_to
	_remove_marker()
	squash = Vector2(1.35, 0.5)
	game.sfx.play_at("bigpop", global_position, 2.0)
	var p = game.player
	var pp: Vector3 = p.global_position
	var d := Vector2(pp.x - position.x, pp.z - position.z).length()
	for i in 8:
		var a := TAU * i / 8.0
		FX.pop(game.level, global_position + Vector3(cos(a), 0.15, sin(a)) * body_r(), Color(0.85, 1.0, 0.95), 0.6)
	if d < _catch_r() and pp.y < position.y + 2.4 and try_swallow():
		return
	# はずれた → まわりに粘着泡の跡を飛び散らせて、べしゃっと潰れる
	var n := 5 if enraged() else 4
	var a0 := randf() * TAU
	for i in n:
		var a := a0 + TAU * i / float(n)
		game.level.spawn_lingering("sticky", global_position + Vector3(cos(a), 0, sin(a)) * (body_r() + 1.1))
	mode = "flat"
	mt = 0.45 if jumps_left > 0 else (1.9 if enraged() else 2.4)
	if jumps_left == 0:
		game.message("べしゃっ! 巨大泡スライムは潰れて動けない。今だ!", 2.0)


# ---- 泡スライムを呼ぶ ----
func _summon(n: int) -> void:
	var lv = game.level
	var kinds: Array = lv.def.get("slime_kinds", ["bind"])
	for i in n:
		for tries in 8:
			var a := randf() * TAU
			var pos := global_position + Vector3(cos(a), 0, sin(a)) * randf_range(body_r() + 0.9, body_r() + 2.4)
			if lv.blocked_at(pos, 0.7):
				continue
			lv.spawn_slime(pos, kinds[randi() % kinds.size()])
			FX.pop(lv, pos + Vector3(0, 0.6, 0), COLOR_CALM, 0.8)
			break
	game.sfx.play_at("blub", global_position, 3.0)


func on_needle(_dir: Vector3) -> void:
	if dead:
		return
	if not active:
		active = true
	squash += Vector2(0.05, -0.05)
	_damage(2 if mode == "flat" else 1)


func _damage(dmg: int) -> void:
	var was := hp
	hp -= dmg
	flash = 0.2
	game.sfx.play_at("hit", aim_point())
	FX.pop(game.level, aim_point() + Vector3(0, 0.4, 0), COLOR_CALM, minf(0.3 * dmg, 0.8))
	if hp <= max_hp / 2 and was > max_hp / 2:
		game.message("巨大泡スライム「ぼこ… ぼこぼこぼこっ!」  体の色が変わって、泡立ちはじめた!", 4.0)
		_summon(2)
	if hp <= 0:
		_die()


func _die() -> void:
	dead = true
	queue.clear()
	_remove_marker()
	var p = game.player
	if p.swallowed and p.swallower == self:
		p.escape()
	remove_from_group("target")
	game.add_kill(self)
	for i in 14:
		var off := Vector3(randf_range(-2.2, 2.2), randf_range(0.3, 3.0), randf_range(-2.2, 2.2))
		FX.pop(game.level, global_position + off, FX.kind_color(FX.EFFECT_KINDS[randi() % FX.EFFECT_KINDS.size()]), randf_range(0.6, 1.4))
	game.sfx.play("bigpop", 3.0)
	visible = false
	game.on_midboss_defeated(_portal_spot(), "巨大泡スライム「ぷるる… ぱちんっ!」  大きな体は、たくさんの泡になってはじけた!")
	queue_free()


# 魔法陣を出す場所。倒したときにプレイヤーが重なっていると、出たとたんに乗ってしまうので、離して出す
func _portal_spot() -> Vector3:
	var pp: Vector3 = game.player.global_position
	if Vector2(pp.x - global_position.x, pp.z - global_position.z).length() > 3.0:
		return global_position
	# 少し離れた、開けた場所を選ぶ (魔法陣はマスの中心に出るので、マスの中心で確かめる)
	var lv = game.level
	var best := home
	var best_d := 1.0e9
	var mine: Vector2i = lv.cell_of(global_position)
	for dz in range(-3, 4):
		for dx in range(-3, 4):
			var c := mine + Vector2i(dx, dz)
			var q: Vector3 = lv.center(c)
			var from_player := Vector2(pp.x - q.x, pp.z - q.z).length()
			var d := Vector2(global_position.x - q.x, global_position.z - q.z).length()
			if lv.ch(c) == "." and from_player > 3.5 and d < best_d:
				best_d = d
				best = q
	return best


func reset_fight() -> void:
	hp = max_hp
	active = false
	queue.clear()
	_remove_marker()
	mode = "idle"
	hop = 0.0
	jumps_left = 0
	swallow_cd = 0.0
	squash = Vector2(1.0, 1.0)
	position = home
	phase_t = 2.5
	ball_hinted = false
	for n in get_tree().get_nodes_in_group("big_bubble"):
		n.reset()
