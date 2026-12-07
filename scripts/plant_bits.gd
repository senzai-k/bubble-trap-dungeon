extends RefCounted
# アルラウネ (plant_boss.gd) の技に使う小さな部品。
#  BounceBubble : 床から湧いて、天井へのぼっていく弾む泡。予告の輪と顔を出す泡 (床) → のぼる → 触れると跳ね上がる。
#                 3 回続けて跳ねると天井の花に届いて、花の中に閉じ込められる (plant_boss.gd の bounce_player / _flower_catch)。
#  WallFlower : 壁に咲く花。咲いたあと、花の泡からシャボン玉を何発も飛ばして、しぼむ。
#  RootGuard  : 根のまわりに立って守るツタ。針で 1〜2 回射つと引っこみ、しばらくすると生え直す。近づくと反撃する (plant_boss.gd の _tick_guards)。
#  SeedBomb   : 山なりに投げる種。落ちた所で芽が出て、ふくらんで、花の爆弾としてはじける (まわりに泡をばらまき、長く残る泡沼を作る)。
#  ceiling_flower() : 天井の花 (茎・花・ふくらむ泡)。待機中の飾りと、運ばれた先の花。
#  FootVines : 本体の足もとのツタ (飾り) / PollenGas : しばらく残る花粉のガス

const FX = preload("res://scripts/fx.gd")
const FoamPatch = preload("res://scripts/foam_patch.gd")


# ---- 天井の花 ----
# parent の下の pos (世界座標) に、天井から下がる花を作る。返すのは {"node", "bubble", "mat"}。grow = 1 で最初から大きい
static func ceiling_flower(parent: Node3D, pos: Vector3, ceil_y: float, grow: float = 1.0) -> Dictionary:
	var root := Node3D.new()
	parent.add_child(root)
	root.global_position = Vector3(pos.x, ceil_y, pos.z)
	var green := FX.mat(Color(0.3, 0.6, 0.3).lerp(Color(0.22, 0.44, 0.2), randf()), 0.7)
	var hues: Array = [Color(1.0, 0.62, 0.8), Color(1.0, 0.72, 0.86), Color(0.92, 0.52, 0.82), Color(1.0, 0.66, 0.68)]
	var pink := FX.mat(hues[randi() % hues.size()], 0.45, 0.0, 0.25)
	var drop := maxf(pos.y, 0.5)        # 花の高さ (天井からの距離)
	# 茎は少しくねらせる (まん中の節をずらした 2 本)
	var knee := Vector3(randf_range(-0.28, 0.28), -drop * randf_range(0.4, 0.6), randf_range(-0.28, 0.28))
	for seg in [[Vector3.ZERO, knee, 0.12], [knee, Vector3(0, -drop, 0), 0.09]]:
		var a: Vector3 = seg[0]
		var b: Vector3 = seg[1]
		var d := b - a
		var m := FX.mesh(root, FX.cyl(float(seg[2]) * 0.7, float(seg[2]), d.length(), 7), green, (a + b) * 0.5)
		m.quaternion = Quaternion(Vector3.UP, -d.normalized())
	for k in randi_range(1, 3):
		var lp := knee * randf_range(0.5, 1.2) + Vector3(randf_range(-0.2, 0.2), randf_range(-0.2, 0.2), randf_range(-0.2, 0.2))
		FX.mesh(root, FX.sphere(0.3, 8), green, lp, Vector3(randf_range(-0.5, 0.5), randf() * TAU, randf_range(-0.5, 0.5)), Vector3(0.55, 0.18, 1.25))
	var head := Node3D.new()
	head.position = Vector3(0, -drop, 0)
	head.rotation.y = randf() * TAU
	root.add_child(head)
	var petals: Array = []
	var count := randi_range(5, 8)
	var size := randf_range(0.8, 1.2)
	for i in count:
		var pv := Node3D.new()
		pv.rotation.y = TAU * float(i) / float(count)
		head.add_child(pv)
		pv.rotation.x = -0.9
		petals.append(pv)
		FX.mesh(pv, FX.sphere(0.5, 10), pink, Vector3(0, -0.5 * size, 0), Vector3.ZERO, Vector3(0.7, 1.3, 0.22) * size)
	# ふくらむ泡 (花の口の下)
	var bub := FX.bubble(1.0, Color(1.0, 0.78, 0.92), 0.4, 0.06)
	bub.position = Vector3(0, -0.9, 0)
	bub.scale = Vector3.ONE * 0.6 * grow
	head.add_child(bub)
	return {"node": root, "bubble": bub, "head": head, "petals": petals}


