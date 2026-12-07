extends Node3D
# 泡の大塔: 第3層と泡の魔女の間のあいだの、縦に長い塔。てっぺんから、いちばん下の魔法陣まで降りる。
#  ・塔は泡の水で満たされていて、水面がゆっくり下がる。水面から出てきた足場を乗り継いで降りていく。
#  ・足場は「下からはすり抜けて乗れるが、上からは抜けられない」。大きな踊り場は、ふちを回りこんで降りる。
#  ・水面から、上昇するシャボン玉がのぼってくる (針で割れる)。当たると包まれて、何段か上の足場までゆっくり戻される。
#    水に落ちたときも、泡に包まれて、直前に立っていた足場まで戻される。勢いよく打ち上げることはしない。
#  ・上からは泡の天井がゆっくり下りてくる。追いつかれると泡に包み込まれて、灯がひとつ消え、塔のてっぺんからやり直し。
#    失敗する (追いつかれる / 力尽きる) たびに、天井の下りる速さは知らせずに少しゆるくなる。
#  ・壁の泡大砲、踊り場の泡砲台、ぐるぐる回る「泡の腕」(跳びこえる) がある。どれも、近い高さにいるときだけ動く。
#  ・ピンク色の「もろい足場」は、乗っているとすぐ消える。ふつうの足場も、長く乗っていると消える (しばらくすると戻る)。
#    踊り場といちばん上の足場は消えない。
#  ・「跳ねる泡の足場」は、乗るとぽよんと弾む。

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
const BACK_STEPS := 2        # 上昇するシャボン玉に当たると戻される段数
const CARRY_ARC := 0.8       # 運び戻すとき、行き先より少し高い所を通る高さ
const CARRY_SPEED := 3.2     # 運び戻される速さ (ゆっくり)

const FRAGILE_AT := [3, 6, 10, 14]   # もろい足場になる段
const BOUNCE_AT := [2, 7, 13]        # 跳ねる泡の足場になる段
# 足場が消えるまでの秒数は、オプション (fragile_sec / stone_sec。0 なら消えない)
const PAD_BACK := 4.5                # 消えた足場が戻るまでの秒数
const PAD_COOL := 0.5                # 降りている間は、この速さで乗っていた時間が戻る (秒 / 秒)
const BOUNCE_V := 9.0                # 跳ねる足場の跳ね上がり (およそ 1.9m。段ひとつぶんは上がれる)
const BOUNCE_V_JUMP := 10.4          # 弾む瞬間に SPACE を押していると、少し高く

const CEIL_START := TOP_H + 6.6      # 泡の天井のはじめの高さ
const CEIL_WAIT := 12.0              # 下りはじめるまで
const CEIL_SPEED := 0.4              # 下りる速さ (m/秒)。水面より少し遅い
const CEIL_EASE := 0.1               # 失敗 1 回ごとに、これだけゆるくなる (割合)
const CEIL_EASE_MIN := 0.55          # どれだけ失敗しても、これより遅くはならない (割合)
const CEIL_MIN := 4.4                # ここより下へは下りない (下りきったら、もう包まれない)
const CEIL_ROOM := 3.3               # 足場の上に、これだけ空いていれば立てる
const CEIL_SWEEP := 2.6              # 天井に包まれてから、てっぺんへ戻るまでの秒数
const CEIL_DAMAGE := 15.0            # 天井に追いつかれたときに減る気力
const CEIL_BUBBLE := 14.0            # てっぺんへ戻ったときに包んでいる泡の強さ (もがけば割れる)
const CEIL_AFTER := 6.0              # その泡から抜け出してから、天井が下りはじめるまで (少なくとも)
const CEIL_N := 196                  # 天井の泡の数 (14 × 14)

