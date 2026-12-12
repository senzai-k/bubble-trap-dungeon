extends Node3D
# 中ボス: シャボンガニ (特大)
#  石けん床の浮き島で戦う。弾むシャボン玉のブレス・突進・床崩しで、プレイヤーを泡だまりへ落とそうとする。
#  突進のあとは目を回して隙だらけ (針のダメージ2倍)。

const FX = preload("res://scripts/fx.gd")

const MAX_HP := 30

var game
var display_name := "シャボンガニ (特大)"
var hp := MAX_HP
var max_hp := MAX_HP
var hit_radius := 1.7
var active := false
var dead := false
var home := Vector3.ZERO
var phase_t := 2.5
var last_attack := -1
var queue: Array = []
var mode := "idle"   # idle / windup / charge / stunned / sweep
var mt := 0.0
var charge_dir := Vector3.ZERO
var charge_dist := 0.0
var charge_hit := false
var sweep_a := 0.0
var sweep_t := 0.0
var strafe := 1.0
var strafe_t := 0.0
var flash := 0.0
var pinch_cd := 0.0
var walk := 0.0
var fig: Node3D
var shell_mat: StandardMaterial3D
var claw_l: Node3D
var claw_r: Node3D
var legs: Array = []
var stars: Node3D


func _ready() -> void:
	add_to_group("target")
	add_to_group("enemy")
	home = position
	fig = Node3D.new()
	fig.scale = Vector3.ONE * 2.3
	add_child(fig)
	shell_mat = FX.mat(Color(0.95, 0.35, 0.3), 0.45, 0.15, 0.2)
	var belly := FX.mat(Color(1.0, 0.85, 0.72), 0.6)
	var gold := FX.mat(Color(1.0, 0.82, 0.35), 0.3, 0.8, 0.6)
	var black := FX.mat(Color(0.05, 0.05, 0.1), 0.3)
	var white := FX.mat(Color(1, 1, 1), 0.3, 0.0, 0.5)
	FX.mesh(fig, FX.sphere(0.62, 20), shell_mat, Vector3(0, 0.62, 0), Vector3.ZERO, Vector3(1.3, 0.6, 1.0))
	FX.mesh(fig, FX.sphere(0.55, 16), belly, Vector3(0, 0.5, 0), Vector3.ZERO, Vector3(1.2, 0.45, 0.9))
	# 大将の兜 (金の飾りと泡の冠)
	FX.mesh(fig, FX.torus(0.3, 0.38), gold, Vector3(0, 0.98, 0.05), Vector3.ZERO, Vector3(1.3, 0.5, 1.0))
	for i in 5:
		var a := TAU * i / 5.0
		var b := FX.bubble(0.09, FX.kind_color(FX.EFFECT_KINDS[i * 2]), 0.6, 0.06)
		b.position = Vector3(cos(a) * 0.32, 1.12, sin(a) * 0.26 + 0.05)
		fig.add_child(b)
	for sx in [-1.0, 1.0]:
		var x: float = sx
		FX.mesh(fig, FX.cyl(0.035, 0.035, 0.35, 6), shell_mat, Vector3(0.2 * x, 1.05, -0.4))
		FX.mesh(fig, FX.sphere(0.11, 10), white, Vector3(0.2 * x, 1.25, -0.42))
		FX.mesh(fig, FX.sphere(0.055, 8), black, Vector3(0.2 * x, 1.27, -0.51))
		for i in 3:
			var leg := Node3D.new()
			leg.position = Vector3(0.6 * x, 0.45, -0.25 + i * 0.25)
			fig.add_child(leg)
			FX.mesh(leg, FX.capsule(0.06, 0.65), shell_mat, Vector3(0.22 * x, -0.15, 0), Vector3(0, 0, -0.9 * x))
			legs.append(leg)
	claw_l = _claw(-1.0)
	claw_r = _claw(1.0)
	# 目を回したときの星
	stars = Node3D.new()
	stars.position = Vector3(0, 3.4, 0)
	add_child(stars)
	var sm := FX.mat(Color(1.0, 0.95, 0.5), 0.3, 0.0, 3.0)
	for i in 4:
		var a := TAU * i / 4.0
		FX.mesh(stars, FX.sphere(0.16, 8), sm, Vector3(cos(a) * 0.8, 0, sin(a) * 0.8))
	stars.visible = false


