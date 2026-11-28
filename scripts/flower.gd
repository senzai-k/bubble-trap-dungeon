extends Node3D
# シャボン花: ふだんはつぼみのように花びらを閉じている。
#  乗ると花びらがぱっと開き、花の中からシャボン玉がふくらんで包み込む (まわりにも泡をばら撒く)。
#  乗らなくても、一定の周期で花を開いて、まわりにシャボン玉をばら撒く。
#  開く少し前には、つぼみがふるふる震えて先が光る。

const FX = preload("res://scripts/fx.gd")

const PETALS := 6
const STEP_R := 1.15
const PERIOD_MIN := 5.5
const PERIOD_MAX := 8.0
const WARN := 0.8
const OPEN_T := 1.4

var game
var state := 0        # 0 閉じている, 1 予兆, 2 開いている, 3 閉じていく
var t := 0.0
var open_k := 0.0     # 0 = 閉, 1 = 満開
var stepped := false
var step_cd := 0.0
var petals: Array = []
var bud: Node3D
var tip_mat: StandardMaterial3D
var core: MeshInstance3D
var core_mat: ShaderMaterial


func _ready() -> void:
	t = randf_range(2.0, PERIOD_MAX)
	var stem_mat := FX.mat(Color(0.35, 0.7, 0.45), 0.7)
	var leaf_mat := FX.mat(Color(0.3, 0.62, 0.4), 0.7)
	# 床に広がる葉
	for i in 4:
		var a := TAU * i / 4.0 + 0.4
		FX.mesh(self, FX.sphere(0.5, 10), leaf_mat, Vector3(cos(a) * 0.55, 0.04, sin(a) * 0.55), Vector3(0, -a, 0), Vector3(1.0, 0.08, 0.45))
	FX.mesh(self, FX.cyl(0.06, 0.09, 0.5, 8), stem_mat, Vector3(0, 0.25, 0))
	bud = Node3D.new()
	bud.position.y = 0.45
	add_child(bud)
	var petal_mat := FX.mat(Color(0.95, 0.72, 0.95), 0.5, 0.0, 0.15)
	tip_mat = FX.mat(Color(0.85, 0.95, 1.0), 0.3, 0.0, 0.4)
	for i in PETALS:
		var pivot := Node3D.new()
		pivot.rotation.y = TAU * i / PETALS
		bud.add_child(pivot)
		var hinge := Node3D.new()
		hinge.position = Vector3(0, 0, -0.08)
		pivot.add_child(hinge)
		# 花びら (ヒンジから上に伸びる、しずく形の板)
		FX.mesh(hinge, FX.sphere(0.32, 10), petal_mat, Vector3(0, 0.32, 0), Vector3.ZERO, Vector3(0.62, 1.0, 0.12))
		FX.mesh(hinge, FX.sphere(0.07, 8), tip_mat, Vector3(0, 0.6, 0))
		petals.append(hinge)
	# 花の中の泡の種
	core = FX.bubble(0.2, Color(0.9, 0.8, 1.0), 0.35, 0.06)
	core.position.y = 0.25
	core_mat = core.material_override
	bud.add_child(core)
	_pose(0.0)


func _pose(k: float) -> void:
	# k = 0: つぼみ (花びらが内側に閉じる)  k = 1: 満開 (外側へ倒れる)
	for h in petals:
		(h as Node3D).rotation.x = lerpf(0.32, -1.35, k)
	core.scale = Vector3.ONE * lerpf(0.12, 0.3, k)


func _process(delta: float) -> void:
	var p = game.player
	var pp: Vector3 = p.global_position
	var d := Vector2(pp.x - position.x, pp.z - position.z).length()
	step_cd = maxf(0.0, step_cd - delta)
	t -= delta
	match state:
		0:
			open_k = move_toward(open_k, 0.0, delta * 2.0)
			tip_mat.emission_energy_multiplier = 0.4
			if d < STEP_R and pp.y < position.y + 0.9 and step_cd <= 0.0 and not p.captured and not p.frozen:
				# 乗った! すぐに開く
				stepped = true
				_open()
			elif t <= 0.0:
				state = 1
				t = WARN
				game.sfx.play_at("blub", global_position, -6.0)
		1:
			# 予兆: つぼみがふるふる震えて先が光る
			bud.rotation = Vector3(sin(t * 40.0) * 0.06, 0, cos(t * 37.0) * 0.06)
			tip_mat.emission_energy_multiplier = 0.4 + 3.0 * (1.0 - t / WARN)
			if d < STEP_R and pp.y < position.y + 0.9 and not p.captured and not p.frozen:
				stepped = true
			if t <= 0.0:
				_open()
		2:
			open_k = move_toward(open_k, 1.0, delta * 7.0)
			if t <= 0.0:
				state = 3
		3:
			open_k = move_toward(open_k, 0.0, delta * 1.5)
			if open_k <= 0.0:
				state = 0
				t = randf_range(PERIOD_MIN, PERIOD_MAX)
	if state != 1:
		bud.rotation = Vector3.ZERO
	_pose(open_k)


func _open() -> void:
	state = 2
	t = OPEN_T
	bud.rotation = Vector3.ZERO
	game.sfx.play_at("foam", global_position, -2.0)
	var p = game.player
	var pp: Vector3 = p.global_position
	var d := Vector2(pp.x - position.x, pp.z - position.z).length()
	if stepped:
		stepped = false
		step_cd = 4.0
		# 花の中からシャボン玉がふくらんで、乗っている人を包み込む
		var bub := FX.bubble(0.3, Color(0.95, 0.8, 1.0), 0.3, 0.06)
		bub.position = Vector3(0, 0.6, 0)
		add_child(bub)
		var tw := bub.create_tween()
		tw.tween_property(bub, "scale", Vector3.ONE * 1.4, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_callback(func() -> void:
			var p2 = game.player
			var pp2: Vector3 = p2.global_position
			var d2 := Vector2(pp2.x - global_position.x, pp2.z - global_position.z).length()
			if d2 < STEP_R + 0.5 and not p2.captured and p2.invuln <= 0.0 and not p2.frozen:
				p2.capture(13.0, "足元のシャボン花がぱっと開いて… 花の中からふくらんだシャボン玉に包まれた!", {"tint": Color(0.95, 0.8, 1.0)})
			else:
				FX.pop(game.level, global_position + Vector3(0, 1.0, 0), Color(0.95, 0.8, 1.0), 1.2)
				game.sfx.play_at("pop", global_position, -3.0)
			bub.queue_free())
		_scatter(5, 3.5)
	else:
		_scatter(8 if d < 12.0 else 0, 4.5)


# 花の中から、まわりへふわっとシャボン玉をばら撒く
func _scatter(n: int, spd: float) -> void:
	if n <= 0:
		return
	var kinds: Array = game.bubble_kinds("trap", game.level.def.get("debuffs", ["bind"]))
	var a0 := randf() * TAU
	for i in n:
		var a := a0 + TAU * i / float(n)
		var k: String = kinds[randi() % kinds.size()]
		var v := Vector3(cos(a) * spd, randf_range(3.0, 4.5), sin(a) * spd)
		game.level.shoot(k, global_position + Vector3(cos(a) * 0.5, 1.1, sin(a) * 0.5), v, 0.3, 3.2, 0.0, 10.0, {"gravity": 4.5})