# ---- 足もとのツタ (飾り。当たりはない) ----
#  本体のまわりの床をはって、先がゆらゆら持ち上がる。技を出しているあいだは大きく動く。倒すとしおれる。
class FootVines extends Node3D:
	const COUNT := 11
	const SEG := 14
	var game
	var boss
	var vines: Array = []      # {"ang", "len", "rise", "curl", "ph", "parts": [MeshInstance3D], "leaves": [..]}
	var t := 0.0
	var stir := 0.0
	var grow := 1.0
	var dying := false

	func _ready() -> void:
		var dark := FX.mat(Color(0.18, 0.4, 0.18), 0.75)
		var light := FX.mat(Color(0.27, 0.54, 0.24), 0.7)
		var leaf := FX.mat(Color(0.34, 0.66, 0.3), 0.7)
		var bud := FX.mat(Color(1.0, 0.55, 0.78), 0.4, 0.0, 0.3)
		var stick := FX.cyl(1.0, 1.0, 1.0, 7)
		for i in COUNT:
			var ang := TAU * float(i) / float(COUNT) + randf_range(-0.2, 0.2)
			var length := randf_range(3.2, 5.4)
			# 壁や穴にはみ出さない長さにする
			while length > 1.8 and not boss._is_floor(global_position + Vector3(cos(ang), 0.0, sin(ang)) * length):
				length -= 0.6
			var parts: Array = []
			var leaves: Array = []
			var m: StandardMaterial3D = dark if i % 2 == 0 else light
			for k in SEG:
				parts.append(FX.mesh(self, stick, m))
			for k in [4, 8, 11]:
				leaves.append([k, FX.mesh(self, FX.sphere(0.5, 8), leaf)])
			if i % 3 == 0:
				leaves.append([SEG, FX.mesh(self, FX.sphere(0.5, 8), bud)])
			vines.append({"ang": ang, "len": length, "rise": randf_range(0.5, 1.9), "curl": randf_range(-0.9, 0.9), "ph": randf() * TAU, "parts": parts, "leaves": leaves})

	func _point(v: Dictionary, u: float) -> Vector3:
		var ang: float = float(v["ang"]) + float(v["curl"]) * u * u + sin(t * 0.9 + float(v["ph"]) + u * 3.0) * 0.12 * u * (1.0 + stir)
		var r: float = 1.1 + float(v["len"]) * u * grow
		var lift: float = float(v["rise"]) * pow(maxf(0.0, u - 0.45) / 0.55, 2.0) * (1.0 + 0.5 * stir)
		lift *= 1.0 + 0.25 * sin(t * 1.7 + float(v["ph"]))
		var hump := 0.22 * absf(sin(u * 7.0 + float(v["ph"]))) * (1.0 - u)
		return Vector3(cos(ang) * r, 0.1 + (lift + hump) * grow, sin(ang) * r)

	func _process(delta: float) -> void:
		t += delta
		var alive: bool = boss != null and is_instance_valid(boss) and not boss.dead
		if not alive:
			dying = true
		if dying:
			grow = move_toward(grow, 0.0, delta * 0.8)
			if grow <= 0.0:
				queue_free()
				return
		else:
			stir = move_toward(stir, 1.0 if boss.mode != "idle" else 0.0, delta * 1.5)
		for v in vines:
			var pts: Array = []
			for k in SEG + 1:
				pts.append(_point(v, float(k) / float(SEG)))
			for k in SEG:
				var a: Vector3 = pts[k]
				var b: Vector3 = pts[k + 1]
				var d := b - a
				var r := lerpf(0.27, 0.055, float(k) / float(SEG)) * maxf(grow, 0.05)
				var mi: MeshInstance3D = v["parts"][k]
				var q := Quaternion(Vector3.UP, d.normalized())
				mi.transform = Transform3D(Basis(q).scaled_local(Vector3(r, d.length() * 1.15 + 0.01, r)), (a + b) * 0.5)
			for lf in v["leaves"]:
				var k2: int = lf[0]
				var n: MeshInstance3D = lf[1]
				if k2 >= SEG:
					n.transform = Transform3D(Basis().scaled(Vector3.ONE * 0.34 * maxf(grow, 0.05)), pts[SEG])
				else:
					var yaw := float(v["ph"]) + float(k2) * 2.1
					n.transform = Transform3D(Basis(Vector3.UP, yaw).scaled_local(Vector3(0.28, 0.07, 0.62) * maxf(grow, 0.05)), (pts[k2] as Vector3) + Vector3(cos(yaw), 0.12, sin(yaw)) * 0.2)


