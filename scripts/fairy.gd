extends Node3D
# シャボンの妖精: きらきらした小さな妖精。プレイヤーのまわりをふわふわ回りながら、ときどき「泡の輪」を作る。
#  泡の輪: プレイヤーを囲むように色とりどりのシャボン玉が輪になって並び、くるくる回りながらすぼまっていく。
#   輪には1か所だけ切れ目がある。切れ目から抜け出すか、輪の泡を針で割って穴をあける。
#   まん中に取り残されると、輪がきゅっと閉じて大きなシャボン玉に包まれる。
#  針2本で消える。1本目では、きらきらと別の場所へ逃げる。妖精が消えると輪もはじける。

const FX = preload("res://scripts/fx.gd")

const RING_N := 12
const RING_R := 4.6
const WARN_T := 0.9
const CLOSE_T := 2.2
const HOVER := 2.0
const ORBIT_R := 6.5

static var hinted := false

var game
var air := false          # 穴の上も飛んで移動する (部屋づくりで穴の上に置いたとき)
var hp := 2
var hit_radius := 0.6
var state := 0     # 0 漂う, 1 予兆 (杖に泡がふくらむ), 2 輪がすぼまる
var cd := 0.0
var t := 0.0
var bob := 0.0
var flash := 0.0
var awake := false
var orbit := 1.0
var orbit_t := 0.0
var ring_c := Vector3.ZERO
var ring_a := 0.0
var ring_shots: Array = []   # [shot, 番号]
var ring_mark: MeshInstance3D
var ring_mat: StandardMaterial3D
var fig: Node3D
var wings: Array = []
var wand_bub: MeshInstance3D
var dress_mat: StandardMaterial3D
var kinds: Array = []


func _ready() -> void:
	add_to_group("target")
	add_to_group("enemy")
	kinds = game.bubble_kinds("fairy", game.level.def.get("fairy_kinds", ["bind", "sticky", "heavy", "confuse"]))
	fig = Node3D.new()
	fig.position.y = HOVER
	add_child(fig)
	var skin := FX.mat(Color(1.0, 0.92, 0.95), 0.5, 0.0, 0.4)
	dress_mat = FX.mat(Color(1.0, 0.6, 0.85), 0.4, 0.0, 0.8)
	var hair := FX.mat(Color(0.75, 0.9, 1.0), 0.4, 0.0, 0.9)
	FX.mesh(fig, FX.cyl(0.05, 0.22, 0.38, 12), dress_mat, Vector3(0, -0.05, 0))
	FX.mesh(fig, FX.sphere(0.13, 12), skin, Vector3(0, 0.25, 0))
	FX.mesh(fig, FX.sphere(0.145, 12), hair, Vector3(0, 0.29, 0.03), Vector3.ZERO, Vector3(1, 0.9, 1))
	FX.mesh(fig, FX.sphere(0.07, 8), hair, Vector3(0, 0.36, 0.13))
	var eye := FX.mat(Color(0.4, 0.9, 1.0), 0.3, 0.0, 4.0)
	FX.mesh(fig, FX.sphere(0.025, 6), eye, Vector3(0.05, 0.26, -0.12))
	FX.mesh(fig, FX.sphere(0.025, 6), eye, Vector3(-0.05, 0.26, -0.12))
	# シャボン膜の羽 (左右に2枚ずつ)
	for sx in [-1.0, 1.0]:
		var x: float = sx
		for up in [0.0, 1.0]:
			var u: float = up
			var piv := Node3D.new()
			piv.position = Vector3(0.04 * x, 0.12 - u * 0.12, 0.06)
			fig.add_child(piv)
			var wing := FX.bubble(1.0, Color(0.85, 0.95, 1.0), 0.25, 0.02)
			wing.scale = Vector3(0.3 - u * 0.08, 0.2 - u * 0.05, 0.02)
			wing.position = Vector3(0.26 * x, 0.06 - u * 0.04, 0.02)
			wing.rotation.z = (0.4 - u * 0.9) * x
			piv.add_child(wing)
			wings.append([piv, x])
	# 杖の先のシャボン玉
	var wood := FX.mat(Color(1.0, 0.9, 0.6), 0.4, 0.3, 0.6)
	FX.mesh(fig, FX.cyl(0.012, 0.012, 0.32, 5), wood, Vector3(0.18, 0.05, -0.08), Vector3(0.4, 0, -0.3))
	wand_bub = FX.bubble(0.12, Color(1.0, 0.75, 0.95), 0.35, 0.06)
	wand_bub.position = Vector3(0.24, 0.22, -0.16)
	fig.add_child(wand_bub)
	# きらきら (ゆっくり落ちていく小さな泡)
	var sp := CPUParticles3D.new()
	sp.mesh = FX.sphere(0.03, 6)
	sp.material_override = FX.mat(Color(1.0, 0.9, 1.0, 0.8), 0.3, 0.0, 3.0)
	sp.amount = 10
	sp.lifetime = 1.2
	sp.local_coords = false
	sp.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	sp.emission_sphere_radius = 0.25
	sp.direction = Vector3.DOWN
	sp.spread = 40.0
	sp.gravity = Vector3(0, -0.4, 0)
	sp.initial_velocity_min = 0.1
	sp.initial_velocity_max = 0.4
	sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fig.add_child(sp)
	# 床に映る輪の目印 (輪といっしょにすぼまる)
	ring_mat = FX.mat(Color(1.0, 0.7, 0.92, 0.55), 0.3, 0.0, 1.6)
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mark = FX.mesh(self, FX.torus(0.93, 1.0), ring_mat)
	ring_mark.top_level = true
	ring_mark.visible = false
	bob = randf() * 6.0
	cd = randf_range(2.0, 3.5)
	orbit = 1.0 if randf() < 0.5 else -1.0


