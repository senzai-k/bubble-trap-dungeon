extends Node3D
# 泡が割れたあとに残るもの
#  kind "sticky": 粘着泡の残り。床にとろりと広がった泡の膜と糸。踏むと【粘着】がうつる。
#  kind "hypno" : 催眠泡のガス。ふわふわ漂う藤色のもや。吸い込むと数秒間動けなくなる。

const FX = preload("res://scripts/fx.gd")
const MAX_ACTIVE := 14

var game
var kind := "sticky"
var radius := 1.0
var life := 6.0
var age := 0.0
var vis: Node3D
var mats: Array = []
var puffs: Array = []


static func count_active(tree: SceneTree) -> int:
	return tree.get_nodes_in_group("lingering").size()


func _ready() -> void:
	add_to_group("lingering")
	vis = Node3D.new()
	add_child(vis)
	var c := FX.kind_color(kind)
	if kind == "sticky":
		radius = 1.0
		life = 7.0
		# 床の膜
		var film := FX.mat(Color(c.r, c.g, c.b, 0.55), 0.15, 0.0, 0.25)
		mats.append(film)
		FX.mesh(vis, FX.cyl(radius, radius * 0.9, 0.04, 18), film, Vector3(0, 0.03, 0))
		# ぷっくりしたしずくと、ねばっと伸びた糸
		for i in 5:
			var a := randf() * TAU
			var r := randf_range(0.15, radius * 0.8)
			var blob := FX.mesh(vis, FX.sphere(randf_range(0.08, 0.16), 10), film, Vector3(cos(a) * r, 0.06, sin(a) * r), Vector3.ZERO, Vector3(1, 0.6, 1))
			blob.name = "Blob%d" % i
		for i in 3:
			var a := randf() * TAU
			var strand := FX.mesh(vis, FX.cyl(0.012, 0.02, randf_range(0.25, 0.5), 5), film, Vector3(cos(a) * 0.5, 0.16, sin(a) * 0.5), Vector3(randf_range(-0.5, 0.5), 0, randf_range(-0.5, 0.5)))
			strand.name = "Strand%d" % i
	else:
		radius = 1.5
		life = 4.5
		for i in 7:
			var m := FX.mat(Color(c.r, c.g, c.b, 0.0), 0.9, 0.0, 0.6)
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mats.append(m)
			var a := TAU * i / 7.0
			var p := FX.mesh(vis, FX.sphere(randf_range(0.5, 0.85), 10), m, Vector3(cos(a) * 0.6, randf_range(-0.2, 0.4), sin(a) * 0.6))
			puffs.append({"node": p, "ph": randf() * TAU, "base": p.position})


func _process(delta: float) -> void:
	age += delta
	var k := 1.0 - clampf((age - (life - 1.0)) / 1.0, 0.0, 1.0)   # 最後の1秒で消える
	var p = game.player
	if kind == "sticky":
		for m in mats:
			(m as StandardMaterial3D).albedo_color.a = 0.55 * k
	else:
		var fade_in := clampf(age / 0.35, 0.0, 1.0)
		for m in mats:
			(m as StandardMaterial3D).albedo_color.a = 0.28 * k * fade_in
		for pf in puffs:
			var n: Node3D = pf["node"]
			n.position = (pf["base"] as Vector3) + Vector3(sin(age * 1.3 + pf["ph"]) * 0.2, age * 0.08, cos(age * 1.1 + pf["ph"]) * 0.2)
		vis.scale = Vector3.ONE * (1.0 + age * 0.08)
	if age >= life:
		queue_free()
		return
	if k < 0.4 or p.frozen or p.captured:
		return
	if kind == "sticky":
		var pp: Vector3 = p.global_position
		if Vector2(pp.x - position.x, pp.z - position.z).length() < radius + 0.25 and absf(pp.y - position.y) < 0.6:
			p.touch_sticky_residue()
	else:
		var pc: Vector3 = p.global_position + Vector3(0, 1.0, 0)
		if pc.distance_to(global_position) < radius * vis.scale.x + 0.3:
			p.inhale_hypno_gas()
