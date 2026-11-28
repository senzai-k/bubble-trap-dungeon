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
	if not active:
		if d < 18.0 and not p.frozen:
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
			if not p.captured and not p.frozen:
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
	game.stat_kills += 1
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
