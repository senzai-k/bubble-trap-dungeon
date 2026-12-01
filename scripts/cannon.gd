extends Node3D
# 泡大砲: 壁から通路に向かってシャボン玉を撃ち続ける
#  pattern: single (1発) / burst (3連射) / spread (3方向) / aimed (プレイヤーを狙う) / double (2列)
#  sensor = true: 周期ではなく、プレイヤーが射線に近づいたのを感知して、先読みして撃つ (狭い通路用)
#                 光った瞬間に狙いが決まるので、光ってから速さを変える (ブレーキ/ダッシュ) とかわせる。弾は割れない。
#  gated = true: ボスが動き出すまで撃たない (ボス部屋のステージギミック用)

const FX = preload("res://scripts/fx.gd")
const SENSE_WARN := 0.45   # 感知型が光ってから撃つまで (この間にダッシュすれば先読みを外せる)

var game
var dir := Vector3.RIGHT
var kinds: Array = ["bind"]
var pattern := "single"
var interval := 2.3
var speed := 7.5
var offset := 0.0
var size_mult := 1.0
var sensor := false
var gated := false
var band := 0.0     # 0 より大きいと、撃つ高さとの差がこれより大きい相手は撃たない (泡の大塔)
var t := 1.0
var idx := 0
var charged := false
var glow_mat: StandardMaterial3D
var queue: Array = []
var sense_cd := 0.0
var sense_t := -1.0
var sense_aim := Vector3.RIGHT
var fired := 0   # 感知型が撃った回数 (テスト用)


func _ready() -> void:
	t = 1.0 + offset
	match pattern:
		"burst":
			interval = maxf(interval, 2.8)
		"spread":
			interval = maxf(interval, 2.6)
		"aimed":
			interval = maxf(interval, 2.0)
		"double":
			interval = maxf(interval, 2.4)
	rotation.y = atan2(-dir.x, -dir.z)
	var brass := FX.mat(Color(0.85, 0.65, 0.3), 0.35, 0.8)
	if pattern == "aimed":
		brass = FX.mat(Color(0.75, 0.75, 0.85), 0.3, 0.9)
	elif pattern == "burst" or pattern == "double":
		brass = FX.mat(Color(0.8, 0.45, 0.35), 0.35, 0.8)
	FX.mesh(self, FX.cyl(0.5, 0.62, 0.7, 16), brass, Vector3(0, 0, -0.3), Vector3(-PI * 0.5, 0, 0))
	FX.mesh(self, FX.torus(0.45, 0.62), brass, Vector3(0, 0, -0.66), Vector3(PI * 0.5, 0, 0))
	if pattern == "spread" or pattern == "double":
		FX.mesh(self, FX.torus(0.5, 0.6), brass, Vector3(0, 0, -0.45), Vector3(PI * 0.5, 0, 0), Vector3(1.3, 1, 1.3))
	glow_mat = FX.mat(Color(0.5, 0.9, 1.0), 0.4, 0.0, 0.5)
	FX.mesh(self, FX.cyl(0.42, 0.42, 0.05, 16), glow_mat, Vector3(0, 0, -0.62), Vector3(-PI * 0.5, 0, 0))
	FX.mesh(self, FX.box(Vector3(1.6, 1.6, 0.1)), FX.mat(Color(0.2, 0.2, 0.26), 0.6, 0.5), Vector3(0, 0, -0.02))


func _process(delta: float) -> void:
	var p = game.player
	var pp: Vector3 = p.global_position
	for i in range(queue.size() - 1, -1, -1):
		queue[i][0] -= delta
		if queue[i][0] <= 0.0:
			var q: Array = queue[i]
			queue.remove_at(i)
			_fire(q[1], q[2], q[3])
	if global_position.distance_to(pp) > 36.0:
		return
	if band > 0.0 and absf(pp.y + 1.0 - global_position.y) > band:
		return
	if gated:
		var b = game.boss
		if b == null or not is_instance_valid(b) or not b.active or b.dead:
			return
	if sensor:
		_sense(delta, p)
		return
	t -= delta
	var k: String = kinds[idx % kinds.size()]
	if t < 0.5:
		if not charged:
			charged = true
			glow_mat.albedo_color = FX.kind_color(k)
			glow_mat.emission = FX.kind_color(k)
		glow_mat.emission_energy_multiplier = 1.0 + (0.5 - t) * 10.0
	if t <= 0.0:
		t = interval
		charged = false
		glow_mat.emission_energy_multiplier = 0.5
		idx += 1
		_volley(k, pp)


