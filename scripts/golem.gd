extends Node3D
# 中ボス: 泡ゴーレム
#  泡のかたまりでできた巨人。正面の石の仮面は針をはじく → 背中の核を狙うか、ひざをついた隙に攻撃。
#  踏みつけ (地面を走る泡の輪: ジャンプでかわす) / 大泡投げ (落ちると分裂) / 突進 / スライム召喚。
#  ゆっくりとしか振り向けないので、回り込むのが攻略のコツ。

const FX = preload("res://scripts/fx.gd")

const MAX_HP := 34

var game
var display_name := "泡ゴーレム"
var hp := MAX_HP
var max_hp := MAX_HP
var hit_radius := 1.7
var active := false
var dead := false
var home := Vector3.ZERO
var phase_t := 2.5
var last_attack := -1
var mode := "walk"   # walk / stomp_up / kneel / throw_up / rush_up / rush
var mt := 0.0
var rush_dir := Vector3.ZERO
var rush_hit := false
var flash := 0.0
var walk := 0.0
var clink_cd := 0.0
var fig: Node3D
var foam_mat: StandardMaterial3D
var core_mat: StandardMaterial3D
var arm_l: Node3D
var arm_r: Node3D
var leg_l: Node3D
var leg_r: Node3D
var held: MeshInstance3D
var ending_carry := false      # ゲームオーバーの部屋: プレイヤーの入ったシャボン玉を頭の上にかかげて広間を歩き、泡の海に放りこむ (main._apply_ending_pose。start_carry)
var carry_to := Vector3.ZERO
var carry_t := 0.0


func _ready() -> void:
	add_to_group("target")
	add_to_group("enemy")
	home = position
	fig = Node3D.new()
	add_child(fig)
	foam_mat = FX.mat(Color(0.88, 0.93, 1.0), 0.35, 0.0, 0.25)
	var foam2 := FX.mat(Color(0.75, 0.85, 1.0), 0.35, 0.0, 0.2)
	var stone := FX.mat(Color(0.45, 0.42, 0.5), 0.8, 0.1)
	core_mat = FX.mat(Color(1.0, 0.4, 0.75), 0.2, 0.0, 3.0)
	# 胴体: 泡のかたまり
	FX.mesh(fig, FX.sphere(1.25, 20), foam_mat, Vector3(0, 2.6, 0), Vector3.ZERO, Vector3(1.1, 1.0, 0.85))
	for i in 9:
		var a := TAU * i / 9.0
		var b := FX.mesh(fig, FX.sphere(0.5, 12), foam2, Vector3(cos(a) * 0.95, 2.6 + sin(a * 2.0) * 0.6, sin(a) * 0.7))
		b.scale = Vector3.ONE * randf_range(0.7, 1.2)
	FX.mesh(fig, FX.sphere(0.6, 14), foam_mat, Vector3(0, 3.95, -0.1))
	# 正面の石の仮面 (針をはじく)
	FX.mesh(fig, FX.box(Vector3(1.2, 1.0, 0.25)), stone, Vector3(0, 3.95, -0.62))
	FX.mesh(fig, FX.box(Vector3(1.8, 1.4, 0.3)), stone, Vector3(0, 2.7, -1.0))
	var eye := FX.mat(Color(0.4, 1.0, 1.0), 0.3, 0.0, 5.0)
	FX.mesh(fig, FX.sphere(0.1, 8), eye, Vector3(0.25, 4.0, -0.78))
	FX.mesh(fig, FX.sphere(0.1, 8), eye, Vector3(-0.25, 4.0, -0.78))
	# 背中の核 (弱点)
	FX.mesh(fig, FX.sphere(0.42, 12), core_mat, Vector3(0, 2.8, 1.0))
	var halo := FX.bubble(0.6, Color(1.0, 0.5, 0.8), 0.4, 0.05)
	halo.position = Vector3(0, 2.8, 1.0)
	fig.add_child(halo)
	arm_l = _limb(Vector3(-1.45, 3.1, 0), foam2, 4, 0.42)
	arm_r = _limb(Vector3(1.45, 3.1, 0), foam2, 4, 0.42)
	leg_l = _limb(Vector3(-0.6, 1.5, 0), foam_mat, 3, 0.5)
	leg_r = _limb(Vector3(0.6, 1.5, 0), foam_mat, 3, 0.5)
	held = FX.kind_bubble("capture", 1.0)
	held.position = Vector3(0, 5.2, 0)
	held.visible = false
	fig.add_child(held)


