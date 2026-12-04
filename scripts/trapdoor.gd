extends Node3D
# 床タイル
#  mode 0: 落とし穴。よく見ると少し暗い石畳。踏むと崩れて、下の泡だまりに落ちる。
#  mode 1: 崩れる石けん床 (中ボスの浮き島)。ボスの攻撃で一時的に崩れる。
#  mode 2: 崩れる石の床 (泡クラゲの女王の浮島と、シャボンオクトパスの浮島)。
#  シャボンオクトパスの触手は、床を崩して穴から生えてくる (warn → 崩れる → on_open)。生えている間は hold で穴を開けたままにする。

const FX = preload("res://scripts/fx.gd")
const FILM = preload("res://shaders/film.gdshader")
const CELL := 4.0

var game
var mode := 0
var cell := Vector2i.ZERO
var soap := false
var state := 0  # 0 床, 1 崩れかけ, 2 穴
var t := 0.0
var revealed := false
var body: StaticBody3D
var shape: CollisionShape3D
var vis: Node3D
var warn_mat: StandardMaterial3D
var warn_mesh: MeshInstance3D
var crack: Node3D
var hold := false                 # true の間は、穴が元に戻らない (触手が生えている間)
var on_open := Callable()         # 穴があいた瞬間に呼ぶ (一度だけ)


func _ready() -> void:
	soap = mode == 1
	body = StaticBody3D.new()
	add_child(body)
	shape = CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(CELL, 0.6, CELL)
	shape.shape = bs
	shape.position.y = -0.3
	body.add_child(shape)
	vis = Node3D.new()
	add_child(vis)
	var lv = game.level
	var mat: Material = lv.floor_mat_dark if mode == 0 else lv.floor_mat
	FX.mesh(vis, FX.box(Vector3(CELL - 0.04, 0.6, CELL - 0.04)), mat, Vector3(0, -0.3, 0))
	if mode == 0:
		# 目を凝らすとわかる細い継ぎ目
		var seam := FX.mat(Color(0.05, 0.04, 0.08), 0.9)
		for i in 4:
			var a := i * PI * 0.5
			var off := Vector3(cos(a), 0, sin(a)) * (CELL * 0.5 - 0.06)
			var sz := Vector3(0.05, 0.02, CELL) if i % 2 == 0 else Vector3(CELL, 0.02, 0.05)
			FX.mesh(vis, FX.box(sz), seam, off + Vector3(0, 0.005, 0))
		crack = Node3D.new()
		vis.add_child(crack)
		var cm := FX.mat(Color(0.03, 0.02, 0.05), 0.9)
		for i in 5:
			var b := FX.mesh(crack, FX.box(Vector3(randf_range(0.6, 1.4), 0.02, 0.06)), cm, Vector3(randf_range(-1, 1), 0.012, randf_range(-1, 1)))
			b.rotation.y = randf() * PI
		crack.visible = false
	elif mode == 1:
		var fm := ShaderMaterial.new()
		fm.shader = FILM
		fm.set_shader_parameter("alpha", 0.36)
		fm.set_shader_parameter("brightness", 0.55)
		fm.set_shader_parameter("scale", 0.5)
		var pm := PlaneMesh.new()
		pm.size = Vector2(CELL - 0.04, CELL - 0.04)
		FX.mesh(vis, pm, fm, Vector3(0, 0.02, 0))
	warn_mat = FX.mat(Color(1.0, 0.35, 0.5, 0.0), 0.5, 0.0, 2.0)
	var wm := PlaneMesh.new()
	wm.size = Vector2(CELL - 0.3, CELL - 0.3)
	warn_mesh = FX.mesh(vis, wm, warn_mat, Vector3(0, 0.035, 0))
	warn_mesh.visible = false


func is_open() -> bool:
	return state == 2


func is_safe() -> bool:
	return mode >= 1 and state == 0


# 崩れる予告 (中ボスが呼ぶ)
func warn(delay: float, opened: Callable = Callable()) -> void:
	if state != 0:
		return
	state = 1
	t = delay
	on_open = opened
	warn_mesh.visible = true


# 触手が引っこんだあと、穴を少しだけ開けておいて元に戻す
func release_hold(linger: float = 2.5) -> void:
	hold = false
	if state == 2:
		t = minf(t, linger)


func _process(delta: float) -> void:
	var p = game.player
	match state:
		0:
			if mode == 0:
				var pp: Vector3 = p.global_position
				if game.level.cell_of(pp) == cell and pp.y < 0.4 and pp.y > -0.5 and p.is_on_floor() and not p.captured and not p.frozen:
					state = 1
					t = 0.32
					warn_mesh.visible = true
					game.sfx.play("crack")
		1:
			t -= delta
			vis.position = Vector3(randf_range(-0.04, 0.04), 0, randf_range(-0.04, 0.04))
			warn_mat.albedo_color.a = 0.25 + 0.35 * absf(sin(t * 18.0))
			if t <= 0.0:
				_open()
		2:
			if not hold:
				t -= delta
			if t <= 0.0:
				restore()


func _open() -> void:
	state = 2
	t = 4.0 if mode == 0 else 4.5
	warn_mesh.visible = false
	vis.position = Vector3.ZERO
	shape.set_deferred("disabled", true)
	var tw := create_tween()
	tw.tween_property(vis, "position:y", -3.2, 0.45).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void: vis.visible = false)
	FX.pop(game.level, global_position + Vector3(0, 0.3, 0), Color(0.7, 0.7, 0.8), 1.2)
	game.sfx.play_at("crumble", global_position)
	if mode == 0:
		revealed = true
	if on_open.is_valid():
		var f := on_open
		on_open = Callable()
		f.call()


func restore() -> void:
	if state == 0:
		return
	state = 0
	hold = false
	on_open = Callable()
	warn_mesh.visible = false
	shape.set_deferred("disabled", false)
	vis.visible = true
	vis.position = Vector3(0, -1.0, 0)
	create_tween().tween_property(vis, "position:y", 0.0, 0.35)
	if crack != null:
		crack.visible = revealed
