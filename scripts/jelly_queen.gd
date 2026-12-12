extends Node3D
# 中ボス: 泡クラゲの女王
#  泡だまりに浮かぶ石の浮島で戦う。高い所をただよい、泡の雨・らせん泡・触手で床崩し・子クラゲ召喚。
#  ときどき急降下してくる → 降りている間は針のダメージ2倍 (ただし触れると包まれる)。

const FX = preload("res://scripts/fx.gd")

const Gulp = preload("res://scripts/jelly_gulp.gd")

const MAX_HP := 30
const HOVER := 5.6
const LOW := 1.7

var game
var display_name := "泡クラゲの女王"
var hp := MAX_HP
var max_hp := MAX_HP
var hit_radius := 1.8
var active := false
var dead := false
var home := Vector3.ZERO
var phase_t := 2.5
var last_attack := -1
var queue: Array = []
var mode := "float"   # float / dive / low / rise
var mt := 0.0
var height := HOVER
var t := 0.0
var flash := 0.0
var bell: Node3D
var bell_mat: StandardMaterial3D
var tentacles: Array = []
var gulp: RefCounted         # 縮んだ相手の丸呑み (jelly_gulp.gd)


func _ready() -> void:
	add_to_group("target")
	add_to_group("enemy")
	add_to_group("jelly")
	home = position
	gulp = Gulp.new()
	gulp.setup(self, {"hover": HOVER, "low": 0.7, "held": 1.9, "grow": 1.0, "reach": 1.5,
		"hold": 5.5, "escape": 13.0, "power": 13.0, "name": "泡クラゲの女王", "color": Color(1.0, 0.6, 0.92)})
	bell = Node3D.new()
	bell.position.y = HOVER
	add_child(bell)
	var col := Color(1.0, 0.55, 0.9)
	bell_mat = FX.mat(Color(col.r, col.g, col.b, 0.55), 0.2, 0.0, 0.9)
	bell_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	FX.mesh(bell, FX.sphere(1.7, 24), bell_mat, Vector3.ZERO, Vector3.ZERO, Vector3(1, 0.65, 1))
	var core := FX.bubble(0.8, Color(1.0, 0.8, 1.0), 0.5, 0.08)
	core.position.y = -0.1
	bell.add_child(core)
	var gold := FX.mat(Color(1.0, 0.85, 0.4), 0.3, 0.8, 0.8)
	FX.mesh(bell, FX.torus(0.55, 0.7), gold, Vector3(0, 1.05, 0), Vector3.ZERO, Vector3(1, 0.6, 1))
	for i in 5:
		var a := TAU * i / 5.0
		var b := FX.kind_bubble(FX.EFFECT_KINDS[i * 2], 0.16)
		b.position = Vector3(cos(a) * 0.62, 1.3, sin(a) * 0.62)
		bell.add_child(b)
	var eye := FX.mat(Color(0.3, 1.0, 1.0), 0.3, 0.0, 4.0)
	FX.mesh(bell, FX.sphere(0.13, 8), eye, Vector3(0.45, 0.2, -1.45))
	FX.mesh(bell, FX.sphere(0.13, 8), eye, Vector3(-0.45, 0.2, -1.45))
	var tm := FX.mat(Color(col.r, col.g, col.b, 0.65), 0.3, 0.0, 0.7)
	for i in 10:
		var a := TAU * i / 10.0
		var piv := Node3D.new()
		piv.position = Vector3(cos(a) * 1.15, -0.55, sin(a) * 1.15)
		bell.add_child(piv)
		var seg := Node3D.new()
		piv.add_child(seg)
		FX.mesh(seg, FX.capsule(0.09, 2.6), tm, Vector3(0, -1.3, 0))
		var tip := FX.kind_bubble(FX.EFFECT_KINDS[i % FX.EFFECT_KINDS.size()], 0.17)
		tip.position = Vector3(0, -2.6, 0)
		seg.add_child(tip)
		tentacles.append(piv)


func aim_point() -> Vector3:
	return global_position + Vector3(0, height, 0)


# ---- 丸呑み (player.gd が呼ぶ) ----

func belly_pos() -> Vector3:
	return gulp.belly_pos()


func spit(broke: bool = false) -> void:
	gulp.spit(broke)


func on_player_left() -> void:
	gulp.on_player_left()


func exit_point() -> Vector3:
	return gulp.exit_point()


func holding() -> bool:
	return gulp.mode == "hold"


func enraged() -> bool:
	return hp <= max_hp / 2


