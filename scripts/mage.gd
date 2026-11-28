extends Node3D
# シャボン魔導士: 距離を取りながら追尾シャボン玉やデバフ泡を放つ。撃たれると瞬間移動。

const FX = preload("res://scripts/fx.gd")

var game
var hp := 3
var hit_radius := 0.75
var cast_t := 1.6
var charging := 0.0
var bob := 0.0
var strafe := 1.0
var strafe_t := 0.0
var flash := 0.0
var fig: Node3D
var wand_bub: MeshInstance3D
var robe_mat: StandardMaterial3D


func _ready() -> void:
	add_to_group("target")
	add_to_group("enemy")
	fig = Node3D.new()
	add_child(fig)
	robe_mat = FX.mat(Color(0.45, 0.25, 0.7), 0.7, 0.0, 0.15)
	var trim := FX.mat(Color(1.0, 0.75, 0.9), 0.4, 0.2, 0.6)
	var skin := FX.mat(Color(0.9, 0.85, 0.95), 0.6)
	FX.mesh(fig, FX.cyl(0.14, 0.52, 1.25, 14), robe_mat, Vector3(0, 0.62, 0))
	FX.mesh(fig, FX.torus(0.42, 0.54), trim, Vector3(0, 0.04, 0), Vector3.ZERO, Vector3(1, 0.5, 1))
	FX.mesh(fig, FX.sphere(0.22, 14), skin, Vector3(0, 1.4, 0))
	FX.mesh(fig, FX.cyl(0.52, 0.52, 0.04, 16), robe_mat, Vector3(0, 1.55, 0))
	FX.mesh(fig, FX.cyl(0.0, 0.3, 0.65, 14), robe_mat, Vector3(0, 1.88, 0))
	var eye := FX.mat(Color(1.0, 0.5, 0.9), 0.3, 0.0, 4.0)
	FX.mesh(fig, FX.sphere(0.04, 8), eye, Vector3(0.08, 1.42, -0.2))
	FX.mesh(fig, FX.sphere(0.04, 8), eye, Vector3(-0.08, 1.42, -0.2))
	# シャボン玉の杖 (輪っか)
	var wood := FX.mat(Color(0.8, 0.7, 0.5), 0.5)
	FX.mesh(fig, FX.cyl(0.03, 0.03, 1.1, 6), wood, Vector3(0.48, 1.0, -0.25))
	FX.mesh(fig, FX.torus(0.15, 0.2), trim, Vector3(0.48, 1.72, -0.25), Vector3(PI * 0.5, 0, 0))
	wand_bub = FX.bubble(0.3, Color(1.0, 0.8, 1.0), 0.3, 0.08)
	wand_bub.position = Vector3(0.48, 1.72, -0.5)
	wand_bub.visible = false
	fig.add_child(wand_bub)
	bob = randf() * 6.0
	cast_t = randf_range(1.2, 2.4)


func aim_point() -> Vector3:
	return global_position + Vector3(0, 1.3, 0)


func _process(delta: float) -> void:
	bob += delta
	fig.position.y = 0.4 + sin(bob * 2.0) * 0.12
	if flash > 0.0:
		flash -= delta
		robe_mat.emission_energy_multiplier = 0.15 + flash * 10.0
	var p = game.player
	var pp: Vector3 = p.global_position
	var to := pp - global_position
	to.y = 0.0
	var d := to.length()
	var sees: bool = d < 18.0 and not p.frozen and game.level.los(aim_point(), pp + Vector3(0, 1, 0))
	if not sees:
		charging = 0.0
		wand_bub.visible = false
		return
	var n := to / maxf(d, 0.01)
	rotation.y = lerp_angle(rotation.y, atan2(-n.x, -n.z), minf(1.0, delta * 6.0))
	strafe_t -= delta
	if strafe_t <= 0.0:
		strafe_t = randf_range(1.5, 3.0)
		strafe = -strafe
	var move := n.cross(Vector3.UP) * strafe * 1.3
	if d < 6.0:
		move -= n * 2.3
	elif d > 11.0:
		move += n * 2.3
	position = game.level.slide(position, move * delta, 0.6)

	if p.captured:
		# 閉じ込めた獲物を眺めている
		charging = 0.0
		wand_bub.visible = false
		return
	if charging > 0.0:
		charging -= delta
		wand_bub.visible = true
		wand_bub.scale = Vector3.ONE * (0.1 + (0.7 - charging) * 0.6)
		if charging <= 0.0:
			wand_bub.visible = false
			_cast(pp)
	else:
		cast_t -= delta
		if cast_t <= 0.0:
			charging = 0.7
			game.sfx.play_at("blub", global_position, -3.0)


func _cast(pp: Vector3) -> void:
	cast_t = randf_range(2.2, 3.2)
	var origin := global_position + Vector3(0, 1.7, 0) - global_transform.basis.z * 0.7
	var aim := (pp + Vector3(0, 0.95, 0) - origin).normalized()
	var kinds: Array = game.bubble_kinds("mage", game.level.def.get("debuffs", ["heavy"]))
	# 出現率で泡を指定しているときは、どの撃ち方もその泡を使う
	var custom: bool = game.custom_kinds("mage")
	var lv = game.level
	match randi() % 3:
		0:
			lv.shoot(kinds[randi() % kinds.size()] if custom else "capture", origin, aim * 3.7, 0.75, 7.5, 1.7, 16.0)
		1:
			for a in [-0.32, 0.0, 0.32]:
				var ang: float = a
				var k: String = kinds[randi() % kinds.size()]
				lv.shoot(k, origin, aim.rotated(Vector3.UP, ang) * 7.5, 0.42, 5.0, 0.0, 12.0)
		2:
			lv.shoot(kinds[randi() % kinds.size()] if custom else "bind", origin, aim.rotated(Vector3.UP, 0.08) * 9.0, 0.4, 4.0, 0.0, 12.0)
			lv.shoot(kinds[randi() % kinds.size()] if custom else "bind", origin, aim.rotated(Vector3.UP, -0.08) * 6.5, 0.4, 5.0, 0.0, 12.0)
	game.sfx.play_at("warp", global_position, -6.0)


func on_needle(_dir: Vector3) -> void:
	hp -= 1
	flash = 0.25
	game.sfx.play_at("hit", global_position)
	if hp <= 0:
		game.stat_kills += 1
		FX.pop(game.level, aim_point(), Color(0.8, 0.5, 1.0), 1.1)
		game.sfx.play_at("bigpop", global_position, -2.0)
		if randf() < 0.15:
			game.level.spawn_pickup("potion", position)
		queue_free()
		return
	# 泡とともに瞬間移動
	var np: Vector3 = game.level.random_free_near(position, 3, true, 5.0)
	if np != position:
		FX.pop(game.level, aim_point(), Color(0.8, 0.5, 1.0), 0.8)
		position = np
		FX.pop(game.level, aim_point(), Color(0.8, 0.5, 1.0), 0.8)
		game.sfx.play_at("warp", global_position)
		charging = 0.0
		cast_t = maxf(cast_t, 1.0)
