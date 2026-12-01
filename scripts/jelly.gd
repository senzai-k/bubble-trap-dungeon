extends Node3D
# 泡クラゲ: 頭上をふわふわ漂って近づき、真上から色つきの泡を降らせる。
#  相手が「縮小」している間だけは、かさを広げてゆっくり下りてきて、すっぽり丸呑みする (jelly_gulp.gd)。
#  下りてくるところは走って避けられる。呑まれると、しばらくしてシャボン玉に包まれた状態で吐き出される。

const FX = preload("res://scripts/fx.gd")
const Gulp = preload("res://scripts/jelly_gulp.gd")
const HOVER := 3.0

const HOLD_TIME := 5.0       # 取り込んでから吐き出すまで
const ESCAPE_POWER := 10.0   # 自動で吐き出さない設定のとき、抜け出すのに必要な連打の量
const SPIT_POWER := 10.0     # 吐き出すときのシャボン玉の膜の厚さ

var game
var hp := 2
var hit_radius := 0.8
var drop_t := 1.5
var t := 0.0
var flash := 0.0
var awake := false
var bell: Node3D
var bell_mat: StandardMaterial3D
var tentacles: Array = []
var kind := "bind"
var gulp: RefCounted         # 丸呑みの動き (jelly_gulp.gd)


func _ready() -> void:
	add_to_group("target")
	add_to_group("enemy")
	add_to_group("jelly")
	var kinds: Array = game.bubble_kinds("jelly", game.level.def.get("jelly_kinds", ["bind", "float", "heavy"]))
	kind = kinds[randi() % kinds.size()]
	var col := FX.kind_color(kind).lerp(Color(1.0, 0.7, 0.95), 0.45)
	bell = Node3D.new()
	bell.position.y = HOVER
	add_child(bell)
	bell_mat = FX.mat(Color(col.r, col.g, col.b, 0.55), 0.2, 0.0, 0.8)
	bell_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	FX.mesh(bell, FX.sphere(0.7, 18), bell_mat, Vector3.ZERO, Vector3.ZERO, Vector3(1, 0.7, 1))
	var core := FX.bubble(0.35, col, 0.5, 0.08)
	core.position.y = -0.05
	bell.add_child(core)
	var tm := FX.mat(Color(col.r, col.g, col.b, 0.6), 0.3, 0.0, 0.6)
	for i in 6:
		var a := TAU * i / 6.0
		var piv := Node3D.new()
		piv.position = Vector3(cos(a) * 0.45, -0.25, sin(a) * 0.45)
		bell.add_child(piv)
		FX.mesh(piv, FX.capsule(0.04, 1.1), tm, Vector3(0, -0.55, 0))
		var tip := FX.bubble(0.09, col, 0.5, 0.05)
		tip.position = Vector3(0, -1.1, 0)
		piv.add_child(tip)
		tentacles.append(piv)
	gulp = Gulp.new()
	gulp.setup(self, {"hover": HOVER, "low": 0.62, "held": 1.5, "grow": 1.75, "reach": 0.85,
		"hold": HOLD_TIME, "escape": ESCAPE_POWER, "power": SPIT_POWER, "name": "泡クラゲ", "color": col})
	t = randf() * 6.0
	drop_t = randf_range(1.0, 2.0)


func aim_point() -> Vector3:
	return global_position + Vector3(0, bell.position.y, 0)


# ---- 丸呑み (player.gd が呼ぶ) ----

func belly_pos() -> Vector3:
	return gulp.belly_pos()


func spit(broke: bool = false) -> void:
	gulp.spit(broke)


func on_player_left() -> void:
	gulp.on_player_left()


func exit_point() -> Vector3:
	return gulp.exit_point()


func holding() -> bool:
	return gulp.mode == "hold"


func _process(delta: float) -> void:
	t += delta
	var pulse := 1.0 + sin(t * 3.0) * 0.08
	if flash > 0.0:
		flash -= delta
		bell_mat.emission_energy_multiplier = 0.8 + flash * 10.0
	var p = game.player
	var pp: Vector3 = p.global_position
	var to := pp - global_position
	to.y = 0.0
	var d := to.length()
	if d < 15.0 and not p.frozen and game.level.los(aim_point(), pp + Vector3(0, 1.2, 0)):
		awake = true
	elif d > 22.0:
		awake = false
	# 丸呑みの動き (下りてくる / 呑んでいる / 戻る)。その間は、ほかの動きをしない
	var busy: bool = gulp.tick(delta, awake)
	var size: float = gulp.size
	bell.scale = Vector3(pulse, 2.0 - pulse, pulse) * size
	hit_radius = 0.8 * size
	for i in tentacles.size():
		var tp: Node3D = tentacles[i]
		tp.rotation = Vector3(sin(t * 2.0 + i) * 0.25, 0, cos(t * 1.7 + i * 1.3) * 0.25) + gulp.tentacle_tilt(tp)
	if busy:
		return
	bell.position.y = move_toward(bell.position.y, HOVER + sin(t * 1.4) * 0.25, delta * 1.6)
	if not awake or p.captured:
		return
	if d > 0.6:
		var step := to / d * minf(1.7, d) * delta
		var np := position + step
		if not game.level.solid_at(np, 0.7):
			position = np
	drop_t -= delta
	if d < 3.2 and drop_t <= 0.0:
		drop_t = randf_range(1.8, 2.4)
		var o := aim_point() + Vector3(0, -0.5, 0)
		for i in 4:
			var a := TAU * i / 4.0 + randf()
			var v := Vector3(cos(a) * 0.9, -3.2, sin(a) * 0.9) + to.normalized() * 0.5
			game.level.shoot(kind, o + Vector3(cos(a) * 0.3, 0, sin(a) * 0.3), v, 0.33, 3.0, 0.0, 11.0)
		game.sfx.play_at("drop", global_position, -3.0)


func on_needle(_dir: Vector3) -> void:
	hp -= 1
	flash = 0.3
	awake = true
	game.sfx.play_at("hit", global_position)
	if hp <= 0:
		game.stat_kills += 1
		FX.pop(game.level, aim_point(), FX.kind_color(kind), 1.0)
		for i in 5:
			var a := TAU * i / 5.0
			game.level.shoot(kind, aim_point(), Vector3(cos(a) * 3.0, 1.0, sin(a) * 3.0), 0.28, 1.2, 0.0, 8.0)
		game.sfx.play_at("bigpop", global_position, -2.0)
		remove_from_group("jelly")
		queue_free()
