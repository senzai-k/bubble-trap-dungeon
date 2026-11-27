extends Node3D
# ステージの仕掛け: 天井の大泡 (巨大泡スライムの戦いの場)
#  天井の金の口から、大きな泡がぶら下がっている。針で割ると、どっと下へ落ちる。
#   ・真下に巨大泡スライムがいれば、下じきにして潰せる (体力が減り、しばらく動けない。針のダメージ2倍)
#   ・真下にプレイヤーがいれば、プレイヤーが包まれる
#  落ちたあとは、しばらくするとまた膨らむ。
#  針の狙いは、スライムが真下にいるとき (大泡が金色に光る) は大泡を優先し、
#  そうでないときは、ほかに的がないときだけ大泡に向く (aim_bias。player._throw_needle が読む)。

const FX = preload("res://scripts/fx.gd")

const HANG_Y := 8.3          # ぶら下がる高さ (泡の中心)。跳んだスライムより上
const RADIUS := 1.05
const CATCH_R := 1.8         # 落ちた所で、プレイヤーや小さなスライムが巻き込まれる広さ
const REACH := 0.8           # スライムの体のふちが、真下からこの距離までなら下じきにできる
const FALL_G := 22.0
const REGROW := 14.0
const TINT := Color(0.8, 1.0, 0.92)          # ふだんの色
const TINT_ARMED := Color(1.0, 0.82, 0.25)   # 下じきにできるときの色

var game
var state := 0               # 0 ぶら下がっている / 1 落ちている / 2 また膨らむのを待っている
var hit_radius := RADIUS
var t := 0.0
var wait_t := 0.0            # また膨らむまでの残り秒
var vy := 0.0
var bub: MeshInstance3D
var bub_mat: ShaderMaterial
var ring_mat: StandardMaterial3D
var ring: MeshInstance3D
var was_ready := false


func _ready() -> void:
	add_to_group("bubble_target")
	add_to_group("big_bubble")
	var top: float = game.level.ceil_h(game.level.cell_of(global_position))
	var gold := FX.mat(Color(1.0, 0.82, 0.38), 0.3, 0.8, 0.5)
	# 天井の金の口
	var pipe := maxf(0.2, top - (HANG_Y + RADIUS * 0.8))
	FX.mesh(self, FX.cyl(0.22, 0.22, pipe, 12), gold, Vector3(0, top - pipe * 0.5, 0))
	FX.mesh(self, FX.torus(0.28, 0.46), gold, Vector3(0, HANG_Y + RADIUS * 0.82, 0), Vector3.ZERO, Vector3(1, 0.7, 1))
	bub = FX.bubble(1.0, TINT, 0.35, 0.05)
	bub_mat = bub.material_override
	bub.scale = Vector3.ONE * RADIUS
	bub.position.y = HANG_Y
	add_child(bub)
	# 中に、小さな泡がぎっしり
	for i in 7:
		var s := FX.bubble(1.0, Color(0.9, 1.0, 1.0), 0.3, 0.06)
		var a := TAU * i / 7.0
		s.position = Vector3(cos(a) * 0.45, sin(a * 2.0) * 0.3 - 0.15, sin(a) * 0.45)
		s.scale = Vector3.ONE * 0.24
		bub.add_child(s)
	# 床の輪 (落ちる場所)。下じきにできるときは金色に光る
	ring_mat = FX.mat(Color(0.8, 1.0, 0.92, 0.35), 0.4, 0.0, 0.5)
	ring = FX.mesh(self, FX.torus(CATCH_R - 0.12, CATCH_R), ring_mat, Vector3(0, 0.04, 0), Vector3.ZERO, Vector3(1, 0.1, 1))
	_set_target(true)


func _set_target(on: bool) -> void:
	if on and not is_in_group("target"):
		add_to_group("target")
	elif not on and is_in_group("target"):
		remove_from_group("target")


func aim_point() -> Vector3:
	return global_position + Vector3(0, bub.position.y, 0)


# 針の狙いの優先度 (小さいほど先に狙う)
func aim_bias() -> float:
	return -3.0 if armed() else 100.0


# 下にいるボス (下じきにできる相手。いなければ null)
func _boss_below() -> Node3D:
	var b = game.boss
	if b == null or not is_instance_valid(b) or not b.has_method("can_be_crushed") or not b.can_be_crushed():
		return null
	if Vector2(b.global_position.x - global_position.x, b.global_position.z - global_position.z).length() > b.body_r() + REACH:
		return null
	return b


