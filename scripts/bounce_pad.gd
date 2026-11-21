extends AnimatableBody3D
# 跳ねるシャボン玉 (アスレチックの新しい足場)
#  泡だまりの上にぷかぷか浮かぶ大きなシャボン玉。乗るとぼよんと高く跳ね上がる。
#  跳ねる瞬間に SPACE を押していると、さらに高く跳べる。

const FX = preload("res://scripts/fx.gd")

const BOUNCE_V := 13.0
const BOUNCE_V_JUMP := 15.5
const TOP := 0.0          # 上の面の高さ (床と同じ)
const R := 1.25

var game
var home := Vector3.ZERO
var t := 0.0
var bob_amp := 0.25
var squash := 0.0
var cd := 0.0
var bub: MeshInstance3D
var bub_mat: ShaderMaterial


func _ready() -> void:
	sync_to_physics = true
	home = position
	t = randf() * 10.0
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = R * 0.9
	sh.height = 0.4
	cs.shape = sh
	cs.position.y = TOP - 0.2
	add_child(cs)
	var tint := Color(1.0, 0.9, 0.35).lerp(Color(1.0, 0.6, 0.8), randf() * 0.5)
	bub = FX.bubble(R, tint, 0.55, 0.05)
	bub_mat = bub.material_override
	bub_mat.set_shader_parameter("glow", 1.4)
	bub.position.y = TOP - R + 0.15
	add_child(bub)
	# 乗れる目印: てっぺんの金の輪と、光る点
	var gold := FX.mat(Color(1.0, 0.82, 0.4), 0.3, 0.6, 1.2)
	var ring := FX.mesh(bub, FX.torus(0.55, 0.62), gold, Vector3(0, 0.93, 0), Vector3.ZERO, Vector3(1, 0.35, 1))
	ring.scale = Vector3(1.0, 0.35, 1.0)
	# 下にぶら下がる小さな泡 (浮いている感じ)
	for i in 3:
		var sb := FX.bubble(randf_range(0.15, 0.3), tint, 0.3, 0.05)
		sb.position = Vector3(randf_range(-0.6, 0.6), TOP - R * 2.0 - randf_range(0.0, 0.4), randf_range(-0.6, 0.6))
		add_child(sb)


func _standing(p) -> bool:
	var pp: Vector3 = p.global_position
	return p.is_on_floor() and Vector2(pp.x - global_position.x, pp.z - global_position.z).length() < R + 0.2 and absf(pp.y - (global_position.y + TOP)) < 0.45


func _physics_process(delta: float) -> void:
	t += delta
	cd = maxf(0.0, cd - delta)
	position = home + Vector3(0, sin(t * 1.3) * bob_amp, 0)
	squash = move_toward(squash, 0.0, delta * 4.0)
	var w := 1.0 + squash * 0.25
	bub.scale = Vector3(w, 2.0 - w, w) * R
	bub_mat.set_shader_parameter("pulse", squash)
	var p = game.player
	if cd <= 0.0 and not p.captured and not p.frozen and _standing(p):
		cd = 0.25
		squash = 1.0
		var v := BOUNCE_V_JUMP if Input.is_action_pressed("jump") else BOUNCE_V
		p.bounce_up(v)
		game.sfx.play_at("boing", global_position, -1.0)
