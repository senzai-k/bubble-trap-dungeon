extends Node3D
# 泡の魔女 (ラスボス)
#  魔女の放つシャボン玉はすべて「割れない」(金の縞)。よけるしかない。
#  第1段階: 弾幕・追尾・泡の雨・泡の輪・スライム召喚
#  第2段階: + 泡の檻・跳ね回る巨大シャボン・分身
#  第3段階: + 泡のバリア (周りを回る核を4つ割ると解ける。解けた直後は隙だらけ)

const FX = preload("res://scripts/fx.gd")
const CloneScript = preload("res://scripts/boss_clone.gd")
const WitchSkin = preload("res://scripts/witch_skin.gd")

const MAX_HP := 48

var game
var display_name := "泡の魔女"
var hp := MAX_HP
var max_hp := MAX_HP
var hit_radius := 1.15
var active := false
var dead := false
var phase_t := 2.5
var last_attack := -1
var hits_since_tp := 0
var queue: Array = []
var bob := 0.0
var flash := 0.0
var home := Vector3.ZERO
var stage := 1
var barrier := false
var barrier_cd := 0.0
var stun := 0.0
var cast_t := 0.0                # 技を使い始めてからしばらく (魔女のモデルの「技」の動きを出す間)
var aura_r := 1.6                # まわりの泡の半径 (魔女のモデルにしたときは、モデルごとの倍率がかかる)
var shield_r := 2.4
var cores: Array = []
var chasers: Array = []
var chaser_t := 3.0
var fig: Node3D
var witch_doll: Node3D = null    # 魔女のモデルを選んでいるときの姿 (witch_skin.gd)。ふだんの姿 (look) は隠す
var look: Node3D
var robe_mat: StandardMaterial3D
var aura: MeshInstance3D
var shield: MeshInstance3D


func _ready() -> void:
	add_to_group("target")
	add_to_group("enemy")
	home = position
	fig = Node3D.new()
	fig.scale = Vector3.ONE * 1.7
	add_child(fig)
	robe_mat = FX.mat(Color(0.95, 0.4, 0.75), 0.6, 0.0, 0.2)
	look = Node3D.new()
	fig.add_child(look)
	FX.witch_figure(look, robe_mat)
	witch_doll = WitchSkin.build(game, fig)
	look.visible = witch_doll == null
	aura = FX.bubble(1.6, Color(1.0, 0.6, 0.9), 0.3, 0.05)
	aura.position = Vector3(0, 1.9, 0)
	add_child(aura)
	for i in 5:
		var a := TAU * i / 5.0
		var o := FX.kind_bubble(FX.EFFECT_KINDS[(i * 2 + 1) % FX.EFFECT_KINDS.size()], 0.28, true)
		fig.add_child(o)
		o.position = Vector3(cos(a) * 2.3, 1.6 + sin(a * 2.0) * 0.5, sin(a) * 2.3) / 1.7
		o.scale = Vector3.ONE * 0.18
	shield = FX.bubble(2.4, Color(1.0, 0.85, 0.4), 0.35, 0.03)
	FX.set_hard(shield.material_override)
	shield.position = Vector3(0, 1.8, 0)
	shield.visible = false
	add_child(shield)
	if witch_doll != null:
		var wm := WitchSkin.aura_mult(witch_doll)
		aura_r = 1.6 * wm
		shield_r = 2.4 * wm
		aura.scale = Vector3.ONE * aura_r
		shield.scale = Vector3.ONE * shield_r


func aim_point() -> Vector3:
	return global_position + Vector3(0, 2.0, 0)


# オプションの「ラスボスの強さ」 0 やさしい / 1 ふつう / 2 むずかしい
func _diff() -> int:
	return clampi(int(game.opt("boss")), 0, 2) if game != null and game.has_method("opt") else 1


const DIFF_HP := [34, 48, 64]            # 体力
const DIFF_PACE := [1.45, 1.0, 0.72]     # 攻撃と攻撃の間隔の倍率
const DIFF_CHASE_T := [4.2, 2.5, 1.7]    # 追尾シャボンを出す間隔
const DIFF_ABSORB := [15.0, 25.0, 32.0]  # 帰還の泡で吸い取られる気力