# ---- 花粉のガス (甘い花粉。しばらくその場に残って、道をふさぐ) ----
#  中にいると催眠。長くいる (SLEEP_AFTER 秒) と、眠ってしまう。ぬけるだけなら催眠ですむ。
class PollenGas extends Node3D:
	const R := 2.0
	const SLEEP_AFTER := 1.2
	var game
	var boss
	var life := 10.0
	var age := 0.0
	var stay := 0.0
	var puffs: Array = []      # {"pos": 床の位置, "node": Node3D, "born": 秒, "ph"}
	var mist: StandardMaterial3D
	var speck: StandardMaterial3D

	func _ready() -> void:
		add_to_group("boss_prop")
		add_to_group("pollen_gas")
		mist = FX.mat(Color(1.0, 0.72, 0.86, 0.09), 1.0, 0.0, 0.0)
		mist.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mist.cull_mode = BaseMaterial3D.CULL_DISABLED
		speck = FX.mat(Color(1.0, 0.88, 0.4, 0.85), 0.5, 0.0, 0.8)
		speck.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	func add_puff(floor_pos: Vector3) -> void:
		var n := Node3D.new()
		add_child(n)
		n.global_position = floor_pos + Vector3(0, 0.9, 0)
		for i in 3:
			var off := Vector3(randf_range(-0.8, 0.8), randf_range(-0.3, 0.6), randf_range(-0.8, 0.8))
			FX.mesh(n, FX.sphere(randf_range(1.0, 1.5), 20), mist, off, Vector3.ZERO, Vector3(1.0, 0.75, 1.0))
		for i in 4:
			FX.mesh(n, FX.sphere(0.06, 6), speck, Vector3(randf_range(-1.5, 1.5), randf_range(-0.6, 1.1), randf_range(-1.5, 1.5)))
		n.scale = Vector3.ONE * 0.1
		puffs.append({"pos": floor_pos, "node": n, "born": age, "ph": randf() * TAU})

	func covers(at: Vector3) -> bool:
		for pf in puffs:
			var c: Vector3 = pf["pos"]
			if age - float(pf["born"]) >= 0.35 and Vector2(at.x - c.x, at.z - c.z).length() < R and at.y > c.y - 1.0 and at.y < c.y + 2.6:
				return true
		return false

	func _process(delta: float) -> void:
		if boss == null or not is_instance_valid(boss) or boss.dead:
			queue_free()
			return
		age += delta
		var fade := clampf((life - age) / 1.5, 0.0, 1.0)
		mist.albedo_color.a = 0.09 * fade
		speck.albedo_color.a = 0.85 * fade
		for pf in puffs:
			var n: Node3D = pf["node"]
			var k := clampf((age - float(pf["born"])) / 0.6, 0.1, 1.0)
			var ph: float = pf["ph"]
			n.scale = Vector3.ONE * k * (1.0 + 0.06 * sin(age * 1.8 + ph))
			n.rotation.y += delta * 0.25
		if age >= life:
			queue_free()
			return
		var p = game.player
		if fade > 0.3 and not p.frozen and covers(p.global_position):
			stay += delta
			p.breathe_pollen(stay >= SLEEP_AFTER)
		else:
			stay = maxf(0.0, stay - delta * 2.0)


