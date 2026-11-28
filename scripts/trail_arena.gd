extends Node3D
# 追跡の間: 部屋のまん中まで入ると、部屋全体が巨大な泡の繭 (ドーム) に包まれて出られなくなる。
#  自分が数秒前に通った道すじを、割れない大きなシャボン玉がそっくりそのまま追いかけてくる。
#  追いつかれると「ころころ…」とシャボン玉ごと部屋の外まで転がし出される (やり直し)。
#  ときどき床から泡があふれて水位が上がる。泡に足を取られると遅くなるので、少し高いブロックへ逃げる。
#  時間まで耐えれば繭がはじけ、ごほうびの宝箱が出る。一度耐えきれば、この層ではもう起こらない。

const FX = preload("res://scripts/fx.gd")
const ChestScript = preload("res://scripts/chest.gd")
const FloodScript = preload("res://scripts/flood.gd")
const CELL := 4.0

const DURATION := 28.0
const LAG := 2.4          # 何秒前の自分を追いかけてくるか
const RADIUS := 1.05
const START_DELAY := 1.6
const DOME_R := 12.8      # (はじけるときの泡の位置に使う)
# 泡の繭は「角の丸い四角」(超楕円)。部屋の四隅まで中に入るので、すみの罠にもさわれる
const DOME_HALF := 13.85  # 見た目の半幅 (部屋の壁のすぐ内側)
const DOME_LIM := 13.4    # プレイヤーが動ける半幅
const DOME_H := 4.7       # 天井 (5) の下に収まる高さ。上の方は丸くすぼまって見える
const DOME_Q := 3.0       # 縦の丸み (小さいほど上が丸い)
const DOME_P := 10.0      # 大きいほど四角に近い

var game
var room_org := Vector2i.ZERO
var open_cells: Array = []     # 出入口 (部屋の中の端のマス)
var repeatable := false        # true: 耐えきったあとも、部屋を出ればまた挑める (ギャラリー)
var state := 0                 # 0 待機, 1 作動中, 2 クリア済み, 3 クリア後 (部屋を出るのを待つ)
var t := 0.0
var trail: Array = []          # [時刻, 位置]
var clock := 0.0
var ball: MeshInstance3D
var ball_on := false
var reform_t := 0.0
var dome: Node3D
var dome_mats: Array = []
var dome_pulse := 0.0
var entry_cell := Vector2i.ZERO
var flood: Node3D
var ghost_t := 0.0
var rewarded := false


func _ready() -> void:
	ball = FX.kind_bubble("capture", RADIUS, true)
	ball.material_override.set_shader_parameter("tint", Color(1.0, 0.7, 0.85))
	ball.material_override.set_shader_parameter("tint_amount", 0.35)
	ball.visible = false
	add_child(ball)
	# 床のまん中の紋章 (ここが罠の部屋だという目印)
	var c: Vector3 = _mid()
	var rune := FX.mat(Color(1.0, 0.6, 0.85, 0.5), 0.4, 0.0, 0.8)
	FX.mesh(self, FX.torus(2.4, 2.6), rune, c + Vector3(0, 0.02, 0), Vector3.ZERO, Vector3(1, 0.02, 1))
	FX.mesh(self, FX.torus(1.2, 1.3), rune, c + Vector3(0, 0.02, 0), Vector3.ZERO, Vector3(1, 0.02, 1))
	# 泡の繭 (作動中だけ見える)。外から見る面と中から見る面
	dome = Node3D.new()
	dome.visible = false
	add_child(dome)
	dome.position = c
	for flip in [false, true]:
		var mi := MeshInstance3D.new()
		mi.mesh = _dome_mesh(flip)
		var m := FX.bubble_mat(Color(1.0, 0.75, 0.9), 0.3, 0.015)
		m.set_shader_parameter("alpha_mul", 0.7 if flip else 1.0)
		m.set_shader_parameter("alpha_base", 0.1)   # 壁に沿った膜でも見えるよう、少し濃いめ
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.scale = Vector3(DOME_HALF, DOME_H, DOME_HALF)
		dome.add_child(mi)
		dome_mats.append(m)
	# 水位の上がる泡だまり (作動中だけ動く)
	flood = FloodScript.new()
	flood.set("game", game)
	flood.set("room_org", room_org)
	flood.set("linked", true)
	game.level.add_child(flood)


