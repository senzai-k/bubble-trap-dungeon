extends Node3D
# 泡吹き蟹: 横歩きで間合いを取り、口から色とりどりの泡を扇状に吹きかけてくる。
# 近づくとハサミで泡をくっつけてくる。

const FX = preload("res://scripts/fx.gd")

var game
var small := false
var hp := 3
var hit_radius := 0.8
var cast_t := 2.0
var charging := 0.0
var shots := 0
var strafe := 1.0
var strafe_t := 0.0
var awake := false
var flash := 0.0
var pinch_cd := 0.0
var walk := 0.0
var fig: Node3D
var shell_mat: StandardMaterial3D
var claw_l: Node3D
var claw_r: Node3D
var legs: Array = []
var foam: MeshInstance3D


func _ready() -> void:
	add_to_group("target")
	add_to_group("enemy")
	if small:
		hp = 2
	elif game.floor_index >= 3:
		hp = 4
	fig = Node3D.new()
	fig.scale = Vector3.ONE * (0.7 if small else 1.0)
	add_child(fig)
	shell_mat = FX.mat(Color(1.0, 0.42, 0.25), 0.5, 0.1, 0.15)
	var belly := FX.mat(Color(1.0, 0.85, 0.7), 0.6)
	var black := FX.mat(Color(0.05, 0.05, 0.1), 0.3)
	var white := FX.mat(Color(1, 1, 1), 0.3, 0.0, 0.5)
	FX.mesh(fig, FX.sphere(0.62, 18), shell_mat, Vector3(0, 0.62, 0), Vector3.ZERO, Vector3(1.25, 0.6, 1.0))
	FX.mesh(fig, FX.sphere(0.55, 14), belly, Vector3(0, 0.5, 0), Vector3.ZERO, Vector3(1.15, 0.45, 0.9))
	# 甲羅の斑点
	for i in 4:
		var a := TAU * i / 4.0 + 0.4
		FX.mesh(fig, FX.sphere(0.09, 8), FX.mat(Color(1.0, 0.7, 0.4), 0.5), Vector3(cos(a) * 0.38, 0.95, sin(a) * 0.3))
	for sx in [-1.0, 1.0]:
		var x: float = sx
		FX.mesh(fig, FX.cyl(0.035, 0.035, 0.35, 6), shell_mat, Vector3(0.2 * x, 1.05, -0.4))
		FX.mesh(fig, FX.sphere(0.1, 10), white, Vector3(0.2 * x, 1.25, -0.42))
		FX.mesh(fig, FX.sphere(0.05, 8), black, Vector3(0.2 * x, 1.27, -0.5))
		for i in 3:
			var leg := Node3D.new()
			leg.position = Vector3(0.6 * x, 0.45, -0.25 + i * 0.25)
			fig.add_child(leg)
			FX.mesh(leg, FX.capsule(0.05, 0.6), shell_mat, Vector3(0.22 * x, -0.15, 0), Vector3(0, 0, -0.9 * x))
			legs.append(leg)
	claw_l = _claw(-1.0)
	claw_r = _claw(1.0)
	foam = FX.bubble(0.18, Color(0.9, 0.95, 1.0), 0.3, 0.08)
	foam.position = Vector3(0, 0.75, -0.62)
	foam.visible = false
	fig.add_child(foam)
	cast_t = randf_range(1.5, 2.8)


func _claw(x: float) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = Vector3(0.62 * x, 0.65, -0.35)
	fig.add_child(pivot)
	FX.mesh(pivot, FX.capsule(0.07, 0.5), shell_mat, Vector3(0.12 * x, 0.05, -0.18), Vector3(-1.0, 0, 0.6 * x))
	FX.mesh(pivot, FX.sphere(0.2, 12), shell_mat, Vector3(0.22 * x, 0.15, -0.48), Vector3.ZERO, Vector3(0.8, 1.0, 1.3))
	FX.mesh(pivot, FX.sphere(0.09, 8), shell_mat, Vector3(0.3 * x, 0.25, -0.68), Vector3.ZERO, Vector3(0.6, 0.6, 1.4))
	return pivot


func aim_point() -> Vector3:
	return global_position + Vector3(0, 0.7 * fig.scale.x, 0)


