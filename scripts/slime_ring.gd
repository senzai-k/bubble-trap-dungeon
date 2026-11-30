extends Node3D
# スライム包囲: 泡スライムが何体もそばに集まると、まわりをぐるりと取り囲んで、いっせいに寄ってくる。
#  輪が閉じる前に走って抜けるか、スライムを倒して数を減らす。閉じられると、体の色の泡に挟まれる (squeeze.gd)。
#  押し返せないと、囲んだスライムの色の効果をまとめて持った泡に包まれる。何体で囲むかはオプションで変えられる。

const FX = preload("res://scripts/fx.gd")
const Squeeze = preload("res://scripts/squeeze.gd")

const NEAR := 6.0          # この中にいるスライムが数える相手
const RING_R := 2.0        # 取り囲むときの輪の半径
const CLOSE_R := 1.05      # 挟んでいる間の輪の半径
const GATHER_T := 2.4      # 取り囲んでから、輪が閉じるまでの秒数
const ESCAPE_R := 2.7      # 輪のまん中からこれだけ離れれば、抜け出せたことになる
const COOLDOWN := 12.0
const NEED := [3, 2, 4]    # オプション「スライム包囲」の番号 -> 囲むのに要る数 (3 はオフ)

var game
var state := 0             # 0 見張り / 1 取り囲み中 / 2 挟んでいる
var t := 0.0
var cd := 3.0
var center := Vector3.ZERO
var members: Array = []
var angles: Array = []
var sq: Node3D = null
var mark: MeshInstance3D
var mark_mat: StandardMaterial3D


func _ready() -> void:
	mark_mat = FX.mat(Color(0.55, 1.0, 0.85, 0.5), 0.4, 0.0, 1.4)
	mark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mark = FX.mesh(self, FX.torus(0.93, 1.0), mark_mat)
	mark.visible = false


func need() -> int:
	var i: int = game.opt("slime_ring")
	return NEED[i] if i < NEED.size() else 0


func _near_slimes(at: Vector3) -> Array:
	var out: Array = []
	for s in get_tree().get_nodes_in_group("slime"):
		if s.is_queued_for_deletion() or not s.awake:
			continue
		var d: Vector3 = s.global_position - at
		if Vector2(d.x, d.z).length() < NEAR and absf(d.y) < 1.5:
			out.append(s)
	return out


func _valid_members() -> Array:
	return members.filter(func(s) -> bool: return is_instance_valid(s) and not s.is_queued_for_deletion())


func _release(push: bool) -> void:
	for s in _valid_members():
		s.ring_slot = Vector3.INF
		s.cooldown = maxf(s.cooldown, 3.5)
		if push:
			var out: Vector3 = s.global_position - center
			out.y = 0.0
			s.vel = out.normalized() * 5.0
	members.clear()
	mark.visible = false
	state = 0
	cd = COOLDOWN
	sq = null


func _process(delta: float) -> void:
	var p = game.player
	var pp: Vector3 = p.global_position
	match state:
		0:
			cd = maxf(0.0, cd - delta)
			var n := need()
			if n <= 0 or cd > 0.0 or p.captured or p.frozen or p.invuln > 0.0 or not p.is_on_floor():
				return
			var near := _near_slimes(pp)
			if near.size() >= n:
				_begin(near, pp)
		1:
			t += delta
			var alive := _valid_members()
			if alive.size() < need() or need() <= 0:
				game.message("スライムの輪がくずれた!", 1.8)
				_release(false)
				return
			if p.captured or p.frozen:
				_release(false)
				return
			# 輪のまん中は、ゆっくりプレイヤーを追う (走れば抜け出せる)
			var to := Vector3(pp.x - center.x, 0, pp.z - center.z)
			if to.length() > ESCAPE_R:
				game.message("スライムの輪から抜け出した!", 1.8)
				_release(false)
				return
			center += to.limit_length(1.0 * delta)
			var u := clampf(t / GATHER_T, 0.0, 1.0)
			_place_members(lerpf(RING_R, CLOSE_R + 0.25, clampf((u - 0.55) / 0.45, 0.0, 1.0)))
			mark.visible = true
			mark.global_position = center + Vector3(0, 0.05, 0)
			var r := lerpf(RING_R, CLOSE_R, u)
			mark.scale = Vector3(r, 0.12, r)
			mark_mat.albedo_color.a = 0.35 + 0.35 * absf(sin(t * 9.0))
			if u >= 1.0:
				_close()
		2:
			if sq == null or not is_instance_valid(sq):
				_release(false)
				return
			_place_members(lerpf(RING_R * 0.8, CLOSE_R, clampf(sq.press, 0.0, 1.0)))


func _begin(near: Array, pp: Vector3) -> void:
	members = near.slice(0, 6)
	center = Vector3(pp.x, maxf(game.level.floor_h(pp), 0.0), pp.z)
	# いまいる向きに近い順に、まわりへ均等に割りふる
	members.sort_custom(func(a, b) -> bool:
		return atan2(a.global_position.z - pp.z, a.global_position.x - pp.x) < atan2(b.global_position.z - pp.z, b.global_position.x - pp.x))
	var first: Node3D = members[0]
	var a0 := atan2(first.global_position.z - pp.z, first.global_position.x - pp.x)
	angles.clear()
	for i in members.size():
		angles.append(a0 + TAU * i / float(members.size()))
	state = 1
	t = 0.0
	_place_members(RING_R)
	game.sfx.play_at("charge", center, -2.0)
	game.message("泡スライムたちに取り囲まれる! 輪が閉じる前に走り抜けるか、倒して数を減らせ!", 3.0)


func _place_members(r: float) -> void:
	for i in members.size():
		var s = members[i]
		if is_instance_valid(s) and not s.is_queued_for_deletion():
			s.ring_slot = center + Vector3(cos(angles[i]) * r, 0, sin(angles[i]) * r)


# 輪が閉じる: そろっていれば、プレイヤーを挟む
func _close() -> void:
	var p = game.player
	var pp: Vector3 = p.global_position
	var arrived: Array = _valid_members().filter(func(s) -> bool: return Vector2(s.global_position.x - center.x, s.global_position.z - center.z).length() < RING_R + 0.5)
	if arrived.size() < need() or Vector2(pp.x - center.x, pp.z - center.z).length() > 1.3:
		game.message("スライムの輪から抜け出した!", 1.8)
		_release(false)
		return
	var colors: Array = []
	var kinds: Array = []
	for s in arrived:
		colors.append(FX.kind_color(s.kind).lerp(Color(0.4, 0.95, 1.0), 0.25))
		if not kinds.has(s.kind):
			kinds.append(s.kind)
	center = Vector3(pp.x, maxf(game.level.floor_h(pp), 0.0), pp.z)
	sq = Squeeze.make(game, "converge", center, {
		"colors": colors, "kinds": kinds, "yaw": p.face_yaw, "power": 20.0,
		"wrap_msg": "むぎゅうぅ… スライムたちの泡がひとつに溶け合って、色とりどりの泡に包まれた!",
		"free_msg": "ぷるるんっ! スライムたちを押し返して、輪の外へ抜け出した!",
		"on_end": func(result: String) -> void: _release(result == "free")})
	if p.start_squeeze(sq):
		state = 2
		mark.visible = false
		game.message("むぎゅむぎゅっ! スライムたちに挟まれた! 連打で押し返せ!", 2.5)
	else:
		_release(true)
