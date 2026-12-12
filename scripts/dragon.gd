extends Node3D
# 中ボス: 泡ドラゴン
#  地上: 首をもたげてから、色とりどりのシャボン玉を扇状に、すばやく大量に吐き出す (泡のブレス)。
#        近づきすぎると、しっぽをぶん回して足元に泡の輪を広げる (ジャンプでかわす)。
#  空中: 舞い上がって上空を旋回しながら、地面に泡を降らせる。飛んでいる間は針が届かない。
#        怒ると、最後に印をつけた場所へ急降下してくる (着地で泡の輪)。
#        降りてきた直後は息が切れていて、針のダメージが2倍。
#  ときどき泡のたまごを産み落とし、中から泡スライムが出てくる。

const FX = preload("res://scripts/fx.gd")

const MAX_HP := 44
const SCALE := 1.45

var game
var display_name := "泡ドラゴン"
var hp := MAX_HP
var max_hp := MAX_HP
var active := false
var dead := false
var home := Vector3.ZERO
var hit_radius := 2.0
var mode := "idle"   # idle / windup / breath / tail / takeoff / fly / dive / land / tired
var last_attack := -1
var flights := 0   # 飛んだ回数 (テスト用)
var dive_from := Vector3.ZERO
var dive_to := Vector3.ZERO
var dive_mark: MeshInstance3D
var dive_mat: StandardMaterial3D
var mt := 0.0
var cd := 2.5
var height := 0.0
var fly_h := 3.4
var flash := 0.0
var t := 0.0
var strafe := 1.0
var strafe_t := 0.0
var breath_dir := Vector3.FORWARD
var shot_t := 0.0
var drop_t := 0.0
var orbit := 0.0
var targetable := true
var contact_cd := 0.0
var fig: Node3D
var neck: Node3D
var head: Node3D
var jaw: Node3D
var wing_l: Node3D
var wing_r: Node3D
var tail: Array = []
var ending_curl := false        # ゲームオーバーの部屋: プレイヤーの入ったシャボン玉のまわりに丸まって、眠って守る (main._apply_ending_pose)
const CURL_R := 1.55            # 丸まった体 (横向き) の中心から、シャボン玉の中心までの距離 (体の大きさを 1 としたとき)
var scale_mat: StandardMaterial3D
var mouth_mat: StandardMaterial3D


