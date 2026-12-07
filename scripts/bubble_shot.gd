extends Node3D
# 飛んでくるシャボン玉 (種類によって効果が違う)
#  hard = true のものは針で割れない (金の縞)。bounces > 0 なら壁で跳ね返る。

const FX = preload("res://scripts/fx.gd")

var game
var kind := "capture"
var vel := Vector3.ZERO
var radius := 0.45
var life := 6.0
var homing := 0.0
var homing_time := 99.0
var power := 14.0
var hit_radius := 0.45
var hard := false
var bounces := 0
var gravity := 0.0
var split_n := 0          # はじけたときに小さな泡に分裂する数
var split_kinds: Array = []
var age := 0.0
var dead := false
var mesh: MeshInstance3D


func _ready() -> void:
	add_to_group("bubble_target")
	hit_radius = radius
	if not hard:
		add_to_group("target")
	add_to_group("shot")
	mesh = FX.kind_bubble(kind, radius, hard)
	add_child(mesh)
	mesh.scale = Vector3.ONE * 0.05
	create_tween().tween_property(mesh, "scale", Vector3.ONE * radius, 0.2)


func aim_point() -> Vector3:
	return global_position


func _process(delta: float) -> void:
	if dead:
		return
	age += delta
	var p = game.player
	var pc: Vector3 = p.global_position + Vector3(0, 0.95 * p.size_scale, 0)
	if homing > 0.0 and age < homing_time and not p.spared():
		var sp := vel.length()
		var want := (pc - global_position).normalized() * sp
		vel = vel.lerp(want, clampf(homing * delta, 0.0, 1.0))
		if vel.length() > 0.01:
			vel = vel.normalized() * sp
	vel.y -= gravity * delta
	var np := position + vel * delta
	var lv = game.level
	if bounces > 0 and lv.solid_at(np + vel.normalized() * radius * 0.5):
		var bx: bool = lv.solid_at(position + Vector3(vel.x * delta + signf(vel.x) * radius, 0, 0))
		var bz: bool = lv.solid_at(position + Vector3(0, 0, vel.z * delta + signf(vel.z) * radius))
		if bx:
			vel.x = -vel.x
		if bz:
			vel.z = -vel.z
		if not bx and not bz:
			vel = -vel
		bounces -= 1
		game.sfx.play_at("boing", global_position, -8.0)
		np = position + vel * delta
	position = np
	var fh: float = lv.floor_h(global_position)
	if age > life or position.y < fh + 0.15 or position.y > lv.ceil_h(lv.cell_of(global_position)) - 0.1 or lv.solid_at(global_position):
		pop()
		return
	# プレイヤーとの接触
	var feet: float = p.global_position.y
	var top: float = feet + 1.7 * p.size_scale
	var dx := Vector2(pc.x - position.x, pc.z - position.z).length()
	var cap_r: float = 1.25 if p.captured else 0.4
	if dx < radius + cap_r and position.y + radius > feet + 0.1 and position.y - radius < top:
		# 催眠泡は、体に当たって割れたときはガスを残さない (その場で即眠りにならないように)
		if p.hit_by_bubble(kind, power, vel):
			pop(kind != "hypno")
		elif not p.captured:
			pop(kind != "hypno")


func on_needle(_dir: Vector3) -> void:
	if hard:
		return
	game.stat_pops += 1
	pop()


func pop(leave := true) -> void:
	if dead:
		return
	dead = true
	FX.pop(game.level, global_position, FX.kind_color(kind), radius)
	game.sfx.play_at("pop", global_position, -6.0)
	if leave and (kind == "sticky" or kind == "hypno") and game.level != null and is_instance_valid(game.level):
		game.level.spawn_lingering.call_deferred(kind, global_position)
	if split_n > 0 and game.level != null and is_instance_valid(game.level):
		var base := global_position
		base.y = maxf(base.y, game.level.floor_h(base) + 0.7)
		var a0 := randf() * TAU
		for i in split_n:
			var a := a0 + TAU * i / float(split_n)
			var dir := Vector3(cos(a), 0, sin(a))
			var k: String = split_kinds[i % split_kinds.size()] if not split_kinds.is_empty() else "bind"
			game.level.shoot.call_deferred(k, base + dir * 0.6, dir * 5.5, 0.32, 2.2, 0.0, 10.0)
	queue_free()
