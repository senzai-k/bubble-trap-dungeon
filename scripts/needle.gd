extends Node3D
# プレイヤーが投げる針。シャボン玉を割り、敵にダメージを与える。

const FX = preload("res://scripts/fx.gd")

var game
var dir := Vector3.FORWARD
var speed := 30.0
var dist := 0.0
var max_dist := 19.0
var prev_pos := Vector3.ZERO
# 縮小中の小さな針: シャボン玉 (グループ bubble_target と泡の繭) は割れず、ほかは 2 回当てて 1 回ぶん
var tiny := false


func _ready() -> void:
	var m := FX.cyl(0.0, 0.04, 0.85, 6)
	var mi := FX.mesh(self, m, FX.mat(Color(1.0, 0.95, 0.7), 0.3, 0.6, 3.5))
	mi.rotation.x = -PI * 0.5
	if tiny:
		mi.scale = Vector3.ONE * 0.45
	var up := Vector3.UP
	if absf(dir.y) > 0.95:
		up = Vector3.RIGHT
	look_at(global_position + dir, up)
	prev_pos = global_position - dir * 0.5   # 投げた手元 (泡の繭の膜をまたいで生まれても当たるように)


func _process(delta: float) -> void:
	var total := speed * delta
	var steps := maxi(1, int(ceil(total / 0.35)))
	var step := total / steps
	for i in steps:
		position += dir * step
		dist += step
		if _check():
			return
		prev_pos = global_position
	if dist > max_dist:
		queue_free()


func _check() -> bool:
	var lv = game.level
	# 泡の繭のドームの膜 (壁ぎわの繭でも膜に先に当たるように、壁より先に調べる)
	for c in get_tree().get_nodes_in_group("cocoon"):
		if c.needle_hits(global_position, prev_pos):
			if tiny:
				_deflect(prev_pos)
				return true
			c.on_needle(dir)
			FX.pop(game.level, prev_pos, Color(0.9, 0.95, 1.0), 0.2)
			queue_free()
			return true
	if position.y < lv.floor_h(global_position) + 0.05 or position.y > lv.ceil_h(lv.cell_of(global_position)) - 0.05 or lv.solid_at(global_position):
		FX.pop(game.level, global_position - dir * 0.2, Color(1.0, 0.95, 0.7), 0.12)
		queue_free()
		return true
	# 割れない泡の壁は針をはじく
	for w in get_tree().get_nodes_in_group("bubble_wall"):
		if w.hard and (w.aim_point() as Vector3).distance_to(global_position) < w.radius:
			game.sfx.play_at("clink", global_position, -6.0)
			FX.pop(game.level, global_position - dir * 0.2, Color(1.0, 0.85, 0.4), 0.15)
			queue_free()
			return true
	# 的のまわりを回ってじゃまをするもの (封印の泡の金の泡)
	for b in get_tree().get_nodes_in_group("needle_block"):
		if b.blocks_needle(global_position):
			queue_free()
			return true
	for t in get_tree().get_nodes_in_group("target"):
		var ap: Vector3 = t.aim_point()
		var hr: float = t.hit_radius
		if ap.distance_to(global_position) < hr + 0.25:
			if tiny:
				_tiny_hit(t)
			else:
				t.on_needle(dir)
				queue_free()
			return true
	return false


func _tiny_hit(t: Node) -> void:
	if t.is_in_group("bubble_target"):
		_deflect(global_position - dir * 0.2)
		return
	var n := int(t.get_meta("tiny_hits", 0)) + 1
	t.set_meta("tiny_hits", n)
	if n % 2 == 0:
		t.on_needle(dir)
	else:
		FX.pop(game.level, global_position, Color(1.0, 0.95, 0.7), 0.14)
		game.sfx.play_at("hit", global_position, -12.0)
	queue_free()


# 小さな針は、シャボン玉の膜にぷにっと弾かれる
func _deflect(at: Vector3) -> void:
	FX.pop(game.level, at, Color(0.85, 0.7, 1.0), 0.14)
	game.sfx.play_at("squeak", at, -6.0)
	if game.player.tiny_msg_cd <= 0.0:
		game.player.tiny_msg_cd = 4.0
		game.message("小さな針は、シャボン玉にぷにっと弾かれた… (縮小中はシャボン玉を割れない)", 2.2)
	queue_free()
