extends AnimatableBody3D
# アスレチックの足場 (下は泡だまり)
#  mode 0: 石の柱   mode 1: 沈む柱 (乗ると少しして沈む。苔むした色が目印)
#  mode 2: シャボン玉に乗って行き来する浮き足場

const FX = preload("res://scripts/fx.gd")
const CELL := 4.0

var game
var mode := 0
var axis := Vector3.RIGHT
var size := 2.2
var span := 4.0
var period := 5.5
var home := Vector3.ZERO
var t := 0.0
var sink := 0     # 0 待機, 1 ぐらぐら, 2 沈む, 3 底, 4 浮上
var st := 0.0
var y_off := 0.0
var vis: Node3D


func _ready() -> void:
	sync_to_physics = true
	home = position
	t = randf() * 10.0
	vis = Node3D.new()
	add_child(vis)
	var lv = game.level
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	if mode == 2:
		size = 2.6
		bs.size = Vector3(size, 0.5, size)
		cs.position.y = -0.25
		FX.mesh(vis, FX.box(Vector3(size, 0.5, size)), lv.floor_mat, Vector3(0, -0.25, 0))
		var gold := FX.mat(Color(1.0, 0.8, 0.45), 0.4, 0.6, 0.3)
		FX.mesh(vis, FX.box(Vector3(size + 0.1, 0.12, size + 0.1)), gold, Vector3(0, -0.45, 0))
		var b := FX.bubble(1.25, Color(0.6, 0.9, 1.0), 0.3, 0.05)
		b.position.y = -1.6
		vis.add_child(b)
	else:
		bs.size = Vector3(size, 4.6, size)
		cs.position.y = -2.3
		var m: Material = lv.floor_mat
		if mode == 1:
			m = FX.mat(Color(0.42, 0.5, 0.36), 0.9)
		FX.mesh(vis, FX.box(Vector3(size, 4.6, size)), m, Vector3(0, -2.3, 0))
		var rim := FX.mat(Color(0.92, 0.96, 1.0, 0.8), 0.3, 0.0, 0.25)
		for i in 6:
			var a := TAU * i / 6.0
			var f := FX.mesh(vis, FX.sphere(0.32, 10), rim, Vector3(cos(a) * size * 0.55, -3.3, sin(a) * size * 0.55))
			f.scale = Vector3.ONE * randf_range(0.7, 1.4)
		if mode == 1:
			var moss := FX.mat(Color(0.3, 0.55, 0.3), 0.9)
			for i in 4:
				FX.mesh(vis, FX.box(Vector3(randf_range(0.3, 0.8), 0.03, randf_range(0.3, 0.8))), moss, Vector3(randf_range(-0.6, 0.6), 0.01, randf_range(-0.6, 0.6)))
	cs.shape = bs
	add_child(cs)


func _standing(p) -> bool:
	var pp: Vector3 = p.global_position
	var half := size * 0.5 + 0.3
	return p.is_on_floor() and absf(pp.x - global_position.x) < half and absf(pp.z - global_position.z) < half and absf(pp.y - global_position.y) < 0.5


func _physics_process(delta: float) -> void:
	var p = game.player
	match mode:
		1:
			match sink:
				0:
					if _standing(p):
						st += delta
						if st > 0.35:
							sink = 1
							st = 0.5
							game.sfx.play_at("crack", global_position, -4.0)
					else:
						st = 0.0
				1:
					st -= delta
					vis.position = Vector3(randf_range(-0.05, 0.05), 0, randf_range(-0.05, 0.05))
					if st <= 0.0:
						sink = 2
						vis.position = Vector3.ZERO
				2:
					y_off -= delta * 3.0
					if y_off <= -4.2:
						sink = 3
						st = 2.5
				3:
					st -= delta
					if st <= 0.0:
						sink = 4
				4:
					y_off += delta * 1.6
					if y_off >= 0.0:
						y_off = 0.0
						sink = 0
						st = 0.0
			position = home + Vector3(0, y_off, 0)
		2:
			t += delta
			position = home + axis * sin(t * TAU / period) * span + Vector3(0, sin(t * 2.0) * 0.06, 0)
