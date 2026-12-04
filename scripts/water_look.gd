extends Node3D
# 水の泡の見た目 (「ゲージの呼び方」が酸素で、「水の泡の見た目」がオンのとき):
#  閉じ込めた泡に水が入り、水面がゆれる。口もとから小さな泡がぷくぷくのぼる。
#  水の高さは、オプションで「頭まで」(はじめはこれ) か「腰まで」か「満タン」を選ぶ。見た目だけで、効果は変わらない。
#  プレイヤー (player.gd) の子。泡の大きさと表示は、閉じ込めの泡 (cap_bubble) に合わせる。

const FX = preload("res://scripts/fx.gd")
const SHADER = preload("res://shaders/water.gdshader")

const COLOR := Color(0.28, 0.68, 1.0)
# 水面の高さ (泡の中心が 0、半径が 1)
const LEVEL_HEAD := 0.8       # 頭の上まで (上に少しだけ空気が残る)
const LEVEL_WAIST := -0.24    # 腰のあたり
const LEVEL_FULL := 1.3       # 満タン (泡の中が水でいっぱい。水面は見えない)
const INSIDE := 0.96         # 膜のすぐ内側に水を描く

var player
var game
var mat: ShaderMaterial
var surf_mat: ShaderMaterial
var body: MeshInstance3D
var surface: MeshInstance3D
var slosh := 0.0
var puff_t := 0.3
var puffs := 0               # 出した泡の数 (自動テスト用)
var level := LEVEL_HEAD


func _ready() -> void:
	mat = ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("water_color", COLOR)
	body = FX.mesh(self, FX.unit_sphere(), mat)
	# 水面の円板 (半径 1 で作り、水の高さに合わせて球の切り口の大きさにする)
	surface = MeshInstance3D.new()
	surface.mesh = _disc(1.0, 48, 6)
	surf_mat = ShaderMaterial.new()
	surf_mat.shader = SHADER
	surf_mat.set_shader_parameter("level", 0.5)     # 円板は全部描くので、判定の高さは上げておく
	surf_mat.set_shader_parameter("water_color", COLOR.lightened(0.25))
	surf_mat.set_shader_parameter("alpha_mul", 1.15)
	surface.material_override = surf_mat
	surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(surface)
	set_level(LEVEL_HEAD)
	visible = false


func set_level(v: float) -> void:
	level = v
	mat.set_shader_parameter("level", v)
	surface.position.y = v
	surface.visible = v < 0.99     # 満タンは水面がない
	var r := sqrt(maxf(1.0 - v * v, 0.01))
	surface.scale = Vector3(r, 1.0, r)


# 中心から輪を重ねた平らな円板
static func _disc(r: float, segs: int, rings: int) -> ArrayMesh:
	var verts := PackedVector3Array()
	var idx := PackedInt32Array()
	for j in rings + 1:
		for i in segs:
			var a := TAU * i / segs
			var rr := r * j / rings
			verts.append(Vector3(cos(a) * rr, 0.0, sin(a) * rr))
	for j in rings:
		for i in segs:
			var a := j * segs + i
			var b := j * segs + (i + 1) % segs
			var c := a + segs
			var d := b + segs
			idx.append_array([a, b, c, b, d, c])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


# 毎フレーム player から呼ぶ。on = 水の泡を見せる、radius = いまの泡の半径、pulse = もがいた勢い
func update(delta: float, on: bool, center_y: float, radius: float, pulse: float) -> void:
	visible = on
	if not on:
		slosh = 0.0
		puff_t = 0.3
		return
	position = Vector3(0, center_y, 0)
	scale = Vector3.ONE * radius * INSIDE
	slosh = maxf(pulse, move_toward(slosh, 0.0, delta * 1.6))
	mat.set_shader_parameter("slosh", slosh)
	# 水面の円板は、ゆらゆら傾けて波に見せる
	surf_mat.set_shader_parameter("slosh", slosh)
	var tt := Time.get_ticks_msec() * 0.001
	surface.rotation = Vector3(sin(tt * 2.1) * (0.025 + slosh * 0.06), 0.0, cos(tt * 1.7) * (0.025 + slosh * 0.06))
	puff_t -= delta
	if puff_t <= 0.0:
		puff_t = randf_range(0.22, 0.5) * (0.5 if slosh > 0.4 else 1.0)
		_puff(center_y, radius)


# 口もとから小さな泡がのぼって、膜の上の方ではじける
func _puff(center_y: float, radius: float) -> void:
	if game == null or game.level == null or player.photo_hidden or player.view_fp():
		return
	var tilt: Node3D = player.tilt
	var from: Vector3 = tilt.global_transform * Vector3(randf_range(-0.05, 0.05), 0.55, -0.26)
	var b := FX.bubble(randf_range(0.03, 0.065), COLOR.lightened(0.45), 0.35, 0.04)
	b.process_mode = Node.PROCESS_MODE_PAUSABLE
	game.level.add_child(b)
	b.global_position = from
	var top: float = player.global_position.y + center_y + radius * 0.82
	var to := Vector3(from.x + randf_range(-0.25, 0.25), maxf(top, from.y + 0.2), from.z + randf_range(-0.25, 0.25))
	var tw := b.create_tween()
	tw.tween_property(b, "global_position", to, randf_range(0.7, 1.2)).set_trans(Tween.TRANS_SINE)
	tw.tween_property(b, "scale", Vector3.ONE * 0.005, 0.18)
	tw.tween_callback(b.queue_free)
	puffs += 1
