extends Node3D
# 泡噴出孔: 不規則な間隔で泡の柱を噴き上げる。
#  予兆の間は周りの空気を吸い込んで引き寄せ、噴き上げると小さな泡をまわりにばら撒く。

const FX = preload("res://scripts/fx.gd")

const WARN := 0.6
const ERUPT := 1.3
const CATCH_R := 2.1
const SUCK_R := 4.2

var game
var kind := "capture"
var t := 0.0
var idle := 2.0
var hit_done := false
var stage := 0
var bubbles: Array = []
var seeds: Array = []
var ring_mat: StandardMaterial3D
var ceiling := false        # true: 天井の噴出孔 (真下へ泡の柱を噴き下ろす)
var vis: Node3D
var mark_mat: StandardMaterial3D


func _ready() -> void:
	t = randf_range(0.5, 3.0)
	idle = t
	vis = Node3D.new()
	add_child(vis)
	if ceiling:
		# 天井に逆さに取りつける。床にはうっすらと濡れた跡
		vis.position.y = game.level.ceil_h(game.level.cell_of(global_position)) - 0.02
		vis.rotation.x = PI
		mark_mat = FX.mat(Color(0.55, 0.75, 0.9, 0.07), 0.2, 0.0, 0.1)
		FX.mesh(self, FX.cyl(CATCH_R, CATCH_R, 0.01, 24), mark_mat, Vector3(0, 0.015, 0))
	FX.mesh(vis, FX.cyl(1.6, 1.6, 0.06, 20), FX.mat(Color(0.12, 0.13, 0.18), 0.5, 0.7), Vector3(0, 0.03, 0))
	var rc := Color(0.4, 0.9, 1.0) if kind == "capture" else FX.kind_color(kind)
	ring_mat = FX.mat(rc, 0.3, 0.0, 1.0)
	FX.mesh(vis, FX.torus(1.25, 1.5), ring_mat, Vector3(0, 0.06, 0), Vector3.ZERO, Vector3(1, 0.25, 1))
	FX.mesh(vis, FX.cyl(0.55, 0.55, 0.08, 14), FX.mat(Color(0.03, 0.03, 0.06), 0.9), Vector3(0, 0.05, 0))
	var bc := Color(0.8, 0.95, 1.0) if kind == "capture" else FX.kind_color(kind)
	for i in 9:
		var b := FX.bubble(0.4, bc, 0.15 if kind == "capture" else 0.55, 0.06)
		b.visible = false
		vis.add_child(b)
		bubbles.append(b)
		seeds.append({
			"off": Vector3(randf_range(-1.1, 1.1), 0, randf_range(-1.1, 1.1)),
			"ph": float(i) / 9.0,
			"r": randf_range(0.35, 0.7),
		})


func _process(delta: float) -> void:
	var p = game.player
	var pp: Vector3 = p.global_position
	var flat := Vector2(pp.x - position.x, pp.z - position.z)
	t -= delta
	match stage:
		0:
			ring_mat.emission_energy_multiplier = 0.8
			if t <= 0.0:
				stage = 1
				t = WARN
				game.sfx.play_at("blub", global_position, -4.0)
		1:
			# 予兆: 小さな泡がぽこぽこ + 吸い込み
			var u := 1.0 - t / WARN
			ring_mat.emission_energy_multiplier = 1.5 + 2.5 * absf(sin(u * 18.0))
			for i in bubbles.size():
				var sd: Dictionary = seeds[i]
				var b: MeshInstance3D = bubbles[i]
				b.visible = true
				var off: Vector3 = sd["off"]
				var ph: float = sd["ph"]
				b.position = off + Vector3(0, 0.1 + absf(sin(u * 9.0 + ph * 6.0)) * 0.35, 0)
				b.scale = Vector3.ONE * (0.1 + 0.12 * u)
			if ceiling:
				mark_mat.albedo_color.a = 0.07 + 0.35 * u
				mark_mat.emission_energy_multiplier = 0.2 + 2.0 * u
			elif flat.length() < SUCK_R and flat.length() > 0.3 and pp.y < 2.5 and not p.captured and p.pull_immune <= 0.0:
				p.push(Vector3(-flat.x, 0, -flat.y).normalized() * 3.4)
			if t <= 0.0:
				stage = 2
				t = ERUPT
				hit_done = false
				game.sfx.play_at("geyser", global_position, -3.0)
				_scatter()
		2:
			var u := 1.0 - t / ERUPT
			ring_mat.emission_energy_multiplier = 4.0
			var fade := sin(clampf(u, 0.0, 1.0) * PI)
			for i in bubbles.size():
				var sd: Dictionary = seeds[i]
				var b: MeshInstance3D = bubbles[i]
				var off: Vector3 = sd["off"]
				var ph: float = sd["ph"]
				var r: float = sd["r"]
				var k := fposmod(u * 2.2 + ph, 1.0)
				b.visible = true
				b.position = off * (0.6 + k * 0.5) + Vector3(0, k * 4.4, 0)
				b.scale = Vector3.ONE * r * (0.5 + k * 0.7) * maxf(fade, 0.2)
			if not hit_done and u > 0.03 and u < 0.9:
				if flat.length() < CATCH_R and pp.y < 3.2:
					hit_done = true
					if p.captured:
						p.reinforce(3.0)
					elif kind == "return":
						p.capture(14.0, "オレンジの泡に包まれた! 早く割らないと灯火まで運び戻される!", {"tint": FX.kind_color("return"), "return_t": 6.0})
					elif kind == "capture":
						p.capture(15.0, "天井から噴き下ろした泡に包まれた!" if ceiling else "床から噴き上がった泡に包まれた!")
					else:
						p.hit_by_bubble(kind, 14.0, Vector3.UP)
			if t <= 0.0:
				stage = 0
				t = randf_range(1.3, 3.0)
				if ceiling:
					mark_mat.albedo_color.a = 0.07
					mark_mat.emission_energy_multiplier = 0.1
				for b in bubbles:
					b.visible = false


# 噴き上げた泡が小さなシャボン玉になってまわりに降る
func _scatter() -> void:
	var kinds: Array = game.bubble_kinds("trap", game.level.def.get("debuffs", ["bind"]))
	var n := 6
	var a0 := randf() * TAU
	for i in n:
		var a := a0 + TAU * i / float(n)
		var k: String = kinds[randi() % kinds.size()]
		if ceiling:
			# 天井からぽたぽたと降ってくる泡
			var vc := Vector3(cos(a) * randf_range(1.5, 3.0), -1.0, sin(a) * randf_range(1.5, 3.0))
			game.level.shoot(k, vis.global_position + Vector3(cos(a) * 1.0, -0.9, sin(a) * 1.0), vc, 0.3, 3.0, 0.0, 10.0, {"gravity": 4.0})
			continue
		var v := Vector3(cos(a) * randf_range(2.5, 4.0), randf_range(4.5, 6.0), sin(a) * randf_range(2.5, 4.0))
		game.level.shoot(k, global_position + Vector3(cos(a) * 0.8, 1.2, sin(a) * 0.8), v, 0.3, 3.5, 0.0, 10.0, {"gravity": 7.0})