func _later(delay: float, f: Callable) -> void:
	queue.append([delay, f])


func _process(delta: float) -> void:
	if dead:
		return
	t += delta
	var pulse := 1.0 + sin(t * 2.2) * 0.07
	bell.scale = Vector3(pulse, 2.0 - pulse, pulse)
	for i in tentacles.size():
		var tp: Node3D = tentacles[i]
		tp.rotation = Vector3(sin(t * 1.6 + i) * 0.3, 0, cos(t * 1.3 + i * 1.7) * 0.3) + gulp.tentacle_tilt(tp)
	if flash > 0.0:
		flash -= delta
		bell_mat.emission_energy_multiplier = 0.9 + flash * 10.0
	var p = game.player
	var pp: Vector3 = p.global_position
	var lv = game.level
	if not active:
		bell.position.y = HOVER + sin(t) * 0.2
		# 部屋づくりの部屋には、決まった浮島がないので、近づくと動き出す
		var near_in_room: bool = lv.def.get("custom_room", false) and Vector2(pp.x - position.x, pp.z - position.z).length() < 14.0
		if (lv.ch(lv.cell_of(pp)) == "t" or near_in_room) and not p.frozen and not game.over_quiet():
			active = true
			phase_t = 2.0
			game.message("泡クラゲの女王「ポコ… ポコポコ…♪」  女王がゆらりと見下ろしている…", 4.5)
			_summon(2)
		return
	for i in range(queue.size() - 1, -1, -1):
		queue[i][0] -= delta
		if queue[i][0] <= 0.0:
			var f: Callable = queue[i][1]
			queue.remove_at(i)
			f.call()

	# 縮んでいる相手は、丸呑みをねらう。その間は、ほかの攻撃をしない
	var was: bool = gulp.busy()
	if gulp.mode != "none" or mode == "float":
		if gulp.tick(delta, active):
			height = bell.position.y
			return
		if was:
			mode = "rise"
			height = bell.position.y

	var to := pp - global_position
	to.y = 0.0
	match mode:
		"float":
			height = move_toward(height, HOVER + sin(t) * 0.25, delta * 3.0)
			# プレイヤーの斜め上へただよう
			var want := pp - to.normalized() * 4.5 if to.length() > 0.1 else pp
			var mv := want - global_position
			mv.y = 0.0
			var step := mv.normalized() * minf(mv.length(), (2.6 if enraged() else 2.0) * delta)
			if not lv.solid_at(global_position + step, 1.5):
				position += step
			if not p.spared() and not p.frozen:
				phase_t -= delta
				if phase_t <= 0.0:
					_next_attack()
		"dive":
			mt -= delta
			height = move_toward(height, LOW, delta * 6.0)
			var mv2 := to.normalized() * minf(to.length(), 6.0 * delta)
			if not lv.solid_at(global_position + mv2, 1.5):
				position += mv2
			if mt <= 0.0:
				mode = "low"
				mt = 2.8 if enraged() else 2.4
		"low":
			mt -= delta
			height = LOW + sin(t * 3.0) * 0.1
			if to.length() < 2.0 and absf(pp.y + 0.9 - height) < 2.2 and not p.captured and p.invuln <= 0.0:
				p.capture(18.0, "女王の触手に絡めとられ、泡で包まれた!")
			if mt <= 0.0:
				mode = "rise"
		"rise":
			height = move_toward(height, HOVER, delta * 4.0)
			if absf(height - HOVER) < 0.05:
				mode = "float"
				phase_t = 1.5
	bell.position.y = height


func _next_attack() -> void:
	var options: Array = [0, 1, 2, 4]
	if get_tree().get_nodes_in_group("summoned").size() < (6 if enraged() else 4):
		options.append(3)
	options.erase(last_attack)
	var pick: int = options[randi() % options.size()]
	last_attack = pick
	var rage := enraged()
	phase_t = 2.4 if rage else 3.2
	match pick:
		0:
			_rain(9 if rage else 7)
		1:
			_tentacle_slam()
			if rage:
				_later(1.5, _tentacle_slam)
		2:
			for w in (4 if rage else 3):
				_later(w * 0.45, _spiral.bind(w * 0.3))
			phase_t += 1.0
		3:
			_summon(4 if rage else 3)
			game.message("泡クラゲの女王「ポコポコポコ…」  子クラゲが集まってきた!")
		4:
			mode = "dive"
			mt = 0.9
			game.sfx.play_at("drop", global_position, 4.0)
			game.message("女王が急降下してくる!", 1.5)
			phase_t += 2.0


