extends RefCounted
# クラゲの丸呑み (泡クラゲ jelly.gd と、泡クラゲの女王 jelly_queen.gd で共通)。
#  相手が「縮小」している間だけ: 頭上へ寄る → かさを広げて、ゆっくり下りる → 真下にいれば丸呑み。
#  呑んだら少し浮いて漂い、時間がたつ (か、もがいて抜け出される) と、シャボン玉に包んで吐き出す。
#  使う側は belly_pos() / spit() / on_player_left() / exit_point() を、ここへ取り次ぐ。
#  使う側のノードには bell (かさ)、game がいること。

const FX = preload("res://scripts/fx.gd")

const SEEK := 6.0        # この中に縮んだ相手がいると、丸呑みをねらう (m)
const CHASE := 2.3       # ねらって寄るときの速さ
const READY_T := 0.55    # 下りる前に、かさを広げて合図する時間
const DOWN_T := 1.25     # 下りるのにかかる時間
const FOLLOW := 1.5      # 下りながら追う速さ (走れば逃げられる)
const COOL := 4.5        # 吐き出した / 空振りしたあと、次にねらうまで
const SPIT_SPEED := 2.6

var owner_node: Node3D
var cfg: Dictionary = {}
var mode := "none"       # none / seek / ready / down / hold / up
var mt := 0.0
var cool := 1.0
var size := 1.0          # かさの大きさ (使う側が、揺れに掛ける)
var from_y := 3.0
var drift := Vector3.ZERO
var drift_t := 0.0
var t := 0.0
var hinted := false


func setup(who: Node3D, settings: Dictionary) -> void:
	owner_node = who
	cfg = settings


# 丸呑みの動きをしている間は true (使う側は、ふだんの動きを止める)
func busy() -> bool:
	return mode != "none"


# いま、相手をねらってよいか
func _wants(p) -> bool:
	return p.has_status("shrink") and not p.captured and not p.frozen and p.invuln <= 0.0


func tick(delta: float, awake: bool) -> bool:
	t += delta
	var game = owner_node.game
	var p = game.player
	var bell: Node3D = owner_node.bell
	var to: Vector3 = p.global_position - owner_node.global_position
	to.y = 0.0
	var d := to.length()
	cool = maxf(0.0, cool - delta)
	var want_size := 1.0
	match mode:
		"none":
			if awake and cool <= 0.0 and _wants(p) and d < SEEK:
				mode = "seek"
				if not hinted:
					hinted = true
					game.message(tr_("小さくなった体を、%sが狙っている…! 真下から逃げて!") % tr_(cfg["name"]), 2.5)
		"seek":
			want_size = 1.2
			if not _wants(p) or d > SEEK + 2.0 or not awake:
				mode = "up"
			else:
				_move(to, d, CHASE, delta)
				if d < 0.7:
					mode = "ready"
					mt = READY_T
					game.sfx.play_at("charge", owner_node.global_position, -6.0)
		"ready":
			want_size = float(cfg["grow"])
			mt -= delta
			_move(to, d, FOLLOW, delta)
			# かさを広げながら、ぷるぷる震える (下りてくる合図)
			bell.position.y += sin(t * 34.0) * 0.015
			if not _wants(p):
				mode = "up"
			elif mt <= 0.0:
				mode = "down"
				mt = 0.0
				from_y = bell.position.y
		"down":
			want_size = float(cfg["grow"])
			mt += delta
			var u := clampf(mt / DOWN_T, 0.0, 1.0)
			var floor_y: float = p.global_position.y - owner_node.global_position.y
			bell.position.y = lerpf(from_y, float(cfg["low"]) + clampf(floor_y, 0.0, 3.0), u * u * (3.0 - 2.0 * u))
			_move(to, d, FOLLOW, delta)
			if u >= 0.72 and d < float(cfg["reach"]) and _wants(p) and absf(floor_y) < 1.6:
				if not _gulp(p):
					mode = "up"
					cool = COOL
			elif u >= 1.0:
				game.message("ふわっ… クラゲのかさを、間一髪でかわした!", 1.8)
				mode = "up"
				cool = COOL
		"hold":
			want_size = float(cfg["grow"])
			bell.position.y = move_toward(bell.position.y, float(cfg["held"]) + sin(t * 1.7) * 0.14, delta * 0.9)
			# あてもなく、ゆっくり漂う (中の人は振り回さない)
			drift_t -= delta
			if drift_t <= 0.0:
				drift_t = randf_range(1.2, 2.2)
				var a := randf() * TAU
				drift = Vector3(cos(a), 0, sin(a)) * 0.7
			var lv = game.level
			if game.over_quiet():
				# ゲームオーバーの部屋では、穴の上の浮島のまわりも ただよう (壁にだけぶつかる)
				var flown: Vector3 = lv.fly(owner_node.position, drift * delta, 1.0)
				if flown.distance_to(owner_node.position) < drift.length() * delta * 0.5:
					drift = -drift
				owner_node.position = flown
			elif lv.is_ground_cell(lv.cell_of(lv.slide(owner_node.position, drift * delta, 1.0))):
				owner_node.position = lv.slide(owner_node.position, drift * delta, 1.0)
			else:
				drift = -drift
		"up":
			bell.position.y = move_toward(bell.position.y, float(cfg["hover"]), delta * 1.5)
			if absf(bell.position.y - float(cfg["hover"])) < 0.05:
				mode = "none"
	size = move_toward(size, want_size, delta * 1.6)
	return busy()


