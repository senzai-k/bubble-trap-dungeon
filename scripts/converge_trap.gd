extends Node3D
# 寄せ集まる泡の罠: 床の小さな泡の輪を踏むと、まわりのいろいろな向きから泡が押し寄せてくる。
#  輪の外へ走り出るか、集まる前に針で泡を割る (3 つ割れば、まとまらずに消える)。
#  まん中に残っていると、泡にぎゅうぎゅう挟まれる (squeeze.gd)。押し返せないと、ひとつの大きな泡になって包まれる。

const FX = preload("res://scripts/fx.gd")
const Squeeze = preload("res://scripts/squeeze.gd")

const TRIGGER := 1.25
const COUNT := 6
const SPAWN_R := 3.7
const GATHER_T := 1.3     # 泡が集まるまでの秒数
const CLOSE_EASE := 0.55  # 挟まれてから膜が閉じるまでの長さの倍 (小さいほど速く取り込まれる。squeeze.gd の ease)
const CATCH_R := 1.7      # この中にいると挟まれる
const NEED := 4           # これだけ残っていないと、挟めない
const REARM := 9.0
const DUR_TOTAL := 4.0    # 泡が 2 種類ずつ 2 つ当たったことにして、効果時間をのばす (種類が少ないほど長い。2 種類なら 2 倍、1 種類なら 4 倍)


# 集まってくる泡 1 つ (針で割れる)
class Orb extends Node3D:
	var game
	var trap
	var kind := "capture"
	var hit_radius := 0.5
	var from := Vector3.ZERO
	var dead := false

	func _ready() -> void:
		add_to_group("target")
		add_to_group("bubble_target")
		var m := FX.kind_bubble(kind, 0.5)
		add_child(m)

	func aim_point() -> Vector3:
		return global_position

	func on_needle(_dir: Vector3) -> void:
		if dead:
			return
		game.stat_pops += 1
		burst()

	func burst() -> void:
		if dead:
			return
		dead = true
		FX.pop(game.level, global_position, FX.kind_color(kind), 0.5)
		game.sfx.play_at("pop", global_position, -6.0)
		queue_free()


var game
var state := 0        # 0 待っている / 1 集まっている / 2 挟んでいる / 3 休み
var t := 0.0
var center := Vector3.ZERO
var orbs: Array = []
var dots: Array = []
var ring_mat: StandardMaterial3D
var hinted := false


func _ready() -> void:
	# 目印: 床の細い輪と、ぷつぷつ浮かぶ小さな泡 (よく見ればわかる)
	ring_mat = FX.mat(Color(0.8, 0.92, 1.0, 0.28), 0.4, 0.0, 0.5)
	FX.mesh(self, FX.torus(TRIGGER - 0.07, TRIGGER), ring_mat, Vector3(0, 0.03, 0), Vector3.ZERO, Vector3(1, 0.2, 1))
	for i in 7:
		var ang := TAU * i / 7.0
		var b := FX.bubble(randf_range(0.07, 0.13), Color(0.85, 0.95, 1.0), 0.2, 0.05)
		b.position = Vector3(cos(ang) * TRIGGER * 0.8, 0.1, sin(ang) * TRIGGER * 0.8)
		add_child(b)
		dots.append(b)


func _kinds() -> Array:
	var pool: Array = game.bubble_kinds("trap", game.level.def.get("debuffs", ["bind"])).filter(
		func(k: String) -> bool: return not (k in ["capture", "return", "bounce", "rainbow"]))
	if pool.is_empty():
		pool = ["capture"]
	var out: Array = []
	var first: String = pool[randi() % pool.size()]
	var second: String = pool[randi() % pool.size()]
	for i in COUNT:
		out.append(first if i % 2 == 0 else second)
	return out


func trigger() -> void:
	state = 1
	t = 0.0
	center = global_position
	orbs.clear()
	var kinds := _kinds()
	var a0 := randf() * TAU
	for i in COUNT:
		var ang := a0 + TAU * i / float(COUNT)
		var o := Orb.new()
		o.game = game
		o.trap = self
		o.kind = kinds[i]
		o.from = center + Vector3(cos(ang) * SPAWN_R, 0.55 + 0.9 * float(i % 3) * 0.5, sin(ang) * SPAWN_R)
		o.position = o.from - global_position
		add_child(o)
		orbs.append(o)
	game.sfx.play_at("charge", global_position, -4.0)
	if not hinted:
		hinted = true
		game.message("まわりから泡が寄ってくる! 輪の外へ走り出るか、針で泡を割れ!", 3.0)


func _alive() -> Array:
	return orbs.filter(func(o) -> bool: return is_instance_valid(o) and not o.dead)


func _clear() -> void:
	for o in _alive():
		o.burst()
	orbs.clear()


func _catch() -> void:
	var p = game.player
	var pp: Vector3 = p.global_position
	var left := _alive()
	var inside := Vector2(pp.x - center.x, pp.z - center.z).length() < CATCH_R and absf(pp.y - center.y) < 1.8
	if left.size() < NEED or not inside or p.captured or p.frozen or p.invuln > 0.0:
		_clear()
		_rest()
		return
	var kinds: Array = []
	var colors: Array = []
	for o in left:
		colors.append(FX.kind_color(o.kind))
		if not kinds.has(o.kind):
			kinds.append(o.kind)
	# 泡効果の累積がオンのときだけ、効果時間をのばす
	var mult := maxf(1.0, DUR_TOTAL / float(maxi(kinds.size(), 1))) if p.stacks() else 1.0
	var wrap_text := tr("むぎゅぎゅっ… 寄り集まった泡がひとつに合体して、まるごと包み込まれた!")
	if mult > 1.0:
		wrap_text += "  " + tr("(重なった泡の効果が長引く!)")
	var s := Squeeze.make(game, "converge", Vector3(pp.x, maxf(game.level.floor_h(pp), 0.0), pp.z), {
		"colors": colors, "kinds": kinds, "yaw": p.face_yaw, "power": 18.0, "ease": CLOSE_EASE, "dur_mult": mult,
		"wrap_msg": wrap_text,
		"on_end": func(_result: String) -> void: _rest()})
	_clear()
	if p.start_squeeze(s):
		state = 2
		game.message("むぎゅっ! まわりの泡に挟まれた! 連打で押し返せ!", 2.5)
	else:
		_rest()


func _rest() -> void:
	state = 3
	t = REARM
	ring_mat.albedo_color.a = 0.08
	for d in dots:
		(d as Node3D).visible = false


func _process(delta: float) -> void:
	var p = game.player
	var pp: Vector3 = p.global_position
	for i in dots.size():
		(dots[i] as Node3D).position.y = 0.1 + 0.06 * sin(Time.get_ticks_msec() * 0.003 + i * 1.3)
	match state:
		0:
			if p.captured or p.frozen or p.invuln > 0.0:
				return
			if Vector2(pp.x - position.x, pp.z - position.z).length() < TRIGGER and absf(pp.y - position.y) < 0.9:
				trigger()
		1:
			t += delta
			var u := clampf(t / GATHER_T, 0.0, 1.0)
			var e := u * u * (3.0 - 2.0 * u)
			for o in _alive():
				var goal: Vector3 = center + Vector3(0, 1.0, 0) + (o.from - center - Vector3(0, 1.0, 0)) * 0.24
				o.global_position = o.from.lerp(goal, e)
			if _alive().is_empty():
				_rest()
			elif u >= 1.0:
				_catch()
		3:
			t -= delta
			if t <= 0.0:
				state = 0
				ring_mat.albedo_color.a = 0.28
				for d in dots:
					(d as Node3D).visible = true
