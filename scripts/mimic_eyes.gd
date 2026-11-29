extends Node3D
# 中泡スライム入りの「罠泡」の目印: ときどき泡の中に、うっすらと目が浮かぶ。
#  割れる泡の壁 (bubble_wall.gd) と巡回する大シャボン (patrol.gd) の泡の中心に付ける。

const FX = preload("res://scripts/fx.gd")

const HIDE_MIN := 2.6        # 目が見えない時間
const HIDE_MAX := 4.6
const SHOW_T := 1.6          # 目が見えている時間 (出る・消えるのも含む)
const FADE_T := 0.4

var game
var radius := 1.3            # 入っている泡の半径
var wait_t := 1.5
var show_t := 0.0
var alpha := 0.0
var face: Node3D
var mats: Array = []         # [マテリアル, いちばん濃いときの不透明度]


func _ready() -> void:
	face = Node3D.new()
	add_child(face)
	# 奥でまるくなっている体の影と、ふたつの目
	var shade := _mat(Color(0.2, 0.75, 0.55), 0.22)
	FX.mesh(face, FX.sphere(radius * 0.42, 14), shade, Vector3(0, -radius * 0.16, 0), Vector3.ZERO, Vector3(1.15, 0.78, 1.0))
	var white := _mat(Color(0.92, 1.0, 0.97), 0.55)
	var black := _mat(Color(0.04, 0.1, 0.12), 0.72)
	for sx in [-1.0, 1.0]:
		var x: float = sx
		var at := Vector3(radius * 0.2 * x, 0.0, -radius * 0.42)
		FX.mesh(face, FX.sphere(radius * 0.115, 12), white, at)
		FX.mesh(face, FX.sphere(radius * 0.062, 10), black, at + Vector3(0, 0, -radius * 0.082))
	wait_t = randf_range(0.8, HIDE_MAX)
	face.visible = false


func _mat(c: Color, top: float) -> StandardMaterial3D:
	var m := FX.mat(Color(c.r, c.g, c.b, 0.0), 0.5)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mats.append([m, top])
	return m


# いま目が見えているか (自動テスト用にも使う)
func peeking() -> bool:
	return face.visible and alpha > 0.5


# すぐに目を出す (自動テストの撮影用)
func peek_now() -> void:
	show_t = SHOW_T


func _process(delta: float) -> void:
	if show_t > 0.0:
		show_t -= delta
		alpha = clampf(minf(show_t, SHOW_T - show_t) / FADE_T, 0.0, 1.0)
		if show_t <= 0.0:
			wait_t = randf_range(HIDE_MIN, HIDE_MAX)
			alpha = 0.0
	else:
		wait_t -= delta
		if wait_t <= 0.0:
			show_t = SHOW_T
	face.visible = alpha > 0.01
	if not face.visible:
		return
	for e in mats:
		(e[0] as StandardMaterial3D).albedo_color.a = alpha * float(e[1])
	# こちらをのぞく。途中で一回まばたきする
	var blink: float = 0.15 if absf(show_t - SHOW_T * 0.42) < 0.07 else 1.0
	face.scale = Vector3(1.0, blink, 1.0)
	if game != null and game.player != null:
		var to: Vector3 = game.player.global_position - global_position
		to.y = 0.0
		if to.length() > 0.1:
			face.global_rotation.y = atan2(-to.x, -to.z)