func aim_point() -> Vector3:
	return global_position + Vector3(0, fig.position.y + 0.15, 0)


func _process(delta: float) -> void:
	bob += delta
	fig.position.y = HOVER + sin(bob * 2.2) * 0.18
	for w in wings:
		(w[0] as Node3D).rotation.y = sin(bob * 30.0) * 0.55 * float(w[1])
	if flash > 0.0:
		flash -= delta
	dress_mat.emission_energy_multiplier = 0.8 + flash * 8.0 + (3.0 if state == 1 else 0.0)
	var lv = game.level
	var p = game.player
	var pp: Vector3 = p.global_position
	var to := pp - global_position
	to.y = 0.0
	var d := to.length()
	if d < 16.0 and not p.frozen and lv.los(aim_point(), pp + Vector3(0, 1.0, 0)):
		awake = true
	elif d > 24.0:
		awake = false
	var n := to / maxf(d, 0.01)
	if awake:
		rotation.y = lerp_angle(rotation.y, atan2(-n.x, -n.z), minf(1.0, delta * 5.0))
	match state:
		0:
			wand_bub.scale = Vector3.ONE * 0.12
			if not awake:
				return
			# プレイヤーのまわりをくるくる回る
			orbit_t -= delta
			if orbit_t <= 0.0:
				orbit_t = randf_range(2.5, 4.5)
				orbit = -orbit
			var move := n.cross(Vector3.UP) * orbit * 2.4 + n * clampf(d - ORBIT_R, -2.0, 2.0) * 1.1
			position = lv.fly(position, move * delta, 0.5) if air else lv.slide(position, move * delta, 0.5)
			position.y = maxf(0.0, lv.floor_h(position))
			cd -= delta
			if cd <= 0.0 and not p.captured and d < 14.0:
				state = 1
				t = WARN_T
				game.sfx.play_at("charge", global_position, -4.0)
		1:
			t -= delta
			wand_bub.scale = Vector3.ONE * lerpf(0.12, 0.4, 1.0 - t / WARN_T)
			if t <= 0.0:
				if p.captured or p.frozen:
					state = 0
					cd = 2.0
				else:
					_open_ring(pp)
					state = 2
					t = CLOSE_T
		2:
			t -= delta
			_update_ring(delta)
			if t <= 0.0:
				_close_ring()
				state = 0
				cd = randf_range(5.0, 6.5)


