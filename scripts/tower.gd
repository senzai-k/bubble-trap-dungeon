extends Node3D
# 泡の大塔: 第2層と中層のあいだの、縦に長い塔。てっぺんから、いちばん下の魔法陣まで降りる。
#  ・塔は泡の水で満たされていて、水面がゆっくり下がる。水面から出てきた足場を乗り継いで降りていく。
#  ・足場は「下からはすり抜けて乗れるが、上からは抜けられない」。大きな踊り場は、ふちを回りこんで降りる。
#  ・水面から、上昇するシャボン玉がのぼってくる (針で割れる)。当たると包まれて、何段か上の足場までゆっくり戻される。
#    水に落ちたときも、泡に包まれて、直前に立っていた足場まで戻される。勢いよく打ち上げることはしない。

const FX = preload("res://scripts/fx.gd")
const CELL := 4.0

const TOP_H := 24.0          # いちばん上の足場の高さ
const STEP_H := 1.5          # 足場 1 段の高さの差 (下から跳んで乗れる高さ)
const STEPS := 16            # 床までの段数
const RADIUS := 6.8          # 足場を並べる輪の半径
const TURN := 0.87           # 1 段ごとに回る角度 (ラジアン。約 50 度)
const PAD := 3.4             # ふつうの足場の大きさ
const DECK := 7.4            # 踊り場の大きさ
const DECK_AT := [4, 8, 12]  # 踊り場になる段
const CHECK_AT := 8          # 灯火のある踊り場
const A0 := PI * 0.5         # いちばん上の足場の向き
const HALF := 10.0           # 塔の内側の半分の広さ

const WATER_START := TOP_H - 0.9
const WATER_WAIT := 4.0      # 水が下がりはじめるまで
const WATER_SPEED := 0.42    # 水面が下がる速さ (m/秒)
const RISE_SPEED := 1.5      # 上昇するシャボン玉の速さ
const RISE_R := 0.75
const RISE_GAP := [2.2, 3.6] # 出てくる間隔
const RISE_MAX := 6
const BACK_STEPS := 3        # 上昇するシャボン玉に当たると戻される段数
const CARRY_SPEED := 3.2     # 運び戻される速さ (ゆっくり)

# 一方通行の足場の当たりは、カメラがすり抜ける別の層に置く
const PLATFORM_LAYER := 4


# 上昇するシャボン玉 1 つ
class Riser extends Node3D:
	var game
	var tower
	var hit_radius := 0.75
	var dead := false
	var age := 0.0
	var phase := 0.0

	func _ready() -> void:
		add_to_group("target")
		add_to_group("bubble_target")
		add_to_group("shot")
		# 飾りの泡と見分けられるように、濃い水色で明るく光り、まわりに白い輪と小さな泡をつれている
		var m := FX.bubble(0.75, Color(0.1, 0.65, 1.0), 0.85, 0.08)
		(m.material_override as ShaderMaterial).set_shader_parameter("glow", 1.7)
		add_child(m)
		var rim := FX.mat(Color(0.85, 0.98, 1.0, 0.75), 0.3, 0.0, 2.0)
		FX.mesh(self, FX.torus(0.8, 0.87), rim, Vector3.ZERO, Vector3.ZERO, Vector3(1, 0.3, 1))
		for i in 4:
			var small := FX.bubble(0.13 + 0.03 * i, Color(0.4, 0.85, 1.0), 0.6, 0.05)
			small.position = Vector3(cos(i * 1.7) * 0.35, -0.85 - 0.28 * i, sin(i * 1.7) * 0.35)
			add_child(small)
		phase = randf() * TAU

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
		FX.pop(game.level, global_position, Color(0.55, 0.85, 1.0), 0.75)
		game.sfx.play_at("pop", global_position, -4.0)
		queue_free()


var game
var pads: Array = []        # {at: Vector3 (上の面のまん中), half: Vector2, body, col, step}
var water_y := WATER_START
var wait := WATER_WAIT
var rise_cd := 4.0
var last_pad := 0           # 直前に立っていた足場の番号 (pads の番号)
var drained := false
var greeted := false
var risers_on := true       # テスト用: false で上昇する泡を止める
var drain_on := true        # テスト用: false で水面を止める
var t := 0.0
var water: MeshInstance3D
var water_mat: StandardMaterial3D
var surface_foam: MultiMeshInstance3D
var foam_base: Array = []