# ---- 弾む泡 (床から湧いて、のぼっていく) ----
#  床の輪から泡が顔を出し (Ω) 、ゆらゆらしながら天井のほうへのぼって、はじける (塔の下から湧く泡のように)。
#  落ちてくる・立っているところで触れると跳ね上がる。何度も跳ねると天井の花の高さまで上がり、花のシャボン玉に触れると入ってしまう (plant_boss.gd)。
class BounceBubble extends Node3D:
	const R := 0.75
	var game
	var boss
	var delay := 0.9          # 床から顔を出している時間 (予告)
	var rise_v := 1.8         # のぼる速さ
	var top_y := 7.4          # 床からこの高さで、はじける
	var age := 0.0
	var state := "mark"       # mark / rise
	var cd := 0.0
	var squash := 0.0
	var phase := 0.0
	var mark: MeshInstance3D
	var mark_mat: StandardMaterial3D
	var ball: MeshInstance3D
	var ball_mat: ShaderMaterial
	var tails: Array = []     # 下にゆれて続く小さな泡
	var done := false

	func _ready() -> void:
		add_to_group("boss_prop")
		add_to_group("bounce_bubble")
		phase = randf() * TAU
		mark_mat = FX.mat(Color(1.0, 0.85, 0.35, 0.5), 0.3, 0.0, 1.2)
		mark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mark = FX.mesh(self, FX.torus(R * 0.82, R), mark_mat, Vector3(0, 0.07, 0), Vector3.ZERO, Vector3(1, 0.2, 1))
		var tint := Color(1.0, 0.9, 0.35).lerp(Color(1.0, 0.6, 0.8), randf() * 0.5)
		ball = FX.bubble(R, tint, 0.55, 0.05)
		ball_mat = ball.material_override
		ball_mat.set_shader_parameter("glow", 0.6)
		ball.position.y = -R * 0.8
		ball.scale = Vector3.ONE * 0.45
		add_child(ball)
		# 乗れる目印: てっぺんの金の輪 (アスレチックの跳ねる泡と同じ)
		var gold := FX.mat(Color(1.0, 0.82, 0.4), 0.3, 0.6, 1.2)
		FX.mesh(ball, FX.torus(0.4, 0.46), gold, Vector3(0, 0.7, 0), Vector3.ZERO, Vector3(1.0, 0.35, 1.0))
		for i in 3:
			var tb := FX.bubble(0.17 - 0.035 * float(i), tint, 0.4, 0.04)
			tb.visible = false
			add_child(tb)
			tails.append(tb)

	func ball_center() -> Vector3:
		return ball.global_position

	func _physics_process(delta: float) -> void:
		if done:
			return
		if boss == null or not is_instance_valid(boss) or boss.dead:
			queue_free()
			return
		age += delta
		cd = maxf(0.0, cd - delta)
		if state == "mark":
			var u := clampf(age / delay, 0.0, 1.0)
			mark_mat.albedo_color.a = 0.25 + 0.5 * absf(sin(age * (6.0 + 8.0 * u)))
			ball.position.y = lerpf(-R * 0.8, R * 0.25, u * u)
			ball.scale = Vector3.ONE * lerpf(0.45, 1.0, u)
			if age >= delay:
				state = "rise"
				age = 0.0
				mark.visible = false
				game.sfx.play_at("blub", global_position, -4.0)
			return
		squash = move_toward(squash, 0.0, delta * 4.0)
		var w := 1.0 + squash * 0.25
		ball.scale = Vector3(w, 2.0 - w, w)
		var y := R * 0.25 + rise_v * age
		ball.position = Vector3(sin(age * 2.1 + phase) * 0.35, y, cos(age * 1.7 + phase) * 0.35)
		ball_mat.set_shader_parameter("pulse", squash)
		for i in tails.size():
			var back := 0.5 + 0.42 * float(i)
			var ty := y - R - back * 0.55
			var tn: Node3D = tails[i]
			tn.visible = ty > 0.0
			var at := age - back / rise_v
			tn.position = Vector3(sin(at * 5.0 + phase) * 0.22, ty, cos(at * 4.0 + phase) * 0.22)
		_check_touch()
		if y >= top_y:
			_pop()

	# 体のどこかが触れたら跳ね上がる
	func _check_touch() -> void:
		var p = game.player
		if cd > 0.0 or p.captured or p.frozen or p.swallowed or p.squeeze != null:
			return
		var pp: Vector3 = p.global_position
		var bc: Vector3 = ball.global_position
		var rr := R * ball.scale.x
		if Vector2(pp.x - bc.x, pp.z - bc.z).length() < rr + 0.25 and bc.y + rr > pp.y - 0.1 and bc.y - rr < pp.y + 1.5 * p.size_scale:
			if boss.bounce_player(self):
				cd = 0.8
				squash = 1.0

	func _pop() -> void:
		if done:
			return
		done = true
		FX.pop(game.level, ball.global_position, Color(1.0, 0.85, 0.5), R * 1.0)
		game.sfx.play_at("pop", ball.global_position, -8.0)
		queue_free()

	func pop_now() -> void:
		_pop()