func _claw(x: float) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = Vector3(0.62 * x, 0.65, -0.35)
	fig.add_child(pivot)
	FX.mesh(pivot, FX.capsule(0.08, 0.5), shell_mat, Vector3(0.12 * x, 0.05, -0.18), Vector3(-1.0, 0, 0.6 * x))
	FX.mesh(pivot, FX.sphere(0.24, 12), shell_mat, Vector3(0.22 * x, 0.15, -0.5), Vector3.ZERO, Vector3(0.8, 1.0, 1.3))
	FX.mesh(pivot, FX.sphere(0.1, 8), shell_mat, Vector3(0.3 * x, 0.27, -0.72), Vector3.ZERO, Vector3(0.6, 0.6, 1.4))
	return pivot


func aim_point() -> Vector3:
	return global_position + Vector3(0, 1.5, 0)


func enraged() -> bool:
	return hp <= max_hp / 2


func _later(delay: float, f: Callable) -> void:
	queue.append([delay, f])


# 足元が崩れていない島の上か
func _can_stand(pos: Vector3) -> bool:
	var lv = game.level
	for o in [Vector3.ZERO, Vector3(1.3, 0, 0), Vector3(-1.3, 0, 0), Vector3(0, 0, 1.3), Vector3(0, 0, -1.3)]:
		var c: Vector2i = lv.cell_of(pos + o)
		var s: String = lv.ch(c)
		if s == "t":
			if lv.tiles.has(c) and lv.tiles[c].is_open():
				return false
		elif not lv.is_ground_cell(c):
			return false
	return true


