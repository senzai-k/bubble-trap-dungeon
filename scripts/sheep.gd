extends Node3D
# 泡羊: 泡の綿毛をまとった羊。遠くから、眠気シャボンと催眠シャボンをのんびり飛ばしてくる、面倒な敵。体力は低い。
#  眠気シャボン ("sleepy") を一定時間のうちに何個も受けると、強化された催眠「うとうと催眠」になる (player.add_sleepy)。
#  近づきすぎると、ぽよんぽよんと跳ねて距離をとる。撃たれると、びっくりして少し跳ね飛ぶ。

const FX = preload("res://scripts/fx.gd")

const KEEP_NEAR := 5.0       # これより近いと、さがる
const KEEP_FAR := 9.0        # これより遠いと、近づく
const SIGHT := 18.0

var game
var hp := 2
var hit_radius := 0.8
var cast_t := 1.8
var charging := 0.0
var strafe := 1.0
var strafe_t := 0.0
var flash := 0.0
var hop_t := 0.0
var bob := 0.0
var casts := 0               # 撃った回数 (テスト用)
var fig: Node3D
var head: Node3D
var puff: MeshInstance3D     # 撃つ前に口もとでふくらむ眠気の泡
var wool_mat: StandardMaterial3D
var wool: Array = []


func _ready() -> void:
	add_to_group("target")
	add_to_group("enemy")
	fig = Node3D.new()
	add_child(fig)
	wool_mat = FX.mat(Color(1.0, 0.97, 0.92), 0.9, 0.0, 0.1)
	var dark := FX.mat(Color(0.3, 0.26, 0.36), 0.7)
	var horn := FX.mat(Color(0.95, 0.85, 0.65), 0.5, 0.1, 0.1)
	# 綿毛: ふわふわの塊を重ねる
	var spots := [
		[Vector3(0, 0.78, 0.05), 0.46], [Vector3(0.3, 0.7, 0.2), 0.34], [Vector3(-0.3, 0.7, 0.2), 0.34],
		[Vector3(0.3, 0.72, -0.2), 0.34], [Vector3(-0.3, 0.72, -0.2), 0.34], [Vector3(0, 0.98, 0.25), 0.34],
		[Vector3(0, 1.0, -0.15), 0.32], [Vector3(0.18, 0.5, 0.0), 0.3], [Vector3(-0.18, 0.5, 0.0), 0.3],
	]
	for sp in spots:
		# 体毛は虹色の泡 (中に薄い綿を入れて、もこもこに見せる)
		var rb := FX.kind_bubble("rainbow", sp[1] * 1.08)
		rb.position = sp[0]
		fig.add_child(rb)
		FX.mesh(fig, FX.sphere(sp[1] * 0.55, 10), wool_mat, sp[0])
	# 綿毛の泡 (眠気の色の小さな泡が、まわりをふわふわ漂う)
	for i in 5:
		var a := TAU * i / 5.0
		var b := FX.kind_bubble("sleepy", 0.1 + 0.03 * (i % 3))
		b.position = Vector3(cos(a) * 0.62, 0.7 + 0.18 * sin(a * 2.0), sin(a) * 0.5)
		b.set_meta("a", a)
		fig.add_child(b)
		wool.append(b)
	# 頭 (前 = -Z)
	head = Node3D.new()
	head.position = Vector3(0, 0.95, -0.52)
	fig.add_child(head)
	FX.mesh(head, FX.sphere(0.22, 14), dark, Vector3(0, 0, 0), Vector3.ZERO, Vector3(0.95, 1.05, 1.05))
	FX.mesh(head, FX.sphere(0.2, 12), wool_mat, Vector3(0, 0.16, 0.08))
	for sx in [-1.0, 1.0]:
		# 耳 (横にたれる)
		FX.mesh(head, FX.sphere(0.09, 8), dark, Vector3(0.24 * sx, 0.04, 0.05), Vector3.ZERO, Vector3(1.5, 0.5, 0.8))
		# 巻き角
		FX.mesh(head, FX.torus(0.07, 0.11), horn, Vector3(0.2 * sx, 0.12, 0.0), Vector3(PI * 0.5, 0, 0))
		# とろんとした半目
		var eye := FX.mat(Color(1.0, 0.95, 0.7), 0.3, 0.0, 2.5)
		FX.mesh(head, FX.sphere(0.035, 8), eye, Vector3(0.09 * sx, 0.04, -0.2), Vector3.ZERO, Vector3(1.4, 0.6, 0.6))
	# 足 (4本)
	for lp in [Vector3(0.22, 0.2, -0.22), Vector3(-0.22, 0.2, -0.22), Vector3(0.22, 0.2, 0.28), Vector3(-0.22, 0.2, 0.28)]:
		FX.mesh(fig, FX.cyl(0.06, 0.07, 0.4, 8), dark, lp)
	# 撃つ前の泡
	puff = FX.kind_bubble("sleepy", 1.0)
	puff.visible = false
	head.add_child(puff)
	bob = randf() * 6.0
	cast_t = randf_range(1.2, 2.4)


func aim_point() -> Vector3:
	return global_position + Vector3(0, 0.95, 0)