func _volley(k: String, pp: Vector3) -> void:
	var aim := dir
	var side := dir.cross(Vector3.UP).normalized()
	# 壁ぎわに寄っていれば当たらない… とならないよう、撃つ位置を左右に少しずらす
	var jitter := side * randf_range(-0.9, 0.9)
	match pattern:
		"single":
			_fire(k, aim, jitter)
		"burst":
			for i in 3:
				queue.append([i * 0.2, k, aim, side * (float(i) - 1.0) * 0.8])
		"spread":
			for a in [-0.32, 0.0, 0.32]:
				var ang: float = a
				_fire(k, aim.rotated(Vector3.UP, ang), Vector3.ZERO)
		"aimed":
			var to: Vector3 = pp + Vector3(0, 0.9, 0) - global_position
			to.y *= 0.4
			if to.length() > 0.1 and to.normalized().angle_to(dir) < 0.9:
				aim = to.normalized()
			_fire(k, aim, Vector3.ZERO)
		"double":
			_fire(k, aim, side * 0.95)
			queue.append([0.35, kinds[(idx + 1) % kinds.size()], aim, -side * 0.95])
	game.sfx.play_at("blub", global_position, -6.0)


# 感知型: プレイヤーが射線の手前まで来たら、到達する位置を先読みして撃つ
func _sense(delta: float, p) -> void:
	sense_cd = maxf(0.0, sense_cd - delta)
	var k: String = kinds[idx % kinds.size()]
	if sense_t >= 0.0:
		sense_t -= delta
		glow_mat.emission_energy_multiplier = 1.0 + (SENSE_WARN - sense_t) * 12.0
		if sense_t <= 0.0:
			sense_t = -1.0
			glow_mat.emission_energy_multiplier = 0.5
			idx += 1
			_fire(k, sense_aim, Vector3.ZERO, speed * 1.1)
			fired += 1
			game.sfx.play_at("blub", global_position, -2.0)
		return
	if sense_cd > 0.0 or p.captured or p.frozen:
		return
	var rel: Vector3 = p.global_position - global_position
	var along := rel.dot(dir)
	var lat := (rel - dir * along)
	lat.y = 0.0
	# 射線の少し手前 (横に 9m 以内) に入ったら撃つ準備
	if along > 0.5 and along < 14.0 and lat.length() < 9.0 and game.level.los(global_position, p.global_position + Vector3(0, 1.0, 0)):
		sense_t = SENSE_WARN
		sense_cd = 1.6
		# 光った瞬間に狙いを決める: 今の速さのまま進んだら弾と出会う場所へ
		var spd := speed * 1.1
		var tgt: Vector3 = p.global_position + Vector3(0, 0.9, 0)
		var hv: Vector3 = Vector3(p.velocity.x, 0, p.velocity.z)
		var lead := SENSE_WARN + global_position.distance_to(tgt) / spd
		for i in 2:
			lead = SENSE_WARN + global_position.distance_to(tgt + hv * lead) / spd
		tgt += hv * clampf(lead, 0.0, 1.6)
		var to: Vector3 = tgt - global_position
		to.y *= 0.3
		sense_aim = dir
		if to.length() > 0.1 and to.normalized().angle_to(dir) < 1.1:
			sense_aim = to.normalized()
		glow_mat.albedo_color = FX.kind_color(k)
		glow_mat.emission = FX.kind_color(k)
		game.sfx.play_at("click", global_position, 2.0)


func _fire(k: String, aim: Vector3, off: Vector3, spd: float = -1.0) -> void:
	if not is_inside_tree():
		return
	var r := 0.8 if k == "capture" else 0.7
	if k == "bounce":
		r = 0.8
	r *= size_mult
	# 感知型 (狭い通路) の弾は金の縞の割れない泡: ブレーキかダッシュでかわすしかない
	game.level.shoot(k, global_position + off + aim * (r + 0.75), aim * (spd if spd > 0.0 else speed), r, 9.0, 0.0, 14.0, {"hard": sensor})
