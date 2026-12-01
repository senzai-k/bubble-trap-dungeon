extends Node3D
# 泡コウモリ: 天井にぶら下がって待ち、近づくと急降下してシャボン玉をぶつけてくる。
# 体当たりのあとは天井へ戻る。針1本で落ちる。

const FX = preload("res://scripts/fx.gd")

var game
var air := false          # 穴の上に置いたとき: ぶら下がる場所を変えない
var home := Vector3.ZERO
var hp := 1
var hit_radius := 0.6
var state := 0     # 0 ぶら下がり, 1 急降下, 2 戻る
var cd := 0.0
var t := 0.0
var hang := Vector3.ZERO
var from := Vector3.ZERO
var to := Vector3.ZERO
var hit := false
var kind := "bind"
var body: Node3D
var wing_l: Node3D
var wing_r: Node3D
var flap := 0.0


func _ready() -> void:
	add_to_group("target")
	add_to_group("enemy")
	var kinds: Array = game.bubble_kinds("bat", game.level.def.get("bat_kinds", ["bind", "heavy"]))
	kind = kinds[randi() % kinds.size()]
	var lv = game.level
	hang = Vector3(position.x, lv.ceil_h(lv.cell_of(position)) - 0.55, position.z)
	position = hang
	home = hang
	body = Node3D.new()
	add_child(body)
	var fur := FX.mat(Color(0.22, 0.14, 0.3), 0.8)
	var membrane := FX.mat(Color(0.35, 0.2, 0.45, 0.85), 0.7)
	membrane.cull_mode = BaseMaterial3D.CULL_DISABLED
	FX.mesh(body, FX.sphere(0.28, 12), fur, Vector3.ZERO, Vector3.ZERO, Vector3(1, 1.15, 1))
	FX.mesh(body, FX.sphere(0.06, 8), FX.mat(Color(1.0, 0.85, 0.3), 0.3, 0.0, 3.0), Vector3(0.1, 0.05, -0.24))
	FX.mesh(body, FX.sphere(0.06, 8), FX.mat(Color(1.0, 0.85, 0.3), 0.3, 0.0, 3.0), Vector3(-0.1, 0.05, -0.24))
	for sx in [-1.0, 1.0]:
		var x: float = sx
		FX.mesh(body, FX.cyl(0.0, 0.07, 0.2, 6), fur, Vector3(0.12 * x, 0.3, 0))
	wing_l = _wing(-1.0, membrane)
	wing_r = _wing(1.0, membrane)
	# 口にくわえたシャボン玉
	var b := FX.kind_bubble(kind, 0.16)
	b.position = Vector3(0, -0.2, -0.25)
	body.add_child(b)
	cd = randf_range(0.5, 1.5)


func _wing(x: float, m: Material) -> Node3D:
	var piv := Node3D.new()
	piv.position = Vector3(0.2 * x, 0.05, 0)
	body.add_child(piv)
	FX.mesh(piv, FX.box(Vector3(0.75, 0.03, 0.4)), m, Vector3(0.38 * x, 0, 0))
	return piv


func aim_point() -> Vector3:
	return global_position


func _process(delta: float) -> void:
	var p = game.player
	var pp: Vector3 = p.global_position
	cd = maxf(0.0, cd - delta)
	match state:
		0:
			# 逆さまにぶら下がって、羽をたたんでいる
			body.rotation.z = PI
			wing_l.rotation.z = 1.2
			wing_r.rotation.z = -1.2
			var flat := Vector2(pp.x - position.x, pp.z - position.z).length()
			if cd <= 0.0 and flat < 8.0 and not p.captured and not p.frozen and game.level.los(global_position, pp + Vector3(0, 1, 0)):
				state = 1
				t = 0.0
				hit = false
				from = global_position
				to = pp + Vector3(0, 1.0, 0) + (pp - from).normalized() * 2.0
				to.y = 1.0
				game.sfx.play_at("flap", global_position, 2.0)
		1:
			t += delta / 0.75
			body.rotation.z = 0.0
			flap += delta * 30.0
			var u := clampf(t, 0.0, 1.0)
			var pos := from.lerp(to, u)
			pos.y = lerpf(from.y, to.y, sin(u * PI * 0.5))
			position = pos
			if not hit and global_position.distance_to(pp + Vector3(0, 1.0, 0)) < 1.0:
				hit = true
				p.hit_by_bubble(kind, 11.0, (to - from).normalized())
			if t >= 1.0:
				state = 2
				t = 0.0
				from = global_position
				if air:
					hang = home
				else:
					var nh: Vector3 = game.level.random_free_near(global_position, 2, true)
					hang = Vector3(nh.x, game.level.ceil_h(game.level.cell_of(nh)) - 0.55, nh.z)
		2:
			t += delta / 1.0
			flap += delta * 24.0
			position = from.lerp(hang, clampf(t, 0.0, 1.0))
			if t >= 1.0:
				state = 0
				cd = randf_range(1.8, 3.0)
	var f := sin(flap) * 0.9 if state != 0 else 0.0
	if state != 0:
		wing_l.rotation.z = f
		wing_r.rotation.z = -f
		var mv := pp - global_position
		rotation.y = atan2(-mv.x, -mv.z)


func on_needle(_dir: Vector3) -> void:
	hp -= 1
	game.sfx.play_at("hit", global_position)
	if hp <= 0:
		game.stat_kills += 1
		FX.pop(game.level, global_position, FX.kind_color(kind), 0.6)
		game.sfx.play_at("pop", global_position)
		queue_free()
