extends Node3D
# 通路を行き来する大きなシャボン玉。触れるとそのまま取り込まれる。

const FX = preload("res://scripts/fx.gd")

const RADIUS := 1.3
const HEIGHT := 1.35

var game
var kind := "capture"
var axis := Vector3.RIGHT
var sign_dir := 1.0
var hit_radius := 1.3
var active := true
var t := 0.0
var home := Vector3.ZERO
var bub: MeshInstance3D


func _ready() -> void:
	add_to_group("bubble_target")
	home = position
	var col := Color(1.0, 0.75, 0.95) if kind == "capture" else FX.kind_color(kind)
	bub = FX.bubble(RADIUS, col, 0.3 if kind == "capture" else 0.5, 0.06)
	bub.position.y = HEIGHT
	add_child(bub)
	# 中でゆらめく小さな泡
	for i in 3:
		var s := FX.bubble(0.22, Color(1.0, 0.8, 1.0), 0.3, 0.08)
		s.position = Vector3(randf_range(-0.5, 0.5), HEIGHT + randf_range(-0.5, 0.5), randf_range(-0.5, 0.5))
		bub.add_child(s)
		s.position = Vector3(randf_range(-0.4, 0.4), randf_range(-0.4, 0.4), randf_range(-0.4, 0.4))
		s.scale = Vector3.ONE * 0.18
	add_to_group("target")


func aim_point() -> Vector3:
	return global_position + Vector3(0, HEIGHT, 0)


func _process(delta: float) -> void:
	if not active:
		t -= delta
		if t <= 0.0:
			active = true
			position = home
			bub.visible = true
			bub.scale = Vector3.ONE * 0.1
			create_tween().tween_property(bub, "scale", Vector3.ONE * RADIUS, 0.6)
			add_to_group("target")
		return
	var step := axis * sign_dir * 2.3 * delta
	if game.level.solid_at(position + axis * sign_dir * (RADIUS + 0.4)):
		sign_dir = -sign_dir
	else:
		position += step
	bub.position.y = HEIGHT + sin(Time.get_ticks_msec() * 0.0025) * 0.12
	var p = game.player
	var pp: Vector3 = p.global_position
	var d := Vector2(pp.x - position.x, pp.z - position.z).length()
	if d < RADIUS + 0.3 and pp.y < 2.4 and not p.captured and p.invuln <= 0.0 and not p.frozen:
		if kind == "return":
			p.capture(18.0, "オレンジの大シャボン玉に取り込まれた! 早く割らないと灯火まで運び戻される!", {"tint": FX.kind_color("return"), "return_t": 7.0})
		else:
			p.capture(20.0, "漂ってきた大きなシャボン玉に取り込まれた!")
		_vanish()


func _vanish() -> void:
	active = false
	t = 9.0
	bub.visible = false
	remove_from_group("target")


func on_needle(_dir: Vector3) -> void:
	if not active:
		return
	game.stat_pops += 1
	FX.pop(game.level, aim_point(), Color(1.0, 0.75, 0.95) if kind == "capture" else FX.kind_color(kind), RADIUS)
	game.sfx.play_at("bigpop", global_position, -4.0)
	_vanish()