func _limb(pos: Vector3, m: Material, n: int, r: float) -> Node3D:
	var piv := Node3D.new()
	piv.position = pos
	fig.add_child(piv)
	for i in n:
		FX.mesh(piv, FX.sphere(r * (1.0 - i * 0.08), 12), m, Vector3(0, -i * r * 0.95, 0))
	return piv


func aim_point() -> Vector3:
	return global_position + Vector3(0, 2.7, 0)


func enraged() -> bool:
	return hp <= max_hp / 2


func _process(delta: float) -> void:
	if dead:
		return
	clink_cd = maxf(0.0, clink_cd - delta)
	if flash > 0.0:
		flash -= delta
		foam_mat.emission_energy_multiplier = 0.25 + flash * 8.0
	core_mat.emission_energy_multiplier = 2.0 + sin(Time.get_ticks_msec() * 0.006) * 1.0
	var p = game.player
	var pp: Vector3 = p.global_position
	var to := pp - global_position
	to.y = 0.0
	var d := to.length()
	if ending_carry:
		_carry(delta)
		return
	if not active:
		if d < 18.0 and not p.frozen and not game.over_quiet():
			active = true
			phase_t = 2.5
			game.message("泡ゴーレム「ゴゴゴ… ブクブク…」  泡の巨人が動き出した!", 4.0)
		return
	var turn := 1.5 if enraged() else 1.1
	match mode:
		"walk":
			if d > 0.1:
				_turn_to(to, turn * delta)
			if d > 4.0:
				_move(-global_transform.basis.z * (2.3 if enraged() else 1.8) * delta)
				walk += delta * 5.0
			leg_l.rotation.x = sin(walk) * 0.4
			leg_r.rotation.x = -sin(walk) * 0.4
			arm_l.rotation.x = -sin(walk) * 0.3
			arm_r.rotation.x = sin(walk) * 0.3
			if not p.spared() and not p.frozen:
				phase_t -= delta
				if phase_t <= 0.0:
					_next_attack()
		"stomp_up":
			mt -= delta
			fig.position.y = move_toward(fig.position.y, 1.2, delta * 3.0)
			arm_l.rotation.x = -2.6
			arm_r.rotation.x = -2.6
			if mt <= 0.0:
				_stomp()
		"kneel":
			mt -= delta
			fig.position.y = move_toward(fig.position.y, -0.9, delta * 6.0)
			fig.rotation.x = move_toward(fig.rotation.x, 0.35, delta * 2.0)
			if mt <= 0.0:
				mode = "walk"
				fig.position.y = 0.0
				fig.rotation.x = 0.0
				phase_t = 1.5
		"throw_up":
			mt -= delta
			arm_l.rotation.x = -3.0
			arm_r.rotation.x = -3.0
			held.visible = true
			held.scale = Vector3.ONE * clampf(1.0 - mt / 0.8, 0.1, 1.0)
			if d > 0.1:
				_turn_to(to, turn * 1.5 * delta)
			if mt <= 0.0:
				_throw(pp)
		"rush_up":
			mt -= delta
			fig.position.x = randf_range(-0.05, 0.05)
			if d > 0.1:
				_turn_to(to, 3.0 * delta)
			if mt <= 0.0:
				fig.position.x = 0.0
				mode = "rush"
				mt = 1.7
				rush_hit = false
				rush_dir = -global_transform.basis.z
				rush_dir.y = 0.0
				rush_dir = rush_dir.normalized()
				game.sfx.play_at("charge", global_position, 3.0)
		"rush":
			mt -= delta
			walk += delta * 14.0
			leg_l.rotation.x = sin(walk) * 0.7
			leg_r.rotation.x = -sin(walk) * 0.7
			if not _move(rush_dir * 8.5 * delta) or mt <= 0.0:
				mode = "kneel" if mt > 0.0 else "walk"
				mt = 1.6
				phase_t = 1.8
				if mode == "kneel":
					game.sfx.play_at("bigpop", global_position)
					game.message("ゴーレムが壁にぶつかって、ひざをついた!", 2.0)
			if not rush_hit and d < 2.6 and not p.captured and p.invuln <= 0.0:
				rush_hit = true
				p.knock(rush_dir * 12.0 + Vector3(0, 4.0, 0), 0.5)
				p.add_bind(2, "ゴーレムの泡の体に突き飛ばされ、泡がまとわりついた!")