func _ready() -> void:
	add_to_group("target")
	add_to_group("enemy")
	home = position
	t = randf() * 6.0
	var lv = game.level
	fly_h = clampf(lv.ceil_h(lv.cell_of(global_position)) - 3.2, 2.6, 5.5)
	fig = Node3D.new()
	fig.scale = Vector3.ONE * SCALE
	add_child(fig)
	# 急降下の着地点の印
	dive_mat = FX.mat(Color(1.0, 0.5, 0.7, 0.6), 0.3, 0.0, 1.5)
	dive_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dive_mark = MeshInstance3D.new()
	dive_mark.mesh = FX.torus(1.6, 1.9)
	dive_mark.material_override = dive_mat
	dive_mark.scale = Vector3(1, 0.05, 1)
	dive_mark.top_level = true
	dive_mark.visible = false
	add_child(dive_mark)
	scale_mat = FX.mat(Color(0.28, 0.72, 0.82), 0.45, 0.2, 0.15)
	var belly := FX.mat(Color(0.85, 0.95, 1.0), 0.5, 0.0, 0.1)
	var horn := FX.mat(Color(1.0, 0.9, 0.6), 0.3, 0.6, 0.3)
	var eye := FX.mat(Color(1.0, 0.9, 0.3), 0.2, 0.0, 4.0)
	mouth_mat = FX.mat(Color(1.0, 0.6, 0.9), 0.3, 0.0, 0.5)
	# 胴体
	FX.mesh(fig, FX.sphere(0.75, 18), scale_mat, Vector3(0, 1.15, 0.2), Vector3.ZERO, Vector3(1.0, 0.85, 1.35))
	FX.mesh(fig, FX.sphere(0.62, 14), belly, Vector3(0, 1.0, 0.05), Vector3.ZERO, Vector3(0.9, 0.7, 1.25))
	# 背中の泡のとげ
	for i in 5:
		var b := FX.bubble(0.16 - i * 0.015, Color(0.7, 0.95, 1.0), 0.4, 0.06)
		b.position = Vector3(0, 1.85 - i * 0.08, -0.35 + i * 0.32)
		fig.add_child(b)
	# 脚
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var x: float = sx
			var z: float = sz
			FX.mesh(fig, FX.capsule(0.15, 0.75), scale_mat, Vector3(0.45 * x, 0.38, 0.45 * z + 0.2))
			FX.mesh(fig, FX.sphere(0.17, 8), horn, Vector3(0.45 * x, 0.05, 0.45 * z + 0.05), Vector3.ZERO, Vector3(1, 0.5, 1.4))
	# 首と頭
	neck = Node3D.new()
	neck.position = Vector3(0, 1.5, -0.65)
	fig.add_child(neck)
	FX.mesh(neck, FX.capsule(0.24, 1.0), scale_mat, Vector3(0, 0.35, -0.2), Vector3(-0.5, 0, 0))
	head = Node3D.new()
	head.position = Vector3(0, 0.8, -0.5)
	neck.add_child(head)
	FX.mesh(head, FX.sphere(0.38, 14), scale_mat, Vector3.ZERO, Vector3.ZERO, Vector3(1.0, 0.85, 1.2))
	FX.mesh(head, FX.box(Vector3(0.42, 0.2, 0.5)), scale_mat, Vector3(0, 0.0, -0.45))
	jaw = Node3D.new()
	jaw.position = Vector3(0, -0.12, -0.2)
	head.add_child(jaw)
	FX.mesh(jaw, FX.box(Vector3(0.36, 0.1, 0.5)), belly, Vector3(0, -0.04, -0.25))
	FX.mesh(head, FX.sphere(0.12, 10), mouth_mat, Vector3(0, -0.08, -0.62))
	for sx in [-1.0, 1.0]:
		var x: float = sx
		FX.mesh(head, FX.sphere(0.07, 8), eye, Vector3(0.2 * x, 0.14, -0.28))
		FX.mesh(head, FX.cyl(0.0, 0.07, 0.42, 8), horn, Vector3(0.18 * x, 0.38, 0.12), Vector3(0.6, 0, -0.35 * x))
	# 翼 (シャボン膜)
	wing_l = _wing(-1.0)
	wing_r = _wing(1.0)
	# しっぽ
	var prev := Vector3(0, 1.05, 1.15)
	for i in 6:
		var r := 0.28 - i * 0.04
		var p := prev + Vector3(0, -0.08, 0.42)
		tail.append(FX.mesh(fig, FX.sphere(r, 10), scale_mat, p))
		prev = p
	var tip := FX.kind_bubble("rainbow", 0.18)
	tip.position = prev + Vector3(0, 0, 0.3)
	fig.add_child(tip)
	tail.append(tip)


func _wing(x: float) -> Node3D:
	var piv := Node3D.new()
	piv.position = Vector3(0.55 * x, 1.6, 0.0)
	fig.add_child(piv)
	FX.mesh(piv, FX.capsule(0.06, 1.7), scale_mat, Vector3(0.75 * x, 0.25, 0), Vector3(0, 0, -1.2 * x))
	var film := FX.bubble(1.0, Color(0.6, 0.95, 1.0), 0.35, 0.04)
	film.position = Vector3(0.85 * x, -0.05, 0.25)
	film.scale = Vector3(0.95, 0.08, 0.7)
	piv.add_child(film)
	return piv


func aim_point() -> Vector3:
	return global_position + Vector3(0, 1.3 * SCALE + height, 0)


func enraged() -> bool:
	return hp <= max_hp / 2


func _set_target(on: bool) -> void:
	if on == targetable:
		return
	targetable = on
	if on:
		add_to_group("target")
	else:
		remove_from_group("target")


func _kinds() -> Array:
	return game.bubble_kinds("boss", game.level.def.get("dragon_kinds", game.level.def.get("debuffs", ["bind"])))