func _process(delta: float) -> void:
	if dead:
		return
	if flash > 0.0:
		flash -= delta
		shell_mat.emission_energy_multiplier = 0.2 + flash * 10.0
	pinch_cd = maxf(0.0, pinch_cd - delta)
	var p = game.player
	var pp: Vector3 = p.global_position
	var to := pp - global_position
	to.y = 0.0
	var d := to.length()
	var lv = game.level
	if not active:
		# 部屋づくりの部屋には、決まった島 (t) がないので、近づくと動き出す。ゲームオーバーの部屋では眠ったまま
		var near_in_room: bool = lv.def.get("custom_room", false) and Vector2(pp.x - position.x, pp.z - position.z).length() < 12.0
		if (lv.ch(lv.cell_of(pp)) == "t" or near_in_room) and not p.frozen and not game.over_quiet():
			active = true
			phase_t = 2.0
			game.message("シャボンガニ (特大)「ブクブクブク…!!」  巨大な蟹がハサミを振り上げた!", 4.5)
			_summon(2)
		return

	for i in range(queue.size() - 1, -1, -1):
		queue[i][0] -= delta
		if queue[i][0] <= 0.0:
			var f: Callable = queue[i][1]
			queue.remove_at(i)
			f.call()

	walk += delta * (10.0 if mode == "idle" or mode == "charge" else 2.0)
	for i in legs.size():
		var leg: Node3D = legs[i]
		leg.rotation.y = sin(walk + i * 1.7) * 0.35
	stars.visible = mode == "stunned"
	if stars.visible:
		stars.rotation.y += delta * 4.0

	match mode:
		"idle":
			if d > 0.1:
				var n := to / d
				rotation.y = lerp_angle(rotation.y, atan2(-n.x, -n.z), minf(1.0, delta * 4.0))
				strafe_t -= delta
				if strafe_t <= 0.0:
					strafe_t = randf_range(1.5, 3.0)
					strafe = -strafe
				var mv := n.cross(Vector3.UP) * strafe * 2.6
				if d > 9.0:
					mv += n * 2.2
				elif d < 4.0:
					mv -= n * 1.5
				var np := position + mv * delta
				if _can_stand(np):
					position = np
				else:
					strafe = -strafe
			if d < 2.6 and pinch_cd <= 0.0 and not p.captured and not game.over_quiet():
				pinch_cd = 1.6
				claw_l.rotation.x = -1.0
				claw_r.rotation.x = -1.0
				game.sfx.play_at("snip", global_position, 2.0)
				if p.invuln <= 0.0:
					p.knock(to.normalized() * 9.0 + Vector3(0, 3.0, 0), 0.4)
			# ゲームオーバーの部屋のボスは、「おかまいなし」でも手出しをしない (ほかの敵はする)
			if not p.spared() and not p.frozen and not game.over_quiet():
				phase_t -= delta
				if phase_t <= 0.0:
					_next_attack()
		"windup":
			mt -= delta
			fig.position = Vector3(randf_range(-0.06, 0.06), 0, randf_range(-0.06, 0.06))
			shell_mat.emission_energy_multiplier = 0.5 + absf(sin(mt * 20.0)) * 2.5
			if d > 0.1:
				rotation.y = lerp_angle(rotation.y, atan2(-to.x, -to.z), minf(1.0, delta * 6.0))
			if mt <= 0.0:
				fig.position = Vector3.ZERO
				mode = "charge"
				charge_dir = -global_transform.basis.z
				charge_dir.y = 0.0
				charge_dir = charge_dir.normalized()
				charge_dist = 0.0
				charge_hit = false
				game.sfx.play_at("charge", global_position, 3.0)
		"charge":
			var sp := 14.0 if enraged() else 12.0
			var np := position + charge_dir * sp * delta
			charge_dist += sp * delta
			if not _can_stand(np + charge_dir * 1.0) or charge_dist > 30.0:
				mode = "stunned"
				mt = 2.4 if enraged() else 2.0
				game.sfx.play_at("bigpop", global_position)
				FX.pop(lv, global_position + Vector3(0, 1.0, 0) + charge_dir * 1.5, Color(1.0, 0.9, 0.6), 1.2)
				game.message("シャボンガニ (特大) は急停止して目を回している! 今だ!", 2.5)
			else:
				position = np
			if not charge_hit and d < 2.4 and absf(pp.y - position.y) < 2.0 and not p.captured:
				charge_hit = true
				if p.invuln <= 0.0:
					var side := to.normalized()
					p.knock((charge_dir * 0.7 + side * 0.5).normalized() * 14.0 + Vector3(0, 4.5, 0), 0.6)
					game.sfx.play("boing")
					game.message("突進に弾き飛ばされた!")
		"stunned":
			mt -= delta
			fig.rotation.z = sin(mt * 12.0) * 0.08
			if mt <= 0.0:
				fig.rotation.z = 0.0
				mode = "idle"
				phase_t = 1.2
		"sweep":
			sweep_t -= delta
			var rate := 0.075 if enraged() else 0.1
			mt -= delta
			if mt <= 0.0:
				mt = rate
				var a := sweep_a + (1.0 - sweep_t / 1.8) * 1.9 - 0.95
				var dir := Vector3(-sin(a), 0, -cos(a))
				var k := "bounce" if randf() < 0.7 else ("bind" if randf() < 0.6 else "return")
				lv.shoot(k, aim_point() + dir * 2.0 + Vector3(0, -0.4, 0), dir * 8.5, 0.55, 4.0, 0.0, 12.0)
				game.sfx.play_at("foam", global_position, -4.0)
			if sweep_t <= 0.0:
				mode = "idle"
				phase_t = 2.2 if enraged() else 3.0
	var cl: float = -1.3 if mode == "windup" or mode == "sweep" else 0.0
	claw_l.rotation.x = lerpf(claw_l.rotation.x, cl, minf(1.0, delta * 8.0))
	claw_r.rotation.x = lerpf(claw_r.rotation.x, cl, minf(1.0, delta * 8.0))


func _next_attack() -> void:
	var options: Array = [0, 1, 2]
	if get_tree().get_nodes_in_group("summoned").size() < (6 if enraged() else 4):
		options.append(4)
	if enraged():
		options.append(3)
	options.erase(last_attack)
	var pick: int = options[randi() % options.size()]
	last_attack = pick
	var rage := enraged()
	phase_t = 2.2 if rage else 3.0
	match pick:
		0:
			# 泡ブレス (弾むシャボン玉で薙ぎ払う)
			mode = "sweep"
			sweep_t = 1.8
			mt = 0.0
			var to: Vector3 = game.player.global_position - global_position
			sweep_a = atan2(-to.x, -to.z)
			rotation.y = sweep_a
			game.sfx.play_at("blub", global_position, 4.0)
		1:
			mode = "windup"
			mt = 0.8 if rage else 1.0
			game.sfx.play_at("scrape", global_position, 3.0)
		2:
			_slam()
			if rage:
				_later(1.6, _slam)
		3:
			_ring()
			_later(0.8, _ring)
		4:
			_summon(4 if rage else 3)
			game.message("シャボンガニ (特大)「ブクブクブクッ!」  子分の蟹が集まってきた!")


