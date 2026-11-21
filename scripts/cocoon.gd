extends Node3D
# 泡の繭: 床にうずくまる白い泡のかたまり。近づくと、まわりから泡の膜がせり上がって閉じ、
#  シャボン玉のドームの中に閉じ込められる。ドームの中は歩けるが外へは出られない。
#  外の罠や敵は健在なので、外から泡を撃ち込まれる。膜を針で何回か突くと割れて解放される。

const FX = preload("res://scripts/fx.gd")

const R := 2.7
const TRIGGER_R := 2.0
const HITS := 4
const CLOSE_T := 0.55
const MAX_T := 16.0     # 何もできなくても、これだけたつと膜が薄くなってはじける
const REARM := 10.0

var game
var state := 0          # 0 待機, 1 閉じていく, 2 閉じた, 3 休み
var t := 0.0
var hp := HITS
var instant := false    # true: 置かれた瞬間に閉じる (分岐路の罠から)
var one_time := false   # true: 1回はじけたら消える
var pod: Node3D
var films: Array = []
var dome: Node3D
var dome_mats: Array = []
var pod_bubbles: Array = []
var pulse := 0.0


func _ready() -> void:
	add_to_group("cocoon")
	pod = Node3D.new()
	add_child(pod)
	# ふだんの姿: 白っぽい泡が寄り集まった、まゆのようなかたまり
	for i in 9:
		var a := TAU * i / 9.0
		var r := 0.45 if i % 2 == 0 else 0.25
		var b := FX.bubble(randf_range(0.22, 0.36), Color(0.95, 0.97, 1.0), 0.4, 0.05)
		b.position = Vector3(cos(a) * r, 0.25 + randf() * 0.35, sin(a) * r)
		pod.add_child(b)
		pod_bubbles.append(b)
	var top := FX.bubble(0.42, Color(0.95, 0.97, 1.0), 0.45, 0.05)
	top.position = Vector3(0, 0.55, 0)
	top.scale = Vector3(0.42, 0.55, 0.42)
	pod.add_child(top)
	# 閉じるときにせり上がる膜 (6枚)
	for i in 6:
		var pivot := Node3D.new()
		pivot.rotation.y = TAU * i / 6.0
		add_child(pivot)
		var hinge := Node3D.new()
		hinge.position = Vector3(0, 0, -R)
		pivot.add_child(hinge)
		var f := FX.bubble(1.0, Color(0.9, 0.95, 1.0), 0.25, 0.04)
		f.scale = Vector3(1.55, R * 0.95, 0.12)
		f.position = Vector3(0, R * 0.9, 0)
		hinge.add_child(f)
		hinge.visible = false
		films.append(hinge)
	# 閉じたドーム (外から見る面と、中から見る面)
	dome = Node3D.new()
	dome.visible = false
	add_child(dome)
	for flip in [false, true]:
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 1.0
		sm.height = 2.0
		sm.radial_segments = 32
		sm.rings = 16
		sm.flip_faces = flip
		mi.mesh = sm
		var m := FX.bubble_mat(Color(0.9, 0.95, 1.0), 0.2, 0.03)
		if flip:
			m.set_shader_parameter("alpha_mul", 0.55)
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.scale = Vector3(R, R * 0.85, R)
		mi.position.y = 0.3
		dome.add_child(mi)
		dome_mats.append(m)
	if instant:
		_close()


func is_closed() -> bool:
	return state == 2


func _ellipse(pos: Vector3) -> float:
	var rel := pos - (global_position + Vector3(0, 0.3, 0))
	return Vector3(rel.x / R, rel.y / (R * 0.85), rel.z / R).length()


# 針がドームの膜を横切ったか (中から突いても外から突いても)
func needle_hits(pos: Vector3, prev: Vector3) -> bool:
	if state != 2:
		return false
	var a := _ellipse(prev)
	var b := _ellipse(pos)
	return (a < 1.0) != (b < 1.0) or absf(b - 1.0) < 0.06


func on_needle(_dir: Vector3) -> void:
	if state != 2:
		return
	hp -= 1
	game.sfx.play_at("pop", global_position, -2.0)
	pulse = 1.0
	if hp <= 0:
		_burst("パチンッ! 泡の繭の膜を突き破った!")
	else:
		game.message(tr("泡の繭の膜がたわんだ! あと %d 回!") % hp, 1.4)


func _process(delta: float) -> void:
	var p = game.player
	var pp: Vector3 = p.global_position
	var d := Vector2(pp.x - global_position.x, pp.z - global_position.z).length()
	t -= delta
	match state:
		0:
			for i in pod_bubbles.size():
				var b: Node3D = pod_bubbles[i]
				b.position.y += sin(Time.get_ticks_msec() * 0.003 + i) * 0.0015
			if d < TRIGGER_R and absf(pp.y - global_position.y) < 1.5 and not p.captured and not p.frozen and p.invuln <= 0.0:
				_close()
		1:
			var u := 1.0 - clampf(t / CLOSE_T, 0.0, 1.0)
			for h in films:
				(h as Node3D).rotation.x = lerpf(0.0, -1.2, u)
			if t <= 0.0:
				state = 2
				t = MAX_T
				for h in films:
					(h as Node3D).visible = false
				dome.visible = true
				game.sfx.play_at("capture", global_position, -2.0)
				game.message(tr("泡の膜が閉じて、シャボン玉のドームに閉じ込められた! 膜を針で %d 回突いて破れ!") % HITS, 3.5)
		2:
			pulse = move_toward(pulse, 0.0, delta * 3.0)
			for m in dome_mats:
				(m as ShaderMaterial).set_shader_parameter("pulse", pulse)
			if d > R + 1.5:
				# 帰還の泡などで外へ運ばれた
				_burst("")
				return
			if t <= 0.0:
				_burst("泡の繭の膜が薄くなって、ぱちんとはじけた…")
		3:
			if t <= 0.0 and d > R + 1.5:
				state = 0
				hp = HITS
				pod.visible = true
				pod.scale = Vector3.ONE * 0.2
				create_tween().tween_property(pod, "scale", Vector3.ONE, 0.6)


func _close() -> void:
	state = 1
	t = CLOSE_T
	hp = HITS
	pod.visible = false
	for h in films:
		(h as Node3D).visible = true
		(h as Node3D).rotation.x = 0.0
	game.sfx.play_at("blub", global_position, 1.0)
	FX.pop(game.level, global_position + Vector3(0, 0.5, 0), Color(0.95, 0.97, 1.0), 0.8)


func _physics_process(_delta: float) -> void:
	if state == 1 or state == 2:
		_hold_inside(game.player)


# ドームの中から出られない (中は自由に歩ける)
func _hold_inside(p) -> void:
	if p.frozen:
		return
	var c := global_position
	var rel: Vector3 = p.global_position - c
	rel.y = 0.0
	var lim := R - 0.5
	if rel.length() > lim:
		var n := rel.normalized()
		p.global_position = Vector3(c.x + n.x * lim, p.global_position.y, c.z + n.z * lim)
		var out: float = p.velocity.dot(n)
		if out > 0.0:
			p.velocity -= n * out


func _burst(msg: String) -> void:
	state = 3
	t = REARM
	dome.visible = false
	for h in films:
		(h as Node3D).visible = false
	FX.pop(game.level, global_position + Vector3(0, 1.3, 0), Color(0.9, 0.95, 1.0), R)
	game.sfx.play_at("bigpop", global_position, 0.0)
	if msg != "":
		game.message(msg, 2.5)
		game.stat_pops += 1
	if one_time:
		queue_free()