func _process(delta: float) -> void:
	if dead:
		return
	t += delta
	contact_cd = maxf(0.0, contact_cd - delta)
	if flash > 0.0:
		flash -= delta
		scale_mat.emission_energy_multiplier = 0.15 + flash * 8.0
	var p = game.player
	var pp: Vector3 = p.global_position
	var to := pp - global_position
	to.y = 0.0
	var d := to.length()
	var lv = game.level
	if ending_curl:
		_curl_anim(delta)
		return
	if not active:
		_idle_anim(delta, false)
		if d < 18.0 and not p.frozen and not game.over_quiet():
			active = true
			cd = 1.5
			game.sfx.play_at("roar", global_position, 4.0)
			game.message("泡ドラゴン「グルルル… ブシュウゥゥゥ!!」  巣の主が目を覚ました!", 4.0)
		return
	var wing_speed := 3.0
	match mode:
		"idle":
			if d > 0.1:
				rotation.y = lerp_angle(rotation.y, atan2(-to.x, -to.z), minf(1.0, delta * 3.0))
			strafe_t -= delta
			if strafe_t <= 0.0:
				strafe_t = randf_range(1.5, 3.0)
				strafe = -strafe
			var n := to / maxf(d, 0.01)
			var mv := n.cross(Vector3.UP) * strafe * 1.8
			if d > 10.0:
				mv += n * 3.0
			elif d < 6.0:
				mv -= n * 2.0
			position = lv.slide(position, mv * delta, 1.5)
			if d > 24.0 or not lv.los(aim_point(), pp + Vector3(0, 1, 0)):
				cd = maxf(cd, 0.6)
			if not p.spared() and not p.frozen:
				cd -= delta
				if cd <= 0.0:
					_next_attack(d)
		"windup":
			mt -= delta
			neck.rotation.x = move_toward(neck.rotation.x, 0.55, delta * 2.0)
			jaw.rotation.x = move_toward(jaw.rotation.x, 0.5, delta * 2.0)
			mouth_mat.emission_energy_multiplier = 0.5 + (0.9 - mt) * 6.0
			if d > 0.1:
				rotation.y = lerp_angle(rotation.y, atan2(-to.x, -to.z), minf(1.0, delta * 5.0))
			if mt <= 0.0:
				mode = "breath"
				mt = 1.9 if enraged() else 1.5
				shot_t = 0.0
				breath_dir = (pp + Vector3(0, 0.9, 0) - _mouth()).normalized()
				game.sfx.play_at("roar", global_position, 3.0)
		"breath":
			mt -= delta
			neck.rotation.x = move_toward(neck.rotation.x, -0.25, delta * 4.0)
			jaw.rotation.x = 0.7
			# 吐きながら、ゆっくり首を振ってプレイヤーを追う
			var want := (pp + Vector3(0, 0.9, 0) - _mouth()).normalized()
			breath_dir = breath_dir.slerp(want, minf(1.0, delta * 0.9)).normalized()
			rotation.y = lerp_angle(rotation.y, atan2(-breath_dir.x, -breath_dir.z), minf(1.0, delta * 3.0))
			shot_t -= delta
			while shot_t <= 0.0:
				shot_t += 0.05
				_breath_shot()
			if mt <= 0.0:
				mode = "idle"
				cd = randf_range(1.8, 2.6) if enraged() else randf_range(2.4, 3.2)
				jaw.rotation.x = 0.0
				mouth_mat.emission_energy_multiplier = 0.5
		"tail":
			# しっぽをぶん回す: 体ごと1回転してから、足元に泡の輪
			mt -= delta
			rotation.y += delta * 9.0
			if mt <= 0.0:
				_ring(0.0)
				mode = "idle"
				cd = randf_range(1.6, 2.4)
		"takeoff":
			mt -= delta
			wing_speed = 14.0
			height = move_toward(height, fly_h, delta * 4.5)
			if height >= fly_h - 0.05:
				mode = "fly"
				mt = 5.0
				drop_t = 0.6
				orbit = atan2(global_position.x - pp.x, global_position.z - pp.z)
		"fly":
			mt -= delta
			wing_speed = 9.0
			height = fly_h + sin(t * 2.0) * 0.2
			# プレイヤーの上空を旋回する
			orbit += delta * 0.9
			var want_pos := pp + Vector3(sin(orbit), 0, cos(orbit)) * 4.5
			var mv2 := want_pos - global_position
			mv2.y = 0.0
			var step := mv2.normalized() * minf(mv2.length(), 7.0 * delta)
			var np := global_position + step
			if not lv.solid_at(np, 1.0):
				global_position = np
			if d > 0.1:
				rotation.y = lerp_angle(rotation.y, atan2(-to.x, -to.z), minf(1.0, delta * 4.0))
			drop_t -= delta
			if drop_t <= 0.0:
				drop_t = 0.36 if enraged() else 0.45
				_bomb(p)
			if mt <= 0.0 or p.spared():
				if enraged() and not p.spared():
					# 急降下: プレイヤーのいる場所に印をつけて、少し後に突っこんでくる
					mode = "dive"
					mt = 1.0
					dive_from = global_position
					dive_to = lv.safe_point_near(pp)
					dive_mark.global_position = dive_to + Vector3(0, 0.06, 0)
					dive_mark.visible = true
					game.sfx.play_at("roar", global_position, 3.0)
					game.message("泡ドラゴンが急降下の構え! 光る輪から離れろ!", 2.0)
				else:
					mode = "land"
					game.sfx.play_at("flap", global_position, 2.0)
		"dive":
			mt -= delta
			wing_speed = 4.0
			dive_mat.albedo_color.a = 0.4 + 0.5 * absf(sin(t * 14.0))
			if mt > 0.45:
				# 狙いを定めて空中で止まる
				height = move_toward(height, fly_h + 0.6, delta * 3.0)
				var tv := dive_to - global_position
				if Vector2(tv.x, tv.z).length() > 0.1:
					rotation.y = lerp_angle(rotation.y, atan2(-tv.x, -tv.z), minf(1.0, delta * 6.0))
			else:
				var u := 1.0 - mt / 0.45
				global_position = Vector3(lerpf(dive_from.x, dive_to.x, u), 0.0, lerpf(dive_from.z, dive_to.z, u))
				height = (fly_h + 0.6) * (1.0 - u)
			if mt <= 0.0:
				global_position = Vector3(dive_to.x, 0.0, dive_to.z)
				height = 0.0
				dive_mark.visible = false
				game.sfx.play_at("stomp", global_position, 5.0)
				FX.pop(game.level, global_position + Vector3(0, 0.4, 0), Color(0.8, 0.95, 1.0), 2.5)
				_ring(0.0)
				_ring(0.13)
				if Vector2(pp.x - global_position.x, pp.z - global_position.z).length() < 2.6 and not p.captured and p.invuln <= 0.0:
					p.capture(16.0, "急降下してきた泡ドラゴンの下じきに… 泡に包まれてしまった!")
				mode = "tired"
				mt = 2.2
				_set_target(true)
		"land":
			wing_speed = 10.0
			height = move_toward(height, 0.0, delta * 4.0)
			if height <= 0.01:
				height = 0.0
				# 足元が穴なら近くの床へ
				if not lv.is_ground_cell(lv.cell_of(global_position)):
					global_position = lv.safe_point_near(global_position)
					global_position.y = 0.0
				mode = "tired"
				mt = 1.9
				_set_target(true)
				game.sfx.play_at("stomp", global_position, -2.0)
		"tired":
			mt -= delta
			neck.rotation.x = move_toward(neck.rotation.x, 0.5, delta * 2.0)
			if mt <= 0.0:
				mode = "idle"
				cd = randf_range(1.5, 2.5)
	if mode != "windup" and mode != "breath" and mode != "tired":
		neck.rotation.x = move_toward(neck.rotation.x, 0.0, delta * 2.0)
		jaw.rotation.x = move_toward(jaw.rotation.x, 0.0, delta * 3.0)
	fig.position.y = height
	var flap := sin(t * wing_speed)
	wing_l.rotation.z = -0.25 + flap * (0.9 if height > 0.3 else 0.25)
	wing_r.rotation.z = 0.25 - flap * (0.9 if height > 0.3 else 0.25)
	for i in tail.size():
		var tn: Node3D = tail[i]
		tn.position.x = sin(t * 2.5 - i * 0.6) * 0.06 * i
	# 体当たり (地上にいるとき)
	if height < 0.5 and d < 2.4 and absf(pp.y - global_position.y) < 1.5 and contact_cd <= 0.0 and not p.captured and p.invuln <= 0.0:
		contact_cd = 1.5
		p.knock(to.normalized() * 9.0 + Vector3(0, 3.5, 0), 0.4)
		p.add_bind(1, "泡ドラゴンの体当たり! 泡がまとわりついた!")


