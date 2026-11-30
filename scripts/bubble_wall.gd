extends StaticBody3D
# 泡の壁: その場に浮かんで道をふさぐ大きなシャボン玉 (体ごとぶつかって通れない)。
#  hard = true : 金の縞の割れない泡。針もはじく。
#  hard = false: 針で割れるが、regrow 秒たつとまた膨らむ。
#  life > 0 なら、その秒数が過ぎるとはじけて消える (泡の魔女の置く泡)。
#  touch = true: 触れると、その泡の色の効果を受ける (泡の魔女の柱 / 泡の林の柱 / ギャラリーの見本)。
#  hide_slime(): 中に中泡スライムがひそむ「罠泡」にする。針で割ると飛び出す (割らなければ、ふつうの泡と同じ)。

const FX = preload("res://scripts/fx.gd")
const MimicEyes = preload("res://scripts/mimic_eyes.gd")

var game
var radius := 1.8
var hard := false
var life := -1.0
var regrow := 7.0
var kind := "capture"
var hit_radius := 1.8
var alive := true
var t := 0.0
var bob := 0.0
var grown := false
var touch := false
var free_pick := false        # ギャラリーの見本の泡 (出禁の設定を受けない)
var touch_cd := 0.0
var squish := 0.0
var mesh: MeshInstance3D
var col: CollisionShape3D
var mimic := false            # 中に中泡スライムがいる
var mimic_rearm := false      # ギャラリー: 出てきたスライムがいなくなったら、また入る
var mimic_slime: Node3D = null
var eyes: Node3D = null


func _ready() -> void:
	add_to_group("bubble_target")
	collision_layer = 2
	collision_mask = 0
	hit_radius = radius
	add_to_group("bubble_wall")
	col = CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = radius * 0.94
	col.shape = sh
	col.position.y = radius
	add_child(col)
	mesh = FX.kind_bubble(kind, radius, hard)
	mesh.position.y = radius
	add_child(mesh)
	bob = randf() * TAU
	_grow()
	if not hard:
		add_to_group("target")


# 罠泡にする
func hide_slime(rearm: bool = false) -> void:
	mimic = true
	mimic_rearm = rearm
	if eyes == null:
		eyes = MimicEyes.new()
		eyes.game = game
		eyes.radius = radius
		eyes.position.y = radius
		add_child(eyes)
	eyes.visible = alive
	eyes.process_mode = Node.PROCESS_MODE_INHERIT


func _drop_eyes() -> void:
	if eyes != null:
		eyes.visible = false
		eyes.process_mode = Node.PROCESS_MODE_DISABLED


func aim_point() -> Vector3:
	return global_position + Vector3(0, radius, 0)


func _grow() -> void:
	grown = false
	mesh.visible = true
	mesh.scale = Vector3.ONE * radius * 0.1
	var tw := mesh.create_tween()
	tw.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(mesh, "scale", Vector3.ONE * radius, 0.45)
	tw.tween_callback(func() -> void: grown = true)


func _process(delta: float) -> void:
	bob += delta
	if alive and grown:
		var w := 1.0 + sin(bob * 2.2) * 0.025 + squish * 0.12
		mesh.scale = Vector3(w, 2.0 - w, w) * radius
		squish = move_toward(squish, 0.0, delta * 3.0)
		if touch:
			_touch(delta)
		# ギャラリー: 出てきたスライムがいなくなったら、また中に入る
		if mimic_rearm and not mimic and not is_instance_valid(mimic_slime):
			hide_slime(true)
	if life > 0.0:
		life -= delta
		if life <= 0.0:
			_burst()
			queue_free()
			return
	if not alive:
		t -= delta
		if t <= 0.0:
			# プレイヤーが中にいる間は膨らまない
			var pp: Vector3 = game.player.global_position
			if Vector2(pp.x - global_position.x, pp.z - global_position.z).length() > radius + 0.8:
				alive = true
				col.set_deferred("disabled", false)
				_grow()
				add_to_group("target")
				game.sfx.play_at("blub", global_position, -4.0)


# 触れた → 泡の効果を受けて、ぷるんと押し返される
func _touch(delta: float) -> void:
	touch_cd = maxf(0.0, touch_cd - delta)
	var p = game.player
	if touch_cd > 0.0 or p.captured or p.frozen:
		return
	var c := aim_point()
	var pc: Vector3 = p.global_position + Vector3(0, 0.9, 0)
	var rel := pc - c
	if rel.length() > radius + 0.6:
		return
	touch_cd = 1.4
	squish = 1.0
	var out := Vector3(rel.x, 0, rel.z)
	if out.length() < 0.05:
		out = Vector3.BACK
	out = out.normalized()
	game.sfx.play_at("boing", global_position, -3.0)
	if p.invuln > 0.0:
		p.push(out * 6.0)
		return
	p.ban_free = free_pick
	p.hit_by_bubble(kind, 13.0, out * 6.0)
	p.ban_free = false
	if not p.captured:
		p.knock(out * 4.5 + Vector3(0, 1.5, 0), 0.22)


func on_needle(_dir: Vector3) -> void:
	if hard or not alive:
		return
	game.stat_pops += 1
	alive = false
	t = regrow
	col.set_deferred("disabled", true)
	mesh.visible = false
	remove_from_group("target")
	_burst()
	if mimic:
		mimic = false
		_drop_eyes()
		mimic_slime = game.level.release_mimic(global_position)


func _burst() -> void:
	FX.pop(game.level, aim_point(), FX.kind_color(kind) if not hard else Color(1.0, 0.85, 0.4), radius)
	game.sfx.play_at("bigpop", global_position, -4.0)