# ---- 壁に咲く花 (シャボン玉を飛ばす) ----
class WallFlower extends Node3D:
	var game
	var boss
	var normal := Vector3.RIGHT   # 壁から部屋のほうへ向く向き
	var kinds: Array = []
	var shots := 6
	var bloom_t := 1.2            # 咲ききるまで (この間は撃たない)
	var gap := 0.55               # 1 発ごとの間
	var age := 0.0
	var fired := 0
	var next_shot := 0.0
	var wilt := false
	var wilt_t := 0.0
	var head: Node3D
	var bud: MeshInstance3D

	func _ready() -> void:
		add_to_group("boss_prop")
		transform = Transform3D(Basis.looking_at(normal, Vector3.UP), position)
		var pink := FX.mat(Color(1.0, 0.55, 0.78), 0.4, 0.0, 0.4)
		var gold := FX.mat(Color(1.0, 0.85, 0.4), 0.4, 0.0, 0.6)
		var green := FX.mat(Color(0.3, 0.6, 0.3), 0.7)
		FX.mesh(self, FX.cyl(0.1, 0.16, 0.7, 8), green, Vector3(0, 0, 0.3), Vector3(PI * 0.5, 0, 0))
		head = Node3D.new()
		add_child(head)
		for i in 9:
			var pv := Node3D.new()
			pv.rotation.z = TAU * float(i) / 9.0
			head.add_child(pv)
			FX.mesh(pv, FX.sphere(0.5, 10), pink, Vector3(0, 0.78, 0), Vector3.ZERO, Vector3(0.4, 0.95, 0.12))
		FX.mesh(head, FX.sphere(0.5, 12), gold, Vector3.ZERO, Vector3.ZERO, Vector3(1.0, 1.0, 0.55))
		head.scale = Vector3.ONE * 0.01
		bud = FX.bubble(0.6, Color(1.0, 0.78, 0.92), 0.4, 0.05)
		bud.position = Vector3(0, 0, -0.8)
		bud.scale = Vector3.ONE * 0.01
		add_child(bud)
		next_shot = gap

	func _process(delta: float) -> void:
		if boss == null or not is_instance_valid(boss) or boss.dead:
			queue_free()
			return
		age += delta
		if wilt:
			wilt_t += delta
			var k := clampf(1.0 - wilt_t / 0.7, 0.01, 1.0)
			head.scale = Vector3.ONE * k
			bud.scale = Vector3.ONE * 0.01
			if wilt_t >= 0.7:
				queue_free()
			return
		var open := clampf(age / bloom_t, 0.0, 1.0)
		var e := 1.0 - pow(1.0 - open, 3.0)
		head.scale = Vector3.ONE * maxf(0.01, e)
		if age < bloom_t:
			bud.scale = Vector3.ONE * maxf(0.01, 0.4 * e)
			return
		next_shot -= delta
		var charge := 1.0 - clampf(next_shot / gap, 0.0, 1.0)
		bud.scale = Vector3.ONE * (0.4 + 0.6 * charge)
		head.rotation.z += delta * 0.6
		if next_shot <= 0.0:
			_fire()
			fired += 1
			next_shot = gap
			if fired >= shots:
				wilt = true

	func _fire() -> void:
		var p = game.player
		var from: Vector3 = bud.global_position
		var goal: Vector3 = p.global_position + Vector3(0, 0.95, 0) + Vector3(p.velocity.x, 0.0, p.velocity.z) * 0.4
		var spread := clampf(2.6 / maxf(from.distance_to(goal), 1.0), 0.04, 0.22)
		var dir := (goal - from).normalized().rotated(Vector3.UP, randf_range(-spread, spread))
		var kind: String = kinds[randi() % kinds.size()] if not kinds.is_empty() else "bind"
		game.level.shoot(kind, from + dir * 0.4, dir * 8.4, 0.55, 8.0, 0.0, 14.0)
		FX.pop(game.level, from, FX.kind_color(kind), 0.45)
		game.sfx.play_at("foam", from, -3.0)