func _ring_pos(i: int, r: float) -> Vector3:
	var a := ring_a + TAU * i / float(RING_N)
	return ring_c + Vector3(cos(a) * r, 0.95, sin(a) * r)


func _open_ring(pp: Vector3) -> void:
	var lv = game.level
	ring_c = Vector3(pp.x, lv.floor_h(pp), pp.z)
	ring_a = randf() * TAU
	ring_shots.clear()
	var gap := randi() % RING_N
	for i in RING_N:
		# 切れ目 (2つぶん空いている)
		if i == gap or i == (gap + 1) % RING_N:
			continue
		var k: String = kinds[randi() % kinds.size()]
		var s: Node3D = lv.shoot(k, _ring_pos(i, RING_R), Vector3.ZERO, 0.42, CLOSE_T + 1.0, 0.0, 10.0)
		ring_shots.append([s, i])
	ring_mark.visible = true
	_place_mark(RING_R)
	wand_bub.scale = Vector3.ONE * 0.12
	game.sfx.play_at("blub", ring_c, 0.0)
	if not hinted:
		hinted = true
		game.message("シャボンの妖精の「泡の輪」! 輪がすぼまる前に、切れ目から抜け出せ! (輪の泡を針で割って穴をあけてもいい)", 4.0)


func _place_mark(r: float) -> void:
	ring_mark.global_position = ring_c + Vector3(0, 0.05, 0)
	ring_mark.scale = Vector3(r, 0.04, r)
	ring_mark.rotation = Vector3.ZERO


func _update_ring(delta: float) -> void:
	var u := clampf(1.0 - t / CLOSE_T, 0.0, 1.0)
	var r := lerpf(RING_R, 0.4, u)
	ring_a += delta * 0.4
	for e in ring_shots:
		var s = e[0]
		if is_instance_valid(s) and not s.dead:
			s.position = _ring_pos(int(e[1]), r)
	_place_mark(r)
	ring_mat.albedo_color.a = 0.35 + 0.35 * absf(sin(bob * 8.0))


func _close_ring() -> void:
	_break_ring()
	var lv = game.level
	FX.pop(lv, ring_c + Vector3(0, 1.0, 0), Color(1.0, 0.75, 0.95), 1.3)
	game.sfx.play_at("bigpop", ring_c, -2.0)
	var p = game.player
	var pp: Vector3 = p.global_position
	if Vector2(pp.x - ring_c.x, pp.z - ring_c.z).length() < 1.6 and absf(pp.y - ring_c.y) < 2.0 and not p.captured:
		p.capture(13.0, "泡の輪がきゅっと閉じて… まん中でひとつの大きなシャボン玉になって包み込まれた!", {"tint": Color(1.0, 0.75, 0.95)})


func _break_ring() -> void:
	for e in ring_shots:
		var s = e[0]
		if is_instance_valid(s) and not s.dead:
			s.pop(false)
	ring_shots.clear()
	ring_mark.visible = false


func on_needle(_dir: Vector3) -> void:
	hp -= 1
	flash = 0.3
	awake = true
	game.sfx.play_at("hit", global_position)
	var lv = game.level
	if hp <= 0:
		game.stat_kills += 1
		_break_ring()
		FX.pop(lv, aim_point(), Color(1.0, 0.8, 0.95), 0.9)
		game.sfx.play_at("bigpop", global_position, -3.0)
		queue_free()
		return
	# きらきらと別の場所へ逃げる
	var np: Vector3 = lv.random_free_near(position, 2, true, 5.0)
	if np != position:
		FX.pop(lv, aim_point(), Color(1.0, 0.85, 1.0), 0.5)
		position = np
		FX.pop(lv, aim_point(), Color(1.0, 0.85, 1.0), 0.5)
		game.sfx.play_at("warp", global_position, -4.0)
