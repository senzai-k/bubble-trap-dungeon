extends Node3D
# 泡スライム: 跳ねて近づき、触れると手足に拘束の泡をくっつける

const FX = preload("res://scripts/fx.gd")

var game
var kind := "bind"
var hp := 2
var hit_radius := 0.65
var vel := Vector3.ZERO
var hop_t := 0.0
var cooldown := 0.0
var wander_dir := Vector3.ZERO
var wander_t := 0.0
var awake := false
var flash := 0.0
var body: Node3D
var jelly_mat: StandardMaterial3D
var ring_slot := Vector3.INF     # スライム包囲で取り囲むときの持ち場 (slime_ring.gd。INF は包囲していない)


func _ready() -> void:
	add_to_group("target")
	add_to_group("enemy")
	add_to_group("slime")
	body = Node3D.new()
	add_child(body)
	# 色つきスライム: 体の色の泡の効果をうつしてくる
	var base := Color(0.35, 0.85, 1.0) if kind == "bind" else FX.kind_color(kind)
	jelly_mat = FX.mat(Color(base.r, base.g, base.b, 0.7), 0.1, 0.0, 0.35)
	FX.mesh(body, FX.sphere(0.55, 16), jelly_mat, Vector3(0, 0.44, 0), Vector3.ZERO, Vector3(1, 0.8, 1))
	var shell := FX.bubble(0.64, base.lerp(Color.WHITE, 0.3), 0.3, 0.07)
	shell.position = Vector3(0, 0.46, 0)
	shell.scale = Vector3(0.64, 0.54, 0.64)
	body.add_child(shell)
	var white := FX.mat(Color(1, 1, 1), 0.3, 0.0, 0.6)
	var black := FX.mat(Color(0.05, 0.05, 0.1), 0.3)
	for sx in [-1.0, 1.0]:
		var x: float = sx
		FX.mesh(body, FX.sphere(0.11, 10), white, Vector3(0.2 * x, 0.56, -0.42))
		FX.mesh(body, FX.sphere(0.055, 8), black, Vector3(0.2 * x, 0.56, -0.51))
	for i in 3:
		var b := FX.bubble(randf_range(0.08, 0.14), Color(0.8, 1.0, 1.0), 0.3, 0.05)
		b.position = Vector3(randf_range(-0.25, 0.25), randf_range(0.25, 0.6), randf_range(-0.2, 0.25))
		body.add_child(b)
	hop_t = randf() * 3.0


func aim_point() -> Vector3:
	return global_position + Vector3(0, 0.5, 0)


func _process(delta: float) -> void:
	var p = game.player
	var pp: Vector3 = p.global_position
	var to := pp - global_position
	to.y = 0.0
	var d := to.length()
	cooldown = maxf(0.0, cooldown - delta)
	var move := Vector3.ZERO
	var chasing := false
	var ringing := ring_slot != Vector3.INF
	if ringing:
		# 取り囲む: 体当たりはせず、持ち場へ回りこんで、プレイヤーのほうを向く
		var go := ring_slot - position
		go.y = 0.0
		move = go.limit_length(1.0) * 5.5
		if d > 0.1:
			rotation.y = lerp_angle(rotation.y, atan2(-to.x, -to.z), minf(1.0, delta * 8.0))
	elif not p.captured and not p.frozen and d < 14.0:
		if awake or game.level.los(aim_point(), pp + Vector3(0, 1, 0)):
			awake = true
			chasing = true
	else:
		awake = false
	if chasing:
		var n := to / maxf(d, 0.01)
		move = n * 3.4 if cooldown <= 0.0 else -n * 1.4
		rotation.y = lerp_angle(rotation.y, atan2(-n.x, -n.z), minf(1.0, delta * 8.0))
	if not chasing and not ringing:
		wander_t -= delta
		if wander_t <= 0.0:
			wander_t = randf_range(1.5, 3.5)
			var a := randf() * TAU
			wander_dir = Vector3(cos(a), 0, sin(a)) * (0.9 if randf() < 0.7 else 0.0)
		move = wander_dir
		if move.length() > 0.1:
			rotation.y = lerp_angle(rotation.y, atan2(-move.x, -move.z), minf(1.0, delta * 4.0))
	vel = vel.lerp(move, minf(1.0, delta * (7.0 if ringing else 4.0)))
	position = game.level.slide(position, vel * delta, 0.55)

	# ぴょんぴょん跳ねる
	hop_t += delta * (7.0 if vel.length() > 0.4 else 2.5)
	var hop := absf(sin(hop_t))
	body.position.y = hop * (0.45 if vel.length() > 0.4 else 0.06)
	var sq := cos(hop_t * 2.0) * 0.12
	body.scale = Vector3(1.0 + sq, 1.0 - sq, 1.0 + sq)
	if flash > 0.0:
		flash -= delta
		jelly_mat.emission_energy_multiplier = 0.35 + flash * 12.0

	if chasing and cooldown <= 0.0 and d < 1.1 and absf(pp.y - position.y) < 1.3:
		cooldown = 1.7
		vel = -to.normalized() * 6.0
		if p.invuln <= 0.0:
			if kind == "bind":
				p.add_bind(1, "泡スライムがまとわりつき、手足に泡がくっついた!")
			else:
				p.hit_by_bubble(kind, 12.0, to.normalized())


func on_needle(dir: Vector3) -> void:
	hp -= 1
	flash = 0.25
	vel += Vector3(dir.x, 0, dir.z) * 5.0
	awake = true
	game.sfx.play_at("hit", global_position)
	if hp <= 0:
		game.stat_kills += 1
		FX.pop(game.level, aim_point(), Color(0.5, 0.9, 1.0) if kind == "bind" else FX.kind_color(kind), 0.8)
		game.sfx.play_at("bigpop", global_position, -3.0)
		if randf() < 0.07 and not is_in_group("summoned"):
			game.level.spawn_pickup("potion", position)
		queue_free()
