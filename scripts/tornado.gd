extends Node3D
# 泡の竜巻: 色とりどりのシャボン玉がうずを巻きながら、部屋の中をさまよう。
#  近くにいるとじわじわ寄ってきて、横向きにぐいぐい吸い寄せる (体は浮かない)。走れば振り切れる。まん中に巻き込まれるとシャボン玉に閉じ込められる。
#  ときどき、まわりに小さな泡をはじき飛ばす。
#  針を4回当てると散ってしまうが、しばらくするとまた元の場所でうずを巻き始める。

const FX = preload("res://scripts/fx.gd")

const PULL_R := 4.6
const CORE_R := 1.0
const SPEED := 2.0
const MAX_HP := 4
const REFORM := 9.0

var game
var hp := MAX_HP
var hit_radius := 1.1
var home := Vector3.ZERO
var goal := Vector3.ZERO
var goal_t := 0.0
var spit_t := 2.0
var spin := 0.0
var t := 0.0
var gone := 0.0
var catch_cd := 0.0
var size_k := 1.0
var fig: Node3D
var balls: Array = []
var seeds: Array = []
var base_mat: StandardMaterial3D
var _kind_list: Array = []
var _kind_rev := -1


func _ready() -> void:
	add_to_group("target")
	home = position
	goal = position
	fig = Node3D.new()
	add_child(fig)
	var kinds := _kinds()
	for i in 22:
		var k: String = kinds[i % kinds.size()]
		var b := FX.kind_bubble(k, 0.2 + 0.12 * randf())
		fig.add_child(b)
		balls.append(b)
		seeds.append({"h": float(i) / 22.0, "ph": randf() * TAU, "sp": randf_range(0.8, 1.3)})
	# 足元の渦
	base_mat = FX.mat(Color(0.75, 0.9, 1.0, 0.35), 0.3, 0.0, 0.6)
	base_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	FX.mesh(fig, FX.torus(0.6, 0.85), base_mat, Vector3(0, 0.05, 0), Vector3.ZERO, Vector3(1, 0.1, 1))
	FX.mesh(fig, FX.torus(1.3, 1.45), base_mat, Vector3(0, 0.04, 0), Vector3.ZERO, Vector3(1, 0.06, 1))


func _kinds() -> Array:
	# 見た目と飛ばす泡で同じ一覧を使い回す (毎回作り直さない)
	if not _kind_list.is_empty() and _kind_rev == game.rates_rev:
		return _kind_list
	var ks: Array = game.level.def.get("debuffs", ["bind"]).duplicate()
	ks.append("capture")
	_kind_list = game.bubble_kinds("tornado", ks)
	_kind_rev = game.rates_rev
	return _kind_list


func aim_point() -> Vector3:
	return global_position + Vector3(0, 1.4, 0)


