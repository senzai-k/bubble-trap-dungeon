extends Node3D
# 床のくぼみ (マップ記号 ","): 通路の床が、ゆるい坂で 1.2m くぼんでいる。
#  底にいれば、巡回の回廊のシャボン玉は頭の上を通り過ぎる。歩いて出入りできる (ジャンプできなくても出られる)。
#  ときどき底が抜けて、泡だまりの穴になる (warn で予告 → しばらく開く → 元に戻る)。

const FX = preload("res://scripts/fx.gd")

const CELL := 4.0
const DEPTH := 1.2
const FLAT := 0.7            # 底の平らな部分の長さの半分
const OPEN_TIME := 4.0
const PIT_Y := -3.6

var game
var cell := Vector2i.ZERO
var along_x := true          # 通路が東西向きか
var state := 0               # 0 床, 1 崩れかけ, 2 底が抜けている
var t := 0.0
var lid_shape: CollisionShape3D
var lid_vis: Node3D
var warn_mat: StandardMaterial3D
var warn_mesh: MeshInstance3D


func _ready() -> void:
	var lv = game.level
	var body := StaticBody3D.new()
	add_child(body)
	var run := CELL * 0.5 - FLAT
	var angle := atan(DEPTH / run)
	var slant := sqrt(run * run + DEPTH * DEPTH)
	var thick := 0.3
	for side in [-1.0, 1.0]:
		var sd: float = side
		var basis := Basis(Vector3.BACK, angle * sd) if along_x else Basis(Vector3.RIGHT, -angle * sd)
		var size := Vector3(slant + 0.04, thick, CELL) if along_x else Vector3(CELL, thick, slant + 0.04)
		var mid := FLAT + run * 0.5
		var top := (Vector3(mid * sd, 0, 0) if along_x else Vector3(0, 0, mid * sd)) + Vector3(0, -DEPTH * 0.5, 0)
		var pos := top - basis.y.normalized() * (thick * 0.5)
		var mi := FX.mesh(self, FX.box(size), lv.floor_mat_alt, pos)
		mi.basis = basis
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = size
		cs.shape = bs
		cs.transform = Transform3D(basis, pos)
		body.add_child(cs)
		# くぼみの縁の目印
		var rim := Vector3(0.08, 0.04, CELL - 0.1) if along_x else Vector3(CELL - 0.1, 0.04, 0.08)
		var edge := (Vector3((CELL * 0.5 - 0.04) * sd, 0, 0) if along_x else Vector3(0, 0, (CELL * 0.5 - 0.04) * sd))
		FX.mesh(self, FX.box(rim), FX.mat(Color(0.5, 1.0, 0.85), 0.4, 0.2, 1.4), edge + Vector3(0, 0.02, 0))
	# 底 (ここだけが抜ける)
	var lid_size := Vector3(FLAT * 2.0 + 0.04, thick, CELL) if along_x else Vector3(CELL, thick, FLAT * 2.0 + 0.04)
	lid_shape = CollisionShape3D.new()
	var lb := BoxShape3D.new()
	lb.size = lid_size
	lid_shape.shape = lb
	lid_shape.position = Vector3(0, -DEPTH - thick * 0.5, 0)
	body.add_child(lid_shape)
	lid_vis = Node3D.new()
	add_child(lid_vis)
	FX.mesh(lid_vis, FX.box(lid_size), lv.floor_mat_dark, Vector3(0, -DEPTH - thick * 0.5, 0))
	warn_mat = FX.mat(Color(1.0, 0.35, 0.5, 0.0), 0.5, 0.0, 2.0)
	var wm := PlaneMesh.new()
	wm.size = Vector2(lid_size.x - 0.1, lid_size.z - 0.3)
	warn_mesh = FX.mesh(lid_vis, wm, warn_mat, Vector3(0, -DEPTH + 0.02, 0))
	warn_mesh.visible = false
	# 抜けたときに下に見える泡だまり
	FX.mesh(self, FX.box(Vector3(CELL, 0.5, CELL)), FX.mat(Color(0.75, 0.82, 0.95), 0.4, 0.0, 0.35), Vector3(0, PIT_Y - 0.25, 0))
	var foam := FX.mat(Color(0.92, 0.96, 1.0, 0.78), 0.25, 0.0, 0.25)
	for i in 9:
		var r := randf_range(0.35, 0.8)
		FX.mesh(self, FX.sphere(r, 10), foam, Vector3(randf_range(-1.5, 1.5), PIT_Y + randf_range(-0.2, 0.2), randf_range(-1.5, 1.5)))


func is_open() -> bool:
	return state == 2


# その地点の床の高さ
func floor_y(pos: Vector3) -> float:
	var d := absf(pos.x - position.x) if along_x else absf(pos.z - position.z)
	if d >= CELL * 0.5:
		return 0.0
	if d <= FLAT:
		return PIT_Y if state == 2 else -DEPTH
	return -DEPTH * (CELL * 0.5 - d) / (CELL * 0.5 - FLAT)


func warn(delay: float) -> void:
	if state != 0:
		return
	state = 1
	t = delay
	warn_mesh.visible = true
	game.sfx.play_at("crack", global_position, -4.0)


func _process(delta: float) -> void:
	match state:
		1:
			t -= delta
			warn_mat.albedo_color.a = 0.25 + 0.5 * absf(sin(t * 18.0))
			lid_vis.position = Vector3(randf_range(-0.03, 0.03), 0, randf_range(-0.03, 0.03))
			if t <= 0.0:
				_open()
		2:
			t -= delta
			if t <= 0.0:
				restore()


func _open() -> void:
	state = 2
	t = OPEN_TIME
	warn_mesh.visible = false
	lid_vis.position = Vector3.ZERO
	lid_vis.visible = false
	lid_shape.set_deferred("disabled", true)
	FX.pop(game.level, global_position + Vector3(0, -DEPTH + 0.2, 0), Color(0.7, 0.7, 0.8), 1.0)
	game.sfx.play_at("crumble", global_position, -2.0)


func restore() -> void:
	if state == 0:
		return
	state = 0
	warn_mesh.visible = false
	lid_shape.set_deferred("disabled", false)
	lid_vis.visible = true
	lid_vis.position = Vector3(0, -1.0, 0)
	create_tween().tween_property(lid_vis, "position:y", 0.0, 0.35)