# ゲームオーバーの部屋: かかげたシャボン玉 (中にプレイヤー) を、ゆらしながら運ぶ。しばらくしたら泡の海のふちへ行って、投げ入れる
# (carry → go → windup → toss → sink)。沈んでいくのは、泡の海の中でゆっくり
const CARRY_TIME := 11.0        # 運びまわる時間
const TOSS_TIME := 1.5          # 泡の海へ、ふわっと放りこむ時間
const SINK_TIME := 11.0         # 泡の海に沈みきるまで
const SINK_DEPTH := 2.9         # 沈む深さ (泡の中心。水面から)
var carry_stage := "carry"
var carry_clock := 0.0
var toss_from := Vector3.ZERO
var toss_to := Vector3.ZERO
var sea_c := Vector3.ZERO       # 泡の海のまん中 (床の高さ)
var sea_stand := Vector3.ZERO   # 投げるときに立つ場所
var sea_has := false


func start_carry() -> void:
	ending_carry = true
	active = true
	carry_stage = "carry"
	carry_clock = 0.0
	carry_t = 0.0
	_find_sea()


# 部屋の穴 (p) = 泡の海。見つけたら、そのふちの、投げやすい場所を決める
func _find_sea() -> void:
	var lv = game.level
	var lo := Vector2i(9999, 9999)
	var hi := Vector2i(-1, -1)
	for z in lv.h:
		for x in lv.w:
			if lv.rows[z][x] == "p":
				lo = Vector2i(mini(lo.x, x), mini(lo.y, z))
				hi = Vector2i(maxi(hi.x, x), maxi(hi.y, z))
	sea_has = hi.x >= 0
	if not sea_has:
		return
	var a: Vector3 = lv.center(lo, 0.0)
	var b: Vector3 = lv.center(hi, 0.0)
	sea_c = (a + b) * 0.5
	# 海の西 (なければ東) のふちから 2.6m 手前に立つ
	var west: Vector3 = Vector3(a.x - lv.CELL * 0.5 - 2.6, 0.0, sea_c.z)
	var east: Vector3 = Vector3(b.x + lv.CELL * 0.5 + 2.6, 0.0, sea_c.z)
	sea_stand = west if not lv.blocked_at(west, 1.4) else east


