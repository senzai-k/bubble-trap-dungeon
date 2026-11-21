extends Node3D
# 送風機: 壁から強い風を吹き出して、プレイヤーを押し流す。風に乗った泡が目印。
#  動いたり止まったりをくり返す。羽根が回り始めたら風が来る合図。穴の近くでは要注意!
#  ランプ: 消灯 = 止まっている / 黄色の点滅 = もうすぐ吹く / 水色 = 送風中。
#  床の矢印: 送風中は風の通り道に光る矢印が流れる (止まっている間はうっすら見えるだけ)。

const FX = preload("res://scripts/fx.gd")

const ON_TIME := 3.2
const OFF_TIME := 2.0
const SPIN_UP := 0.7

var game
var off_time := OFF_TIME        # 止まっている時間 (風の渡り廊下では長め)
var dir := Vector3.RIGHT
var strength := 7.5
var reach := 12.0
var t := 0.0
var state := 0   # 0 停止, 1 回り始め, 2 送風
var spin := 0.0
var blades: Node3D
var stream: CPUParticles3D
var streaks: CPUParticles3D
var lamp_mat: StandardMaterial3D
var arrow_mat: StandardMaterial3D
var arrows: Array = []
var scroll := 0.0


func _ready() -> void:
	rotation.y = atan2(-dir.x, -dir.z)
	t = randf_range(0.5, OFF_TIME + 1.0)
	# 届く距離: 壁に当たるまで (最大5マス)
	var lv = game.level
	var c: Vector2i = lv.cell_of(global_position + dir * 0.5)
	var n := 0
	while n < 5 and not lv.solid_cell(c):
		n += 1
		c += Vector2i(roundi(dir.x), roundi(dir.z))
	reach = maxf(4.0, n * 4.0)
	var frame := FX.mat(Color(0.55, 0.6, 0.7), 0.35, 0.8)
	FX.mesh(self, FX.torus(0.75, 0.9), frame, Vector3(0, 0, -0.1), Vector3(PI * 0.5, 0, 0))
	FX.mesh(self, FX.box(Vector3(1.9, 1.9, 0.1)), FX.mat(Color(0.2, 0.22, 0.28), 0.6, 0.5), Vector3(0, 0, -0.02))
	FX.mesh(self, FX.sphere(0.16, 10), frame, Vector3(0, 0, -0.2))
	blades = Node3D.new()
	blades.position = Vector3(0, 0, -0.2)
	add_child(blades)
	var bm := FX.mat(Color(0.75, 0.95, 1.0), 0.4, 0.3, 0.4)
	for i in 4:
		var b := FX.mesh(blades, FX.box(Vector3(0.18, 0.7, 0.04)), bm, Vector3.ZERO)
		b.rotation.z = i * PI * 0.5
		b.position = Vector3(cos(i * PI * 0.5 + PI * 0.5), sin(i * PI * 0.5 + PI * 0.5), 0) * 0.38
	# 風に乗って流れる泡
	#  direction はノードから見た向き (このノードは -Z が風下を向くように回してある)。
	#  発生位置は壁の面より手前にして、向かいの壁に届く前に消えるよう寿命を決める (壁を突き抜けないように)
	stream = CPUParticles3D.new()
	stream.mesh = FX.sphere(0.08, 8)
	stream.material_override = FX.bubble_mat(Color(0.8, 0.95, 1.0), 0.2, 0.0)
	stream.amount = 26
	stream.lifetime = maxf(0.3, (reach - 2.2) / 10.0)
	stream.local_coords = false
	stream.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	stream.emission_sphere_radius = 0.6
	stream.direction = Vector3.FORWARD
	stream.spread = 8.0
	stream.gravity = Vector3.ZERO
	stream.initial_velocity_min = 8.0
	stream.initial_velocity_max = 10.0
	stream.scale_amount_min = 0.6
	stream.scale_amount_max = 2.0
	stream.emitting = false
	stream.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(stream)
	stream.position = Vector3(0, 0, -0.9)
	# 風の筋 (送風中だけ、細長い白い線がびゅうびゅう流れる)
	streaks = CPUParticles3D.new()
	streaks.mesh = FX.box(Vector3(0.035, 0.9, 0.035))
	streaks.material_override = FX.mat(Color(0.85, 0.97, 1.0, 0.45), 0.3, 0.0, 1.2)
	streaks.amount = 22
	streaks.lifetime = maxf(0.2, (reach - 2.9) / 15.0)
	streaks.local_coords = false
	streaks.particle_flag_align_y = true
	streaks.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	streaks.emission_sphere_radius = 0.75
	streaks.direction = Vector3.FORWARD
	streaks.spread = 5.0
	streaks.gravity = Vector3.ZERO
	streaks.initial_velocity_min = 12.0
	streaks.initial_velocity_max = 15.0
	streaks.emitting = false
	streaks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(streaks)
	streaks.position = Vector3(0, 0, -1.0)
	# 状態ランプ (枠の上)
	lamp_mat = FX.mat(Color(0.25, 0.25, 0.3), 0.3, 0.0, 0.01)
	FX.mesh(self, FX.sphere(0.17, 10), lamp_mat, Vector3(0, 1.08, -0.12))
	FX.mesh(self, FX.cyl(0.2, 0.22, 0.08, 10), frame, Vector3(0, 0.96, -0.12))
	# 床の矢印 (風の通り道)
	arrow_mat = FX.mat(Color(0.6, 0.95, 1.0, 0.08), 0.3, 0.0, 0.01)
	arrow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var n_ar := int(reach / 2.0)
	for i in n_ar:
		var ar := Node3D.new()
		add_child(ar)
		for sx in [-1.0, 1.0]:
			var x: float = sx
			var bar := FX.mesh(ar, FX.box(Vector3(0.14, 0.02, 0.85)), arrow_mat, Vector3(0.27 * x, 0, 0.0))
			bar.rotation.y = -0.75 * x
			bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		arrows.append(ar)
	_place_arrows()