func _summon(n: int) -> void:
	for i in n:
		for tries in 6:
			var a := randf() * TAU
			var pos := global_position + Vector3(cos(a), 0, sin(a)) * randf_range(3.0, 5.0)
			pos.y = 0.0
			if _can_stand(pos):
				game.level.spawn_crab(pos, true)
				FX.pop(game.level, pos + Vector3(0, 0.6, 0), Color(1.0, 0.6, 0.4), 0.8)
				break


# ハサミを叩きつけて、プレイヤーの周りの床を崩す
func _slam() -> void:
	if dead:
		return
	claw_l.rotation.x = 0.8
	claw_r.rotation.x = 0.8
	game.sfx.play_at("crumble", global_position, 4.0)
	var lv = game.level
	var pc: Vector2i = lv.cell_of(game.player.global_position)
	var me: Vector2i = lv.cell_of(global_position)
	var cand: Array = []
	for c in lv.tiles:
		var tile = lv.tiles[c]
		if tile.mode < 1 or tile.state != 0:
			continue
		if absi(c.x - me.x) <= 1 and absi(c.y - me.y) <= 1:
			continue
		var dd: int = absi(c.x - pc.x) + absi(c.y - pc.y)
		if dd <= 2:
			cand.append(c)
	cand.shuffle()
	var n := mini(cand.size(), 7 if enraged() else 5)
	if lv.tiles.has(pc) and cand.has(pc):
		cand.erase(pc)
		cand.push_front(pc)
	for i in n:
		lv.tiles[cand[i]].warn(1.1 + i * 0.05)
	# 衝撃波の泡
	for i in 10:
		var a := TAU * i / 10.0
		var dir := Vector3(cos(a), 0, sin(a))
		lv.shoot("bind", global_position + dir * 2.2 + Vector3(0, 0.6, 0), dir * 5.0, 0.4, 3.5, 0.0, 10.0)


func _ring() -> void:
	if dead:
		return
	var n := 14
	var gap := randi() % n
	for i in n:
		var gi := (i - gap + n) % n
		if gi < 3:
			continue
		var a := TAU * i / float(n)
		var dir := Vector3(cos(a), 0, sin(a))
		game.level.shoot("bounce" if i % 3 == 0 else "heavy", global_position + dir * 2.2 + Vector3(0, 0.9, 0), dir * 6.0, 0.5, 5.0, 0.0, 12.0)
	game.sfx.play_at("geyser", global_position)


func on_needle(_dir: Vector3) -> void:
	if dead:
		return
	if not active:
		active = true
	var dmg := 2 if mode == "stunned" else 1
	hp -= dmg
	flash = 0.2
	game.sfx.play_at("hit", global_position)
	FX.pop(game.level, aim_point(), Color(1.0, 0.6, 0.4), 0.3 * dmg)
	if hp <= max_hp / 2 and hp + dmg > max_hp / 2:
		game.message("シャボンガニ (特大)「ブクブクブクブクッ!!!」  甲羅が真っ赤に燃え上がった!", 4.0)
		_summon(3)
	if hp <= 0:
		_die()


func _die() -> void:
	dead = true
	queue.clear()
	remove_from_group("target")
	game.add_kill(self)
	for i in 10:
		var off := Vector3(randf_range(-2, 2), randf_range(0.5, 3.0), randf_range(-2, 2))
		FX.pop(game.level, global_position + off, FX.kind_color(FX.EFFECT_KINDS[randi() % FX.EFFECT_KINDS.size()]), randf_range(0.6, 1.4))
	game.sfx.play("bigpop", 3.0)
	visible = false
	game.on_midboss_defeated(position, "シャボンガニ (特大)「ブク… ブク……」  巨大な蟹は無数の泡になってはじけた!")
	queue_free()


func reset_fight() -> void:
	hp = max_hp
	active = false
	queue.clear()
	mode = "idle"
	position = home
	phase_t = 2.5
	fig.position = Vector3.ZERO
	game.level.reset_tiles()