func _carry(delta: float) -> void:
	var lv = game.level
	var p = game.player
	carry_clock += delta
	walk += delta * 3.0
	match carry_stage:
		"carry", "go":
			if carry_stage == "carry" and sea_has and carry_clock > CARRY_TIME:
				carry_stage = "go"
			if carry_stage == "carry":
				_carry_roam(delta)
			else:
				var to := sea_stand - position
				to.y = 0.0
				if to.length() < 1.0:
					carry_stage = "windup"
					carry_clock = 0.0
					# 海のほうを向く
				else:
					_turn_to(to, 1.2 * delta)
					if not _move(-global_transform.basis.z * 1.8 * delta) and carry_clock > CARRY_TIME + 25.0:
						carry_stage = "windup"       # 行きつけないときは、その場から
						carry_clock = 0.0
			_carry_pose(delta, 1.0)
		"windup":
			var to2 := sea_c - position
			to2.y = 0.0
			_turn_to(to2, 2.0 * delta)
			var u := clampf(carry_clock / 1.0, 0.0, 1.0)
			arm_l.rotation.x = lerpf(-2.5, -3.3, u)
			arm_r.rotation.x = lerpf(-2.5, -3.3, u)
			fig.position.y = lerpf(0.0, -0.25, u)
			_hold_spot(0.0)
			if carry_clock >= 1.0:
				carry_stage = "toss"
				carry_clock = 0.0
				toss_from = p.global_position
				toss_to = Vector3(sea_c.x, -1.35, sea_c.z) + Vector3(randf_range(-0.8, 0.8), 0.0, randf_range(-0.8, 0.8))
				game.sfx.play_at("scrape", global_position, 2.0)
		"toss":
			p.pitch = lerpf(p.pitch, -1.05, minf(1.0, delta * 1.5))       # 沈むところが見えるよう、上から見おろす
			var u2 := clampf(carry_clock / TOSS_TIME, 0.0, 1.0)
			arm_l.rotation.x = lerpf(-3.3, -1.0, minf(1.0, u2 * 3.0))
			arm_r.rotation.x = arm_l.rotation.x
			fig.position.y = lerpf(-0.25, 0.0, minf(1.0, u2 * 3.0))
			var at := toss_from.lerp(toss_to, u2 * u2 * (3.0 - 2.0 * u2))
			at.y += 4.0 * 2.2 * u2 * (1.0 - u2)         # ゆるい弧 (ふわっと放る)
			p.pin_at = at
			if u2 >= 1.0:
				carry_stage = "sink"
				carry_clock = 0.0
				FX.pop(game.level, Vector3(toss_to.x, 0.2, toss_to.z), Color(0.9, 0.95, 1.0), 2.4)
				FX.pop(game.level, Vector3(toss_to.x, -0.4, toss_to.z), Color(1.0, 0.8, 0.95), 1.6)
				game.sfx.play_at("blub", Vector3(toss_to.x, 0.0, toss_to.z), 4.0)
		"sink":
			# 侵入者を排除したあと、ゴーレムはじっと見おろす
			p.pitch = lerpf(p.pitch, -1.05, minf(1.0, delta * 1.5))
			arm_l.rotation.x = lerpf(arm_l.rotation.x, 0.1, minf(1.0, delta * 2.0))
			arm_r.rotation.x = lerpf(arm_r.rotation.x, 0.1, minf(1.0, delta * 2.0))
			leg_l.rotation.x = lerpf(leg_l.rotation.x, 0.0, minf(1.0, delta * 3.0))
			leg_r.rotation.x = lerpf(leg_r.rotation.x, 0.0, minf(1.0, delta * 3.0))
			var u3 := clampf(carry_clock / SINK_TIME, 0.0, 1.0)
			var e := 1.0 - pow(1.0 - u3, 2.0)               # はじめは速く、だんだんゆっくり
			var sway := Vector3(sin(carry_clock * 0.9) * 0.25, 0.0, cos(carry_clock * 0.7) * 0.25) * u3
			var surf := Vector3(toss_to.x, -1.35, toss_to.z)
			p.pin_at = surf + sway + Vector3(0, -SINK_DEPTH * e, 0)
			if int(carry_clock * 3.0) != int((carry_clock - delta) * 3.0) and u3 < 0.9:
				FX.pop(game.level, Vector3(toss_to.x + randf_range(-1.2, 1.2), 0.1, toss_to.z + randf_range(-1.2, 1.2)), Color(0.9, 0.95, 1.0), 0.5)