# 戦いが始まるとき (まだ1発も当たっていなければ) 強さに合わせた体力にする
func _apply_difficulty() -> void:
	if hp == max_hp:
		max_hp = DIFF_HP[_diff()]
		hp = max_hp


# 魔女のモデルの動きの場面 (clips.gd の witch_*): 気絶 → 技を使っている → 段階 (ふだん / 後半 / 最後)
func _witch_state() -> String:
	if stun > 0.0:
		return "stun"
	if cast_t > 0.0:
		return "cast"
	return "idle"


func enraged() -> bool:
	return hp <= max_hp / 2


func _process(delta: float) -> void:
	if dead:
		return
	bob += delta
	fig.position.y = 0.5 + sin(bob * 1.6) * 0.18
	aura.position.y = 1.9 + sin(bob * 1.6) * 0.18
	cast_t = maxf(0.0, cast_t - delta)
	if witch_doll != null:
		WitchSkin.animate(witch_doll, _witch_state(), stage, delta, bob)
	if flash > 0.0:
		flash -= delta
		robe_mat.emission_energy_multiplier = 0.2 + flash * 10.0
		if witch_doll != null:
			aura.scale = Vector3.ONE * aura_r * (1.0 + flash * 0.6)
	elif witch_doll != null:
		aura.scale = Vector3.ONE * aura_r
	var p = game.player
	var pp: Vector3 = p.global_position
	var to := pp - global_position
	to.y = 0.0
	var d := to.length()
	if d > 0.1 and stun <= 0.0:
		rotation.y = lerp_angle(rotation.y, atan2(-to.x, -to.z), minf(1.0, delta * 5.0))
	if not active:
		if pp.z < home.z + 38.0 and not p.frozen:
			active = true
			_apply_difficulty()
			phase_t = 2.5
			game.notice("泡の魔女「ようこそ、わたしのシャボンの間へ… わたしの泡は割れないわよ♪」", 4.5)
			chaser_t = 4.0
			_later(1.8, _walls.bind(3))
		return

	_update_cores(delta)
	_update_chasers(delta)
	if stun > 0.0:
		stun -= delta
		fig.rotation.z = sin(stun * 10.0) * 0.15
		if stun <= 0.0:
			fig.rotation.z = 0.0
		return
	for i in range(queue.size() - 1, -1, -1):
		queue[i][0] -= delta
		if queue[i][0] <= 0.0:
			var f: Callable = queue[i][1]
			queue.remove_at(i)
			f.call()
	if stage >= 3 and not barrier:
		barrier_cd -= delta
		if barrier_cd <= 0.0:
			_raise_barrier()
	if p.captured or p.frozen:
		return
	phase_t -= delta
	if phase_t <= 0.0:
		_next_attack()


func _later(delay: float, f: Callable) -> void:
	queue.append([delay, f])


# 他の攻撃の最中もずっと追いかけてくる追尾シャボン (段階ごとに 1 / 2 / 3 個)
func _update_chasers(delta: float) -> void:
	for i in range(chasers.size() - 1, -1, -1):
		var c = chasers[i]
		if not is_instance_valid(c) or c.dead:
			chasers.remove_at(i)
	chaser_t -= delta
	var p = game.player
	var most := stage + _diff() - 1   # やさしい: 0/1/2個  ふつう: 1/2/3個  むずかしい: 2/3/4個
	if chaser_t > 0.0 or chasers.size() >= most or p.captured or p.frozen or stun > 0.0:
		return
	chaser_t = DIFF_CHASE_T[_diff()]
	var a := randf() * TAU
	var o := _origin() + Vector3(cos(a) * 1.6, 0.8, sin(a) * 1.6)
	var pp: Vector3 = p.global_position + Vector3(0, 0.9, 0)
	var k := "allure" if randf() < 0.35 else ("capture" if randf() < 0.6 else "return")
	var s: Node3D = game.level.shoot(k, o, (pp - o).normalized() * 3.3, 0.7, 13.0, 1.3, 18.0, {"hard": true, "homing_time": 99.0})
	chasers.append(s)
	game.sfx.play_at("blub", global_position, -2.0)