func _mid() -> Vector3:
	return game.level.center(room_org + Vector2i(3, 3))


# 角の丸い四角の泡の繭のメッシュ: 球の頂点を、横は超楕円 (四隅まで届く)、縦は壁ぎわが立ち上がる形に引き伸ばす
static func _dome_mesh(flip: bool) -> ArrayMesh:
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 64
	sm.rings = 32
	sm.flip_faces = flip
	var arr: Array = sm.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var orig_n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	for i in verts.size():
		var v: Vector3 = verts[i]
		var r := Vector2(v.x, v.z).length()
		if r < 0.00001:
			continue
		var cx := absf(v.x) / r
		var cz := absf(v.z) / r
		var sq := 1.0 / pow(pow(cx, DOME_P) + pow(cz, DOME_P), 1.0 / DOME_P)
		var side := pow(maxf(0.0, 1.0 - pow(absf(v.y), DOME_Q)), 1.0 / DOME_Q)
		var k := sq * side / r
		verts[i] = Vector3(v.x * k, v.y, v.z * k)
	# 法線を形に合わせて作り直す (継ぎ目の頂点は位置でまとめる)
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var acc: Dictionary = {}
	for t in range(0, idx.size(), 3):
		var a: Vector3 = verts[idx[t]]
		var fn: Vector3 = (verts[idx[t + 1]] - a).cross(verts[idx[t + 2]] - a)
		for j in 3:
			var key := Vector3i((verts[idx[t + j]] * 2000.0).round())
			acc[key] = acc.get(key, Vector3.ZERO) + fn
	var norms := PackedVector3Array()
	norms.resize(verts.size())
	for i in verts.size():
		var n: Vector3 = acc.get(Vector3i((verts[i] * 2000.0).round()), Vector3.ZERO)
		n = n.normalized() if n.length() > 0.0 else orig_n[i]
		if n.dot(orig_n[i]) < 0.0:
			n = -n
		norms[i] = n
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_TANGENT] = null
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return am


# 超楕円の「ものさし」: 1 未満なら繭の内側
func _sq_norm(x: float, z: float) -> float:
	return pow(pow(absf(x) / DOME_LIM, DOME_P) + pow(absf(z) / DOME_LIM, DOME_P), 1.0 / DOME_P)


func _inner(pos: Vector3) -> bool:
	var cc: Vector2i = game.level.cell_of(pos)
	return cc.x >= room_org.x + 1 and cc.y >= room_org.y + 1 and cc.x <= room_org.x + 5 and cc.y <= room_org.y + 5


func _process(delta: float) -> void:
	var p = game.player
	match state:
		0:
			if _inner(p.global_position) and not p.captured and not p.frozen and game.state == game.PLAY:
				_begin()
		1:
			_run(delta, p)
		3:
			if not game.level.in_room(p.global_position, room_org):
				state = 0
	if dome.visible:
		dome_pulse = move_toward(dome_pulse, 0.0, delta * 2.0)
		for m in dome_mats:
			(m as ShaderMaterial).set_shader_parameter("pulse", dome_pulse)


func _begin() -> void:
	state = 1
	t = DURATION
	clock = 0.0
	trail.clear()
	ball_on = false
	reform_t = START_DELAY
	entry_cell = _nearest_open(game.player.global_position)
	_seal(true)
	flood.activate(true)
	game.sfx.play("door")
	game.sfx.play("charge", -2.0)
	game.message(tr("部屋じゅうが巨大な泡の繭に包まれた! 自分の通った跡をシャボン玉が追いかけてくる… 追いつかれたら部屋の外へ転がし出される! %d 秒耐えろ!") % int(DURATION), 4.5)