# 運びまわる (しばらくは、広間をぐるぐる)
func _carry_roam(delta: float) -> void:
	var lv = game.level
	carry_t -= delta
	var to := carry_to - position
	to.y = 0.0
	if carry_t <= 0.0 or to.length() < 1.5:
		carry_t = randf_range(4.0, 7.0)
		carry_to = position
		for tries in 24:
			var c := Vector2i(randi_range(1, lv.w - 2), randi_range(1, lv.h - 2))
			var q: Vector3 = lv.center(c, position.y)
			if lv.is_ground_cell(c) and Vector2(q.x - position.x, q.z - position.z).length() > 4.0 and not lv.blocked_at(q, 1.4):
				carry_to = q
				break
		to = carry_to - position
		to.y = 0.0
	if to.length() > 0.1:
		_turn_to(to, 0.9 * delta)
	if not _move(-global_transform.basis.z * 1.4 * delta):
		carry_t = minf(carry_t, 0.2)           # 壁や柱に当たったら、行き先を決め直す


# かかげて歩く姿 (腕を上げ、足を動かし、泡を頭の上にとどめる)
func _carry_pose(delta: float, _k: float) -> void:
	leg_l.rotation.x = sin(walk) * 0.35
	leg_r.rotation.x = -sin(walk) * 0.35
	arm_l.rotation.x = -2.5 + sin(walk * 0.5) * 0.08
	arm_r.rotation.x = -2.5 - sin(walk * 0.5) * 0.08
	fig.position.y = absf(sin(walk)) * 0.06
	_hold_spot(walk)


func _hold_spot(w: float) -> void:
	var p = game.player
	var spot: Vector3 = fig.to_global(Vector3(sin(w * 0.5) * 0.12, 5.5 + sin(t_bob()) * 0.1, -0.5))
	p.pin_at = spot - Vector3(0, 1.65 * p.size_scale, 0)


func t_bob() -> float:
	return Time.get_ticks_msec() * 0.0016


func _turn_to(to: Vector3, max_step: float) -> void:
	var want := atan2(-to.x, -to.z)
	var diff := wrapf(want - rotation.y, -PI, PI)
	rotation.y += clampf(diff, -max_step, max_step)


func _move(step: Vector3) -> bool:
	var np := position + step
	if game.level.blocked_at(np, 1.4):
		return false
	position = np
	return true


func _next_attack() -> void:
	var options: Array = [0, 1, 2]
	if get_tree().get_nodes_in_group("summoned").size() < (6 if enraged() else 4):
		options.append(3)
	options.erase(last_attack)
	var pick: int = options[randi() % options.size()]
	last_attack = pick
	phase_t = 2.2 if enraged() else 3.0
	match pick:
		0:
			mode = "stomp_up"
			mt = 0.75
			game.sfx.play_at("scrape", global_position, 2.0)
		1:
			mode = "throw_up"
			mt = 0.8
		2:
			mode = "rush_up"
			mt = 0.7
			game.sfx.play_at("scrape", global_position, 2.0)
		3:
			_summon(4 if enraged() else 3)


# 踏みつけ: 地面を走る泡の輪 (ジャンプでかわす)
func _stomp() -> void:
	fig.position.y = 0.0
	arm_l.rotation.x = 0.0
	arm_r.rotation.x = 0.0
	game.sfx.play_at("stomp", global_position, 4.0)
	var kinds: Array = game.bubble_kinds("boss", game.level.def.get("debuffs", ["bind"]))
	var waves := 2 if enraged() else 1
	for w in waves:
		var n := 24
		for i in n:
			var a := TAU * i / float(n) + w * 0.13
			var dir := Vector3(cos(a), 0, sin(a))
			var s: Node3D = game.level.shoot(kinds[i % kinds.size()], global_position + dir * (2.0 + w * 1.5) + Vector3(0, 0.42, 0), dir * (6.5 - w * 1.2), 0.38, 3.2, 0.0, 10.0)
			s.set("hard", false)
	FX.pop(game.level, global_position + Vector3(0, 0.3, 0), Color(0.9, 0.95, 1.0), 2.5)
	mode = "kneel"
	mt = 2.6 if not enraged() else 2.2