# 壁の泡大砲 [撃つ高さの段, 撃ち方, 間隔]
const CANNONS := [[5, "single", 2.8], [11, "burst", 3.6], [15, "aimed", 3.2]]
const TURRET_DECKS := [4, 12]        # 泡砲台がある踊り場
const ARM_STEPS := [9, 13]           # 回る泡の腕がある段の高さ
const ARM_R := [4.4, 5.8, 7.2, 8.6]  # 腕に並ぶ泡の、塔のまん中からの距離
const ARM_SPEED := 0.5               # 腕の回る速さ (ラジアン/秒)
const ARM_BUBBLE := 0.42             # 腕の泡の大きさ
const ARM_LIFT := 0.55               # 腕の高さ (足場の上の面から。跳びこえられる高さ)
const ARM_BACK := 5.0                # 割れた腕の泡が戻るまでの秒数
const GIMMICK_BAND := 3.2            # 大砲や砲台は、この高さの差の中にいるときだけ動く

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


# 回る泡の腕の泡 1 つ (針で割れる。少しするとまたふくらむ)
class ArmBubble extends Node3D:
	var game
	var kind := "bind"
	var hit_radius := 0.42
	var gone := 0.0
	var look: Node3D

	func _ready() -> void:
		look = FX.kind_bubble(kind, 0.42)
		add_child(look)
		show_up()

	func aim_point() -> Vector3:
		return global_position

	func on_needle(_dir: Vector3) -> void:
		if gone > 0.0:
			return
		game.stat_pops += 1
		burst()

	func burst() -> void:
		if gone > 0.0:
			return
		gone = 5.0
		look.visible = false
		remove_from_group("target")
		remove_from_group("bubble_target")
		FX.pop(game.level, global_position, FX.kind_color(kind), 0.42)
		game.sfx.play_at("pop", global_position, -8.0)

	func show_up() -> void:
		gone = 0.0
		if look != null:
			look.visible = true
		add_to_group("target")
		add_to_group("bubble_target")


var game
var pads: Array = []        # {at: Vector3 (上の面のまん中), half: Vector2, body, col, step, kind, look, skin, held, gone, squash}
var ceil_y := CEIL_START
var ceil_wait := CEIL_WAIT
var ceil_warned := false
var sweep_t := -1.0          # 0 以上なら、天井に包まれて、てっぺんへ戻されるところ
var top_wrap := false        # てっぺんへ戻ってきた泡に、まだ包まれている (その間、天井は下りてこない)
var arms: Array = []         # {y, angle, dir, bubbles: [ArmBubble]}
var cannons: Array = []
var turrets: Array = []
var arms_on := true          # テスト用: false で泡の腕を止める
var ceil_on := true         # テスト用: false で泡の天井を止める
var fade_on := true         # テスト用: false で足場が消えない
var bounce_on := true       # テスト用: false で跳ねない
var lid: MultiMeshInstance3D
var lid_base: Array = []
var lid_film: MeshInstance3D
var bounce_cd := 0.0
var last_pos := Vector3.INF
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
	_build_lid()
	_build_arms()
	_build_guns()
	# てっぺんが出発点、まん中の踊り場に灯火
	lv.start_pos = axis_pos() + step_pos(0)
	lv.spawn_pickup("checkpoint", axis_pos() + step_pos(CHECK_AT))
	if lv.def.get("gallery_arena", false):
		var back: Node3D = lv._add(lv.PickupScript, axis_pos() + step_pos(0) + Vector3(1.5, 0, 0.9), {"kind": "warp", "arena": ""})
		back.set("warp_cd", 3.0)
		lv._make_sign(back.position + Vector3(0, 3.0, 0), "ギャラリーへ戻る", 0.5)
	lv._make_sign(axis_pos() + step_pos(0) + Vector3(0, 3.2, 0), "泡の大塔\n下がる水面、下りてくる泡の天井。\nいちばん下の魔法陣を目指そう", 0.62)


func _kind_of(step: int) -> String:
	if FRAGILE_AT.has(step):
		return "fragile"
	if BOUNCE_AT.has(step):
		return "bounce"
	if step == 0 or DECK_AT.has(step):
		return "solid"
	return "stone"