# 泡の柱: 割れない大きなシャボン玉を床に置いて、しばらく通れなくする
func _walls(n: int) -> void:
	if dead:
		return
	var lv = game.level
	var pp: Vector3 = game.player.global_position
	var existing := get_tree().get_nodes_in_group("bubble_wall")
	if existing.size() >= 9:
		return
	var placed: Array = []
	for e in existing:
		placed.append((e as Node3D).global_position)
	var cells: Array = []
	for z in lv.h:
		for x in lv.w:
			var c := Vector2i(x, z)
			if lv.ch(c) != "." or c.y > 9:
				continue
			cells.append(c)
	cells.shuffle()
	var made := 0
	for c in cells:
		if made >= n:
			break
		var wp: Vector3 = lv.center(c) + Vector3(randf_range(-0.8, 0.8), 0, randf_range(-0.8, 0.8))
		if Vector2(wp.x - pp.x, wp.z - pp.z).length() < 4.0 or Vector2(wp.x - global_position.x, wp.z - global_position.z).length() < 3.5:
			continue
		var ok := true
		for q in placed:
			if (q as Vector3).distance_to(wp) < 5.0:
				ok = false
				break
		if not ok:
			continue
		placed.append(wp)
		lv.spawn_bubble_wall(wp, 1.5, true, randf_range(14.0, 18.0), _kinds()[randi() % _kinds().size()], true)
		made += 1
	game.sfx.play_at("geyser", global_position, 2.0)
	game.notice("泡の魔女「泡の柱よ… 道をふさぎなさい。触れたら… ふふ」", 2.5)


func _next_attack() -> void:
	var options: Array = [0, 1, 2, 3, 9]
	if stage >= 2:
		options.append_array([4, 6, 7, 7])
		if get_tree().get_nodes_in_group("boss_clone").is_empty():
			options.append(8)
			if stage >= 3:
				options.append(8)
	if get_tree().get_nodes_in_group("summoned").size() < 4 + stage * 2:
		options.append(5)
	options.erase(last_attack)
	var pick: int = options[randi() % options.size()]
	last_attack = pick
	var rage := stage >= 2
	cast_t = 1.6
	phase_t = [3.3, 2.6, 2.1][stage - 1] * DIFF_PACE[_diff()]
	match pick:
		0:
			for v in (4 if rage else 3):
				_later(v * 0.6, _volley.bind(7 if rage else 5))
			phase_t += 1.6
		1:
			for i in (3 if rage else 2):
				_later(i * 0.5, _homing)
			phase_t += 1.0
		2:
			_rain(9 if rage else 6)
			phase_t += 1.2
		3:
			_ring(0.0)
			if rage:
				_later(0.9, _ring.bind(0.2))
			phase_t += 0.8
		4:
			_teleport()
			_later(0.5, _volley.bind(7))
			_later(1.0, _rain.bind(5))
			phase_t += 1.5
		5:
			_summon()
		6:
			_cage()
			phase_t += 1.8
		7:
			_giant()
			phase_t += 0.5
		8:
			if stage >= 3:
				_phantoms()
				phase_t += 2.5
			else:
				_clones()
				phase_t += 0.8
		9:
			_walls(3 + stage)
			_later(0.8, _volley.bind(5))
			phase_t += 0.6
	if (stage == 3 and randf() < [0.0, 0.5, 0.8][_diff()]) or (stage == 2 and _diff() == 2 and randf() < 0.35):
		# 第3段階は攻撃を重ねてくる (むずかしいでは第2段階から)
		_later(1.2, _volley.bind(5))
	if randf() < 0.45:
		_later(phase_t - 0.6, _teleport)
	game.sfx.play_at("warp", global_position, -3.0)


func _origin() -> Vector3:
	return global_position + Vector3(0, 1.6, 0)


func _kinds() -> Array:
	return game.bubble_kinds("boss", game.level.def.get("debuffs", ["heavy"]))


func _shot(k: String, pos: Vector3, vel: Vector3, r: float, life: float, homing: float, power: float, extra: Dictionary = {}) -> void:
	var e := {"hard": true}
	e.merge(extra, true)
	game.level.shoot(k, pos, vel, r, life, homing, power, e)