# 足場の上の面のまん中 (段 0 がてっぺん)。塔のまん中からの相対位置
static func step_pos(i: int) -> Vector3:
	var a := A0 + TURN * i
	var r := RADIUS - (0.8 if DECK_AT.has(i) else 0.0)
	return Vector3(cos(a) * r, TOP_H - STEP_H * i, sin(a) * r)


# 塔のまん中 (地図の 7x7 のまん中)
static func axis_pos() -> Vector3:
	return Vector3(3.5 * CELL, 0.0, 3.5 * CELL)


# 開始の向き: 次の足場のほう
static func start_yaw() -> float:
	var d := step_pos(1) - step_pos(0)
	return atan2(-d.x, -d.z)


func _ready() -> void:
	var lv = game.level
	global_position = axis_pos()
	lv.tower = self
	var stone: Material = lv.floor_mat
	var deck_mat: Material = lv.floor_mat_alt
	for i in STEPS:
		var deck := DECK_AT.has(i)
		var size := DECK if deck else (4.4 if i == 0 else PAD)
		_add_pad(step_pos(i), Vector2(size, size) * 0.5, deck_mat if deck else stone, i)
	_build_walls()
	_build_water()
	# てっぺんが出発点、まん中の踊り場に灯火
	lv.start_pos = axis_pos() + step_pos(0)
	lv.spawn_pickup("checkpoint", axis_pos() + step_pos(CHECK_AT))
	if lv.def.get("gallery_arena", false):
		var back: Node3D = lv._add(lv.PickupScript, axis_pos() + step_pos(0) + Vector3(1.5, 0, 0.9), {"kind": "warp", "arena": ""})
		back.set("warp_cd", 3.0)
		lv._make_sign(back.position + Vector3(0, 3.0, 0), "ギャラリーへ戻る", 0.5)
	lv._make_sign(axis_pos() + step_pos(0) + Vector3(0, 3.2, 0), "泡の大塔\n水面が下がると足場が出てくる。いちばん下の魔法陣を目指そう", 0.62)


func _add_pad(at: Vector3, half: Vector2, mat: Material, step: int) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = PLATFORM_LAYER
	body.collision_mask = 0
	body.position = at
	add_child(body)
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(half.x * 2.0, 0.3, half.y * 2.0)
	col.shape = box
	col.position.y = -0.15
	body.add_child(col)
	FX.mesh(body, FX.box(box.size), mat, Vector3(0, -0.15, 0))
	# ふちの金の線と、下についた泡 (下からは抜けられる、薄い足場の目印)
	var trim := FX.mat(Color(1.0, 0.85, 0.5), 0.4, 0.6, 0.5)
	for s in [-1.0, 1.0]:
		FX.mesh(body, FX.box(Vector3(half.x * 2.0, 0.06, 0.07)), trim, Vector3(0, 0.0, half.y * s))
		FX.mesh(body, FX.box(Vector3(0.07, 0.06, half.y * 2.0)), trim, Vector3(half.x * s, 0.0, 0))
	for k in (10 if half.x > 2.5 else 4):
		var b := FX.bubble(randf_range(0.22, 0.45), Color(0.75, 0.9, 1.0), 0.3, 0.04)
		b.position = Vector3(randf_range(-half.x * 0.75, half.x * 0.75), -0.45, randf_range(-half.y * 0.75, half.y * 0.75))
		body.add_child(b)
	pads.append({"at": axis_pos() + at, "half": half, "body": body, "col": col, "step": step})


# 層の壁より上の、塔の高い壁と灯り
func _build_walls() -> void:
	var lv = game.level
	var low: float = lv.WALL_TOP
	var high: float = float(lv.def.get("ceil", 30.0)) + 1.0
	var h := high - low
	var solid := StaticBody3D.new()
	add_child(solid)
	for dv in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
		var d: Vector3 = dv
		var size := Vector3(CELL, h, HALF * 2.0) if absf(d.x) > 0.5 else Vector3(HALF * 2.0 + CELL * 2.0, h, CELL)
		var at := d * (HALF + CELL * 0.5) + Vector3(0, low + h * 0.5, 0)
		FX.mesh(self, FX.box(size), lv.wall_mat, at)
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = size
		cs.shape = bs
		cs.position = at
		solid.add_child(cs)
	var lcol: Color = lv.def["light"]
	var orb_mat := FX.mat(lcol.lerp(Color.WHITE, 0.3), 0.3, 0.0, 3.0)
	for i in 8:
		var a := TAU * i / 8.0 * 2.0 + 0.4
		var p := Vector3(cos(a) * 7.6, 3.0 + i * 3.2, sin(a) * 7.6)
		FX.mesh(self, FX.sphere(0.28, 12), orb_mat, p)
		var l := OmniLight3D.new()
		l.light_color = lcol
		l.light_energy = 2.0
		l.omni_range = 14.0
		l.position = p
		add_child(l)
	# 壁に貼りついた泡
	var rng := RandomNumberGenerator.new()
	rng.seed = 5150
	for i in 90:
		var side := rng.randi() % 4
		var u := rng.randf_range(-9.4, 9.4)
		var y := rng.randf_range(0.6, TOP_H + 4.0)
		var p := Vector3(u, y, HALF - 0.05)
		match side:
			1:
				p = Vector3(u, y, -HALF + 0.05)
			2:
				p = Vector3(HALF - 0.05, y, u)
			3:
				p = Vector3(-HALF + 0.05, y, u)
		var b := FX.bubble(rng.randf_range(0.2, 0.7), Color(0.7, 0.85, 1.0), 0.25, 0.03)
		(b.material_override as ShaderMaterial).set_shader_parameter("alpha_mul", 0.55)
		b.position = p
		add_child(b)