# シャボン玉 (bubble_at) を、体・首・しっぽでぐるりと囲むように、ここに丸まる。体の左がわ (-x) にシャボン玉が来る
func curl_around(bubble_at: Vector3) -> void:
	ending_curl = true
	active = false
	mode = "idle"
	_set_target(true)
	rotation.y = PI
	var off := global_transform.basis * Vector3(CURL_R * SCALE, 0.0, -0.2 * SCALE)
	global_position = Vector3(bubble_at.x, global_position.y, bubble_at.z) + off


func uncurl() -> void:
	if not ending_curl:
		return
	ending_curl = false
	neck.rotation = Vector3.ZERO
	head.rotation = Vector3.ZERO
	fig.position.y = 0.0


func _curl_anim(delta: float) -> void:
	var breathe := sin(t * 1.3)
	fig.position.y = move_toward(fig.position.y, -0.2 + breathe * 0.025, delta * 2.0)
	wing_l.rotation.z = lerpf(wing_l.rotation.z, 1.15, minf(1.0, delta * 2.0))
	wing_r.rotation.z = lerpf(wing_r.rotation.z, -1.15, minf(1.0, delta * 2.0))
	# 首をまげて、頭をシャボン玉のそばにおく (ときどき、かるく身じろぎ)
	neck.rotation = Vector3(-1.05 + breathe * 0.02, 1.35 + sin(t * 0.4) * 0.03, 0.0)
	head.rotation = Vector3(0.45, 0.0, 0.0)
	jaw.rotation.x = 0.0
	mouth_mat.emission_energy_multiplier = 0.2
	# しっぽは、シャボン玉のうしろをまわりこむ
	var c := Vector3(-CURL_R, 0.0, 0.2)
	var a0 := atan2(1.37, CURL_R)
	for i in tail.size():
		var tn: Node3D = tail[i]
		var u := float(i) / float(maxi(1, tail.size() - 1))
		var a := a0 + (float(i) + 1.0) * 0.26
		var r := lerpf(2.1, 1.45, u)
		tn.position = c + Vector3(cos(a) * r, 0.34 - u * 0.1 + sin(t * 1.3 - i * 0.5) * 0.015, sin(a) * r)


