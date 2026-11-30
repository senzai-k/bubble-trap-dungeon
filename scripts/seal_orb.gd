extends Node3D
# 封印の間の「封印の泡」: 台の上の泡。針で何回か当てると割れる。
#  まわりを金の縞の小さな泡が回っていて、針をはじく。すき間をねらって投げる。

const FX = preload("res://scripts/fx.gd")

const Y := 1.35            # 泡の高さ
const R := 0.7
const SHIELD_R := 0.4
const SHIELD_ORBIT := 1.55
const SHIELD_SPEED := 1.25   # 回る速さ (ラジアン/秒)

var game
var gate
var color := Color(1.0, 0.6, 0.8)
var hp := 3
var shield_n := 3
var turn := 1.0
var hit_radius := 0.75
var dead := false
var a := 0.0
var flash := 0.0
var clink_cd := 0.0
var orb: MeshInstance3D
var core_mat: StandardMaterial3D
var shields: Array = []


func _ready() -> void:
	add_to_group("target")
	add_to_group("bubble_target")
	add_to_group("needle_block")
	var stone := FX.mat(Color(0.46, 0.42, 0.58), 0.6, 0.3)
	FX.mesh(self, FX.cyl(0.38, 0.55, 0.55, 14), stone, Vector3(0, 0.27, 0))
	FX.mesh(self, FX.torus(0.34, 0.44), FX.mat(color, 0.3, 0.2, 1.6), Vector3(0, 0.56, 0), Vector3.ZERO, Vector3(1, 0.3, 1))
	orb = FX.bubble(R, color, 0.55, 0.05)
	orb.position.y = Y
	add_child(orb)
	core_mat = FX.mat(color.lerp(Color.WHITE, 0.35), 0.2, 0.0, 2.6)
	FX.mesh(self, FX.sphere(0.2, 12), core_mat, Vector3(0, Y, 0))
	for i in shield_n:
		var s := FX.bubble(SHIELD_R, Color(1.0, 0.85, 0.45), 0.4, 0.03)
		FX.set_hard(s.material_override)
		add_child(s)
		shields.append(s)
	a = randf() * TAU
	_place_shields()


func aim_point() -> Vector3:
	return global_position + Vector3(0, Y, 0)


func _place_shields() -> void:
	for i in shields.size():
		var ang := a + TAU * i / float(shields.size())
		(shields[i] as Node3D).position = Vector3(cos(ang) * SHIELD_ORBIT, Y, sin(ang) * SHIELD_ORBIT)


# 針の通り道が、回っている金の泡にさえぎられるか
func blocks_needle(pos: Vector3) -> bool:
	for s in shields:
		if (s as Node3D).global_position.distance_to(pos) < SHIELD_R + 0.08:
			if clink_cd <= 0.0:
				clink_cd = 0.15
				game.sfx.play_at("clink", pos, -6.0)
				FX.pop(game.level, pos, Color(1.0, 0.85, 0.4), 0.15)
			return true
	return false


func on_needle(_dir: Vector3) -> void:
	if dead:
		return
	hp -= 1
	flash = 0.25
	game.sfx.play_at("hit", global_position)
	if hp > 0:
		FX.pop(game.level, aim_point(), color, 0.35)
		return
	dead = true
	game.stat_pops += 1
	FX.pop(game.level, aim_point(), color, 1.2)
	game.sfx.play_at("bigpop", global_position, 0.0)
	remove_from_group("target")
	remove_from_group("bubble_target")
	remove_from_group("needle_block")
	for s in shields:
		FX.pop(game.level, (s as Node3D).global_position, Color(1.0, 0.85, 0.4), SHIELD_R)
		(s as Node3D).queue_free()
	shields.clear()
	orb.visible = false
	core_mat.albedo_color = Color(0.35, 0.33, 0.4)
	core_mat.emission_enabled = false
	if gate != null and is_instance_valid(gate):
		gate.on_orb_popped()


func _process(delta: float) -> void:
	clink_cd = maxf(0.0, clink_cd - delta)
	if dead:
		return
	a += delta * SHIELD_SPEED * turn
	_place_shields()
	if flash > 0.0:
		flash -= delta
	core_mat.emission_energy_multiplier = 2.6 + maxf(flash, 0.0) * 20.0
	orb.scale = Vector3.ONE * R * (1.0 + sin(a * 2.3) * 0.03 + maxf(flash, 0.0) * 0.5)