func _add_pad(at: Vector3, half: Vector2, mat: Material, step: int) -> void:
	var kind := _kind_of(step)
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
	var look := Node3D.new()
	body.add_child(look)
	var skin: StandardMaterial3D = null
	match kind:
		"fragile":
			# もろい足場: 向こうが透ける、うすいピンクの泡の板
			skin = FX.mat(Color(1.0, 0.62, 0.86, 0.5), 0.2, 0.0, 0.7)
			FX.mesh(look, FX.box(Vector3(half.x * 2.0, 0.14, half.y * 2.0)), skin, Vector3(0, -0.08, 0))
			for k in 16:
				var b := FX.bubble(randf_range(0.18, 0.34), Color(1.0, 0.7, 0.9), 0.55, 0.06)
				b.position = Vector3(-half.x + 0.42 + (k % 4) * (half.x * 2.0 - 0.84) / 3.0, -0.24, -half.y + 0.42 + (k / 4) * (half.y * 2.0 - 0.84) / 3.0)
				look.add_child(b)
		"bounce":
			# 跳ねる泡の足場: 上が平たい、大きなむにむにのシャボン玉と金の輪
			var dome := FX.bubble(1.0, Color(1.0, 0.88, 0.4), 0.55, 0.05)
			(dome.material_override as ShaderMaterial).set_shader_parameter("glow", 1.4)
			dome.scale = Vector3(half.x * 1.12, 0.46, half.y * 1.12)
			dome.position.y = -0.42
			look.add_child(dome)
			var gold := FX.mat(Color(1.0, 0.82, 0.4), 0.3, 0.6, 1.2)
			FX.mesh(look, FX.torus(0.62, 0.74), gold, Vector3(0, 0.02, 0), Vector3.ZERO, Vector3(1, 0.3, 1))
			FX.mesh(look, FX.torus(half.x - 0.12, half.x), gold, Vector3(0, -0.04, 0), Vector3.ZERO, Vector3(1, 0.3, 1))
		_:
			FX.mesh(look, FX.box(box.size), mat, Vector3(0, -0.15, 0))
	if kind != "bounce":
		# ふちの線と、下についた泡 (下からは抜けられる、薄い足場の目印)
		var trim := FX.mat(Color(1.0, 0.55, 0.8) if kind == "fragile" else Color(1.0, 0.85, 0.5), 0.4, 0.6, 0.5)
		for s in [-1.0, 1.0]:
			FX.mesh(look, FX.box(Vector3(half.x * 2.0, 0.06, 0.07)), trim, Vector3(0, 0.0, half.y * s))
			FX.mesh(look, FX.box(Vector3(0.07, 0.06, half.y * 2.0)), trim, Vector3(half.x * s, 0.0, 0))
	for k in (10 if half.x > 2.5 else 4):
		var b := FX.bubble(randf_range(0.22, 0.45), Color(0.75, 0.9, 1.0), 0.3, 0.04)
		b.position = Vector3(randf_range(-half.x * 0.75, half.x * 0.75), -0.45, randf_range(-half.y * 0.75, half.y * 0.75))
		look.add_child(b)
	pads.append({"at": axis_pos() + at, "half": half, "body": body, "col": col, "step": step,
		"kind": kind, "look": look, "skin": skin, "held": 0.0, "gone": 0.0, "squash": 0.0})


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
		l.add_to_group("scene_light")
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


# ---- 上から下りてくる泡の天井 ----

func _build_lid() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = FX.unit_sphere()
	mm.instance_count = CEIL_N
	var rng := RandomNumberGenerator.new()
	rng.seed = 7117
	var tints := [Color(1.0, 0.75, 0.93), Color(0.72, 0.88, 1.0), Color(0.86, 0.78, 1.0), Color.WHITE]
	for i in CEIL_N:
		var r := rng.randf_range(0.5, 1.05)
		# 14 × 14 の格子にばらけて並べる (大きなすき間ができないように)
		var gx := -9.3 + (i % 14) * 1.43 + rng.randf_range(-0.45, 0.45)
		var gz := -9.3 + (i / 14) * 1.43 + rng.randf_range(-0.45, 0.45)
		var up := rng.randf_range(0.0, 0.8)
		lid_base.append([Vector3(gx, r + up, gz), r, rng.randf() * TAU])
		mm.set_instance_color(i, tints[rng.randi() % tints.size()])
	lid = MultiMeshInstance3D.new()
	lid.multimesh = mm
	var mat := FX.bubble_mat(Color.WHITE, 0.42, 0.05)
	mat.set_shader_parameter("alpha_mul", 0.62)
	lid.material_override = mat
	lid.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lid.extra_cull_margin = 40.0
	add_child(lid)
	var film := FX.mat(Color(0.92, 0.82, 1.0, 0.16), 0.15, 0.0, 0.5)
	film.cull_mode = BaseMaterial3D.CULL_DISABLED
	lid_film = FX.mesh(self, FX.box(Vector3(HALF * 2.0 - 0.1, 0.05, HALF * 2.0 - 0.1)), film, Vector3.ZERO)
	_place_lid()