func _rain(n: int) -> void:
	var pp: Vector3 = game.player.global_position
	for i in n:
		var off := Vector3.ZERO
		if i > 0:
			var a := randf() * TAU
			off = Vector3(cos(a), 0, sin(a)) * randf_range(2.0, 6.0)
		var pos := Vector3(pp.x + off.x, 0, pp.z + off.z)
		if game.level.solid_at(pos, 0.5):
			continue
		game.level.spawn_rain(pos, 1.0 + i * 0.08, 18.0)
	game.sfx.play_at("drop", global_position, 3.0)


# 触手を叩きつけて、プレイヤーのまわりの足場を崩す
func _tentacle_slam() -> void:
	if dead:
		return
	var lv = game.level
	var pc: Vector2i = lv.cell_of(game.player.global_position)
	var cand: Array = []
	for c in lv.tiles:
		var tile = lv.tiles[c]
		if tile.mode < 1 or tile.state != 0:
			continue
		if absi(c.x - pc.x) + absi(c.y - pc.y) <= 2:
			cand.append(c)
	cand.shuffle()
	if cand.has(pc):
		cand.erase(pc)
		cand.push_front(pc)
	var n := mini(cand.size(), 7 if enraged() else 5)
	for i in n:
		lv.tiles[cand[i]].warn(1.0 + i * 0.05)
	var o := aim_point()
	for i in 8:
		var a := TAU * i / 8.0
		var dir := Vector3(cos(a), 0, sin(a))
		lv.shoot("bounce", o + dir * 1.8, dir * 4.5 + Vector3(0, -3.2, 0), 0.5, 3.0, 0.0, 12.0)
	game.sfx.play_at("crumble", game.player.global_position, 2.0)


# らせん状に降り注ぐ色とりどりの泡
func _spiral(rot: float) -> void:
	if dead:
		return
	var kinds: Array = game.bubble_kinds("boss", game.level.def.get("debuffs", ["bind"]))
	var o := aim_point()
	var n := 10
	for i in n:
		var a := TAU * i / float(n) + rot
		var dir := Vector3(cos(a), 0, sin(a))
		game.level.shoot(kinds[(i + int(rot * 10.0)) % kinds.size()], o + dir * 1.8, dir * 5.0 + Vector3(0, -3.0, 0), 0.4, 3.5, 0.0, 11.0)
	game.sfx.play_at("foam", global_position)


func _summon(n: int) -> void:
	var pp: Vector3 = game.player.global_position
	for i in n:
		var a := randf() * TAU
		var pos := global_position.lerp(pp, 0.5) + Vector3(cos(a), 0, sin(a)) * randf_range(2.0, 5.0)
		pos.y = 0.0
		if game.level.solid_at(pos, 0.8):
			continue
		game.level.spawn_jelly(pos)
		FX.pop(game.level, pos + Vector3(0, 3.0, 0), Color(1.0, 0.6, 0.9), 0.8)


func on_needle(_dir: Vector3) -> void:
	if dead:
		return
	if not active:
		active = true
	var dmg := 2 if mode == "low" or mode == "dive" else 1
	hp -= dmg
	flash = 0.2
	game.sfx.play_at("hit", aim_point())
	FX.pop(game.level, aim_point(), Color(1.0, 0.6, 0.9), 0.3 * dmg)
	if hp <= max_hp / 2 and hp + dmg > max_hp / 2:
		game.message("泡クラゲの女王「プルルルルンッ!!」  女王の体が怪しく光り出した!", 4.0)
		_summon(3)
	if hp <= 0:
		_die()


func _die() -> void:
	dead = true
	queue.clear()
	remove_from_group("target")
	game.add_kill(self)
	for i in 12:
		var off := Vector3(randf_range(-2, 2), randf_range(-1.0, 1.5), randf_range(-2, 2))
		FX.pop(game.level, aim_point() + off, FX.kind_color(FX.EFFECT_KINDS[randi() % FX.EFFECT_KINDS.size()]), randf_range(0.6, 1.4))
	game.sfx.play("bigpop", 3.0)
	visible = false
	var gp: Vector3 = game.level.safe_point_near(global_position)
	game.on_midboss_defeated(gp, "泡クラゲの女王「ポコ… ポ……」  女王はきらきらと泡になって消えた!")
	queue_free()


func reset_fight() -> void:
	hp = max_hp
	active = false
	queue.clear()
	mode = "float"
	height = HOVER
	position = home
	phase_t = 2.5
	game.level.reset_tiles()