# ---- 根を守るツタ (地面から生えて、根のまわりに立っている。針で 1〜2 回射つと引っこみ、しばらくすると生え直す) ----
class RootGuard extends Node3D:
	const SEG := 12
	const HEIGHT := 2.9
	var game
	var boss
	var guard_root: Node3D        # 守っている根
	var hp := 2
	var hp_max := 2
	var hit_radius := 0.75
	var t := 0.0
	var len_k := 0.0              # 0〜1。生える・引っこむ
	var down_t := 0.0             # 引っこんでいる残りの秒
	var flash := 0.0
	var segs: Array = []
	var leaves: Array = []
	var skin: StandardMaterial3D

	func _ready() -> void:
		add_to_group("target")
		add_to_group("boss_prop")
		add_to_group("guard_vine")
		hp = hp_max
		t = randf() * 10.0
		skin = FX.mat(Color(0.62, 0.9, 0.32), 0.55, 0.0, 0.35)
		var leaf_mat := FX.mat(Color(0.72, 0.95, 0.4), 0.6, 0.0, 0.3)
		for i in SEG:
			segs.append(FX.mesh(self, FX.cyl(1.0, 1.0, 1.0, 8), skin))
		for i in 5:
			leaves.append(FX.mesh(self, FX.sphere(1.0, 8), leaf_mat))
		_draw()

	# 立っている (針をうけとめている)
	func up() -> bool:
		return down_t <= 0.0 and not is_queued_for_deletion()

	func aim_point() -> Vector3:
		return global_position + Vector3(0, 1.3, 0)

	# 根より先にねらう
	func aim_bias() -> float:
		return -2.2

	func _process(delta: float) -> void:
		if boss == null or not is_instance_valid(boss) or boss.dead or guard_root == null or not is_instance_valid(guard_root) or guard_root.dead:
			queue_free()
			return
		t += delta
		flash = maxf(0.0, flash - delta)
		if down_t > 0.0:
			down_t -= delta
			len_k = maxf(0.0, len_k - delta / 0.5)
			if down_t <= 0.0:
				hp = hp_max
				add_to_group("target")
				FX.pop(game.level, global_position + Vector3(0, 0.3, 0), Color(0.7, 1.0, 0.6), 0.7)
				game.sfx.play_at("crack", global_position, -6.0)
		else:
			len_k = minf(1.0, len_k + delta / 0.6)
		_draw()

	func _draw() -> void:
		skin.emission_enabled = true
		skin.emission = Color(0.5, 0.8, 0.25).lerp(Color(1.0, 0.9, 0.6), minf(1.0, flash * 3.0))
		skin.emission_energy_multiplier = 0.3 + flash * 4.0
		# 根のほうへ、先を少しかぶせるように立つ
		var inward := Vector3.ZERO
		if guard_root != null and is_instance_valid(guard_root):
			inward = guard_root.position - position
			inward.y = 0.0
			inward = inward.normalized()
		var side := inward.cross(Vector3.UP)
		var pts: Array = []
		for i in SEG + 1:
			var u := float(i) / float(SEG)
			var sway := side * sin(t * 1.9 + u * 3.2) * 0.34 * u + inward * (u * u * 0.7 + sin(t * 1.3 + u * 2.0) * 0.14 * u)
			pts.append(Vector3(0, HEIGHT * u * len_k, 0) + sway * len_k)
		for i in SEG:
			var u2 := float(i) / float(SEG)
			var thick := lerpf(0.25, 0.1, u2) * (1.0 + flash * 0.6)
			(segs[i] as Node3D).transform = _seg_xf(pts[i], pts[i + 1], thick)
			(segs[i] as Node3D).visible = len_k > 0.02
		for k in leaves.size():
			var idx := clampi(int(float(SEG) * (0.2 + 0.17 * float(k))), 0, SEG - 1)
			var a2: Vector3 = pts[idx]
			var out := side * (1.0 if k % 2 == 0 else -1.0)
			if out.length() < 0.1:
				out = Vector3.RIGHT
			var lf := leaves[k] as Node3D
			lf.transform = Transform3D(Basis.looking_at(out + Vector3.UP * 0.35, Vector3.UP).scaled_local(Vector3(0.17, 0.035, 0.36)), a2 + out * 0.22)
			lf.visible = len_k > 0.5

	static func _seg_xf(a: Vector3, b: Vector3, thick: float) -> Transform3D:
		var d := b - a
		var ln := d.length()
		if ln < 0.0005:
			return Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.0001), a)
		var y := d / ln
		var ref := Vector3.RIGHT if absf(y.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
		var x := ref.cross(y).normalized()
		var z := x.cross(y).normalized()
		return Transform3D(Basis(x * thick, y * ln * 1.05, z * thick), (a + b) * 0.5)

	func on_needle(_dir: Vector3) -> void:
		if not up():
			return
		hp -= 1
		flash = 0.35
		game.sfx.play_at("hit", global_position)
		FX.pop(game.level, aim_point(), Color(0.7, 1.0, 0.6), 0.5)
		if hp <= 0:
			down_t = boss.GUARD_REGROW
			remove_from_group("target")
			game.sfx.play_at("pop", global_position, -2.0)
			boss.on_guard_left(self)


# ---- 花の爆弾 ----
class SeedBomb extends Node3D:
	const BLAST_R := 2.6
	var game
	var boss
	var from := Vector3.ZERO
	var to := Vector3.ZERO
	var flight := 1.0
	var fuse := 1.8           # 芽が出てから、はじけるまで
	var foam_life := 26.0
	var age := 0.0
	var sprouted := false
	var seed_node: MeshInstance3D
	var bud: Node3D
	var ring: MeshInstance3D
	var ring_mat: StandardMaterial3D
	var done := false

	func _ready() -> void:
		add_to_group("boss_prop")
		seed_node = FX.mesh(self, FX.sphere(0.24, 10), FX.mat(Color(0.25, 0.16, 0.12), 0.6), Vector3.ZERO, Vector3.ZERO, Vector3(1.0, 1.35, 1.0))
		seed_node.top_level = true
		seed_node.global_position = from
		ring_mat = FX.mat(Color(1.0, 0.55, 0.78, 0.4), 0.3, 0.0, 1.0)
		ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ring = FX.mesh(self, FX.torus(BLAST_R - 0.15, BLAST_R), ring_mat, Vector3.ZERO, Vector3.ZERO, Vector3(1, 0.15, 1))
		ring.top_level = true
		ring.global_position = to + Vector3(0, 0.08, 0)
		ring.visible = false

	func _process(delta: float) -> void:
		if done:
			return
		if boss == null or not is_instance_valid(boss) or boss.dead:
			queue_free()
			return
		age += delta
		if not sprouted:
			var u := clampf(age / flight, 0.0, 1.0)
			seed_node.global_position = from.lerp(to, u) + Vector3(0, 4.0 * 3.2 * u * (1.0 - u), 0)
			seed_node.rotation += Vector3(4.0, 2.0, 0.0) * delta
			if u >= 1.0:
				_sprout()
			return
		var s := age - flight
		var k := clampf(s / fuse, 0.0, 1.0)
		var beat := 1.0 + 0.1 * sin(age * (8.0 + 14.0 * k))
		bud.scale = Vector3.ONE * lerpf(0.3, 1.25, k) * beat
		ring_mat.albedo_color.a = 0.2 + 0.5 * absf(sin(age * (5.0 + 12.0 * k)))
		if s >= fuse:
			_burst()

	func _sprout() -> void:
		sprouted = true
		seed_node.visible = false
		bud = Node3D.new()
		add_child(bud)
		bud.top_level = true
		bud.global_position = to + Vector3(0, 0.5, 0)
		FX.mesh(bud, FX.cyl(0.07, 0.1, 0.8, 8), FX.mat(Color(0.3, 0.6, 0.3), 0.7), Vector3(0, -0.25, 0))
		var pink := FX.mat(Color(1.0, 0.55, 0.78), 0.4, 0.0, 0.5)
		for i in 6:
			var pv := Node3D.new()
			pv.rotation.y = TAU * float(i) / 6.0
			bud.add_child(pv)
			pv.rotation.x = 0.35
			FX.mesh(pv, FX.sphere(0.4, 10), pink, Vector3(0, 0.35, 0), Vector3.ZERO, Vector3(0.7, 1.2, 0.5))
		ring.visible = true
		game.sfx.play_at("blub", to, -2.0)
		FX.pop(game.level, to + Vector3(0, 0.2, 0), Color(1.0, 0.8, 0.9), 0.5)

	func _burst() -> void:
		if done:
			return
		done = true
		FX.pop(game.level, to + Vector3(0, 0.8, 0), Color(1.0, 0.6, 0.82), 2.0)
		game.sfx.play_at("bigpop", to, 1.0)
		boss.seed_burst(to)
		queue_free()