func _place_lid() -> void:
	var mm := lid.multimesh
	for i in lid_base.size():
		var at: Vector3 = lid_base[i][0]
		var r: float = lid_base[i][1]
		var ph: float = lid_base[i][2]
		var w := 1.0 + sin(t * 1.9 + ph) * 0.07
		var pos := Vector3(at.x + sin(t * 0.7 + ph) * 0.18, ceil_y + at.y + sin(t * 1.4 + ph * 2.0) * 0.14, at.z + cos(t * 0.6 + ph) * 0.18)
		mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(r * w, r * (2.0 - w), r * w)), pos))
	lid_film.position = Vector3(0, ceil_y + 1.5, 0)


# いまの天井の下りる速さ (失敗した回数だけ、こっそりゆるくなる)
func ceil_speed() -> float:
	return CEIL_SPEED * maxf(CEIL_EASE_MIN, 1.0 - CEIL_EASE * game.tower_fails)


# 灯火へ戻ったときなど: 天井を頭の上まで引き上げて、消えた足場も戻す
func relax(pos: Vector3) -> void:
	ceil_y = maxf(ceil_y, minf(pos.y + CEIL_START - TOP_H, CEIL_START))
	ceil_wait = maxf(ceil_wait, 6.0)
	ceil_warned = false
	sweep_t = -1.0
	for i in pads.size():
		_restore_pad(i)


func _tick_lid(delta: float, p) -> void:
	if not ceil_on:
		return
	if top_wrap:
		if p.captured:
			ceil_wait = maxf(ceil_wait, CEIL_AFTER)
		else:
			top_wrap = false
	if ceil_wait > 0.0:
		ceil_wait -= delta
	elif ceil_y > CEIL_MIN:
		ceil_y = maxf(CEIL_MIN, ceil_y - ceil_speed() * delta)
	if ceil_y <= CEIL_MIN + 0.05:
		return
	var head: float = p.global_position.y + 1.6 * p.size_scale
	var gap := ceil_y - head
	if gap < 2.6 and not ceil_warned and not p.captured:
		ceil_warned = true
		game.message("上から泡の天井が下りてきた! のんびりしていると包み込まれてしまう!", 3.5)
		game.sfx.play("blub", -4.0, 0.6)
	elif gap > 5.0:
		ceil_warned = false
	if gap < 0.15 and not p.is_carried() and p.squeeze == null and p.invuln <= 0.0:
		_ceiling_catch(p)


# 天井の泡に追いつかれると減る気力 (「閉じ込め中の気力の減り」が 0 なら、減らさない)
func ceil_damage() -> float:
	return CEIL_DAMAGE if game.opt("drain_pct") > 0 else 0.0


# 天井の泡に追いつかれた: 気力が少し減り、包み込まれて、少しすると泡のまま塔のてっぺんへ。
#  灯が減るのは、ほかの泡と同じで、気力が 0 になったときだけ
func _ceiling_catch(p) -> void:
	if sweep_t >= 0.0 or p.hp <= 0.0:
		return
	if p.captured:
		p.escape()
	p.invuln = 0.0
	p.capture(30.0, "もこもこ… 下りてきた泡の天井に、すっぽり包み込まれた…!",
		{"force": true, "tint": Color(0.92, 0.8, 1.0)})
	game.sfx.play("blub", -2.0, 0.6)
	var dmg := ceil_damage()
	if dmg > 0.0 and p.hp <= dmg:
		if not game.sandbox():
			p.hp = 0.0     # 気力が尽きた: ふだんどおりの敗北になる
			return
		p.hp = p.max_hp    # 見学室と部屋づくりでは力尽きない
	else:
		p.hp -= dmg
	sweep_t = CEIL_SWEEP
	p.sweep_hold()