func _nearest_open(pos: Vector3) -> Vector2i:
	var best: Vector2i = open_cells[0] if not open_cells.is_empty() else room_org + Vector2i(3, 0)
	var bd := 1e9
	for oc in open_cells:
		var d: float = game.level.center(oc).distance_to(Vector3(pos.x, 0, pos.z))
		if d < bd:
			bd = d
			best = oc
	return best


func _physics_process(_delta: float) -> void:
	if state != 1:
		return
	var p = game.player
	if p.frozen or p.is_carried():
		return
	# 繭の中から出られない (中は自由に動ける)
	var c := _mid()
	var rel: Vector3 = p.global_position - c
	rel.y = 0.0
	var sn := _sq_norm(rel.x, rel.z)
	if sn > 1.0:
		var inside := rel / sn
		p.global_position = Vector3(c.x + inside.x, p.global_position.y, c.z + inside.z)
		var g := Vector3(signf(rel.x) * pow(absf(inside.x) / DOME_LIM, DOME_P - 1.0), 0.0,
			signf(rel.z) * pow(absf(inside.z) / DOME_LIM, DOME_P - 1.0))
		var n := g.normalized() if g.length() > 0.0001 else rel.normalized()
		var out: float = p.velocity.dot(n)
		if out > 0.0:
			p.velocity -= n * out
		if dome_pulse < 0.2:
			dome_pulse = 0.6
			game.sfx.play_at("boing", p.global_position, -8.0)


func _run(delta: float, p) -> void:
	var lv = game.level
	if not lv.in_room(p.global_position, room_org) or game.state == game.GAMEOVER:
		# 転がし出された / 帰還の泡で運ばれた / 力尽きた → 仕切り直し
		_abort()
		return
	if p.is_carried():
		return
	clock += delta
	if not p.captured:
		t -= delta
	game.event_text = tr("追跡の間  残り %d 秒") % int(ceil(maxf(t, 0.0)))
	# 自分の位置を記録
	trail.append([clock, p.global_position + Vector3(0, RADIUS - 0.1, 0)])
	while trail.size() > 2 and float(trail[1][0]) < clock - LAG - 0.5:
		trail.pop_front()
	if reform_t > 0.0:
		reform_t -= delta
		if reform_t <= 0.0:
			ball_on = true
			ball.visible = true
			ball.scale = Vector3.ONE * 0.1
			create_tween().tween_property(ball, "scale", Vector3.ONE * RADIUS, 0.4)
			ball.global_position = _trail_at(clock - LAG)
			game.sfx.play_at("blub", ball.global_position, 0.0)
	if ball_on:
		var want := _trail_at(clock - LAG)
		var prev := ball.global_position
		ball.global_position = prev.lerp(want, minf(1.0, delta * 10.0))
		var mv := ball.global_position - prev
		mv.y = 0.0
		if mv.length() > 0.001:
			ball.rotate(Vector3.UP.cross(mv.normalized()).normalized(), mv.length() / RADIUS)
		# 追いつかれた → ころころ… 部屋の外まで転がし出される (ほかの泡の中にいても)
		var pc: Vector3 = p.global_position + Vector3(0, 0.9, 0)
		if pc.distance_to(ball.global_position) < RADIUS + 0.45 and not p.frozen and (p.captured or p.invuln <= 0.0):
			_roll_out(p)
			return
	# ときどき、跡に残った泡がはじけて小さな泡になる (動き続けないと危ない)
	ghost_t -= delta
	if ghost_t <= 0.0 and ball_on:
		ghost_t = 2.2
		var kinds: Array = game.bubble_kinds("trap", game.level.def.get("debuffs", ["bind"]))
		var base := ball.global_position
		for i in 3:
			var a := randf() * TAU
			var dir := Vector3(cos(a), 0, sin(a))
			lv.shoot(kinds[randi() % kinds.size()], base + dir * (RADIUS + 0.4), dir * 3.5, 0.28, 2.0, 0.0, 10.0)
	if t <= 0.0:
		_clear()


