extends Node3D
# シャボン膜の輪っか: 通路をふさぐ巨大なシャボン玉の輪。
# 膜が張ったままくぐると、膜が体を包んでシャボン玉になる。針で膜を割れば数秒だけ通れる。

const FX = preload("res://scripts/fx.gd")
const FILM = preload("res://shaders/film.gdshader")

const CY := 1.9
const R := 1.72

var game
var along_z := true
var active := true
var t := 0.0
var hit_radius := 1.5
var film: MeshInstance3D


func _ready() -> void:
	add_to_group("bubble_target")
	if not along_z:
		rotation.y = PI * 0.5
	var gold := FX.mat(Color(1.0, 0.75, 0.9), 0.3, 0.7, 0.5)
	FX.mesh(self, FX.torus(R - 0.1, R + 0.1), gold, Vector3(0, CY, 0), Vector3(PI * 0.5, 0, 0))
	FX.mesh(self, FX.cyl(0.07, 0.07, 5.0 - (CY + R), 8), gold, Vector3(0, (5.0 + CY + R) * 0.5, 0))
	var fm := ShaderMaterial.new()
	fm.shader = FILM
	fm.set_shader_parameter("alpha", 0.5)
	fm.set_shader_parameter("brightness", 1.1)
	fm.set_shader_parameter("scale", 1.6)
	fm.set_shader_parameter("speed", 0.8)
	film = FX.mesh(self, FX.cyl(R - 0.1, R - 0.1, 0.03, 32), fm, Vector3(0, CY, 0), Vector3(PI * 0.5, 0, 0))
	add_to_group("target")


func aim_point() -> Vector3:
	return global_position + Vector3(0, 1.5, 0)


func _process(delta: float) -> void:
	if not active:
		t -= delta
		if t <= 0.0:
			active = true
			film.visible = true
			film.scale = Vector3(0.05, 1, 0.05)
			create_tween().tween_property(film, "scale", Vector3.ONE, 0.5)
			add_to_group("target")
			game.sfx.play_at("blub", global_position, -4.0)
		return
	var p = game.player
	var rel: Vector3 = p.global_position - global_position
	var axis_d := rel.z if along_z else rel.x
	var lat := rel.x if along_z else rel.z
	if absf(axis_d) < 0.45 and absf(lat) < 1.95 and rel.y < 3.4:
		if not p.captured and p.invuln <= 0.0 and not p.frozen:
			p.capture(15.0, "輪っかをくぐった瞬間、膜が体を包んでシャボン玉になった!")
			_break(false)


# 膜をすぐに張り直す (狭い通路で追いかけっこが始まるとき)
func rearm() -> void:
	if active:
		return
	active = true
	t = 0.0
	film.visible = true
	film.scale = Vector3.ONE
	add_to_group("target")


func _break(effect: bool) -> void:
	active = false
	t = 6.0
	film.visible = false
	remove_from_group("target")
	if effect:
		FX.pop(game.level, global_position + Vector3(0, CY, 0), Color(1.0, 0.8, 0.95), 1.5)
		game.sfx.play_at("bigpop", global_position, -4.0)


func on_needle(_dir: Vector3) -> void:
	if not active:
		return
	game.stat_pops += 1
	_break(true)
