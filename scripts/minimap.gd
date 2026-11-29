extends Control
# 歩いた場所が埋まっていくミニマップ (マップの大きさに合わせて縮尺が変わる)

var game
var t := 0.0


func _process(delta: float) -> void:
	t += delta
	if t > 0.08:
		t = 0.0
		if game != null and game.level != null and game.player != null:
			game.level.reveal(game.level.cell_of(game.player.global_position))
		queue_redraw()


func _draw() -> void:
	if game == null or game.level == null or game.player == null:
		return
	var lv = game.level
	var p = game.player
	var pp: Vector3 = p.global_position
	var lw: int = lv.w
	var lh: int = lv.h
	var S: float = floorf(minf(size.x / float(lw), size.y / float(lh)))
	S = clampf(S, 3.0, 9.0)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.02, 0.08, 0.45))
	var origin := size * 0.5 - Vector2(lw, lh) * S * 0.5
	var g := maxf(S - 1.0, 1.0)
	for c in lv.explored:
		var cv: Vector2i = c
		var s: String = lv.ch(cv)
		var col := Color(0.72, 0.78, 1.0, 0.8)
		if s == "~":
			col = Color(1.0, 0.7, 0.95, 0.85)
		elif s == "f":
			col = Color(1.0, 1.0, 1.0, 0.9)
		elif s == "p":
			col = Color(0.25, 0.3, 0.6, 0.7)
		elif s == "b":
			col = Color(0.95, 0.8, 0.5, 0.9)
		elif s == "t" and lv.tiles.has(cv) and lv.tiles[cv].soap:
			col = Color(1.0, 0.7, 0.95, 0.85)
		elif s == ":":
			col = Color(1.0, 0.82, 0.9, 0.9)
		elif lv.hollows.has(cv):
			col = Color(0.6, 1.0, 0.85, 0.9)
		elif lv.hmap.has(cv):
			col = Color(0.85, 0.9, 1.0, 0.9)
		draw_rect(Rect2(origin + Vector2(cv.x, cv.y) * S, Vector2(g, g)), col)
	for c in lv.doors:
		var cv: Vector2i = c
		draw_rect(Rect2(origin + Vector2(cv.x, cv.y) * S, Vector2(g, g)), Color(1.0, 0.8, 0.3, 0.95))
	var ec: Vector2i = lv.exit_cell
	if ec.x >= 0 and lv.explored.has(ec):
		draw_rect(Rect2(origin + Vector2(ec.x, ec.y) * S, Vector2(g, g)), Color(0.3, 1.0, 1.0, 1.0))
	# 清めの泉 (かれると灰色)
	for f in get_tree().get_nodes_in_group("fountain"):
		if f.is_queued_for_deletion() or not lv.explored.has(lv.cell_of(f.global_position)):
			continue
		var fp := origin + Vector2(f.global_position.x, f.global_position.z) / 4.0 * S
		draw_circle(fp, maxf(2.5, S * 0.45), Color(0.55, 0.55, 0.65, 0.9) if f.used else Color(0.3, 1.0, 0.75, 1.0))
	var mp := origin + Vector2(pp.x, pp.z) / 4.0 * S
	var yaw: float = p.yaw
	var fwd := Vector2(-sin(yaw), -cos(yaw))
	draw_circle(mp, 3.5, Color(1.0, 0.35, 0.45))
	draw_line(mp, mp + fwd * 8.0, Color(1.0, 0.9, 0.5), 2.0)