func _volley(n: int) -> void:
	if dead:
		return
	var pp: Vector3 = game.player.global_position + Vector3(0, 0.9, 0)
	var o := _origin()
	var aim := (pp - o).normalized()
	var kinds := _kinds()
	for i in n:
		var ang := (float(i) / float(n - 1) - 0.5) * 1.3
		var k: String = kinds[randi() % kinds.size()]
		if i == n / 2:
			k = "capture" if randf() < 0.5 else "return"
		elif randf() < 0.12:
			k = "return"
		_shot(k, o + aim * 1.2, aim.rotated(Vector3.UP, ang) * 8.0, 0.45, 6.0, 0.0, 16.0)
	game.sfx.play_at("blub", global_position)


func _homing() -> void:
	if dead:
		return
	var a := randf() * TAU
	var o := _origin() + Vector3(cos(a) * 1.5, 0.6, sin(a) * 1.5)
	var pp: Vector3 = game.player.global_position + Vector3(0, 0.9, 0)
	var k := "capture" if randf() < 0.5 else "return"
	_shot(k, o, (pp - o).normalized() * 3.9, 0.8, 7.0, 1.6, 20.0, {"homing_time": 3.2})
	game.sfx.play_at("blub", global_position)


func _rain(n: int) -> void:
	if dead:
		return
	var pp: Vector3 = game.player.global_position
	for i in n:
		var off := Vector3.ZERO
		if i > 0:
			var a := randf() * TAU
			off = Vector3(cos(a), 0, sin(a)) * randf_range(2.5, 7.0)
		var pos := Vector3(pp.x + off.x, 0, pp.z + off.z)
		if game.level.solid_at(pos, 0.5):
			continue
		game.level.spawn_rain(pos, 1.1 + i * 0.08, 22.0, true)
	game.sfx.play_at("drop", global_position, 3.0)


func _ring(rot: float) -> void:
	if dead:
		return
	var o := Vector3(global_position.x, 0.8, global_position.z)
	var n := 16
	var gap := randi() % n
	for i in n:
		var gi := (i - gap + n) % n
		if gi < 2 or (gi >= 8 and gi < 10):
			continue
		var a := TAU * i / float(n) + rot
		var dir := Vector3(cos(a), 0, sin(a))
		_shot("bind" if i % 2 == 0 else "heavy", o + dir * 1.5, dir * 5.5, 0.45, 7.0, 0.0, 14.0)
	game.sfx.play_at("geyser", global_position)


# 泡の檻: プレイヤーを囲む輪が縮んでくる。すき間から抜け出そう。
func _cage() -> void:
	if dead:
		return
	var c: Vector3 = game.player.global_position
	var n := 18
	var gap := randi() % n
	var kinds := ["bind", "heavy", "capture", "return", "hiccup"]
	for i in n:
		var gi := (i - gap + n) % n
		if gi < 3:
			continue
		var a := TAU * i / float(n)
		var pos := c + Vector3(cos(a), 0, sin(a)) * 7.5 + Vector3(0, 0.9, 0)
		if game.level.solid_at(pos):
			continue
		var vel := (c + Vector3(0, 0.9, 0) - pos).normalized() * 2.3
		_shot(kinds[i % kinds.size()], pos, vel, 0.55, 3.1, 0.0, 16.0)
	game.sfx.play_at("geyser", c, 2.0)
	game.notice("泡の魔女「泡の檻よ… 逃げられるかしら?」", 2.5)


# 跳ね回る巨大シャボン
func _giant() -> void:
	if dead:
		return
	var pp: Vector3 = game.player.global_position
	var o := _origin()
	var dir := pp - o
	dir.y = 0.0
	dir = dir.normalized()
	# 第2段階で2つ、第3段階で3つ。速く跳ね回る
	var n := 2 if stage < 3 else 3
	for i in n:
		var d2 := dir.rotated(Vector3.UP, (float(i) - (n - 1) * 0.5) * 0.9 + randf_range(-0.2, 0.2))
		_shot("capture" if i != 1 else "allure", o + d2 * 2.0 + Vector3(0, 0.2, 0), d2 * 8.2, 1.45, 11.0, 0.0, 24.0, {"bounces": 18})
	game.sfx.play_at("bigpop", global_position, -2.0)
	game.notice("泡の魔女「大きな泡は好き? 壁で跳ねて、どこまでも追いかけるわよ」", 2.5)