# 大泡投げ: 放物線を描いて落ち、はじけると小さな泡に分裂する
func _throw(pp: Vector3) -> void:
	held.visible = false
	arm_l.rotation.x = -0.6
	arm_r.rotation.x = -0.6
	mode = "walk"
	var o := global_position + Vector3(0, 5.0, 0)
	var target := pp + Vector3(0, 0.9, 0)
	var flat := target - o
	flat.y = 0.0
	# 遠くても滞空時間は 1.3 秒まで (山なりに投げすぎて天井に当たらないように、速く低く投げる)
	var tt := clampf(flat.length() / 11.0, 0.45, 1.3)
	var spd := flat.length() / tt
	var g := 12.0
	var vy := (target.y - o.y) / tt + 0.5 * g * tt
	var kinds: Array = game.bubble_kinds("boss", game.level.def.get("debuffs", ["bind"]))
	game.level.shoot("capture", o, flat.normalized() * spd + Vector3(0, vy, 0), 1.0, 5.0, 0.0, 18.0,
		{"gravity": g, "split_n": 7 if enraged() else 6, "split_kinds": kinds})
	game.sfx.play_at("blub", global_position, 4.0)


func _summon(n: int) -> void:
	var kinds: Array = game.level.def.get("slime_kinds", ["bind"])
	for i in n:
		var pos: Vector3 = game.level.random_free_near(position, 3, false, 3.0)
		if pos == position:
			continue
		game.level.spawn_slime(pos, kinds[randi() % kinds.size()])
		FX.pop(game.level, pos + Vector3(0, 0.5, 0), Color(0.8, 0.9, 1.0), 0.8)
	game.message("泡ゴーレムの体から、泡のスライムがこぼれ落ちた!")


func on_needle(dir: Vector3) -> void:
	if dead:
		return
	if not active:
		active = true
	var fwd := -global_transform.basis.z
	var facing := Vector3(dir.x, 0, dir.z).normalized().dot(fwd)
	var dmg := 1
	if mode == "kneel":
		dmg = 2
	elif facing < -0.4:
		# 正面から → 石の仮面ではじかれる
		game.sfx.play_at("clink", aim_point())
		FX.pop(game.level, aim_point() + fwd * 1.2, Color(0.7, 0.7, 0.75), 0.25)
		if clink_cd <= 0.0:
			clink_cd = 4.0
			game.message("カキン! 石の仮面に針がはじかれた。背中の核を狙え!", 2.0)
		return
	elif facing > 0.4:
		dmg = 2   # 背中の核に命中
	hp -= dmg
	flash = 0.25
	game.sfx.play_at("hit", aim_point())
	FX.pop(game.level, aim_point(), Color(1.0, 0.6, 0.85), 0.3 * dmg)
	if hp <= max_hp / 2 and hp + dmg > max_hp / 2:
		game.message("泡ゴーレム「ゴゴゴゴ…!!」  ゴーレムの泡がふくれ上がった!", 3.0)
		_summon(3)
	if hp <= 0:
		_die()


func _die() -> void:
	dead = true
	remove_from_group("target")
	game.add_kill(self)
	for i in 14:
		var off := Vector3(randf_range(-2, 2), randf_range(0.5, 4.5), randf_range(-2, 2))
		FX.pop(game.level, global_position + off, Color(0.9, 0.95, 1.0), randf_range(0.6, 1.5))
	game.sfx.play("bigpop", 3.0)
	visible = false
	game.on_midboss_defeated(position, "泡ゴーレム「ブク… ブク…」  巨人はただの泡の山になってくずれ落ちた!")
	queue_free()


func reset_fight() -> void:
	hp = max_hp
	active = false
	mode = "walk"
	position = home
	rotation = Vector3.ZERO
	fig.position = Vector3.ZERO
	fig.rotation = Vector3.ZERO
	phase_t = 2.5
