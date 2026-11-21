extends Node3D
# 狭い通路: 入ると後ろから巨大なシャボン玉が転がってくる (割れない)。
# 立ち止まると追いつかれ、通路の入口まで転がし戻される。

const FX = preload("res://scripts/fx.gd")
const RADIUS := 1.75

var game
var cells: Array = []
var out_a := Vector2i.ZERO
var out_b := Vector2i.ZERO
var room_org := Vector2i.ZERO
var pts: Array = []
var state := 0      # 0 待機, 1 追跡中, 2 プレイヤーが出るまで休み
var s := 0.0
var speed := 0.0
var path: Array = []
var was_inside := false
var ball: MeshInstance3D


var traps: Array = []   # 通路の中の輪っか・天井の泡 (追いかけっこのたびに張り直す)


func _ready() -> void:
	for c in cells:
		pts.append(game.level.center(c))
	ball = FX.kind_bubble("capture", RADIUS, true)
	ball.visible = false
	add_child(ball)
	var lv = game.level
	for key in ["W", "C"]:
		for n in lv.spawned.get(key, []):
			if is_instance_valid(n) and lv.in_room(n.global_position, room_org):
				traps.append(n)
	# 横の大砲は「通りかかった瞬間」を狙う感知型にする
	for n in lv.spawned.get(">", []):
		if is_instance_valid(n) and lv.in_room(n.global_position - n.dir * 2.5, room_org):
			n.sensor = true


func _rearm() -> void:
	for n in traps:
		if is_instance_valid(n) and n.has_method("rearm"):
			n.rearm()


func _inside(pos: Vector3) -> bool:
	var c: Vector2i = game.level.cell_of(pos)
	return cells.has(c)


func _process(delta: float) -> void:
	var p = game.player
	var pp: Vector3 = p.global_position
	var inside := _inside(pp)
	match state:
		0:
			if inside and not was_inside and not p.captured and not p.frozen:
				var c: Vector2i = game.level.cell_of(pp)
				var near_a: bool = c == cells[0] or c == cells[1]
				var near_b: bool = c == cells[cells.size() - 1] or c == cells[cells.size() - 2]
				if near_a or near_b:
					_start(near_a)
		1:
			speed = minf(5.7, speed + 0.9 * delta)
			s += speed * delta
			var wp := _at(s)
			ball.global_position = wp + Vector3(0, RADIUS + 0.05, 0)
			ball.rotate(Vector3.UP.cross(_dir_at(s)).normalized(), speed * delta / RADIUS)
			var pc: Vector3 = pp + Vector3(0, 0.9, 0)
			if pc.distance_to(ball.global_position) < RADIUS + 0.4 and not p.frozen:
				if p.captured:
					p.reinforce(4.0)
					_finish(true)
				elif p.invuln <= 0.0:
					var back: Array = []
					var k := _index_at(s)
					for i in range(k, -1, -1):
						back.append(path[i] + Vector3(0, 0.9, 0))
					p.capture(16.0, "巨大なシャボン玉に追いつかれた! 通路の入口まで転がし戻される…", {"carry": back, "speed": 8.0, "after": 10.0, "roll": true})
					_finish(false)
					_rearm()
					state = 2
			elif s >= _total() - 0.5:
				_finish(true)
				if not inside:
					game.message("ふう… 巨大シャボン玉から逃げ切った!")
			elif not inside and not p.captured and pp.distance_to(ball.global_position) > 10.0:
				_finish(true)
		2:
			if not inside:
				state = 0
	was_inside = inside


func _start(from_a: bool) -> void:
	state = 1
	s = 0.0
	speed = 3.6
	path = []
	var outside: Vector2i = out_a if from_a else out_b
	path.append(game.level.center(outside))
	if from_a:
		path.append_array(pts)
	else:
		var rp := pts.duplicate()
		rp.reverse()
		path.append_array(rp)
	_rearm()
	ball.visible = true
	ball.scale = Vector3.ONE * RADIUS
	ball.global_position = path[0] + Vector3(0, RADIUS, 0)
	game.sfx.play_at("roll", ball.global_position, 3.0)
	game.message("ゴロゴロゴロ… 背後から巨大なシャボン玉が転がってくる! 止まるな!", 3.5)


func _finish(pop: bool) -> void:
	if pop and ball.visible:
		FX.pop(game.level, ball.global_position, Color(0.85, 0.95, 1.0), RADIUS)
		game.sfx.play_at("bigpop", ball.global_position, -2.0)
	ball.visible = false
	state = 2 if _inside(game.player.global_position) else 0


func _total() -> float:
	var t := 0.0
	for i in range(1, path.size()):
		t += (path[i] as Vector3).distance_to(path[i - 1])
	return t


func _index_at(dist: float) -> int:
	var t := 0.0
	for i in range(1, path.size()):
		t += (path[i] as Vector3).distance_to(path[i - 1])
		if t >= dist:
			return i - 1
	return path.size() - 1


func _at(dist: float) -> Vector3:
	var t := dist
	for i in range(1, path.size()):
		var a: Vector3 = path[i - 1]
		var b: Vector3 = path[i]
		var seg := a.distance_to(b)
		if t <= seg:
			return a.lerp(b, t / maxf(seg, 0.001))
		t -= seg
	return path[path.size() - 1]


func _dir_at(dist: float) -> Vector3:
	var a := _at(dist)
	var b := _at(dist + 0.3)
	var d := b - a
	if d.length() < 0.001:
		return Vector3.FORWARD
	return d.normalized()
