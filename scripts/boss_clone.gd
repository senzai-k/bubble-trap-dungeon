extends Node3D
# 泡の魔女の分身
#  分身 (第2段階): 少し透けている。割れない泡を撃ってくるが、針1本で消える。
#  幻影 (第3段階, phantom = true): 針の効かない幻。プレイヤーを取り囲むように回りこみ、
#                                   別々の方向から順番に泡を撃ってくる。しばらくすると消える。

const FX = preload("res://scripts/fx.gd")
const WitchSkin = preload("res://scripts/witch_skin.gd")

var game
var phantom := false
var hit_radius := 1.1
var life := 14.0
var cast_t := 1.4
var orbit := 0.0
var bob := 0.0
var fig: Node3D
var witch_doll: Node3D = null    # 魔女のモデルを選んでいるときの姿
var look: Node3D


func _ready() -> void:
	add_to_group("boss_clone")
	if not phantom:
		add_to_group("target")
		add_to_group("enemy")
	else:
		life = 10.0
	fig = Node3D.new()
	fig.scale = Vector3.ONE * 1.7
	add_child(fig)
	var robe := FX.mat(Color(0.95, 0.5, 0.85, 0.55), 0.6, 0.0, 0.4)
	if phantom:
		robe = FX.mat(Color(0.55, 0.35, 1.0, 0.35), 0.6, 0.0, 1.2)
	look = Node3D.new()
	fig.add_child(look)
	FX.witch_figure(look, robe, 0.55 if not phantom else 0.3)
	witch_doll = WitchSkin.build(game, fig, 0.55 if not phantom else 0.3)
	look.visible = witch_doll == null
	bob = randf() * 6.0
	if not phantom:
		cast_t = randf_range(1.0, 2.0)


func aim_point() -> Vector3:
	return global_position + Vector3(0, 2.0, 0)


func _process(delta: float) -> void:
	bob += delta
	fig.position.y = 0.5 + sin(bob * 1.6) * 0.18
	if witch_doll != null:
		WitchSkin.animate(witch_doll, "idle", 1, delta, bob)
	life -= delta
	if life <= 0.0:
		_vanish()
		return
	var p = game.player
	var to: Vector3 = p.global_position - global_position
	to.y = 0.0
	if to.length() > 0.1:
		rotation.y = lerp_angle(rotation.y, atan2(-to.x, -to.z), minf(1.0, delta * 5.0))
	if phantom:
		_orbit(delta, p)
	if p.spared() or p.frozen:
		return
	cast_t -= delta
	if cast_t <= 0.0:
		cast_t = randf_range(2.0, 2.8) if not phantom else 1.9
		var o := global_position + Vector3(0, 1.6, 0)
		var pp: Vector3 = p.global_position
		var aim := (pp + Vector3(0, 0.9, 0) - o).normalized()
		var kinds: Array = game.bubble_kinds("boss", game.level.def.get("debuffs", ["heavy"]))
		var angs: Array = [-0.25, 0.0, 0.25] if not phantom else [-0.36, -0.18, 0.0, 0.18, 0.36]
		for a in angs:
			var ang: float = a
			game.level.shoot(kinds[randi() % kinds.size()], o + aim, aim.rotated(Vector3.UP, ang) * 7.0, 0.42, 5.0, 0.0, 12.0, {"hard": true})
		game.sfx.play_at("blub", global_position, -3.0)


# 幻影: プレイヤーのまわりをゆっくり回りながら距離をとる
func _orbit(delta: float, p) -> void:
	var lv = game.level
	orbit += delta * 0.35
	var pp: Vector3 = p.global_position
	var want := Vector3(pp.x, 0, pp.z)
	for r in [8.5, 6.5, 4.5]:
		var cand := Vector3(pp.x, 0, pp.z) + Vector3(sin(orbit), 0, cos(orbit)) * float(r)
		if not lv.solid_at(cand, 0.8):
			want = cand
			break
	var mv := want - global_position
	mv.y = 0.0
	global_position += mv.normalized() * minf(mv.length(), 7.0 * delta)


func on_needle(_dir: Vector3) -> void:
	if phantom:
		return
	game.add_kill(self)
	_vanish()


func _vanish() -> void:
	FX.pop(game.level, aim_point(), Color(1.0, 0.6, 0.9) if not phantom else Color(0.7, 0.45, 1.0), 1.3)
	game.sfx.play_at("bigpop", global_position, -3.0)
	queue_free()
