extends Node3D
# 巨大泡スライムがばらまく泡沼
#  泡のかたまりが山なりに飛んで、落ちた所にしばらく泡沼が残る。
#  上にいる間は、床の泡沼と同じ (足が遅くなり、立っていると手足に泡がくっつく)。ジャンプで飛び越えられる。
#  戦いが終わったとき (倒した / やり直し) は、まとめて消える。

const FX = preload("res://scripts/fx.gd")

const RADIUS := 1.75         # 泡沼の広さ
const LIFE := 22.0           # 残る秒数 (標準。life で変えられる)
const FADE := 2.5            # 最後のこの秒数で、しぼんで消える
const GROW := 0.35           # 落ちてから広がりきるまで
const ARC_H := 3.0           # 飛ぶ山の高さ
const MAX_ACTIVE := 9        # 一度に残る数 (飛んでいる途中のものも数える)

var game
var from := Vector3.ZERO     # 飛びはじめる位置
var to := Vector3.ZERO       # 落ちる位置 (床)
var flight := 1.3            # 飛んでいる時間
var life := LIFE             # 残る秒数 (アルラウネの花の爆弾は長い)
var age := 0.0
var landed := false
var glob: Node3D = null
var mark: Node3D = null
var pool: Node3D = null
var blobs: Array = []


func _ready() -> void:
	add_to_group("summoned")
	add_to_group("foam_patch")
	var foam := FX.mat(Color(0.94, 0.98, 1.0, 0.85), 0.25, 0.0, 0.25)
	# 飛んでいる泡のかたまり
	glob = Node3D.new()
	add_child(glob)
	for i in 6:
		var off := Vector3(randf_range(-0.3, 0.3), randf_range(-0.25, 0.25), randf_range(-0.3, 0.3))
		FX.mesh(glob, FX.sphere(randf_range(0.18, 0.34), 10), foam, off)
	glob.global_position = from
	# 落ちてくる場所の目印
	mark = Node3D.new()
	add_child(mark)
	mark.global_position = to + Vector3(0, 0.05, 0)
	FX.mesh(mark, FX.torus(RADIUS - 0.14, RADIUS), FX.mat(Color(0.95, 0.98, 1.0, 0.75), 0.4, 0.0, 1.0), Vector3.ZERO, Vector3.ZERO, Vector3(1, 0.12, 1))


# この位置が泡沼の上か
func covers(pos: Vector3) -> bool:
	if not landed:
		return false
	return Vector2(pos.x - to.x, pos.z - to.z).length() < RADIUS * _size() and absf(pos.y - to.y) < 0.6


# いまの広がり (0〜1)
func _size() -> float:
	var t := age - flight
	return minf(clampf(t / GROW, 0.0, 1.0), clampf((life - t) / FADE, 0.0, 1.0))


func _process(delta: float) -> void:
	age += delta
	if not landed:
		var u := clampf(age / flight, 0.0, 1.0)
		glob.global_position = from.lerp(to, u) + Vector3(0, 4.0 * ARC_H * u * (1.0 - u), 0)
		glob.rotation += Vector3(3.0, 2.0, 0.0) * delta
		if u >= 1.0:
			_land()
		return
	if age - flight >= life:
		queue_free()
		return
	var k := maxf(_size(), 0.01)
	pool.scale = Vector3(k, minf(1.0, k * 1.5), k)
	for b in blobs:
		var n: Node3D = b["node"]
		n.position.y = float(b["y"]) + sin(age * 2.2 + float(b["ph"])) * 0.05


func _land() -> void:
	landed = true
	age = flight
	add_to_group("foam_pool")
	glob.queue_free()
	glob = null
	mark.queue_free()
	mark = null
	pool = Node3D.new()
	add_child(pool)
	pool.global_position = to
	pool.scale = Vector3.ONE * 0.01
	var foam := FX.mat(Color(0.92, 0.96, 1.0, 0.8), 0.25, 0.0, 0.25)
	FX.mesh(pool, FX.cyl(RADIUS, RADIUS, 0.04, 28), FX.mat(Color(0.82, 0.9, 1.0, 0.55), 0.2, 0.0, 0.3), Vector3(0, 0.03, 0))
	for i in 20:
		var a := TAU * i / 20.0 * 2.39
		var r := RADIUS * 0.86 * sqrt((i + 0.5) / 20.0)
		var s := randf_range(0.18, 0.42)
		var y := randf_range(-0.03, 0.08)
		var m := FX.mesh(pool, FX.sphere(s, 10), foam, Vector3(cos(a) * r, y, sin(a) * r))
		blobs.append({"node": m, "y": y, "ph": randf() * TAU})
	FX.pop(game.level, to + Vector3(0, 0.3, 0), Color(0.92, 0.97, 1.0), 0.9)
	game.sfx.play_at("foam", to, -3.0)