func _idle_anim(delta: float, _flying: bool) -> void:
	var flap := sin(t * 2.0)
	wing_l.rotation.z = -0.25 + flap * 0.15
	wing_r.rotation.z = 0.25 - flap * 0.15
	neck.rotation.x = sin(t * 0.8) * 0.08
	fig.position.y = height


func _mouth() -> Vector3:
	return head.global_position + (-global_transform.basis.z) * 0.6 * SCALE + Vector3(0, -0.15, 0)


func _next_attack(d: float) -> void:
	var options: Array = [0, 0, 1]     # 0 ブレス / 1 飛ぶ / 2 しっぽ / 3 たまご
	if d < 5.0:
		options.append_array([2, 2])
	if get_tree().get_nodes_in_group("summoned").size() < (5 if enraged() else 3):
		options.append(3)
	if fly_h < 2.6:
		options.erase(1)
	if options.size() > 1:
		options.erase(last_attack)
	var pick: int = options[randi() % options.size()]
	last_attack = pick
	match pick:
		0:
			mode = "windup"
			mt = 0.9 if not enraged() else 0.75
			game.sfx.play_at("charge", global_position, 1.0)
		1:
			mode = "takeoff"
			mt = 1.0
			flights += 1
			_set_target(false)
			game.sfx.play_at("flap", global_position, 4.0)
			game.message("泡ドラゴンが舞い上がった! 降りてくるまでは針が届かない!", 2.5)
		2:
			mode = "tail"
			mt = 0.7
			game.sfx.play_at("scrape", global_position, 3.0)
		3:
			_eggs(3 if enraged() else 2)
			cd = 1.6


# 泡のブレス: 扇状にばらばらと大量に
func _breath_shot() -> void:
	var kinds := _kinds()
	var o := _mouth()
	var fan := 0.78 if enraged() else 0.62
	for i in (3 if enraged() else 2):
		var ang := randf_range(-fan, fan)
		var dir := breath_dir.rotated(Vector3.UP, ang)
		dir.y += randf_range(-0.05, 0.08)
		var k: String = kinds[randi() % kinds.size()]
		var r := randf_range(0.3, 0.48)
		game.level.shoot(k, o + dir * 0.4, dir.normalized() * randf_range(8.5, 12.5), r, 2.6, 0.0, 10.0)
	if randf() < 0.3:
		game.sfx.play_at("foam", global_position, -6.0)


# 足元に広がる泡の輪 (ジャンプでかわす)
func _ring(rot: float) -> void:
	var kinds := _kinds()
	var n := 22
	for i in n:
		var a := TAU * i / float(n) + rot
		var dir := Vector3(cos(a), 0, sin(a))
		var s: Node3D = game.level.shoot(kinds[i % kinds.size()], global_position + dir * 2.2 + Vector3(0, 0.42, 0), dir * 6.5, 0.38, 3.0, 0.0, 10.0)
		s.set("hard", false)
	game.sfx.play_at("stomp", global_position, 2.0)


