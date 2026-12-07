extends Node3D
# アルラウネ (plant_boss.gd) の「根」。広間の隅から生えるこぶ。本体の色 (緑・桃色) とは違う、赤紫の根。
#  針で壊せる。生えている間、本体は根に守られていて、針が効かない。ぜんぶ壊すと本体がむき出しになる。
#  本体のダメージが増えるほど、同時に生える根の数が増える (最大は 4 隅)。

const FX = preload("res://scripts/fx.gd")

const ROOT_HP := 2
const RISE_T := 0.9

var game
var boss
var hp := ROOT_HP
var max_hp := ROOT_HP
var hit_radius := 1.0
var dead := false
var age := 0.0
var flash := 0.0
var body: Node3D
var core_mat: StandardMaterial3D
var skin_mat: StandardMaterial3D
var knots: Array = []


func _ready() -> void:
	add_to_group("target")
	add_to_group("boss_prop")
	add_to_group("plant_root")
	body = Node3D.new()
	add_child(body)
	skin_mat = FX.mat(Color(0.5, 0.16, 0.42), 0.5, 0.1, 0.12)
	core_mat = FX.mat(Color(1.0, 0.35, 0.7), 0.3, 0.0, 1.0)
	# 太い根のこぶ (うねりながら立ち上がる)
	for i in 5:
		var a := TAU * float(i) / 5.0 + 0.3
		var arm := Node3D.new()
		arm.rotation.y = a
		body.add_child(arm)
		for j in 5:
			var u := float(j) / 4.0
			var seg := FX.mesh(arm, FX.sphere(0.5 - 0.28 * u, 12), skin_mat, Vector3(0.55 + 0.45 * u, 0.18 + 0.9 * (1.0 - u) * u * 2.0, 0))
			knots.append(seg)
	FX.mesh(body, FX.sphere(0.8, 16), skin_mat, Vector3(0, 0.55, 0), Vector3.ZERO, Vector3(1.0, 1.15, 1.0))
	# 光る実 (ここをねらう)
	FX.mesh(body, FX.sphere(0.42, 14), core_mat, Vector3(0, 1.35, 0))
	for i in 3:
		var a2 := TAU * float(i) / 3.0
		FX.mesh(body, FX.sphere(0.12, 8), core_mat, Vector3(cos(a2) * 0.55, 1.1, sin(a2) * 0.55))
	body.scale = Vector3(1.0, 0.01, 1.0)


func aim_point() -> Vector3:
	return global_position + Vector3(0, 1.3, 0)


# 本体より先にねらう
func aim_bias() -> float:
	return -1.5


func _process(delta: float) -> void:
	if dead:
		return
	age += delta
	var u := clampf(age / RISE_T, 0.0, 1.0)
	var e := 1.0 - pow(1.0 - u, 3.0)
	var wob := 1.0 + sin(age * 4.0) * 0.03
	body.scale = Vector3(wob, maxf(0.01, e) * (2.0 - wob), wob)
	if flash > 0.0:
		flash -= delta
	core_mat.emission_energy_multiplier = 1.0 + 0.6 * sin(age * 5.0) + flash * 8.0
	skin_mat.emission_energy_multiplier = 0.12 + flash * 3.0


# 生えきっていない間 (RISE_T) は針が効かない
func solid() -> bool:
	return age >= RISE_T * 0.7


func on_needle(_dir: Vector3) -> void:
	if dead or not solid():
		return
	# ツタに守られている根は、ツタが針をうける
	if boss != null and is_instance_valid(boss) and boss.root_guard_hit(self, _dir):
		return
	hp -= 1
	flash = 0.25
	game.sfx.play_at("hit", global_position)
	FX.pop(game.level, aim_point(), Color(1.0, 0.5, 0.8), 0.5)
	if hp <= 0:
		_break()


func _break() -> void:
	dead = true
	remove_from_group("target")
	FX.pop(game.level, aim_point(), Color(1.0, 0.45, 0.78), 1.4)
	FX.pop(game.level, global_position + Vector3(0, 0.4, 0), Color(0.85, 0.3, 0.6), 1.1)
	game.sfx.play_at("bigpop", global_position, 0.0)
	if boss != null and is_instance_valid(boss):
		boss.on_root_broken(self)
	queue_free()