func _process(delta: float) -> void:
	t += delta
	catch_cd = maxf(0.0, catch_cd - delta)
	if gone > 0.0:
		gone -= delta
		if gone <= 0.0:
			# 元の場所でまたうずを巻き始める
			position = home
			hp = MAX_HP
			fig.visible = true
			size_k = 0.1
			add_to_group("target")
			game.sfx.play_at("wind", global_position, -6.0)
		return
	size_k = move_toward(size_k, 1.0, delta * 0.8)
	spin += delta * 5.0
	for i in balls.size():
		var sd: Dictionary = seeds[i]
		var hk := fposmod(float(sd["h"]) + t * 0.18 * float(sd["sp"]), 1.0)
		var r := (0.35 + hk * 1.25) * size_k
		var a := spin * float(sd["sp"]) + float(sd["ph"])
		var b: Node3D = balls[i]
		b.position = Vector3(cos(a) * r, hk * 3.4 * size_k + 0.15, sin(a) * r)
	fig.rotation.y = -spin * 0.2
	var lv = game.level
	# さまよう: 近くの床の点へゆっくり移動 (穴の上には出ない)
	goal_t -= delta
	var to_goal := goal - position
	to_goal.y = 0.0
	var pl = game.player
	var pd: float = Vector2(pl.global_position.x - position.x, pl.global_position.z - position.z).length()
	if pd < 9.0 and position.distance_to(home) < 10.0 and not pl.captured and pl.pull_immune <= 0.0 and lv.is_ground_cell(lv.cell_of(pl.global_position)) and lv.los(aim_point(), pl.global_position + Vector3(0, 1, 0)):
		# 近くにいるプレイヤーの方へ、じわじわ寄っていく (走れば振り切れる)
		goal = Vector3(pl.global_position.x, position.y, pl.global_position.z)
		goal_t = 0.5
		to_goal = goal - position
		to_goal.y = 0.0
	elif goal_t <= 0.0 or to_goal.length() < 0.5:
		goal_t = randf_range(3.0, 5.0)
		goal = lv.random_free_near(home, 2, false)
	if to_goal.length() > 0.1:
		var mv := to_goal.normalized() * SPEED * delta
		var np: Vector3 = lv.slide(position, mv, 0.9)
		if lv.is_ground_cell(lv.cell_of(np)):
			position = np
		else:
			goal_t = 0.0
	var p = game.player
	if p.frozen or p.captured:
		return
	var rel: Vector3 = global_position - p.global_position
	rel.y = 0.0
	var d := rel.length()
	if absf(p.global_position.y - global_position.y) > 2.5:
		return
	# シャボン玉から抜け出した直後は吸い込まれない (はめ技にならないように)
	var immune: bool = p.pull_immune > 0.0 or p.invuln > 0.0
	# 横向きにぐるりと回りこむように吸い寄せる (体は浮かせない)
	if d < PULL_R * size_k and d > 0.2 and not immune:
		var n := rel / d
		var side := n.cross(Vector3.UP)
		var k := 1.0 - d / (PULL_R * size_k)
		p.push((n * 4.2 + side * 2.0) * k * size_k)
	if d < CORE_R * size_k and catch_cd <= 0.0 and not immune:
		catch_cd = 3.0
		p.capture(14.0, "泡の竜巻に巻き込まれた! ぐるぐる回されて… シャボン玉に閉じ込められた!")
		game.sfx.play_at("foam", global_position, 0.0)
	# ときどき小さな泡をはじき飛ばす
	spit_t -= delta
	if spit_t <= 0.0:
		spit_t = randf_range(1.6, 2.4)
		if d < 14.0:
			var ks := _kinds()
			var a0 := randf() * TAU
			for i in 3:
				var a := a0 + TAU * i / 3.0
				var dir := Vector3(cos(a), 0, sin(a))
				lv.shoot(ks[randi() % ks.size()], global_position + dir * 1.5 + Vector3(0, 1.0 + i * 0.5, 0), dir * 5.0 + dir.cross(Vector3.UP) * 2.0, 0.32, 2.6, 0.0, 10.0)


func on_needle(_dir: Vector3) -> void:
	if gone > 0.0:
		return
	hp -= 1
	size_k = maxf(0.4, size_k - 0.18)
	FX.pop(game.level, aim_point(), Color(0.8, 0.95, 1.0), 0.5)
	game.sfx.play_at("pop", global_position, -2.0)
	if hp <= 0:
		gone = REFORM
		fig.visible = false
		remove_from_group("target")
		game.stat_kills += 1
		for i in 6:
			FX.pop(game.level, global_position + Vector3(randf_range(-1, 1), randf_range(0.3, 3.0), randf_range(-1, 1)), FX.kind_color(_kinds()[i % _kinds().size()]), 0.6)
		game.sfx.play_at("bigpop", global_position, -2.0)
		game.message("泡の竜巻が散った! …でも、しばらくするとまた渦を巻きそうだ。", 2.5)