func _process(delta: float) -> void:
	if flash > 0.0:
		flash -= delta
		shell_mat.emission_energy_multiplier = 0.15 + flash * 12.0
	pinch_cd = maxf(0.0, pinch_cd - delta)
	# 足元の床が崩れたら泡だまりへ落ちる
	var lv = game.level
	if lv.ch(lv.cell_of(global_position)) == "t" and not lv.is_ground_cell(lv.cell_of(global_position)):
		FX.pop(lv, aim_point(), Color(1.0, 0.55, 0.35), 0.8)
		game.sfx.play_at("pop", global_position)
		queue_free()
		return
	var p = game.player
	var pp: Vector3 = p.global_position
	var to := pp - global_position
	to.y = 0.0
	var d := to.length()
	var sees: bool = d < 16.0 and not p.frozen and game.level.los(aim_point(), pp + Vector3(0, 1, 0))
	if sees:
		awake = true
	elif d > 20.0:
		awake = false
	var move := Vector3.ZERO
	if awake and d > 0.1:
		var n := to / d
		rotation.y = lerp_angle(rotation.y, atan2(-n.x, -n.z), minf(1.0, delta * 5.0))
		strafe_t -= delta
		if strafe_t <= 0.0:
			strafe_t = randf_range(1.2, 2.6)
			strafe = -strafe
		# 横歩き
		move = n.cross(Vector3.UP) * strafe * 2.4
		if d < 4.5:
			move -= n * 1.6
		elif d > 9.0:
			move += n * 2.0
		if charging > 0.0:
			move *= 0.2
	position = game.level.slide(position, move * delta, 0.6)
	walk += delta * (12.0 if move.length() > 0.3 else 2.0)
	for i in legs.size():
		var leg: Node3D = legs[i]
		leg.rotation.y = sin(walk + i * 1.7) * 0.35
	fig.position.y = absf(sin(walk * 0.5)) * 0.04

	# ハサミ
	if awake and d < 1.6 and pinch_cd <= 0.0 and not p.captured and absf(pp.y - position.y) < 1.4:
		pinch_cd = 1.8
		claw_l.rotation.x = -0.8
		claw_r.rotation.x = -0.8
		game.sfx.play_at("snip", global_position)
		if p.invuln <= 0.0:
			if game.custom_kinds("crab"):
				var ks: Array = game.bubble_kinds("crab", ["bind"])
				p.hit_by_bubble(ks[randi() % ks.size()], 10.0, to.normalized())
			else:
				p.add_bind(1, "蟹のハサミで泡を手足に塗りつけられた!")
			p.knock(to.normalized() * 6.0 + Vector3(0, 2.0, 0), 0.25)
	var cl: float = -1.2 if charging > 0.0 else 0.0
	claw_l.rotation.x = lerpf(claw_l.rotation.x, cl, minf(1.0, delta * 8.0))
	claw_r.rotation.x = lerpf(claw_r.rotation.x, cl, minf(1.0, delta * 8.0))

	if not awake or p.captured:
		charging = 0.0
		foam.visible = false
		return
	if charging > 0.0:
		charging -= delta
		foam.visible = true
		foam.scale = Vector3.ONE * (0.1 + (0.7 - charging) * 0.35) * (1.0 + 0.2 * sin(charging * 40.0))
		if charging <= 0.0:
			foam.visible = false
			_blow(pp)
	else:
		cast_t -= delta
		if cast_t <= 0.0 and sees:
			charging = 0.7
			game.sfx.play_at("blub", global_position, -2.0)


func _blow(pp: Vector3) -> void:
	shots += 1
	cast_t = randf_range(2.4, 3.4)
	var origin := global_position + Vector3(0, 0.8 * fig.scale.x, 0) - global_transform.basis.z * 0.8
	var aim := pp + Vector3(0, 0.9, 0) - origin
	aim.y *= 0.3
	aim = aim.normalized()
	var kinds: Array = game.bubble_kinds("crab", game.level.def.get("crab_kinds", ["bind", "heavy"]))
	if shots % 3 == 0:
		# 泡の連射
		for i in 7:
			var k: String = kinds[randi() % kinds.size()]
			var delay := i * 0.11
			get_tree().create_timer(delay, false).timeout.connect(func() -> void:
				if is_instance_valid(self) and is_inside_tree():
					game.level.shoot(k, origin, aim.rotated(Vector3.UP, randf_range(-0.12, 0.12)) * 8.5, 0.3, 4.0, 0.0, 10.0))
	else:
		var n := 6 if not small else 4
		for i in n:
			var ang := (float(i) / float(n - 1) - 0.5) * 1.1
			var k: String = kinds[randi() % kinds.size()]
			game.level.shoot(k, origin, aim.rotated(Vector3.UP, ang) * randf_range(5.5, 7.0), 0.32, 4.0, 0.0, 10.0)
	game.sfx.play_at("foam", global_position)


func on_needle(dir: Vector3) -> void:
	hp -= 1
	flash = 0.25
	awake = true
	game.sfx.play_at("hit", global_position)
	position = game.level.slide(position, Vector3(dir.x, 0, dir.z) * 0.5, 0.6)
	if hp <= 0:
		game.stat_kills += 1
		FX.pop(game.level, aim_point(), Color(1.0, 0.55, 0.35), 0.9)
		for i in 4:
			FX.pop(game.level, aim_point() + Vector3(randf_range(-0.6, 0.6), randf_range(0, 0.6), randf_range(-0.6, 0.6)), FX.kind_color(FX.EFFECT_KINDS[randi() % FX.EFFECT_KINDS.size()]), 0.3)
		game.sfx.play_at("bigpop", global_position, -2.0)
		if randf() < 0.1 and not small and not is_in_group("summoned"):
			game.level.spawn_pickup("potion", position)
		queue_free()
