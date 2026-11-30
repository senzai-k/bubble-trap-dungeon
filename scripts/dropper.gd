extends Node3D
# 天井で待ち伏せるシャボン玉。天井に半分めり込んでいて、うっすらとしか見えない。
# ときどき落ちる小さなしずくが目印。真下を通ると一気に落ちてくる。
# one_shot = true のときはボスの「泡の雨」として使う (予告マーカーつき)

const FX = preload("res://scripts/fx.gd")
const Squeeze = preload("res://scripts/squeeze.gd")

const RAIN_Y := 3.72
const RADIUS := 1.2

var game
var one_shot := false
var hard := false
var delay := 0.0
var power := 20.0
var hit_radius := 1.2
var state := 0  # 0 待機, 1 落下, 2 再生待ち, 3 予告
var t := 0.0
var vy := 0.0
var hang_y := 3.72
var drip_t := 2.0
var bub: MeshInstance3D
var bub_mat: ShaderMaterial
var marker: MeshInstance3D
var targetable := false


func _ready() -> void:
	add_to_group("bubble_target")
	bub = FX.bubble(RADIUS, Color(0.8, 0.92, 1.0), 0.15, 0.05)
	bub_mat = bub.material_override
	add_child(bub)
	if one_shot:
		hang_y = RAIN_Y
		state = 3
		t = delay
		marker = FX.mesh(self, FX.cyl(1.45, 1.45, 0.02, 24), FX.mat(Color(1.0, 0.4, 0.8, 0.45), 0.5, 0.0, 1.5), Vector3(0, 0.04, 0))
		bub.scale = Vector3.ONE * 0.1
		create_tween().tween_property(bub, "scale", Vector3.ONE * RADIUS, maxf(0.1, delay))
	else:
		# 天井に半分埋まった、ほとんど透明な泡
		hang_y = game.level.ceil_h(game.level.cell_of(global_position)) - 0.15
		_camouflage(true)
		drip_t = randf_range(1.0, 4.0)
	bub.position.y = hang_y
	if hard:
		FX.set_hard(bub_mat)
	_set_target(true)


func _camouflage(on: bool) -> void:
	bub_mat.set_shader_parameter("alpha_mul", 0.32 if on else 1.0)
	bub_mat.set_shader_parameter("wobble", 0.008 if on else 0.05)


func _set_target(on: bool) -> void:
	if on == targetable or (on and hard):
		return
	targetable = on
	if on:
		add_to_group("target")
	else:
		remove_from_group("target")


func aim_point() -> Vector3:
	if state == 0:
		return global_position + Vector3(0, hang_y - 0.75, 0)
	return global_position + Vector3(0, bub.position.y, 0)


func _process(delta: float) -> void:
	var p = game.player
	var pp: Vector3 = p.global_position
	var d := Vector2(pp.x - position.x, pp.z - position.z).length()
	match state:
		0:
			bub.position.y = hang_y + sin(Time.get_ticks_msec() * 0.002 + position.x) * 0.03
			drip_t -= delta
			if drip_t <= 0.0:
				drip_t = randf_range(2.5, 5.0)
				_drip()
			if d < 2.0 and not p.captured and not p.frozen:
				state = 1
				vy = 6.0
				_camouflage(false)
				game.sfx.play_at("drop", global_position)
		3:
			t -= delta
			if marker != null:
				marker.scale = Vector3.ONE * (1.0 + 0.08 * sin(t * 20.0))
			if t <= 0.0:
				state = 1
				vy = 4.0
		1:
			vy += 34.0 * delta
			bub.position.y -= vy * delta
			if bub.position.y <= 1.15:
				if d < 1.7 and pp.y < 2.3 and not p.captured and p.invuln <= 0.0 and not p.frozen:
					if game.opt("drop_style") == 1:
						_press_down(p)
					else:
						p.capture(power, "天井から降ってきた大きなシャボン玉に包まれた!")
				else:
					FX.pop(game.level, global_position + Vector3(0, 1.1, 0), Color(0.8, 0.92, 1.0), RADIUS)
					game.sfx.play_at("pop", global_position, -2.0)
				_finish()
		2:
			t -= delta
			if t <= 0.0:
				state = 0
				bub.visible = true
				bub.position.y = hang_y
				bub.scale = Vector3.ONE * 0.1
				_camouflage(true)
				create_tween().tween_property(bub, "scale", Vector3.ONE * RADIUS, 0.6)
				_set_target(true)


# オプション「天井の泡の包み方: 押し倒してむにゅっと」: あお向けに押し倒されて、上から泡に押しつぶされる
func _press_down(p) -> void:
	var at: Vector3 = p.global_position
	at.y = maxf(game.level.floor_h(at), 0.0)
	var sq := Squeeze.make(game, "above", at, {
		"yaw": p.face_yaw, "power": power, "colors": [Color(0.8, 0.92, 1.0)],
		"wrap_msg": "むにゅうぅぅ… 上からのしかかった大きなシャボン玉に、まるごと包み込まれた!",
		"free_msg": "ぷるんっ! 上の泡を押しのけて、起き上がった!"})
	if p.start_squeeze(sq):
		game.message("むにゅっ! 大きなシャボン玉に押し倒された! 連打で押し返せ!", 2.5)


# すぐに天井へ戻す (狭い通路で追いかけっこが始まるとき)
func rearm() -> void:
	if one_shot or state == 0:
		return
	state = 0
	bub.visible = true
	bub.position.y = hang_y
	bub.scale = Vector3.ONE * RADIUS
	_camouflage(true)
	_set_target(true)


# 目印のしずく (小さな泡がぽとりと落ちる)
func _drip() -> void:
	var drop := FX.bubble(0.07, Color(0.85, 0.95, 1.0), 0.2, 0.0)
	game.level.add_child(drop)
	var start := global_position + Vector3(randf_range(-0.4, 0.4), hang_y - 1.0, randf_range(-0.4, 0.4))
	drop.global_position = start
	var tw := drop.create_tween()
	tw.tween_property(drop, "global_position:y", 0.05, 0.75).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_callback(drop.queue_free)


func _finish() -> void:
	if one_shot:
		queue_free()
		return
	state = 2
	t = 7.0
	bub.visible = false
	_set_target(false)


func on_needle(_dir: Vector3) -> void:
	if state == 2:
		return
	game.stat_pops += 1
	FX.pop(game.level, aim_point(), Color(0.8, 0.92, 1.0), RADIUS)
	game.sfx.play_at("bigpop", global_position, -4.0)
	_finish()