func _build_water() -> void:
	water_mat = FX.mat(Color(0.5, 0.75, 1.0, 0.42), 0.15, 0.0, 0.35)
	water_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	water = FX.mesh(self, FX.box(Vector3(HALF * 2.0 - 0.1, 1.0, HALF * 2.0 - 0.1)), water_mat, Vector3.ZERO)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = FX.sphere(1.0, 10)
	mm.instance_count = 110
	var rng := RandomNumberGenerator.new()
	rng.seed = 909
	for i in mm.instance_count:
		foam_base.append([Vector3(rng.randf_range(-9.6, 9.6), rng.randf_range(-0.12, 0.08), rng.randf_range(-9.6, 9.6)), rng.randf_range(0.16, 0.42)])
	surface_foam = MultiMeshInstance3D.new()
	surface_foam.multimesh = mm
	surface_foam.material_override = FX.mat(Color(0.93, 0.97, 1.0, 0.6), 0.2, 0.0, 0.3)
	surface_foam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(surface_foam)
	_place_water()


func _place_water() -> void:
	var depth := maxf(water_y, 0.02)
	water.scale = Vector3(1.0, depth, 1.0)
	water.position = Vector3(0, depth * 0.5, 0)
	water.visible = water_y > 0.05
	surface_foam.visible = water.visible
	if not water.visible:
		return
	var mm := surface_foam.multimesh
	for i in foam_base.size():
		var off: Vector3 = foam_base[i][0]
		var r: float = foam_base[i][1]
		var y := water_y + off.y + sin(t * 1.8 + i) * 0.06
		mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(r, r * 0.6, r)), Vector3(off.x, y, off.z)))


# ---- 足場 ----

func _over(pad: Dictionary, pos: Vector3, margin: float = 0.0) -> bool:
	var at: Vector3 = pad["at"]
	var half: Vector2 = pad["half"]
	return absf(pos.x - at.x) < half.x + margin and absf(pos.z - at.z) < half.y + margin


# その地点の下にある、いちばん高い床の高さ (level.floor_h がこれを使う)
func floor_at(pos: Vector3) -> float:
	var best := 0.0
	for pad in pads:
		var y: float = (pad["at"] as Vector3).y
		if y <= pos.y + 0.35 and y > best and _over(pad, pos):
			best = y
	return best


# いま立っている足場の番号 (なければ -1)
func standing_pad(p) -> int:
	if not p.is_on_floor():
		return -1
	var pos: Vector3 = p.global_position
	for i in pads.size():
		if absf(pos.y - (pads[i]["at"] as Vector3).y) < 0.25 and _over(pads[i], pos, 0.35):
			return i
	return -1


# 下からはすり抜け、上からは乗れる: 足がその足場より上にあるときだけ、当たりをつける
func _physics_process(_delta: float) -> void:
	var p = game.player
	var pos: Vector3 = p.global_position
	var falling: bool = p.velocity.y <= 0.05
	for pad in pads:
		var top: float = (pad["at"] as Vector3).y
		var solid: bool = pos.y >= top - (0.22 if falling else 0.03)
		var col: CollisionShape3D = pad["col"]
		if col.disabled == solid:
			col.disabled = not solid


# ---- 毎フレーム ----