# てっぺんに戻ってきた: シャボン玉に包まれたまま (この泡は、もがけば割れる)
func wrap_at_top(p) -> void:
	top_wrap = true
	p.invuln = 0.0
	p.capture(CEIL_BUBBLE, "", {"force": true, "tint": Color(0.92, 0.8, 1.0)})


# ---- 回る泡の腕と、大砲・砲台 ----

func _build_arms() -> void:
	var lv = game.level
	var pool: Array = game.bubble_kinds("trap", ["bind", "heavy", "sticky", "confuse", "hiccup"])
	var kinds: Array = pool.filter(func(k: String) -> bool: return not (k in ["return", "bounce", "rainbow", "sleep"]))
	if kinds.is_empty():
		kinds = ["capture"]
	for n in ARM_STEPS.size():
		var y: float = step_pos(ARM_STEPS[n]).y + ARM_LIFT
		var list: Array = []
		for side in 2:
			for i in ARM_R.size():
				var b := ArmBubble.new()
				b.game = game
				b.kind = kinds[(n * 3 + side * 2 + i) % kinds.size()]
				add_child(b)
				list.append(b)
		# 通り道の目印: うすい輪
		var guide := FX.mat(Color(0.85, 0.75, 1.0, 0.22), 0.4, 0.0, 0.8)
		guide.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		FX.mesh(self, FX.torus(float(ARM_R[2]) - 0.04, float(ARM_R[2]) + 0.04), guide, Vector3(0, y, 0), Vector3.ZERO, Vector3(1, 0.2, 1))
		FX.mesh(self, FX.sphere(0.34, 14), lv.floor_mat_alt, Vector3(0, y, 0))
		arms.append({"y": y, "angle": n * 1.9, "dir": 1.0 if n % 2 == 0 else -1.0, "bubbles": list})
	_tick_arms(0.0, game.player)


func _tick_arms(delta: float, p) -> void:
	for a in arms:
		if arms_on:
			a["angle"] = float(a["angle"]) + ARM_SPEED * float(a["dir"]) * delta
		var list: Array = a["bubbles"]
		for k in list.size():
			var b: ArmBubble = list[k]
			var ang: float = float(a["angle"]) + (PI if k >= ARM_R.size() else 0.0)
			var r: float = ARM_R[k % ARM_R.size()]
			b.position = Vector3(cos(ang) * r, float(a["y"]) + sin(t * 2.0 + k) * 0.05, sin(ang) * r)
			if b.gone > 0.0:
				b.gone -= delta
				if b.gone <= 0.0:
					b.show_up()
				continue
			if not arms_on or p.captured or p.frozen or p.invuln > 0.0:
				continue
			var at := b.global_position
			var feet: float = p.global_position.y
			if Vector2(at.x - p.global_position.x, at.z - p.global_position.z).length() < ARM_BUBBLE + 0.32 \
					and at.y + ARM_BUBBLE > feet + 0.08 and at.y - ARM_BUBBLE < feet + 1.55 * p.size_scale:
				var kind: String = b.kind
				b.burst()
				p.hit_by_bubble(kind, 12.0)


func _build_guns() -> void:
	var lv = game.level
	var kinds: Array = game.bubble_kinds("cannon", lv.def.get("cannon_kinds", ["bind"]))
	for c in CANNONS:
		var at := step_pos(c[0])
		# 足場から遠いほうの壁に置いて、足場の上を横切るように撃つ
		var along_x := absf(at.x) >= absf(at.z)
		var s := signf(at.x if along_x else at.z)
		if s == 0.0:
			s = 1.0
		var dir := Vector3(s, 0, 0) if along_x else Vector3(0, 0, s)
		var pos := Vector3(-s * HALF, at.y + 1.0, at.z) if along_x else Vector3(at.x, at.y + 1.0, -s * HALF)
		var gun: Node3D = lv._add(lv.CannonScript, axis_pos() + pos, {"dir": dir, "kinds": kinds, "pattern": c[1],
			"interval": float(c[2]), "speed": 6.5, "offset": float(c[0]) * 0.31, "size_mult": 0.8, "band": GIMMICK_BAND})
		cannons.append(gun)
	for d in TURRET_DECKS:
		var at := step_pos(d)
		var inward := -Vector3(at.x, 0, at.z).normalized() * 2.3
		var gun: Node3D = lv._add(lv.TurretScript, axis_pos() + at + inward, {"mode": "track", "kinds": kinds, "band": GIMMICK_BAND})
		turrets.append(gun)


