extends Node3D
# 坂の上から次々に転がってくる大きなシャボン玉 (割れない)。
# 巻き込まれると、シャボン玉ごと坂の下まで転がされてしまう。左右のくぼみが安全地帯。

const FX = preload("res://scripts/fx.gd")

var game
var bottom := Vector3.ZERO
var room_org := Vector2i.ZERO
var room_size := Vector2i(7, 7)
var down := Vector3.BACK
var lateral := Vector3.RIGHT
var length := 20.0
var spawn_t := 1.0
var balls: Array = []
var active := false
var warned := false


func _ready() -> void:
	var d := bottom - position
	d.y = 0.0
	length = d.length()
	down = d / maxf(length, 0.01)
	lateral = down.cross(Vector3.UP).normalized()
	# 坂の上の泡の巣 (飾り)
	var nest := FX.mat(Color(0.9, 0.95, 1.0, 0.85), 0.3, 0.0, 0.3)
	for i in 7:
		var off := lateral * randf_range(-5.0, 5.0) - down * randf_range(1.2, 1.8)
		var b := FX.mesh(self, FX.sphere(1.0, 10), nest, off + Vector3(0, randf_range(0.1, 0.4), 0))
		b.scale = Vector3.ONE * randf_range(0.3, 0.6)


func _process(delta: float) -> void:
	var p = game.player
	var inside: bool = game.level.in_room(p.global_position, room_org, room_size)
	if inside and not active:
		active = true
		spawn_t = 0.6
		if not warned:
			warned = true
	elif not inside and active and balls.is_empty():
		active = false
	if active and inside:
		spawn_t -= delta
		if spawn_t <= 0.0:
			spawn_t = randf_range(1.1, 2.0)
			_spawn()
			if randf() < 0.35:
				_spawn()
	for i in range(balls.size() - 1, -1, -1):
		if _step(balls[i], delta, p):
			balls.remove_at(i)


func _spawn() -> void:
	var r := randf_range(0.95, 1.7)
	var lim := 6.0 - r * 0.8
	var b := {
		"r": r,
		"l": randf_range(-lim, lim),
		"lim": lim,
		"s": -0.5,
		"v": 0.0,
		"vmax": randf_range(6.5, 10.0),
		"zig": randf_range(1.5, 3.0) if randf() < 0.3 else 0.0,
		"ph": randf() * TAU,
		"grow": 0.7,
		"node": FX.kind_bubble("capture", r, true),
	}
	var mi: MeshInstance3D = b["node"]
	mi.scale = Vector3.ONE * 0.05
	add_child(mi)
	balls.append(b)
	game.sfx.play_at("roll", global_position, -2.0)


# 1つ動かす。消えたら true
func _step(b: Dictionary, delta: float, p) -> bool:
	var mi: MeshInstance3D = b["node"]
	var r: float = b["r"]
	if b["grow"] > 0.0:
		b["grow"] -= delta
		mi.scale = Vector3.ONE * r * clampf(1.0 - b["grow"] / 0.7, 0.05, 1.0)
	else:
		b["v"] = minf(b["vmax"], b["v"] + 5.5 * delta)
		b["s"] += b["v"] * delta
		mi.rotate(lateral, b["v"] * delta / r)
	var l: float = b["l"]
	if b["zig"] > 0.0:
		l = clampf(l + sin(b["s"] * 0.35 + b["ph"]) * b["zig"], -b["lim"], b["lim"])
	var wp: Vector3 = global_position + down * b["s"] + lateral * l
	wp.y = game.level.floor_h(wp) + r
	mi.global_position = wp
	if b["s"] > length + 1.0:
		FX.pop(game.level, wp, Color(0.85, 0.95, 1.0), r)
		game.sfx.play_at("pop", wp, -2.0)
		mi.queue_free()
		return true
	# プレイヤーとの接触
	var pc: Vector3 = p.global_position + Vector3(0, 0.9, 0)
	if b["grow"] <= 0.1 and pc.distance_to(wp) < r + 0.45 and not p.frozen:
		if p.captured:
			p.reinforce(3.0)
		elif p.invuln <= 0.0:
			var path: Array = [bottom + Vector3(0, 0.9, 0)]
			p.capture(16.0, "転がってきたシャボン玉に巻き込まれた! ころころ… 坂の下まで転がされる!", {"carry": path, "speed": maxf(7.0, b["v"]), "after": 10.0, "roll": true})
			mi.queue_free()
			return true
	return false
