extends StaticBody3D
# 清めの泉: そばで E を押すと、体についた泡 (手錠・足かせ、鈍足などの状態異常) を洗い流す。使えるのは1回だけ。
#  泡をつけたまま遊びたい人もいるので、近づいただけでは使わない。層の異変の効果は消えない。
#  ギャラリーでは、少したつと水が湧き直す。敗北して戻されたときも湧き直す。

const FX = preload("res://scripts/fx.gd")

const REACH := 2.0           # E が届く距離
const REFILL := 6.0          # ギャラリーで湧き直すまでの秒数
const WATER := Color(0.5, 0.95, 1.0)
const DRY := Color(0.4, 0.4, 0.48)

var game
var used := false
var refill_t := 0.0
var t := 0.0
var water: Node3D            # 水が入っているときだけ見えるもの
var drops: Array = []
var orb_mat: StandardMaterial3D
var light: OmniLight3D


func _ready() -> void:
	add_to_group("fountain")
	collision_layer = 2      # カメラはすり抜ける
	collision_mask = 0
	var col := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = 0.78
	sh.height = 0.5
	col.shape = sh
	col.position.y = 0.25
	add_child(col)
	var stone := FX.mat(Color(0.78, 0.8, 0.9), 0.55, 0.1)
	var gold := FX.mat(Color(1.0, 0.85, 0.45), 0.3, 0.8, 0.5)
	# 水盤
	FX.mesh(self, FX.cyl(0.66, 0.5, 0.34, 24), stone, Vector3(0, 0.17, 0))
	FX.mesh(self, FX.torus(0.62, 0.8), stone, Vector3(0, 0.38, 0), Vector3.ZERO, Vector3(1, 0.7, 1))
	FX.mesh(self, FX.torus(0.74, 0.8), gold, Vector3(0, 0.44, 0), Vector3.ZERO, Vector3(1, 0.4, 1))
	# まん中の柱と、てっぺんのしずく
	FX.mesh(self, FX.cyl(0.07, 0.13, 0.9, 12), stone, Vector3(0, 0.75, 0))
	FX.mesh(self, FX.cyl(0.24, 0.1, 0.1, 16), stone, Vector3(0, 1.2, 0))
	orb_mat = FX.mat(WATER, 0.1, 0.2, 2.2)
	FX.mesh(self, FX.sphere(0.13, 14), orb_mat, Vector3(0, 1.42, 0))
	FX.mesh(self, FX.cyl(0.0, 0.1, 0.18, 12), orb_mat, Vector3(0, 1.57, 0))

	water = Node3D.new()
	add_child(water)
	var wm := FX.mat(Color(WATER.r, WATER.g, WATER.b, 0.62), 0.05, 0.3, 0.9)
	FX.mesh(water, FX.cyl(0.62, 0.62, 0.04, 24), wm, Vector3(0, 0.37, 0))
	# 水面から立ちのぼる、澄んだ小さな泡
	for i in 9:
		var b := FX.bubble(randf_range(0.035, 0.08), WATER, 0.45, 0.04)
		water.add_child(b)
		drops.append({"node": b, "a": randf() * TAU, "r": randf_range(0.14, 0.52), "u": i / 9.0, "base": b.scale})

	light = OmniLight3D.new()
	light.add_to_group("scene_light")
	light.light_color = WATER
	light.light_energy = 1.1
	light.omni_range = 6.0
	light.shadow_enabled = false
	light.position.y = 1.5
	add_child(light)
	t = randf() * 6.0


func _process(delta: float) -> void:
	t += delta
	if used:
		if refill_t > 0.0:
			refill_t -= delta
			if refill_t <= 0.0:
				_set_used(false)
				game.sfx.play_at("blub", global_position, -4.0)
	else:
		for d in drops:
			d["u"] = fposmod(float(d["u"]) + delta * 0.32, 1.0)
			var u: float = d["u"]
			var n: MeshInstance3D = d["node"]
			var a: float = float(d["a"]) + t * 0.3
			var r: float = float(d["r"]) * (1.0 - u * 0.25)
			n.position = Vector3(cos(a) * r, 0.4 + u * 1.5, sin(a) * r)
			n.scale = (d["base"] as Vector3) * sin(u * PI)
		orb_mat.emission_energy_multiplier = 2.2 + sin(t * 2.4) * 0.7

	var p = game.player
	var pp: Vector3 = p.global_position
	var dist := Vector2(pp.x - global_position.x, pp.z - global_position.z).length()
	if dist > REACH or absf(pp.y - global_position.y) > 1.8 or p.frozen or p.captured:
		return
	if used:
		game.set_prompt("清めの泉は、もうかれている…")
	elif not p.has_removable_bubbles():
		game.set_prompt("清めの泉 : 体に泡がついているときに使える (1回だけ)")
	else:
		game.set_prompt("E : 清めの泉の水で、体の泡を洗い流す (1回だけ)")
		if p._just("interact"):
			use()


func use() -> bool:
	if used or not game.player.has_removable_bubbles():
		return false
	game.player.clear_bubbles()
	_set_used(true)
	if game.level.def.get("gallery", false):
		refill_t = REFILL
	for i in 3:
		FX.pop(game.level, global_position + Vector3(0, 0.6 + i * 0.5, 0), WATER, 0.9 - i * 0.2)
	game.sfx.play("heal")
	game.notice("さぁっ… 澄んだ泉の水が、体の泡を洗い流した! (泉の水はかれてしまった)", 3.5)
	game.say("spring")
	return true


# 水を元に戻す (敗北して戻されたとき)
func refill() -> void:
	refill_t = 0.0
	_set_used(false)


func _set_used(v: bool) -> void:
	used = v
	water.visible = not v
	var c := DRY if v else WATER
	orb_mat.albedo_color = c
	orb_mat.emission = c
	orb_mat.emission_energy_multiplier = 0.1 if v else 2.2
	light.visible = not v