func _process(delta: float) -> void:
	t -= delta
	match state:
		0:
			spin = move_toward(spin, 0.0, delta * 8.0)
			_lamp(Color(0.25, 0.25, 0.3), 0.0)
			arrow_mat.albedo_color.a = move_toward(arrow_mat.albedo_color.a, 0.08, delta * 2.0)
			arrow_mat.emission_energy_multiplier = move_toward(arrow_mat.emission_energy_multiplier, 0.0, delta * 4.0)
			if t <= 0.0:
				state = 1
				t = SPIN_UP
				game.sfx.play_at("wind", global_position, -6.0)
		1:
			spin = move_toward(spin, 18.0, delta * 25.0)
			# もうすぐ吹く: 黄色の点滅、床の矢印もちかちか
			var blink := 1.0 if fmod(t, 0.2) > 0.1 else 0.0
			_lamp(Color(1.0, 0.85, 0.2), 1.0 + 4.0 * blink)
			arrow_mat.albedo_color = Color(1.0, 0.9, 0.4, 0.15 + 0.35 * blink)
			arrow_mat.emission = Color(1.0, 0.85, 0.3)
			arrow_mat.emission_energy_multiplier = 0.4 + 1.2 * blink
			if t <= 0.0:
				state = 2
				t = ON_TIME
				stream.emitting = true
				streaks.emitting = true
				arrow_mat.albedo_color = Color(0.6, 0.95, 1.0, 0.7)
				arrow_mat.emission = Color(0.5, 0.9, 1.0)
				game.sfx.play_at("wind", global_position, -1.0)
		2:
			spin = 22.0
			_lamp(Color(0.4, 0.95, 1.0), 4.0)
			arrow_mat.emission_energy_multiplier = 1.6 + sin(t * 12.0) * 0.4
			scroll = fposmod(scroll + delta * 7.0, 2.0)
			_place_arrows()
			_blow()
			if t <= 0.0:
				state = 0
				t = off_time
				stream.emitting = false
				streaks.emitting = false
				arrow_mat.albedo_color = Color(0.6, 0.95, 1.0, 0.3)
				arrow_mat.emission = Color(0.5, 0.9, 1.0)
	blades.rotation.z += spin * delta


func _lamp(c: Color, e: float) -> void:
	lamp_mat.albedo_color = c
	lamp_mat.emission = c
	lamp_mat.emission_energy_multiplier = e


# 床の矢印を並べる (送風中は風下へ流れる)。穴の上でも床の高さに浮かべて、風の通り道を見せる
func _place_arrows() -> void:
	var fy := -1.17   # 送風機は床から 1.2 の高さ
	for i in arrows.size():
		var ar: Node3D = arrows[i]
		var along := 1.2 + i * 2.0 + scroll
		ar.visible = along < reach - 0.3
		ar.position = Vector3(0, fy, -along)


func _blow() -> void:
	var p = game.player
	if p.captured or p.frozen:
		return
	# 風よけの泡の中にいる間は風を受けない
	for sp in game.level.wind_safe:
		var d: Vector3 = p.global_position - (sp as Vector3)
		if Vector2(d.x, d.z).length() < 1.75:
			return
	var rel: Vector3 = p.global_position - global_position
	var along := rel.dot(dir)
	var lat := (rel - dir * along)
	lat.y = 0.0
	if along > -0.5 and along < reach and lat.length() < 1.9 and p.global_position.y < global_position.y + 2.5:
		var k := 1.0 - clampf(along / reach, 0.0, 1.0) * 0.45
		p.push(dir * strength * k)