# 泡のたまご: しばらくすると割れて、泡スライムが出てくる
func _eggs(n: int) -> void:
	var lv = game.level
	var kinds: Array = lv.def.get("slime_kinds", ["bind"])
	for i in n:
		var pos: Vector3 = lv.random_free_near(position, 3, false, 3.0)
		if pos == position:
			continue
		var egg := FX.kind_bubble("capture", 0.5)
		egg.position = pos + Vector3(0, 0.5, 0)
		egg.scale = Vector3(0.5, 0.62, 0.5)
		lv.add_child(egg)
		egg.add_to_group("boss_prop")
		var k: String = kinds[randi() % kinds.size()]
		var tw := egg.create_tween()
		tw.tween_property(egg, "scale", Vector3(0.6, 0.7, 0.6), 1.2).set_trans(Tween.TRANS_SINE)
		tw.tween_property(egg, "scale", Vector3(0.5, 0.62, 0.5), 1.0).set_trans(Tween.TRANS_SINE)
		tw.tween_callback(func() -> void:
			if dead or not is_instance_valid(lv):
				egg.queue_free()
				return
			FX.pop(lv, egg.position, Color(0.8, 0.95, 1.0), 0.7)
			game.sfx.play_at("pop", egg.position, -2.0)
			lv.spawn_slime(pos, k)
			egg.queue_free())
	game.sfx.play_at("blub", global_position, 2.0)
	game.message("泡ドラゴンが泡のたまごを産み落とした! 何か出てきそうだ…", 2.5)


# 上空から地面へ泡を降らせる (落ちる場所に印が出る)
func _bomb(p) -> void:
	var lv = game.level
	var pp: Vector3 = p.global_position
	var hv := Vector3(p.velocity.x, 0, p.velocity.z)
	var spots: Array = [pp + hv * 0.7]
	var a := randf() * TAU
	spots.append(pp + Vector3(cos(a), 0, sin(a)) * randf_range(2.0, 4.5))
	if enraged():
		spots.append(pp + Vector3(cos(a + 2.5), 0, sin(a + 2.5)) * randf_range(2.0, 4.5))
	for s in spots:
		var pos: Vector3 = s
		pos.y = 0.0
		if lv.solid_at(pos, 0.5) or not lv.is_ground_cell(lv.cell_of(pos)):
			continue
		lv.spawn_rain(pos, 0.75, 14.0)
	# 口からも小さな泡をばら撒く
	var o := _mouth()
	var kinds := _kinds()
	for i in 3:
		var tgt: Vector3 = pp + Vector3(randf_range(-3, 3), 0.2, randf_range(-3, 3))
		var dir := (tgt - o).normalized()
		game.level.shoot(kinds[randi() % kinds.size()], o + dir * 0.4, dir * 8.0, 0.3, 2.0, 0.0, 10.0)
	game.sfx.play_at("drop", global_position, -2.0)


func on_needle(_dir: Vector3) -> void:
	if not targetable or dead:
		return
	active = true
	var dmg := 2 if mode == "tired" else 1
	hp -= dmg
	flash = 0.25
	game.sfx.play_at("hit", aim_point())
	FX.pop(game.level, aim_point(), Color(0.6, 0.95, 1.0), 0.3 * dmg)
	if mode == "idle":
		cd = minf(cd, 0.8)
	if hp <= max_hp / 2 and hp + dmg > max_hp / 2:
		game.sfx.play_at("roar", global_position, 5.0)
		game.message("泡ドラゴン「ギュオオオォォ…!!」  ドラゴンの泡のうろこが逆立った!", 3.0)
		_eggs(3)
	if hp <= 0:
		_die()


func _die() -> void:
	dead = true
	remove_from_group("target")
	dive_mark.visible = false
	game.add_kill(self)
	for i in 14:
		var off := Vector3(randf_range(-2, 2), randf_range(0.5, 3.5), randf_range(-2, 2))
		FX.pop(game.level, global_position + off + Vector3(0, height, 0), FX.kind_color(FX.EFFECT_KINDS[randi() % FX.EFFECT_KINDS.size()]), randf_range(0.6, 1.4))
	game.sfx.play("bigpop", 3.0)
	visible = false
	var gp: Vector3 = game.level.safe_point_near(global_position)
	game.on_midboss_defeated(gp, "泡ドラゴン「グルル… ブク……」  ドラゴンは無数のシャボン玉になってはじけた!")
	queue_free()


func reset_fight() -> void:
	hp = max_hp
	active = false
	mode = "idle"
	height = 0.0
	fig.position.y = 0.0
	position = home
	rotation = Vector3.ZERO
	cd = 2.5
	dive_mark.visible = false
	_set_target(true)