func _process(delta: float) -> void:
	t += delta
	var p = game.player
	if p.frozen:
		return
	var pos: Vector3 = p.global_position
	if not greeted and game.state == game.PLAY:
		greeted = true
		game.message("泡の水面がゆっくり下がっていく… 出てきた足場を乗り継いで、いちばん下の魔法陣を目指そう!", 5.0)
	if wait > 0.0:
		wait -= delta
	elif drain_on and water_y > 0.0:
		water_y = maxf(0.0, water_y - WATER_SPEED * delta)
	if water_y <= 0.0 and not drained:
		drained = true
		game.message("泡の水が引ききった! 底の魔法陣へ降りよう", 3.5)
	_place_water()
	var on := standing_pad(p)
	if on >= 0 and not p.captured:
		last_pad = on
	# 水に落ちた
	if water_y > 0.05 and pos.y < water_y - 0.3 and not p.captured and p.squeeze == null:
		_fall_in(p)
	# 上昇するシャボン玉
	rise_cd -= delta
	if rise_cd <= 0.0:
		rise_cd = randf_range(RISE_GAP[0], RISE_GAP[1])
		if risers_on and water_y > 0.4 and not p.captured and pos.y - water_y < 14.0:
			spawn_riser(randf() < 0.6)
	for n in get_children():
		if n is Riser and not n.dead:
			_move_riser(n, delta)


# aimed: プレイヤーの真下あたりから
func spawn_riser(aimed: bool, at: Vector3 = Vector3.INF) -> Node3D:
	var count := 0
	for n in get_children():
		if n is Riser and not n.dead:
			count += 1
	if count >= RISE_MAX:
		return null
	var p = game.player
	var start := at
	if start == Vector3.INF:
		var c := axis_pos()
		if aimed:
			start = p.global_position + Vector3(randf_range(-1.2, 1.2), 0, randf_range(-1.2, 1.2))
		else:
			start = c + Vector3(randf_range(-8.0, 8.0), 0, randf_range(-8.0, 8.0))
		start.x = clampf(start.x, c.x - 8.8, c.x + 8.8)
		start.z = clampf(start.z, c.z - 8.8, c.z + 8.8)
		start.y = maxf(water_y - 0.2, 0.6)
	var r := Riser.new()
	r.game = game
	r.tower = self
	add_child(r)
	r.global_position = start
	game.sfx.play_at("blub", start, -8.0)
	return r


func _move_riser(r: Riser, delta: float) -> void:
	r.age += delta
	r.global_position += Vector3(sin(r.age * 1.7 + r.phase) * 0.25, RISE_SPEED, cos(r.age * 1.3 + r.phase) * 0.25) * delta
	if r.global_position.y > TOP_H + 4.0 or r.age > 20.0:
		r.burst()
		return
	var p = game.player
	if p.captured or p.frozen or p.invuln > 0.0:
		return
	var mid: Vector3 = p.global_position + Vector3(0, 0.9 * p.size_scale, 0)
	if mid.distance_to(r.global_position) < RISE_R + 0.4:
		r.burst()
		_lift(p)


# 戻す先の足場: step 段より上で、水面から出ているもの
func _pad_for(step: int) -> int:
	var i := clampi(step, 0, pads.size() - 1)
	while i > 0 and (pads[i]["at"] as Vector3).y < water_y + 0.6:
		i -= 1
	return i


func _current_step(pos: Vector3) -> int:
	return clampi(floori((TOP_H - pos.y) / STEP_H + 0.35), 0, STEPS)


func _lift(p) -> void:
	var i := _pad_for(_current_step(p.global_position) - BACK_STEPS)
	_carry_to(p, i, "上昇するシャボン玉に包まれた! ぷかぷかと、上の足場まで戻されていく…", 12.0)


func _fall_in(p) -> void:
	var i := _pad_for(last_pad)
	FX.pop(game.level, p.global_position + Vector3(0, 0.6, 0), Color(0.6, 0.85, 1.0), 1.4)
	_carry_to(p, i, "とぷんっ… 泡の水に落ちた! シャボン玉に包まれて、さっきの足場へ運び戻される…", 10.0)


func _carry_to(p, i: int, msg: String, power: float) -> void:
	var goal: Vector3 = pads[i]["at"]
	var from: Vector3 = p.global_position
	var high := maxf(goal.y, from.y) + 1.3
	var path: Array = [Vector3(from.x, high, from.z), Vector3(goal.x, high, goal.z), goal + Vector3(0, 0.5, 0)]
	p.capture(power, msg, {"force": true, "carry": path, "speed": CARRY_SPEED, "after": 5.0, "tint": Color(0.6, 0.85, 1.0)})
	last_pad = i
	rise_cd = maxf(rise_cd, 3.0)