func _clones() -> void:
	if dead:
		return
	for i in 2:
		var pos: Vector3 = game.level.random_free_near(position, 5, false, 7.0)
		if pos == position:
			continue
		var cl: Node3D = CloneScript.new()
		cl.game = game
		cl.position = pos
		game.level.add_child(cl)
		cl.add_to_group("summoned")
		FX.pop(game.level, pos + Vector3(0, 2.0, 0), Color(1.0, 0.6, 0.9), 1.4)
	game.notice("泡の魔女「「「どれが本物か、わかるかしら?」」」", 3.0)


# 第3段階の幻影: 針の効かない幻が3方向から取り囲み、順番に泡を撃ってくる
func _phantoms() -> void:
	if dead:
		return
	var pp: Vector3 = game.player.global_position
	var a0 := randf() * TAU
	for i in 3:
		var cl: Node3D = CloneScript.new()
		cl.game = game
		cl.phantom = true
		cl.orbit = a0 + TAU * i / 3.0
		cl.cast_t = 1.1 + i * 0.6
		cl.position = Vector3(pp.x, 0, pp.z) + Vector3(sin(cl.orbit), 0, cos(cl.orbit)) * 3.0
		game.level.add_child(cl)
		FX.pop(game.level, cl.position + Vector3(0, 2.0, 0), Color(0.7, 0.4, 1.0), 1.4)
	game.notice("泡の魔女「「「逃げ場はないわ…!」」」  針の効かない幻影に取り囲まれた!", 3.0)


func _summon() -> void:
	if dead:
		return
	var kinds: Array = game.level.def.get("slime_kinds", ["bind"])
	var lv = game.level
	for i in 3 + stage - 1:
		var pos: Vector3 = lv.random_free_near(position, 3, false, 3.0)
		lv.spawn_slime(pos, kinds[randi() % kinds.size()])
		FX.pop(lv, pos + Vector3(0, 0.5, 0), Color(0.5, 0.9, 1.0), 0.8)
	if stage >= 2:
		# 第2段階からは蟹とコウモリも呼ぶ
		for i in 2:
			var pos: Vector3 = lv.random_free_near(position, 4, false, 4.0)
			lv.spawn_crab(pos, true)
			FX.pop(lv, pos + Vector3(0, 0.5, 0), Color(1.0, 0.6, 0.4), 0.8)
		for i in stage - 1:
			var pos: Vector3 = lv.random_free_near(game.player.global_position, 3, false, 3.0)
			lv.spawn_bat(pos)
	game.notice("泡の魔女「おいで、わたしの可愛い泡たち」")


# 帰還の泡で吸い寄せた相手の気力を吸い取る
func absorb_player() -> void:
	var p = game.player
	if dead or not p.captured:
		return
	p.hp -= DIFF_ABSORB[_diff()]
	hp = mini(max_hp, hp + 2 + _diff() * 2)
	p.escape()
	var away: Vector3 = p.global_position - global_position
	away.y = 0.0
	p.knock(away.normalized() * 12.0 + Vector3(0, 5.0, 0), 0.6)
	flash = 0.6
	FX.pop(game.level, aim_point(), Color(1.0, 0.55, 0.15), 2.0)
	game.sfx.play("gameover", -6.0)
	game.notice("泡の魔女「いただきまーす♪」  魔女に気力を吸い取られた! (魔女の体力が少し回復)", 3.5)


func _teleport() -> void:
	if dead or stun > 0.0:
		return
	hits_since_tp = 0
	var np: Vector3 = game.level.random_free_near(position, 6, false, 8.0)
	if np == position:
		return
	FX.pop(game.level, aim_point(), Color(1.0, 0.6, 0.9), 1.5)
	position = np
	FX.pop(game.level, aim_point(), Color(1.0, 0.6, 0.9), 1.5)
	game.sfx.play_at("warp", global_position, 2.0)


# ---- バリア (第3段階) ----

func _raise_barrier() -> void:
	barrier = true
	shield.visible = true
	shield.scale = Vector3.ONE * 0.3
	create_tween().tween_property(shield, "scale", Vector3.ONE * shield_r, 0.5)
	for c in cores:
		if is_instance_valid(c):
			c.queue_free()
	cores.clear()
	for i in 4:
		var core := BarrierCore.new()
		core.game = game
		core.boss = self
		core.ang = TAU * i / 4.0
		game.level.add_child(core)
		cores.append(core)
	game.sfx.play_at("door", global_position, 2.0)
	game.notice("泡の魔女「この泡の守りは破れないわ!」  (周りを回る泡の核を割ろう!)", 3.5)