func _process(delta: float) -> void:
	bob += delta
	# ふわふわ揺れる綿毛の泡
	for n in wool:
		var b: Node3D = n
		if b.has_meta("a"):
			var a: float = float(b.get_meta("a")) + delta * 0.6
			b.set_meta("a", a)
			b.position = Vector3(cos(a) * 0.62, 0.7 + 0.18 * sin(a * 2.0 + bob), sin(a) * 0.5)
	# 跳ねる (ぽよんぽよん)
	hop_t = maxf(0.0, hop_t - delta)
	fig.position.y = absf(sin(bob * 3.0)) * 0.05 + _hop_height()
	fig.scale = Vector3.ONE * (1.0 + sin(bob * 2.0) * 0.015)
	if flash > 0.0:
		flash -= delta
		wool_mat.emission_energy_multiplier = 0.1 + flash * 8.0
	var p = game.player
	var pp: Vector3 = p.global_position
	var to := pp - global_position
	to.y = 0.0
	var d := to.length()
	var sees: bool = d < SIGHT and not p.frozen and game.level.los(aim_point(), pp + Vector3(0, 1, 0))
	if not sees:
		charging = 0.0
		puff.visible = false
		return
	var n := to / maxf(d, 0.01)
	rotation.y = lerp_angle(rotation.y, atan2(-n.x, -n.z), minf(1.0, delta * 5.0))
	strafe_t -= delta
	if strafe_t <= 0.0:
		strafe_t = randf_range(1.8, 3.4)
		strafe = -strafe
	var move := n.cross(Vector3.UP) * strafe * 0.9
	if d < KEEP_NEAR:
		move -= n * 2.6
		if hop_t <= 0.0 and d < KEEP_NEAR - 1.2:
			hop_t = 0.5
			game.sfx.play_at("boing", global_position, -10.0)
	elif d > KEEP_FAR:
		move += n * 1.7
	if charging > 0.0:
		move *= 0.3      # ためている間は、ほとんど動かない
	position = game.level.slide(position, move * delta, 0.6)

	if p.spared() or (p.has_status("doze") and p.onslaught() < 2):
		# 眠った (閉じ込めた) 獲物を、のんびり眺めている
		charging = 0.0
		puff.visible = false
		return
	if charging > 0.0:
		charging -= delta
		puff.visible = true
		var u := clampf(1.0 - charging / 0.8, 0.0, 1.0)
		puff.scale = Vector3.ONE * (0.04 + u * 0.22)
		puff.position = Vector3(0, 0.0, -0.3 - u * 0.2)
		head.rotation.x = -0.3 * u
		if charging <= 0.0:
			puff.visible = false
			head.rotation.x = 0.0
			_cast(pp)
	else:
		cast_t -= delta
		if cast_t <= 0.0:
			charging = 0.8
			game.sfx.play_at("squeak", global_position, -4.0)


func _hop_height() -> float:
	if hop_t <= 0.0:
		return 0.0
	return sin((0.5 - hop_t) / 0.5 * PI) * 0.45


func _cast(pp: Vector3) -> void:
	casts += 1
	cast_t = randf_range(2.4, 3.4)
	var origin := global_position + Vector3(0, 1.0, 0) - global_transform.basis.z * 0.8
	var aim := (pp + Vector3(0, 0.95, 0) - origin).normalized()
	# 泡の種類: 眠気 (ふつう) と催眠。出現率の設定があれば、その泡
	var kinds: Array = game.bubble_kinds("sheep", game.level.def.get("sheep_kinds", ["sleepy", "hypno"]))
	var custom: bool = game.custom_kinds("sheep")
	var lv = game.level
	match randi() % 4:
		0:
			# ゆっくり追ってくる眠気の泡
			lv.shoot(kinds[randi() % kinds.size()] if custom else "sleepy", origin, aim * 3.8, 0.5, 8.0, 1.1, 12.0)
		1, 2:
			# 眠気の泡を 3 つ、扇に (続けて受けると うとうと催眠)
			for a in [-0.3, 0.0, 0.3]:
				var ang: float = a
				var k: String = kinds[randi() % kinds.size()] if custom else "sleepy"
				lv.shoot(k, origin, aim.rotated(Vector3.UP, ang) * 4.8, 0.4, 6.0, 0.0, 12.0)
		3:
			# 催眠シャボンを 1 つ
			lv.shoot(kinds[randi() % kinds.size()] if custom else "hypno", origin, aim * 5.4, 0.45, 6.5, 0.0, 12.0)
	game.sfx.play_at("blub", global_position, -4.0)


func on_needle(_dir: Vector3) -> void:
	hp -= 1
	flash = 0.25
	game.sfx.play_at("hit", global_position)
	if hp <= 0:
		game.add_kill(self)
		FX.pop(game.level, aim_point(), Color(1.0, 0.95, 0.85), 1.1)
		FX.pop(game.level, aim_point() + Vector3(0, 0.3, 0), FX.kind_color("sleepy"), 0.8)
		game.sfx.play_at("bigpop", global_position, -2.0)
		if randf() < 0.15:
			game.level.spawn_pickup("potion", position)
		queue_free()
		return
	# びっくりして、ぽよんと跳ねる
	hop_t = 0.5
	charging = 0.0
	puff.visible = false
	head.rotation.x = 0.0
	cast_t = maxf(cast_t, 1.0)
	game.sfx.play_at("boing", global_position, -6.0)