# 下りてくる間、触手は外へ広がり、呑んだあとは体の下にそっと垂れる
func tentacle_tilt(tp: Node3D) -> Vector3:
	var open := 0.0
	if mode == "ready" or mode == "down":
		open = 0.75
	elif mode == "hold":
		open = 0.28
	var out := Vector2(tp.position.x, tp.position.z).normalized()
	return Vector3(-out.y, 0.0, out.x) * open


func _move(to: Vector3, d: float, speed: float, delta: float) -> void:
	if d < 0.05:
		return
	var np: Vector3 = owner_node.position + to / d * minf(speed * delta, d)
	if not owner_node.game.level.solid_at(np, 0.7):
		owner_node.position = np


func _gulp(p) -> bool:
	var game = owner_node.game
	if not p.swallow(owner_node, float(cfg["hold"]), float(cfg["escape"])):
		return false
	mode = "hold"
	drift_t = 0.8
	drift = Vector3.ZERO
	FX.pop(game.level, p.global_position + Vector3(0, 0.5, 0), cfg["color"], 1.0)
	game.sfx.play_at("blub", owner_node.global_position, 3.0)
	game.message(tr_("すぽんっ… 小さくなった体ごと、%sのかさの中へ呑み込まれた! (中にいる間も気力は減る)") % tr_(cfg["name"]), 3.5)
	return true


# 取り込んだ相手を置く位置 (足もと)。かさのまん中あたりに浮かぶ
func belly_pos() -> Vector3:
	var bell: Node3D = owner_node.bell
	return owner_node.global_position + Vector3(sin(t * 1.3) * 0.07, bell.position.y - 0.46 + sin(t * 2.1) * 0.05, cos(t * 1.1) * 0.07)


# シャボン玉に包んで吐き出す (broke = もがいて抜け出された)
func spit(broke: bool = false) -> void:
	var game = owner_node.game
	var p = game.player
	if not p.swallowed or p.swallower != owner_node:
		return
	var dir := _open_dir()
	var msg := tr_("ぷはっ… もがいて%sのかさから抜け出した! …けれど、シャボン玉に包まれたままだ!") if broke else tr_("ぽわんっ… シャボン玉に包まれたまま、%sのかさから吐き出された!")
	p.spit_out(dir * SPIT_SPEED, "", float(cfg["power"]), broke, msg % tr_(cfg["name"]))
	FX.pop(game.level, belly_pos() + dir * 0.9, cfg["color"], 0.8)
	game.sfx.play_at("bigpop", owner_node.global_position, -4.0)
	on_player_left()


# 相手が中からいなくなった (吐き出した / 護符で抜けられた)
func on_player_left() -> void:
	if mode != "hold":
		return
	mode = "up"
	cool = COOL


# 中から出るときの場所 (かさのすぐ外の、床のある側)
func exit_point() -> Vector3:
	var lv = owner_node.game.level
	var at: Vector3 = owner_node.global_position + _open_dir() * (float(cfg["reach"]) + 0.9)
	at.y = maxf(lv.floor_h(at), 0.0) + 0.1
	return at


func _open_dir() -> Vector3:
	var lv = owner_node.game.level
	var a0 := randf() * TAU
	var best := Vector3(cos(a0), 0, sin(a0))
	var best_run := -1
	for i in 12:
		var a := a0 + TAU * i / 12.0
		var dir := Vector3(cos(a), 0, sin(a))
		var run := 0
		for s in range(1, 7):
			var at: Vector3 = owner_node.global_position + dir * float(s) * 0.75
			if lv.blocked_at(at, 0.6) or not lv.is_ground_cell(lv.cell_of(at)):
				break
			run = s
		if run > best_run:
			best_run = run
			best = dir
	return best


static func tr_(s: String) -> String:
	return String(TranslationServer.translate(s))