func _update_cores(_delta: float) -> void:
	if not barrier:
		return
	var alive := 0
	for c in cores:
		if is_instance_valid(c) and not c.dead:
			alive += 1
	if alive == 0:
		barrier = false
		shield.visible = false
		cores.clear()
		barrier_cd = 16.0
		stun = 3.5
		queue.clear()
		FX.pop(game.level, aim_point(), Color(1.0, 0.85, 0.4), 2.4)
		game.sfx.play("bigpop", 2.0)
		game.message("バリアが砕けた! 魔女が目を回している、今のうちに攻撃だ!", 3.0)


func on_needle(_dir: Vector3) -> void:
	if dead:
		return
	if not active:
		active = true
		_apply_difficulty()
	if barrier:
		game.sfx.play_at("clink", global_position)
		FX.pop(game.level, aim_point(), Color(1.0, 0.85, 0.4), 0.3)
		return
	var dmg := 2 if stun > 0.0 else 1
	hp -= dmg
	flash = 0.2
	hits_since_tp += 1
	game.sfx.play_at("hit", global_position)
	FX.pop(game.level, aim_point(), Color(1.0, 0.7, 0.95), 0.3)
	var new_stage := 1 if hp > max_hp * 2 / 3 else (2 if hp > max_hp / 3 else 3)
	if new_stage != stage:
		stage = new_stage
		if stage == 2:
			game.notice("泡の魔女「…やるじゃない。本気で包んであげる!」", 4.0)
		elif stage == 3:
			game.notice("泡の魔女「許さない… 泡の底に沈めてあげる!!」", 4.0)
			barrier_cd = 0.5
	if hp <= 0:
		_die()
	elif hits_since_tp >= 5 and stun <= 0.0:
		_teleport()


func _die() -> void:
	dead = true
	queue.clear()
	remove_from_group("target")
	for c in cores:
		if is_instance_valid(c):
			c.queue_free()
	for c in get_tree().get_nodes_in_group("boss_clone"):
		c.queue_free()
	game.add_kill(self)
	for i in 8:
		var off := Vector3(randf_range(-1.5, 1.5), randf_range(0.5, 3.5), randf_range(-1.5, 1.5))
		FX.pop(game.level, global_position + off, Color(1.0, 0.6, 0.9), randf_range(0.6, 1.4))
	game.sfx.play("bigpop", 3.0)
	visible = false
	game.on_boss_defeated(position)
	queue_free()


# プレイヤーが倒れてやり直すとき
func reset_fight() -> void:
	max_hp = DIFF_HP[_diff()]
	hp = max_hp
	active = false
	queue.clear()
	position = home
	phase_t = 2.5
	hits_since_tp = 0
	stage = 1
	stun = 0.0
	barrier = false
	shield.visible = false
	chasers.clear()
	chaser_t = 3.0
	for c in cores:
		if is_instance_valid(c):
			c.queue_free()
	cores.clear()
	for c in get_tree().get_nodes_in_group("boss_clone"):
		c.queue_free()


# バリアの核: 魔女の周りを回る。針で割れる。
class BarrierCore extends Node3D:
	var game
	var boss: Node3D
	var ang := 0.0
	var dead := false
	var hit_radius := 0.5
	var mesh: MeshInstance3D

	func _ready() -> void:
		add_to_group("target")
		add_to_group("bubble_target")
		mesh = FX.kind_bubble("rainbow", 0.45)
		add_child(mesh)

	func aim_point() -> Vector3:
		return global_position

	func _process(delta: float) -> void:
		if not is_instance_valid(boss):
			queue_free()
			return
		ang += delta * 1.1
		global_position = boss.global_position + Vector3(cos(ang) * 3.0, 2.0 + sin(ang * 2.0) * 0.4, sin(ang) * 3.0)

	func on_needle(_dir: Vector3) -> void:
		if dead:
			return
		dead = true
		game.stat_pops += 1
		FX.pop(game.level, global_position, Color(1.0, 0.85, 0.4), 0.6)
		game.sfx.play_at("bigpop", global_position, -2.0)
		queue_free()