# ---- 足場 ----

# その足場に乗れるか (消えていないか)
func pad_here(i: int) -> bool:
	return float(pads[i]["gone"]) <= 0.0


func _restore_pad(i: int) -> void:
	var pad: Dictionary = pads[i]
	pad["held"] = 0.0
	var look: Node3D = pad["look"]
	look.position = Vector3.ZERO
	if float(pad["gone"]) <= 0.0:
		return
	pad["gone"] = 0.0
	look.visible = true
	look.scale = Vector3.ONE * 0.2
	var tw := look.create_tween()
	tw.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(look, "scale", Vector3.ONE, 0.4)


func vanish_pad(i: int) -> void:
	var pad: Dictionary = pads[i]
	pad["gone"] = PAD_BACK
	pad["held"] = 0.0
	(pad["look"] as Node3D).visible = false
	(pad["look"] as Node3D).position = Vector3.ZERO
	(pad["col"] as CollisionShape3D).disabled = true
	var at: Vector3 = pad["at"]
	var half: Vector2 = pad["half"]
	var col := Color(1.0, 0.7, 0.9) if pad["kind"] == "fragile" else Color(0.8, 0.9, 1.0)
	for k in 6:
		FX.pop(game.level, at + Vector3(randf_range(-half.x, half.x) * 0.8, -0.1, randf_range(-half.y, half.y) * 0.8), col, 0.45)
	game.sfx.play_at("bigpop", at, -8.0)


# 乗っていた時間を数えて、消したり戻したりする。跳ねる足場もここで
func _tick_pads(delta: float, p, on: int) -> void:
	bounce_cd = maxf(0.0, bounce_cd - delta)
	for i in pads.size():
		var pad: Dictionary = pads[i]
		var look: Node3D = pad["look"]
		if float(pad["gone"]) > 0.0:
			pad["gone"] = maxf(0.01, float(pad["gone"]) - delta)
			# 体に重なっている間は、戻るのを待つ
			var inside: bool = _over(pad, p.global_position, 0.3) and absf(p.global_position.y - (pad["at"] as Vector3).y + 0.8) < 1.1
			if float(pad["gone"]) <= 0.011 and not inside:
				_restore_pad(i)
			continue
		var kind: String = pad["kind"]
		if kind == "bounce":
			pad["squash"] = move_toward(float(pad["squash"]), 0.0, delta * 4.0)
			var w: float = 1.0 + float(pad["squash"]) * 0.2
			look.scale = Vector3(w, 2.0 - w, w)
			if i == on and bounce_on and bounce_cd <= 0.0 and not p.captured and not p.frozen:
				bounce_cd = 0.25
				pad["squash"] = 1.0
				var v := BOUNCE_V_JUMP if Input.is_action_pressed("jump") and not p.locked() else BOUNCE_V
				p.bounce_up(v * p._jump_scale())
				game.sfx.play_at("boing", pad["at"], -2.0)
			continue
		if kind == "solid" or not fade_on:
			continue
		var hold := float(game.opt("fragile_sec" if kind == "fragile" else "stone_sec"))
		if hold <= 0.0:
			look.position = Vector3.ZERO
			continue
		if i == on:
			pad["held"] = float(pad["held"]) + delta
		else:
			pad["held"] = maxf(0.0, float(pad["held"]) - delta * PAD_COOL)
		var k := float(pad["held"]) / hold
		# 消えそうになると、ぷるぷる震える (ふつうの足場は、長く乗ったときだけ)
		var warn := clampf((k - (0.15 if kind == "fragile" else 0.55)) / 0.45, 0.0, 1.0)
		look.position = Vector3(sin(t * 47.0) * 0.05, sin(t * 31.0) * 0.03, cos(t * 41.0) * 0.05) * warn
		if pad["skin"] != null:
			(pad["skin"] as StandardMaterial3D).albedo_color.a = 0.5 - 0.3 * warn * absf(sin(t * 14.0))
		if k >= 1.0:
			vanish_pad(i)