# いま割れば、スライムを下じきにできる
func armed() -> bool:
	return state == 0 and _boss_below() != null


func _process(delta: float) -> void:
	t += delta
	match state:
		0:
			bub.position.y = HANG_Y + sin(t * 1.7 + position.x) * 0.07
			var on := armed()
			if on and not was_ready:
				game.sfx.play_at("blub", global_position, 2.0)
				game.boss.hint_big_bubble()
			was_ready = on
			_show_armed(on)
		1:
			vy += FALL_G * delta
			bub.position.y -= vy * delta
			var b := _boss_below()
			if b != null and bub.position.y - RADIUS <= b.body_top():
				_splash(b)
			elif bub.position.y <= RADIUS:
				_splash(null)
		2:
			wait_t -= delta
			if wait_t <= 0.0:
				reset()


# 下じきにできる合図: 大泡が金色になって脈打つ。床の輪は、スライムの体に隠れないように外へ広がる
func _show_armed(on: bool) -> void:
	var k := 0.5 + 0.5 * sin(t * 9.0)
	bub_mat.set_shader_parameter("tint", TINT_ARMED if on else TINT)
	bub_mat.set_shader_parameter("tint_amount", 0.6 + 0.35 * k if on else 0.35)
	if bub.scale.x > RADIUS * 0.95:
		bub.scale = Vector3.ONE * RADIUS * (1.06 + 0.09 * k if on else 1.0)
	var wide := 1.0
	if on:
		wide = (game.boss.body_r() * 1.1 + 0.35 + 0.15 * k) / CATCH_R
	ring.scale = Vector3(wide, 0.1, wide)
	ring_mat.albedo_color = Color(1.0, 0.85, 0.35, 0.95) if on else Color(TINT.r, TINT.g, TINT.b, 0.35)
	ring_mat.emission = TINT_ARMED if on else TINT
	ring_mat.emission_energy_multiplier = 1.0 + 1.8 * k if on else 0.5


# 落ちはじめる
func _drop() -> void:
	state = 1
	vy = 2.0
	was_ready = false
	ring.scale = Vector3(1.0, 0.1, 1.0)
	_set_target(false)
	game.sfx.play_at("drop", aim_point(), 3.0)


func _splash(b: Node3D) -> void:
	var at := aim_point()
	state = 2
	wait_t = REGROW
	bub.visible = false
	ring.visible = false
	FX.pop(game.level, at, Color(0.8, 1.0, 0.92), RADIUS * 1.8)
	for i in 8:
		var a := TAU * i / 8.0
		FX.pop(game.level, Vector3(at.x + cos(a) * CATCH_R, maxf(0.3, at.y - 1.0), at.z + sin(a) * CATCH_R), Color(0.9, 1.0, 1.0), 0.5)
	game.sfx.play_at("bigpop", at, 3.0)
	if b != null:
		b.crush()
	var p = game.player
	var pp: Vector3 = p.global_position
	if Vector2(pp.x - global_position.x, pp.z - global_position.z).length() < CATCH_R and pp.y < at.y and not p.captured and p.invuln <= 0.0 and not p.frozen:
		p.capture(16.0, "天井の大泡がどっと落ちてきて、包み込まれた!")
	# 巻き込まれた小さな泡スライムは、はじける
	for n in get_tree().get_nodes_in_group("summoned"):
		if n.is_in_group("enemy") and not n.is_queued_for_deletion():
			if Vector2(n.global_position.x - global_position.x, n.global_position.z - global_position.z).length() < CATCH_R:
				for i in 2:
					if not n.is_queued_for_deletion():
						n.on_needle(Vector3.DOWN)


# また膨らむ
func reset() -> void:
	state = 0
	was_ready = false
	bub_mat.set_shader_parameter("tint", TINT)
	bub_mat.set_shader_parameter("tint_amount", 0.35)
	bub.visible = true
	ring.visible = true
	bub.position.y = HANG_Y
	bub.scale = Vector3.ONE * 0.1
	create_tween().tween_property(bub, "scale", Vector3.ONE * RADIUS, 0.8).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_set_target(true)


func on_needle(_dir: Vector3) -> void:
	if state != 0:
		return
	game.stat_pops += 1
	_drop()