func _roll_out(p) -> void:
	var lv = game.level
	var path: Array = []
	var from: Vector2i = lv.cell_of(p.global_position)
	var cells: Array = lv._corridor_path(from, entry_cell, room_org)
	if cells.is_empty():
		cells = [entry_cell]
	for c in cells:
		path.append(lv.center(c, lv.cell_h(c) + 0.9))
	# 出入口の外へ
	var dv := Vector2i.ZERO
	if entry_cell.x == room_org.x:
		dv = Vector2i(-1, 0)
	elif entry_cell.x == room_org.x + 6:
		dv = Vector2i(1, 0)
	elif entry_cell.y == room_org.y:
		dv = Vector2i(0, -1)
	else:
		dv = Vector2i(0, 1)
	path.append(lv.center(entry_cell + dv, 0.9))
	var out2: Vector2i = entry_cell + dv * 2
	if lv.is_ground_cell(out2) and not lv.solid_cell(out2):
		path.append(lv.center(out2, lv.cell_h(out2) + 0.9))
	ball_on = false
	ball.visible = false
	game.sfx.play_at("roll", p.global_position, 2.0)
	p.roll_away(path, "追跡のシャボン玉に追いつかれた! ころころ… シャボン玉ごと部屋の外まで転がし出される!", 7.5, 6.0)
	game.event_text = ""


func _trail_at(time: float) -> Vector3:
	if trail.is_empty():
		return game.player.global_position
	if float(trail[0][0]) >= time:
		return trail[0][1]
	for i in range(1, trail.size()):
		var t1: float = trail[i][0]
		if t1 >= time:
			var t0: float = trail[i - 1][0]
			var u := (time - t0) / maxf(t1 - t0, 0.0001)
			return (trail[i - 1][1] as Vector3).lerp(trail[i][1], u)
	return trail[trail.size() - 1][1]


func _pop_ball() -> void:
	if not ball_on:
		return
	ball_on = false
	ball.visible = false
	FX.pop(game.level, ball.global_position, Color(1.0, 0.75, 0.9), RADIUS)
	game.sfx.play_at("bigpop", ball.global_position, -2.0)
	trail.clear()
	reform_t = 4.5


func is_sealed() -> bool:
	return dome.visible


func _seal(on: bool) -> void:
	if on:
		dome.visible = true
		dome.scale = Vector3(1.0, 0.05, 1.0)
		var tw := create_tween()
		tw.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(dome, "scale", Vector3.ONE, 0.7)
		dome_pulse = 1.0
		game.sfx.play_at("capture", _mid(), 2.0)
	elif dome.visible:
		dome.visible = false
		var c := _mid()
		for i in 6:
			var a := TAU * i / 6.0
			FX.pop(game.level, c + Vector3(cos(a) * DOME_R * 0.8, 2.0, sin(a) * DOME_R * 0.8), Color(1.0, 0.75, 0.9), 2.0)
		game.sfx.play_at("bigpop", game.player.global_position, 0.0)


func _abort() -> void:
	state = 0
	_pop_ball()
	ball_on = false
	ball.visible = false
	reform_t = 0.0
	_seal(false)
	flood.activate(false)
	game.event_text = ""


func _clear() -> void:
	state = 3 if repeatable else 2
	_pop_ball()
	reform_t = 0.0
	_seal(false)
	flood.activate(false)
	game.event_text = ""
	game.sfx.play("clear", -4.0)
	if rewarded:
		game.message("耐えきった! 泡の繭がはじけた。", 3.0)
		return
	rewarded = true
	game.message("耐えきった! 泡の繭がはじけて出られるようになった。部屋のまん中にごほうびの宝箱が現れた!", 4.0)
	var lv = game.level
	var c: Vector2i = room_org + Vector2i(3, 3)
	var pos: Vector3 = lv.center(c, lv.cell_h(c))
	if lv.solid_cell(c) or lv.ch(c) != ".":
		pos = lv.random_free_near(pos, 2, false)
	var chest: Node3D = ChestScript.new()
	chest.set("game", game)
	chest.set("mimic", false)
	chest.position = pos
	lv.add_child(chest)
	FX.pop(lv, pos + Vector3(0, 1.0, 0), Color(1.0, 0.9, 0.5), 1.0)