func _over(pad: Dictionary, pos: Vector3, margin: float = 0.0) -> bool:
	var at: Vector3 = pad["at"]
	var half: Vector2 = pad["half"]
	return absf(pos.x - at.x) < half.x + margin and absf(pos.z - at.z) < half.y + margin


# その地点の下にある、いちばん高い床の高さ (level.floor_h がこれを使う)
func floor_at(pos: Vector3) -> float:
	var best := 0.0
	for pad in pads:
		var y: float = (pad["at"] as Vector3).y
		if y <= pos.y + 0.35 and y > best and float(pad["gone"]) <= 0.0 and _over(pad, pos):
			best = y
	return best


# いま立っている足場の番号 (なければ -1)
func standing_pad(p) -> int:
	if not p.is_on_floor():
		return -1
	var pos: Vector3 = p.global_position
	for i in pads.size():
		if pad_here(i) and absf(pos.y - (pads[i]["at"] as Vector3).y) < 0.25 and _over(pads[i], pos, 0.35):
			return i
	return -1


# 下からはすり抜け、上からは乗れる: 足がその足場より上にあるときだけ、当たりをつける
func _physics_process(_delta: float) -> void:
	var p = game.player
	var pos: Vector3 = p.global_position
	var falling: bool = p.velocity.y <= 0.05
	for pad in pads:
		var top: float = (pad["at"] as Vector3).y
		var solid: bool = float(pad["gone"]) <= 0.0 and pos.y >= top - (0.22 if falling else 0.03)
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
	if sweep_t >= 0.0:
		# 天井に包まれている: 天井も水面も止めて、少し眺めてからてっぺんへ
		_place_lid()
		if sweep_t > 0.0:
			sweep_t = maxf(0.0, sweep_t - delta)
		if sweep_t == 0.0 and game.state == game.PLAY:
			sweep_t = 9999.0
			game.restart_tower()
		return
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
	# 灯火へ戻されたなど、急に場所が変わった: 天井と足場を落ち着かせる
	if last_pos != Vector3.INF and last_pos.distance_to(pos) > 4.0 and not p.captured:
		relax(pos)
	last_pos = pos
	var on := standing_pad(p)
	if on >= 0 and not p.captured:
		last_pad = on
	_tick_pads(delta, p, -1 if p.captured else on)
	_tick_arms(delta, p)
	_tick_lid(delta, p)
	_place_lid()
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


# その足場へ戻してよいか: 水面から出ていて、消えておらず、泡の天井の下に立てる
func _pad_ok(i: int) -> bool:
	var y: float = (pads[i]["at"] as Vector3).y
	var under: bool = not ceil_on or ceil_y <= CEIL_MIN + 0.05 or y + CEIL_ROOM < ceil_y
	return pad_here(i) and y >= water_y + 0.6 and under


# 水面の上にある、いちばん低い足場
func _lowest_dry() -> int:
	for i in range(pads.size() - 1, -1, -1):
		if pad_here(i) and (pads[i]["at"] as Vector3).y >= water_y + 0.6:
			return i
	return 0


# 戻す先の足場: step 段にいちばん近い (同じ近さなら上の) 、戻してよい足場
func _pad_for(step: int) -> int:
	var want := clampi(step, 0, pads.size() - 1)
	for d in pads.size():
		for i in [want - d, want + d]:
			if i >= 0 and i < pads.size() and _pad_ok(i):
				return i
	return _lowest_dry()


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
	var high := maxf(goal.y, from.y) + CARRY_ARC
	var path: Array = [Vector3(from.x, high, from.z), Vector3(goal.x, high, goal.z), goal + Vector3(0, 0.5, 0)]
	p.capture(power, msg, {"force": true, "carry": path, "speed": CARRY_SPEED, "after": 5.0, "tint": Color(0.6, 0.85, 1.0)})
	last_pad = i
	rise_cd = maxf(rise_cd, 3.0)
